"""Gera os personagens do Strike Go (policial e terrorista) no Blender, com esqueleto e animacoes.

Uso:
    blender -b -P tools/blender/build_characters.py -- <pasta_saida_glb> [pasta_renders]

Saida: police.glb e terror.glb, cada um com as animacoes "idle", "walk" e "run" (ciclos em loop,
walk/run com o mesmo comprimento e a mesma fase para misturar sem escorregar o pe).

Convencoes: Blender Z para cima, personagem olhando para -Y, lado esquerdo do personagem em +X.
No glTF isso vira Y para cima, frente +Z, esquerda +X (mesma convencao do codigo do jogo).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Euler, Matrix, Quaternion, Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(os.path.dirname(__file__), "out")
RENDERS = argv[1] if len(argv) > 1 else None
FPS = 30
CYCLE = 24      # walk e run: 24 quadros (0,8 s) para ficarem em fase
IDLE = 60

# ------------------------------------------------------------------ esqueleto
# nome: (cabeca, cauda, pai)
BONES = {
    "Hips": ((0, 0, 0.98), (0, 0, 1.06), None),
    "Spine": ((0, 0, 1.06), (0, 0, 1.20), "Hips"),
    "Spine1": ((0, 0, 1.20), (0, 0, 1.44), "Spine"),
    "Neck": ((0, 0, 1.46), (0, 0, 1.54), "Spine1"),
    "Head": ((0, 0, 1.54), (0, 0, 1.76), "Neck"),
}
for _s, _side in ((1, "Left"), (-1, "Right")):
    BONES.update({
        _side + "Shoulder": ((_s * 0.05, -0.01, 1.40), (_s * 0.19, 0, 1.42), "Spine1"),
        _side + "Arm": ((_s * 0.22, 0, 1.42), (_s * 0.27, 0, 1.15), _side + "Shoulder"),
        _side + "ForeArm": ((_s * 0.27, 0, 1.15), (_s * 0.29, -0.03, 0.90), _side + "Arm"),
        _side + "Hand": ((_s * 0.29, -0.03, 0.90), (_s * 0.30, -0.04, 0.80), _side + "ForeArm"),
        _side + "UpLeg": ((_s * 0.11, 0, 0.94), (_s * 0.115, 0, 0.51), "Hips"),
        _side + "Leg": ((_s * 0.115, 0, 0.51), (_s * 0.115, 0.015, 0.10), _side + "UpLeg"),
        _side + "Foot": ((_s * 0.115, 0.015, 0.10), (_s * 0.115, -0.13, 0.03), _side + "Leg"),
    })

# ------------------------------------------------------------------ materiais
_mats = {}


def _lin(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def mat(name, color, rough=0.75, metal=0.0):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    if m.node_tree is None:
        m.use_nodes = True
    # cores escritas em sRGB (como num seletor de cor); o Blender trabalha em linear
    c = tuple(_lin(v) for v in color) + (1.0,)
    m.diffuse_color = c
    m.roughness = rough
    m.metallic = metal
    if m.node_tree:
        for n in m.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                n.inputs["Base Color"].default_value = c
                n.inputs["Roughness"].default_value = rough
                n.inputs["Metallic"].default_value = metal
    _mats[name] = m
    return m


# ------------------------------------------------------------------ primitivas
PARTS = []


def _finish(bm, material, bone, smooth=True):
    me = bpy.data.meshes.new("part")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("part", me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(material)
    for p in me.polygons:
        p.use_smooth = smooth
    vg = ob.vertex_groups.new(name=bone)
    vg.add(list(range(len(me.vertices))), 1.0, "REPLACE")
    PARTS.append(ob)
    return ob


def _xf(bm, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    m = (Matrix.Translation(Vector(loc)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
         @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0)))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)


def box(size, loc, material, bone, rot=(0, 0, 0), bevel=0.02, segs=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0:
        b = min(bevel, min(size) * 0.49)
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=b, segments=segs, profile=0.5, affect="EDGES",
                        clamp_overlap=True)
    _xf(bm, loc, rot)
    return _finish(bm, material, bone)


def cyl(r1, r2, p1, p2, material, bone, segs=12, bevel=0.0):
    """Cilindro (ou tronco de cone) de p1 (raio r1) ate p2 (raio r2), com borda arredondada opcional."""
    p1 = Vector(p1)
    p2 = Vector(p2)
    d = p2 - p1
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=d.length)
    if bevel > 0:
        caps = [f for f in bm.faces if len(f.verts) == segs]
        edges = list({e for f in caps for e in f.edges})
        bmesh.ops.bevel(bm, geom=edges, offset=min(bevel, d.length * 0.45, min(r1, r2) * 0.9), segments=2,
                        profile=0.5, affect="EDGES", clamp_overlap=True)
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    m = Matrix.Translation((p1 + p2) * 0.5) @ q.to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return _finish(bm, material, bone)


def sph(r, loc, material, bone, scale=(1, 1, 1), rot=(0, 0, 0), segs=14, rings=9, cut_below=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=r)
    if cut_below is not None:
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < cut_below * r - 1e-6], context="VERTS")
        bmesh.ops.holes_fill(bm, edges=list(bm.edges), sides=0)
    _xf(bm, loc, rot, scale)
    return _finish(bm, material, bone)


def prism(points, thick, loc, material, bone, rot=(0, 0, 0), bevel=0.0):
    """Poligono no plano XZ (frente olhando -Y) extrudado em Y."""
    bm = bmesh.new()
    vs = [bm.verts.new((p[0], -thick * 0.5, p[1])) for p in points]
    f = bm.faces.new(vs)
    if f.normal.y > 0:
        f.normal_flip()
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    moved = [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, thick, 0), verts=moved)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, profile=0.5, affect="EDGES",
                        clamp_overlap=True)
    _xf(bm, loc, rot)
    return _finish(bm, material, bone, smooth=False)


def star_pts(r_out, r_in, n=5):
    pts = []
    for i in range(n * 2):
        a = math.pi * 0.5 + i * math.pi / n
        r = r_out if i % 2 == 0 else r_in
        pts.append((math.cos(a) * r, math.sin(a) * r))
    return pts


def shield_pts(w, h):
    return [(-w, h * 0.5), (w, h * 0.5), (w, -h * 0.05), (0, -h * 0.5), (-w, -h * 0.05)]


def badge(loc, rot, bone, size, gold, navy):
    """Distintivo: escudo dourado, miolo azul e estrela dourada."""
    prism(shield_pts(size * 0.5, size * 1.1), 0.008, loc, gold, bone, rot)
    fwd = Euler([math.radians(a) for a in rot]).to_matrix() @ Vector((0, -1, 0))
    l2 = Vector(loc) + fwd * 0.005
    prism(shield_pts(size * 0.38, size * 0.86), 0.006, l2, navy, bone, rot)
    l3 = Vector(loc) + fwd * 0.009
    prism(star_pts(size * 0.27, size * 0.11), 0.005, l3, gold, bone, rot)


# ------------------------------------------------------------------ corpo
def build_body(kind):
    police = kind == "police"
    skin = mat("Skin", (0.88, 0.62, 0.45) if police else (0.85, 0.6, 0.43), 0.6)
    if police:
        shirt = mat("Shirt", (0.17, 0.2, 0.37))
        shirt_d = mat("ShirtDark", (0.13, 0.15, 0.3))
        pants = mat("Pants", (0.15, 0.17, 0.32))
        pants_d = mat("PantsDark", (0.12, 0.13, 0.26))
        vest = mat("Vest", (0.12, 0.12, 0.13), 0.8)
        vest_l = mat("VestLight", (0.18, 0.18, 0.2), 0.8)
        strap = vest
    else:
        shirt = mat("Shirt", (0.55, 0.16, 0.17))
        shirt_d = mat("ShirtDark", (0.45, 0.12, 0.13))
        pants = mat("Pants", (0.3, 0.27, 0.24))
        pants_d = mat("PantsDark", (0.24, 0.22, 0.2))
        vest = mat("Vest", (0.66, 0.55, 0.38), 0.85)
        vest_l = mat("VestLight", (0.74, 0.62, 0.44), 0.85)
        strap = vest
    black = mat("Gear", (0.1, 0.1, 0.11), 0.7)
    rubber = mat("Rubber", (0.07, 0.07, 0.075), 0.9)
    metal = mat("Metal", (0.62, 0.63, 0.66), 0.35, 0.8)
    white = mat("EyeWhite", (0.95, 0.95, 0.92), 0.4)
    iris = mat("Iris", (0.2, 0.13, 0.08), 0.3)
    brow = mat("Hair", (0.2, 0.14, 0.1), 0.9)

    # ---------------- pernas
    for s, side in ((1, "Left"), (-1, "Right")):
        x = s * 0.115
        up, leg, foot = side + "UpLeg", side + "Leg", side + "Foot"
        cyl(0.12, 0.096, (s * 0.1, 0, 0.99), (x, 0, 0.49), pants, up, bevel=0.03)
        cyl(0.097, 0.084, (x, 0, 0.53), (x, 0.012, 0.21), pants, leg, bevel=0.02)
        cyl(0.1, 0.094, (x, 0.012, 0.27), (x, 0.012, 0.165), pants_d, leg, bevel=0.03)
        # joelheira
        sph(0.072, (x, -0.074, 0.50), black, leg, scale=(1.15, 0.6, 1.25))
        cyl(0.099, 0.099, (x, 0.004, 0.455), (x, 0.004, 0.43), black, leg)
        # bota
        cyl(0.086, 0.09, (x, 0.014, 0.2), (x, 0.014, 0.07), rubber, leg, bevel=0.01)
        box((0.14, 0.28, 0.095), (x, -0.058, 0.06), rubber, foot, bevel=0.04)
        box((0.15, 0.295, 0.03), (x, -0.06, 0.015), black, foot, bevel=0.01)
        box((0.06, 0.012, 0.11), (x, -0.066, 0.15), black, leg, rot=(-12, 0, 0), bevel=0.005)
        if s > 0:  # bolso cargo na coxa esquerda
            box((0.035, 0.12, 0.15), (x + 0.106, -0.005, 0.71), pants_d, up, bevel=0.012)
            box((0.04, 0.128, 0.032), (x + 0.108, -0.005, 0.79), pants, up, bevel=0.01)
        else:  # coldre na coxa direita
            box((0.05, 0.1, 0.19), (x - 0.108, -0.02, 0.76), black, up, bevel=0.014)
            box((0.035, 0.07, 0.05), (x - 0.11, -0.02, 0.87), black, up, bevel=0.01)
            cyl(0.109, 0.107, (x, 0, 0.72), (x, 0, 0.685), black if police else vest, up)
            cyl(0.006, 0.006, (s * 0.06, -0.1, 1.02), (x - 0.06, -0.06, 0.86), black, "Hips", segs=6)

    # ---------------- quadril e cinto
    box((0.4, 0.25, 0.2), (0, 0.0, 0.965), pants, "Hips", bevel=0.08)
    box((0.41, 0.27, 0.058), (0, 0.0, 1.06), black, "Hips", bevel=0.02)
    box((0.085, 0.02, 0.048), (0, -0.136, 1.06), metal, "Hips", bevel=0.008)
    pouch = black if police else vest
    for px in ((0.12, 0.165) if police else (0.15,)):
        for sx in (1, -1):
            box((0.065, 0.05, 0.08), (sx * px, -0.115 if px < 0.15 else -0.09, 1.045), pouch, "Hips", bevel=0.012)
    box((0.028, 0.012, 0.028), (0.03, -0.142, 1.02), metal, "Hips", bevel=0.004)

    # ---------------- tronco
    box((0.33, 0.22, 0.18), (0, 0.0, 1.15), shirt, "Spine", bevel=0.07)
    box((0.44, 0.27, 0.24), (0, 0.005, 1.33), shirt, "Spine1", bevel=0.09)
    sph(0.1, (0, 0.02, 1.445), shirt, "Spine1", scale=(1.45, 1.0, 0.55))
    if police:
        box((0.47, 0.31, 0.30), (0, 0.0, 1.265), vest, "Spine1", bevel=0.05)
        for sx in (1, -1):
            box((0.1, 0.3, 0.05), (sx * 0.14, 0.0, 1.425), vest, "Spine1", bevel=0.02)
        for z in (1.31, 1.345, 1.38):
            box((0.36, 0.006, 0.012), (0, -0.157, z), vest_l, "Spine1", bevel=0)
        for px in (-0.15, -0.05, 0.05, 0.15):
            box((0.088, 0.06, 0.12), (px, -0.178, 1.19), vest_l, "Spine1", bevel=0.016)
            box((0.094, 0.066, 0.03), (px, -0.18, 1.255), vest, "Spine1", bevel=0.01)
            box((0.02, 0.006, 0.02), (px, -0.214, 1.245), metal, "Spine1", bevel=0.003)
        gold = mat("Gold", (0.95, 0.72, 0.3), 0.35, 0.7)
        navy = mat("BadgeNavy", (0.15, 0.18, 0.38))
        badge((0.07, -0.16, 1.355), (0, 0, 0), "Spine1", 0.07, gold, navy)
        # radio
        box((0.05, 0.035, 0.11), (0.17, -0.17, 1.365), black, "Spine1", bevel=0.01)
        cyl(0.006, 0.005, (0.18, -0.17, 1.42), (0.18, -0.17, 1.53), black, "Spine1", segs=6)
        # gola
        for sx in (1, -1):
            box((0.08, 0.06, 0.03), (sx * 0.05, -0.06, 1.475), shirt, "Spine1", rot=(25, 0, sx * 20), bevel=0.01)
        cyl(0.072, 0.066, (0, 0.005, 1.44), (0, 0.005, 1.5), shirt, "Spine1")
    else:
        box((0.46, 0.30, 0.25), (0, 0.0, 1.225), vest, "Spine1", bevel=0.05)
        for sx in (1, -1):
            box((0.075, 0.29, 0.045), (sx * 0.135, 0.0, 1.43), vest, "Spine1", bevel=0.015)
            box((0.05, 0.04, 0.05), (sx * 0.135, -0.155, 1.385), black, "Spine1", bevel=0.01)
            box((0.03, 0.02, 0.2), (sx * 0.135, -0.16, 1.29), vest_l, "Spine1", bevel=0.006)
        for px in (-0.15, -0.05, 0.05, 0.15):
            box((0.088, 0.06, 0.12), (px, -0.178, 1.17), vest_l, "Spine1", bevel=0.016)
            box((0.094, 0.066, 0.03), (px, -0.18, 1.235), vest, "Spine1", bevel=0.01)
        box((0.4, 0.02, 0.03), (0, -0.152, 1.105), black, "Spine1", bevel=0.005)
        # lenco tatico liso no pescoco
        scarf = mat("Scarf", (0.42, 0.44, 0.32), 0.9)
        cyl(0.112, 0.092, (0, 0.0, 1.425), (0, 0.0, 1.535), scarf, "Spine1", bevel=0.03)
        prism([(-0.14, 0.0), (0.14, 0.0), (0.0, -0.17)], 0.035, (0, -0.105, 1.45), scarf, "Spine1",
              rot=(12, 0, 0), bevel=0.012)

    # ---------------- bracos
    for s, side in ((1, "Left"), (-1, "Right")):
        arm, fore, hand = side + "Arm", side + "ForeArm", side + "Hand"
        sph(0.092, (s * 0.232, 0.0, 1.385), shirt, arm, scale=(1.0, 1.0, 1.0))
        cyl(0.09, 0.08, (s * 0.23, 0, 1.40), (s * 0.262, 0, 1.22), shirt, arm, bevel=0.02)
        cyl(0.093, 0.093, (s * 0.26, 0, 1.235), (s * 0.266, 0, 1.18), shirt_d, arm, bevel=0.012)
        cyl(0.074, 0.072, (s * 0.263, 0, 1.2), (s * 0.27, 0, 1.14), skin, arm)
        sph(0.071, (s * 0.27, 0.0, 1.15), skin, fore)
        cyl(0.074, 0.058, (s * 0.27, 0, 1.15), (s * 0.288, -0.028, 0.94), skin, fore, bevel=0.01)
        cyl(0.066, 0.066, (s * 0.286, -0.025, 0.975), (s * 0.29, -0.03, 0.915), black, fore, bevel=0.01)
        box((0.095, 0.1, 0.11), (s * 0.295, -0.035, 0.85), black, hand, bevel=0.032)
        box((0.084, 0.045, 0.045), (s * 0.297, -0.08, 0.818), skin, hand, bevel=0.018)
        sph(0.023, (s * 0.255, -0.075, 0.855), skin, hand, scale=(1, 1, 1.4))
        if police:
            badge((s * 0.335, 0.0, 1.305), (0, -4 * s, 90 * s), arm, 0.075, mat("Gold", (0.95, 0.72, 0.3), 0.35, 0.7),
                  mat("BadgeNavy", (0.15, 0.18, 0.38)))

    # ---------------- cabeca
    head_mat = skin if police else mat("Mask", (0.13, 0.13, 0.14), 0.95)
    cyl(0.058, 0.058, (0, 0.0, 1.44), (0, 0.0, 1.57), head_mat, "Neck")
    sph(0.11, (0, 0.0, 1.635), head_mat, "Head", scale=(0.95, 1.05, 1.15))
    box((0.15, 0.13, 0.085), (0, -0.03, 1.56), head_mat, "Head", bevel=0.035)
    for sx in (1, -1):
        sph(0.028, (sx * (0.104 if police else 0.098), 0.005, 1.625), head_mat, "Head", scale=(0.5, 1.0, 1.3))
    sph(0.019, (0, -0.114, 1.612), head_mat, "Head", scale=(0.85, 0.9, 1.2))
    if not police:
        box((0.15, 0.03, 0.05), (0, -0.098, 1.645), skin, "Head", bevel=0.012)
    for sx in (1, -1):
        sph(0.018, (sx * 0.04, -0.104, 1.645), white, "Head", scale=(1.15, 0.6, 0.85))
        sph(0.0105, (sx * 0.04, -0.113, 1.645), iris, "Head")
        box((0.048, 0.014, 0.013), (sx * 0.042, -0.111, 1.669), brow if police else skin, "Head",
            rot=(0, -16 * sx, 0), bevel=0.004)
    if police:
        box((0.04, 0.006, 0.007), (0, -0.115, 1.577), mat("Mouth", (0.5, 0.25, 0.2)), "Head", bevel=0)
        # cabelo e bone
        sph(0.112, (0, 0.03, 1.645), brow, "Head", scale=(0.98, 0.95, 1.05))
        for sx in (1, -1):
            box((0.018, 0.045, 0.06), (sx * 0.1, -0.025, 1.635), brow, "Head", bevel=0.006)
        sph(0.125, (0, 0.005, 1.675), shirt, "Head", scale=(1.0, 1.08, 0.78), cut_below=0.0)
        cyl(0.115, 0.115, (0, -0.105, 1.68), (0, -0.105, 1.665), shirt, "Head", segs=16, bevel=0.006)
        sph(0.012, (0, 0.005, 1.773), shirt, "Head")
        badge((0, -0.128, 1.725), (-18, 0, 0), "Head", 0.045, mat("Gold", (0.95, 0.72, 0.3), 0.35, 0.7),
              mat("BadgeNavy", (0.15, 0.18, 0.38)))
        # fone de radio
        for sx in (1, -1):
            cyl(0.04, 0.04, (sx * 0.112, 0.0, 1.625), (sx * 0.14, 0.0, 1.625), black, "Head", bevel=0.01)



# ------------------------------------------------------------------ montagem
def build_rig():
    data = bpy.data.armatures.new("Rig")
    rig = bpy.data.objects.new("Rig", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (h, t, parent) in BONES.items():
        eb = data.edit_bones.new(name)
        eb.head = h
        eb.tail = t
        eb.roll = 0.0
    for name, (h, t, parent) in BONES.items():
        if parent:
            data.edit_bones[name].parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def join_parts(rig):
    bpy.ops.object.select_all(action="DESELECT")
    for p in PARTS:
        p.select_set(True)
    bpy.context.view_layer.objects.active = PARTS[0]
    bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "Body"
    body.data.name = "Body"
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
    body.parent = rig
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    return body


# ------------------------------------------------------------------ animacao
def qx(a):
    return Quaternion((1, 0, 0), a)


def qy(a):
    return Quaternion((0, 1, 0), a)


def qz(a):
    return Quaternion((0, 0, 1), a)


class Keyer:
    def __init__(self, rig):
        self.rig = rig
        self.pb = rig.pose.bones
        for b in self.pb:
            b.rotation_mode = "QUATERNION"

    def rot(self, name, q, f):
        b = self.pb[name]
        r = b.bone.matrix_local.to_quaternion()
        b.rotation_quaternion = r.inverted() @ q @ r
        b.keyframe_insert("rotation_quaternion", frame=f, group=name)

    def loc(self, name, v, f):
        b = self.pb[name]
        b.location = b.bone.matrix_local.to_3x3().inverted() @ Vector(v)
        b.keyframe_insert("location", frame=f, group=name)


def new_action(rig, name):
    rig.animation_data_create()
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    for b in rig.pose.bones:
        b.rotation_quaternion = Quaternion()
        b.location = Vector()
    return act



def locomotion(rig, name, amp, knee_max, stance_knee, bob, lean, arm_amp, elbow, yaw, roll, toe=0.35,
               knee_shift=0.3, base_knee=0.05):
    new_action(rig, name)
    k = Keyer(rig)
    for f in range(CYCLE + 1):
        ph = 2.0 * math.pi * f / CYCLE
        for side, off in (("Left", 0.0), ("Right", math.pi)):
            p = ph + off
            a = amp * math.sin(p)                          # >0: coxa para frente
            swing = max(0.0, math.cos(p))                  # perna indo para frente (no ar)
            knee = knee_max * max(0.0, math.cos(p + knee_shift)) ** 1.4 + stance_knee * max(0.0, -math.cos(p)) ** 0.7 + base_knee
            toe_down = toe * max(0.0, -math.sin(p) * math.cos(p) * 2.0 if math.cos(p) > 0 else 0.0)
            k.rot(side + "UpLeg", qx(-a - lean * 0.6), f)
            k.rot(side + "Leg", qx(knee), f)
            k.rot(side + "Foot", qx(a - knee + lean * 0.2 + toe_down), f)
            # bracos (o jogo sobrescreve com IK quando ha arma; aqui balancam opostos as pernas)
            arm_a = -amp * arm_amp * math.sin(p)
            k.rot(side + "Arm", qx(-arm_a) @ qy(-0.08 if side == "Left" else 0.08), f)
            k.rot(side + "ForeArm", qx(-elbow - 0.25 * max(0.0, math.sin(p)) * arm_amp), f)
        k.loc("Hips", (0, 0, -bob * 0.5 + bob * math.cos(2 * ph) * 0.5 - bob * 0.2), f)
        k.rot("Hips", qz(-yaw * math.sin(ph)) @ qx(lean * 0.4) @ qy(roll * math.cos(2 * ph + 0.6)), f)
        k.rot("Spine", qz(yaw * 0.6 * math.sin(ph)) @ qx(lean * 0.4), f)
        k.rot("Spine1", qz(yaw * 0.5 * math.sin(ph)) @ qx(lean * 0.3 + 0.02 * math.cos(2 * ph)), f)
        k.rot("Head", qx(-lean * 0.8) @ qz(-yaw * 0.3 * math.sin(ph)), f)


def idle(rig):
    new_action(rig, "idle")
    k = Keyer(rig)
    for f in range(IDLE + 1):
        t = 2.0 * math.pi * f / IDLE
        br = math.sin(t)
        k.loc("Hips", (0.006 * math.sin(t * 0.5 * 2), 0, -0.012 + 0.004 * br), f)
        k.rot("Hips", qy(0.012 * math.sin(t)), f)
        k.rot("Spine1", qx(-0.02 * br), f)
        k.rot("Spine", qx(0.01 * br), f)
        k.rot("Head", qz(0.05 * math.sin(t)) @ qx(0.015 * br), f)
        for side, s in (("Left", 1), ("Right", -1)):
            k.rot(side + "UpLeg", qx(-0.05) @ qy(-0.03 * s), f)
            k.rot(side + "Leg", qx(0.12 + 0.01 * br), f)
            k.rot(side + "Foot", qx(-0.07 - 0.01 * br), f)
            k.rot(side + "Arm", qx(-0.08 + 0.02 * br) @ qy(-0.1 * s), f)
            k.rot(side + "ForeArm", qx(-0.35), f)


# ------------------------------------------------------------------ renders de conferencia
def render_checks(kind, rig):
    if not RENDERS:
        return
    os.makedirs(RENDERS, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = True
    sc.render.resolution_x = 640
    sc.render.resolution_y = 720
    sc.render.film_transparent = False
    sc.world = sc.world or bpy.data.worlds.new("W")
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 60
    cam = bpy.data.objects.new("Cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    shots = [("front", (0.9, -4.2, 1.3), "idle", 0), ("side", (-4.3, -0.4, 1.2), "run", 6),
             ("run", (2.6, -3.4, 1.4), "run", 3), ("walk", (2.6, -3.4, 1.4), "walk", 9)]
    for tag, pos, act, frame in shots:
        rig.animation_data.action = bpy.data.actions[act]
        sc.frame_set(frame)
        cam.location = pos
        d = Vector((0, 0, 0.95)) - Vector(pos)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(RENDERS, "%s_%s.png" % (kind, tag))
        bpy.ops.render.render(write_still=True)
    sc.collection.objects.unlink(cam)


def make(kind):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    PARTS.clear()
    bpy.context.scene.render.fps = FPS
    rig = build_rig()
    build_body(kind)
    body = join_parts(rig)
    #           nome    coxa  joelho  apoio balanco inclin. bracos cotov. giro  rolagem
    locomotion(rig, "walk", 0.38, 1.0, 0.12, 0.026, 0.03, 0.55, 0.35, 0.07, 0.03, knee_shift=0.35)
    locomotion(rig, "run", 0.56, 1.8, 0.32, 0.05, 0.16, 0.9, 1.25, 0.1, 0.04, knee_shift=0.75, base_knee=0.15)
    idle(rig)
    rig.animation_data.action = bpy.data.actions["idle"]
    bpy.context.scene.frame_set(0)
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
                              export_apply=False, export_force_sampling=True)
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    print("[chars] %s -> %s  (%d triangulos)" % (kind, path, tris))


if __name__ == "__main__":
    for _k in ("police", "terror"):
        make(_k)
