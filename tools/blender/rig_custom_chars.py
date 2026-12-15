"""Adapta modelos 3D prontos (sem esqueleto) ao jogo: reduz a malha, encaixa o esqueleto do Strike Go,
calcula os pesos da pele e exporta com as mesmas animacoes idle/walk/run de build_characters.py.

Uso:
    blender -b -P tools/blender/rig_custom_chars.py -- <terror_src.glb> <police_src.glb> <pasta_saida> [renders]

Os modelos de origem precisam estar em pe, de frente para -Y do Blender (+Z do glTF), bracos para baixo.
"""
import bpy
import math
import os
import sys
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_characters as bc  # noqa: E402  (animacoes e Keyer)

argv = sys.argv[sys.argv.index("--") + 1:]
SRC = {"terror": argv[0], "police": argv[1]}
OUT = argv[2]
RENDERS = argv[3] if len(argv) > 3 else None
H = 1.80
TRIS = 12000
TEX = 1024

# raio tipico de cada osso (m): a distancia ate o osso e dividida por ele na hora de pesar a pele
RADIUS = {"Hips": 0.17, "Spine": 0.17, "Spine1": 0.18, "Neck": 0.07, "Head": 0.13,
          "Shoulder": 0.08, "Arm": 0.075, "ForeArm": 0.06, "Hand": 0.055, "UpLeg": 0.11, "Leg": 0.085, "Foot": 0.07}


def short(name):
    for p in ("Left", "Right"):
        if name.startswith(p):
            return name[len(p):]
    return name


# ------------------------------------------------------------------ malha
def load_mesh(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = bc.FPS
    bpy.ops.import_scene.gltf(filepath=path)
    ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    ob.parent = None
    for o in list(bpy.context.scene.objects):
        if o != ob:
            bpy.data.objects.remove(o)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    co = np.array([v.co for v in ob.data.vertices])
    mn, mx = co.min(0), co.max(0)
    s = H / (mx[2] - mn[2])
    ob.location = Vector((-(mn[0] + mx[0]) / 2 * s, -(mn[1] + mx[1]) / 2 * s, -mn[2] * s))
    ob.scale = (s, s, s)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    n0 = len(ob.data.polygons)
    # junta antes vertices duplicados nas costuras e reduz sem cruzar as ilhas de UV
    # (senao um triangulo pega o fundo preto da textura entre as ilhas)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.object.mode_set(mode="OBJECT")
    mod = ob.modifiers.new("dec", "DECIMATE")
    mod.ratio = TRIS / n0
    mod.delimit = {"UV"}
    bpy.ops.object.modifier_apply(modifier="dec")
    ob.name = ob.data.name = "Body"
    # textura menor para o celular
    for mat in ob.data.materials:
        mat.name = "Body"
        for node in mat.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image:
                img = node.image
                if max(img.size) > TEX:
                    img.scale(TEX, TEX)
                _bleed(img)
                img.pack()
    print("[rig] %s: %d -> %d triangulos" % (path, n0, len(ob.data.polygons)))
    return ob


def _bleed(img, steps=24):
    """Espalha a cor das ilhas sobre o fundo preto do atlas (evita costuras escuras)."""
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb = px[:, :, :3]
    filled = rgb.sum(2) > 0.04
    for _ in range(steps):
        if filled.all():
            break
        acc = np.zeros_like(rgb)
        cnt = np.zeros((h, w), np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            m = np.roll(filled, (dy, dx), (0, 1))
            acc += np.roll(rgb, (dy, dx), (0, 1)) * m[:, :, None]
            cnt += m
        grow = (~filled) & (cnt > 0)
        rgb[grow] = acc[grow] / cnt[grow][:, None]
        filled |= grow
    px[:, :, :3] = rgb
    img.pixels[:] = px.ravel()


# ------------------------------------------------------------------ esqueleto medido na malha
def fit_bones(co):
    def sl(z, dz=0.025):
        return co[np.abs(co[:, 2] - z) < dz]

    def leg(z, s):
        p = sl(z)
        p = p[(s * p[:, 0] > 0.02) & (np.abs(p[:, 0]) < 0.27)]  # sem as maos, que ficam na altura da coxa
        return np.array([p[:, 0].mean(), p[:, 1].mean(), z])

    def arm(z, s, depth):
        p = sl(z)
        p = p[s * p[:, 0] > 0]
        ext = (s * p[:, 0]).max()
        a = p[s * p[:, 0] > ext - depth]
        return np.array([a[:, 0].mean(), a[:, 1].mean(), z])

    def mid(z):
        p = sl(z)
        p = p[np.abs(p[:, 0]) < 0.12]
        return float(p[:, 1].mean())

    def v(p):
        return tuple(round(float(x), 4) for x in p)

    yb = {z: mid(z) for z in (0.94, 1.02, 1.18, 1.42, 1.5, 1.56, 1.76)}
    bones = {
        "Hips": ((0, yb[0.94], 0.94), (0, yb[1.02], 1.02), None),
        "Spine": ((0, yb[1.02], 1.02), (0, yb[1.18], 1.18), "Hips"),
        "Spine1": ((0, yb[1.18], 1.18), (0, yb[1.42], 1.42), "Spine"),
        "Neck": ((0, yb[1.42], 1.44), (0, yb[1.56], 1.54), "Spine1"),
        "Head": ((0, yb[1.56], 1.54), (0, yb[1.56], 1.78), "Neck"),
    }
    for s, side in ((1, "Left"), (-1, "Right")):
        sh = arm(1.33, s, 0.11)
        sh[2] = 1.41
        el = arm(1.12, s, 0.12)
        wr = arm(0.93, s, 0.11)
        hd = arm(0.80, s, 0.09)
        hip = leg(0.80, s)
        hip = np.array([hip[0] * 0.85, hip[1], 0.92])
        kn = leg(0.48, s)
        an = leg(0.12, s)
        foot = co[(co[:, 2] < 0.06) & (s * co[:, 0] > 0.02)]
        toe = np.array([an[0], foot[:, 1].min() + 0.04, 0.03])
        bones.update({
            side + "Shoulder": ((s * 0.05, yb[1.42] - 0.01, 1.40), v(sh), "Spine1"),
            side + "Arm": (v(sh), v(el), side + "Shoulder"),
            side + "ForeArm": (v(el), v(wr), side + "Arm"),
            side + "Hand": (v(wr), v(hd), side + "ForeArm"),
            side + "UpLeg": (v(hip), v(kn), "Hips"),
            side + "Leg": (v(kn), v(an), side + "UpLeg"),
            side + "Foot": (v(an), v(toe), side + "Leg"),
        })
    return bones


def build_rig(bones):
    data = bpy.data.armatures.new("Rig")
    rig = bpy.data.objects.new("Rig", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (h, t, parent) in bones.items():
        eb = data.edit_bones.new(name)
        eb.head = h
        eb.tail = t
        eb.roll = 0.0
    for name, (h, t, parent) in bones.items():
        if parent:
            data.edit_bones[name].parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


# ------------------------------------------------------------------ pesos da pele
def seg_dist(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-9), 0.0, 1.0)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1)


def skin(body, rig, bones):
    co = np.array([v.co for v in body.data.vertices])
    names = list(bones.keys())
    d = np.zeros((len(co), len(names)))
    for j, n in enumerate(names):
        h, t, _ = bones[n]
        d[:, j] = seg_dist(co, np.array(h), np.array(t)) / RADIUS[short(n)]
        # lado: pele da esquerda nao segue osso da direita (e vice-versa)
        if n.startswith("Left"):
            d[co[:, 0] < -0.03, j] = 1e6
        elif n.startswith("Right"):
            d[co[:, 0] > 0.03, j] = 1e6
        if short(n) == "Shoulder":
            d[:, j] *= 1.6  # clavicula pesa pouco
        # mao e coxa ficam lado a lado: uma nao pode puxar a pele da outra
        if short(n) in ("UpLeg", "Hips"):
            d[(co[:, 2] > 0.6) & (np.abs(co[:, 0]) > 0.28), j] = 1e6
        if short(n) in ("Arm", "ForeArm", "Hand"):
            d[co[:, 2] < 0.72, j] = 1e6
            d[np.abs(co[:, 0]) < 0.2, j] *= 3.0
    w = 1.0 / np.power(d + 0.05, 5)
    # so os 3 ossos mais fortes por vertice
    keep = np.argsort(-w, axis=1)[:, :3]
    mask = np.zeros_like(w, dtype=bool)
    np.put_along_axis(mask, keep, True, axis=1)
    w = np.where(mask, w, 0.0)
    w /= w.sum(1, keepdims=True)
    # suaviza pelas arestas (evita costuras duras)
    edges = np.array([e.vertices[:] for e in body.data.edges])
    for _ in range(3):
        acc = w.copy()
        cnt = np.ones(len(co))
        np.add.at(acc, edges[:, 0], w[edges[:, 1]])
        np.add.at(acc, edges[:, 1], w[edges[:, 0]])
        np.add.at(cnt, edges[:, 0], 1)
        np.add.at(cnt, edges[:, 1], 1)
        w = 0.5 * w + 0.5 * acc / cnt[:, None]
    w = np.where(d < 1e5, w, 0.0)  # a suavizacao nao reintroduz osso proibido
    w[w < 0.02] = 0.0
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    for j, n in enumerate(names):
        vg = body.vertex_groups.new(name=n)
        idx = np.nonzero(w[:, j])[0]
        for i in idx:
            vg.add([int(i)], float(w[i, j]), "REPLACE")
    body.parent = rig
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = rig


# ------------------------------------------------------------------ montagem
def make(kind):
    body = load_mesh(SRC[kind])
    co = np.array([v.co for v in body.data.vertices])
    bones = fit_bones(co)
    for n, (h, t, _) in bones.items():
        print("   %-14s %s -> %s" % (n, h, t))
    rig = build_rig(bones)
    skin(body, rig, bones)
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.shade_smooth()
    #               nome    coxa  joelho apoio balanco inclin. bracos cotov. giro rolagem
    bc.locomotion(rig, "walk", 0.38, 1.0, 0.12, 0.026, 0.03, 0.55, 0.35, 0.07, 0.03, knee_shift=0.35)
    bc.locomotion(rig, "run", 0.56, 1.8, 0.32, 0.05, 0.16, 0.9, 1.25, 0.1, 0.04, knee_shift=0.75, base_knee=0.15)
    bc.idle(rig)
    if RENDERS:
        render_checks(kind, rig)
    rig.animation_data.action = bpy.data.actions["idle"]
    bpy.context.scene.frame_set(0)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, kind + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="ACTIONS", export_skins=True, export_yup=True,
                              export_apply=False, export_force_sampling=True, export_image_format="JPEG",
                              export_jpeg_quality=88)
    print("[rig] %s -> %s" % (kind, path))


def render_checks(kind, rig):
    os.makedirs(RENDERS, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = 480
    sc.render.resolution_y = 560
    cd = bpy.data.cameras.new("Cam")
    cd.lens = 60
    cam = bpy.data.objects.new("Cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    shots = [("idle", (0.9, -4.2, 1.3), "idle", 0), ("walk", (3.2, -2.6, 1.4), "walk", 6),
             ("run_side", (-4.3, -0.4, 1.2), "run", 6), ("run", (2.6, -3.4, 1.4), "run", 18)]
    for tag, pos, act, frame in shots:
        rig.animation_data.action = bpy.data.actions[act]
        sc.frame_set(frame)
        cam.location = pos
        dd = Vector((0, 0, 0.95)) - Vector(pos)
        cam.rotation_euler = dd.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(RENDERS, "%s_%s.png" % (kind, tag))
        bpy.ops.render.render(write_still=True)
    sc.collection.objects.unlink(cam)


for _k in ("terror", "police"):
    make(_k)
