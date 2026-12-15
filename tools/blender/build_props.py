"""Objetos originais dos mapas (modelados por codigo, low-poly) -> assets/props/custom/<nome>.glb

Uso: blender -b -P tools/blender/build_props.py -- <pasta_saida> [renders]

Convencao: Z para cima, comprimento no eixo X, base no chao (z = 0), centro em x = y = 0.
O jogo escala cada objeto para caber no espaco dos tiles (map_builder.gd, _prop).
"""
import bpy
import math
import os
import sys

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = argv[0]
RENDERS = argv[1] if len(argv) > 1 else None
_mats = {}


def mat(name, col, metal=0.0, rough=0.7, emit=None, strength=2.0):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    _mats[name] = m
    return m


def box(name, size, loc, m, bevel=0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        mod = o.modifiers.new("bev", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier="bev")
    o.data.materials.append(m)
    return o


def cyl(name, r, depth, loc, m, rot=(0, 0, 0), verts=12):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=verts)
    o = bpy.context.object
    o.name = name
    o.data.materials.append(m)
    return o


def sphere(name, r, loc, m, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=12, ring_count=8)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    o.data.materials.append(m)
    return o


def finish(name, parts):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    bpy.ops.object.shade_flat()
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True)
    print("[props]", name, len(o.data.polygons), "faces")
    return o


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()


# ---------------------------------------------------------------- metro
def train_car():
    clear()
    L, W, H = 10.0, 2.8, 3.0
    silver = mat("silver", (0.62, 0.65, 0.7), 0.7, 0.35)
    stripe = mat("stripe", (0.05, 0.45, 0.5), 0.2, 0.5)
    glass = mat("glass", (0.05, 0.08, 0.1), 0.0, 0.15, (0.55, 0.75, 0.95), 1.6)
    door = mat("door", (0.35, 0.38, 0.42), 0.6, 0.4)
    dark = mat("under", (0.06, 0.06, 0.07), 0.3, 0.8)
    roof = mat("roof", (0.4, 0.42, 0.45), 0.5, 0.5)
    p = [box("body", (L, W, H - 0.6), (0, 0, 0.6 + (H - 0.6) / 2), silver, 0.12)]
    p.append(box("under", (L - 0.6, W - 0.5, 0.6), (0, 0, 0.3), dark))
    p.append(box("roof", (L - 0.4, W - 0.6, 0.18), (0, 0, H + 0.08), roof))
    for x in (-2.8, 2.8):
        p.append(box("ac", (1.4, 1.2, 0.22), (x, 0, H + 0.26), roof))
    for side in (-1, 1):
        y = side * (W / 2 + 0.01)
        p.append(box("stripe", (L - 0.2, 0.04, 0.22), (0, y, 1.25), stripe))
        for x in (-3.9, -1.3, 1.3, 3.9):
            p.append(box("win", (1.5, 0.04, 0.8), (x, y, 2.05), glass))
        for x in (-2.6, 0.0, 2.6):
            p.append(box("door", (0.9, 0.05, 2.0), (x, y, 1.65), door))
            p.append(box("dwin", (0.6, 0.06, 0.6), (x, y, 2.2), glass))
    for x in (-L / 2 + 0.06, L / 2 - 0.06):
        p.append(box("end", (0.06, 1.4, 1.0), (x, 0, 2.0), glass))
    for x in (-3.6, -2.6, 2.6, 3.6):
        for side in (-1, 1):
            p.append(cyl("wheel", 0.38, 0.15, (x, side * 0.95, 0.38), dark, (math.pi / 2, 0, 0)))
    return finish("train_car", p)


def vending():
    clear()
    red = mat("red", (0.7, 0.08, 0.08), 0.3, 0.4)
    glass = mat("vglass", (0.1, 0.12, 0.14), 0.0, 0.1, (0.9, 0.95, 1.0), 1.2)
    goods = [mat("g%d" % i, c, 0.0, 0.5) for i, c in enumerate([(0.9, 0.7, 0.1), (0.1, 0.5, 0.9), (0.2, 0.75, 0.3)])]
    dark = mat("vdark", (0.08, 0.08, 0.09), 0.4, 0.5)
    p = [box("body", (0.9, 0.8, 1.9), (0, 0, 0.95), red, 0.03)]
    p.append(box("glass", (0.58, 0.04, 1.3), (-0.1, -0.41, 1.15), glass))
    for row in range(4):
        for col in range(3):
            p.append(box("item", (0.12, 0.05, 0.16), (-0.3 + col * 0.18, -0.43, 0.65 + row * 0.3), goods[(row + col) % 3]))
    p.append(box("panel", (0.18, 0.04, 0.5), (0.3, -0.41, 1.3), dark))
    p.append(box("slot", (0.5, 0.05, 0.14), (-0.1, -0.41, 0.3), dark))
    return finish("vending", p)


def ticket_machine():
    clear()
    grey = mat("tgrey", (0.45, 0.48, 0.52), 0.6, 0.35)
    screen = mat("screen", (0.05, 0.1, 0.2), 0.0, 0.2, (0.3, 0.6, 1.0), 2.0)
    dark = mat("tdark", (0.1, 0.1, 0.12), 0.4, 0.5)
    yellow = mat("tyellow", (0.9, 0.7, 0.1), 0.2, 0.5)
    p = [box("body", (0.75, 0.6, 1.55), (0, 0, 0.78), grey, 0.04)]
    p.append(box("top", (0.8, 0.65, 0.12), (0, 0, 1.6), yellow))
    p.append(box("screen", (0.45, 0.04, 0.35), (0, -0.31, 1.2), screen))
    p.append(box("keys", (0.3, 0.05, 0.2), (0, -0.31, 0.85), dark))
    p.append(box("slot", (0.4, 0.05, 0.08), (0, -0.31, 0.5), dark))
    return finish("ticket_machine", p)


def bench():
    clear()
    wood = mat("bwood", (0.45, 0.28, 0.14), 0.0, 0.7)
    metal = mat("bmetal", (0.2, 0.22, 0.25), 0.7, 0.4)
    p = []
    for i in range(3):
        p.append(box("slat", (1.8, 0.14, 0.05), (0, -0.18 + i * 0.16, 0.45), wood))
    for i in range(2):
        p.append(box("back", (1.8, 0.05, 0.12), (0, 0.24, 0.62 + i * 0.16), wood))
    for x in (-0.75, 0.75):
        p.append(box("leg", (0.06, 0.5, 0.45), (x, 0.02, 0.22), metal))
        p.append(box("post", (0.06, 0.06, 0.45), (x, 0.24, 0.62), metal))
    return finish("bench", p)


def trash_bin():
    clear()
    metal = mat("tbin", (0.25, 0.3, 0.28), 0.6, 0.45)
    dark = mat("tbin_d", (0.05, 0.05, 0.05), 0.2, 0.8)
    p = [cyl("bin", 0.3, 0.9, (0, 0, 0.45), metal, verts=14)]
    p.append(cyl("lid", 0.33, 0.06, (0, 0, 0.93), metal, verts=14))
    p.append(cyl("hole", 0.22, 0.02, (0, 0, 0.97), dark, verts=14))
    return finish("trash_bin", p)


# ---------------------------------------------------------------- vila (mercado)
def market_stall():
    clear()
    wood = mat("swood", (0.42, 0.27, 0.15), 0.0, 0.8)
    cloth_a = mat("cloth_a", (0.75, 0.18, 0.12), 0.0, 0.9)
    cloth_b = mat("cloth_b", (0.9, 0.82, 0.62), 0.0, 0.9)
    fruit = [mat("f%d" % i, c, 0.0, 0.6) for i, c in enumerate([(0.9, 0.5, 0.1), (0.75, 0.1, 0.1), (0.4, 0.6, 0.15), (0.85, 0.75, 0.2)])]
    p = []
    for x in (-0.85, 0.85):
        for y in (-0.75, 0.75):
            p.append(box("pole", (0.08, 0.08, 2.2), (x, y, 1.1), wood))
    p.append(box("table", (1.8, 1.0, 0.08), (0, -0.2, 0.85), wood))
    p.append(box("front", (1.8, 0.05, 0.8), (0, -0.7, 0.45), wood))
    for i in range(6):
        c = cloth_a if i % 2 == 0 else cloth_b
        p.append(box("canopy", (0.32, 1.9, 0.04), (-0.8 + i * 0.32, 0, 2.2), c, rot=(math.radians(-8), 0, 0)))
    k = 0
    for i in range(4):
        for j in range(2):
            p.append(sphere("fruit", 0.1, (-0.6 + i * 0.4, -0.45 + j * 0.25, 0.98), fruit[k % 4], (1.4, 1.2, 1)))
            k += 1
    p.append(box("crate", (0.5, 0.4, 0.35), (0.55, 0.45, 0.18), wood))
    p.append(box("crate2", (0.5, 0.4, 0.35), (-0.5, 0.5, 0.18), wood))
    return finish("market_stall", p)


def clay_pots():
    clear()
    clay = mat("clay", (0.62, 0.32, 0.18), 0.0, 0.85)
    clay2 = mat("clay2", (0.75, 0.48, 0.3), 0.0, 0.85)
    p = []
    for (x, y, s, m) in [(-0.35, -0.3, 1.0, clay), (0.4, -0.2, 0.8, clay2), (0.0, 0.4, 1.15, clay), (0.45, 0.45, 0.6, clay2)]:
        p.append(sphere("pot", 0.32 * s, (x, y, 0.3 * s), m, (1, 1, 1.15)))
        p.append(cyl("neck", 0.13 * s, 0.22 * s, (x, y, 0.66 * s), m, verts=10))
    return finish("clay_pots", p)


def car_wreck():
    clear()
    rust = mat("rust", (0.42, 0.22, 0.12), 0.4, 0.8)
    paint = mat("cpaint", (0.55, 0.6, 0.52), 0.3, 0.6)
    glass = mat("cglass", (0.05, 0.06, 0.07), 0.2, 0.2)
    tire = mat("tire", (0.05, 0.05, 0.05), 0.0, 0.9)
    p = [box("body", (4.2, 1.75, 0.65), (0, 0, 0.6), paint, 0.08)]
    p.append(box("cabin", (2.1, 1.55, 0.6), (-0.15, 0, 1.2), paint, 0.12))
    p.append(box("rust1", (1.0, 1.77, 0.3), (1.4, 0, 0.5), rust))
    p.append(box("rust2", (0.8, 1.77, 0.25), (-1.6, 0, 0.75), rust))
    p.append(box("wind", (0.05, 1.4, 0.5), (0.92, 0, 1.2), glass, rot=(0, math.radians(-25), 0)))
    p.append(box("rear", (0.05, 1.4, 0.45), (-1.2, 0, 1.2), glass, rot=(0, math.radians(25), 0)))
    for side in (-1, 1):
        p.append(box("side", (1.8, 0.04, 0.4), (-0.15, side * 0.79, 1.22), glass))
    for x in (-1.35, 1.35):
        for side in (-1, 1):
            p.append(cyl("wheel", 0.36, 0.25, (x, side * 0.8, 0.36), tire, (math.pi / 2, 0, 0)))
    return finish("car_wreck", p)


def pallet_drums():
    clear()
    wood = mat("pwood", (0.55, 0.42, 0.25), 0.0, 0.85)
    blue = mat("drum_b", (0.1, 0.25, 0.55), 0.4, 0.45)
    p = [box("pallet", (1.6, 1.6, 0.14), (0, 0, 0.07), wood)]
    for x in (-0.4, 0.4):
        for y in (-0.4, 0.4):
            p.append(cyl("drum", 0.32, 1.0, (x, y, 0.64), blue, verts=14))
            p.append(cyl("rim", 0.33, 0.04, (x, y, 1.1), blue, verts=14))
    return finish("pallet_drums", p)


def palm_planter():
    clear()
    stone = mat("pstone", (0.72, 0.64, 0.52), 0.0, 0.9)
    soil = mat("soil", (0.25, 0.18, 0.12), 0.0, 1.0)
    bark = mat("bark", (0.42, 0.32, 0.2), 0.0, 0.9)
    leaf = mat("leaf", (0.22, 0.45, 0.16), 0.0, 0.7)
    leaf2 = mat("leaf2", (0.3, 0.52, 0.2), 0.0, 0.7)
    p = [box("planter", (1.6, 1.6, 0.9), (0, 0, 0.45), stone, 0.05)]
    p.append(box("soil", (1.4, 1.4, 0.05), (0, 0, 0.9), soil))
    # tronco levemente curvo em segmentos
    z = 0.9
    x = 0.0
    for i in range(6):
        r = 0.16 - i * 0.012
        p.append(cyl("trunk", r, 0.36, (x, 0, z + 0.18), bark, (0, math.radians(6 + i * 2), 0), 8))
        z += 0.34
        x += 0.035 + i * 0.01
    top = (x, 0, z)
    # folhas: lâminas finas inclinadas em volta do topo
    for i in range(9):
        a = i / 9 * 2 * math.pi
        l = 1.05
        cx = top[0] + math.cos(a) * l * 0.5
        cy = top[1] + math.sin(a) * l * 0.5
        o = box("frond", (l, 0.28, 0.03), (cx, cy, top[2] - 0.12), leaf if i % 2 else leaf2,
                rot=(0, math.radians(35), a))
        p.append(o)
    p.append(sphere("crown", 0.16, top, bark))
    return finish("palm_planter", p)


def cart():
    clear()
    wood = mat("cwood", (0.48, 0.32, 0.18), 0.0, 0.85)
    dark = mat("cdark", (0.22, 0.15, 0.09), 0.0, 0.9)
    cloth = mat("ccloth", (0.78, 0.7, 0.52), 0.0, 0.95)
    p = [box("bed", (1.7, 1.1, 0.08), (0, 0, 0.62), wood)]
    for side in (-1, 1):
        p.append(box("rail", (1.7, 0.06, 0.35), (0, side * 0.53, 0.82), wood))
        p.append(cyl("wheel", 0.42, 0.08, (0.1, side * 0.62, 0.42), dark, (math.pi / 2, 0, 0), 14))
    p.append(box("back", (0.06, 1.1, 0.35), (-0.82, 0, 0.82), wood))
    for side in (-1, 1):
        p.append(box("shaft", (1.0, 0.05, 0.05), (1.3, side * 0.35, 0.55), wood, rot=(0, math.radians(12), 0)))
    p.append(box("load", (1.2, 0.9, 0.35), (-0.1, 0, 0.84), cloth, 0.12))
    p.append(cyl("sack", 0.22, 0.6, (0.3, 0.1, 1.1), cloth, (0, math.pi / 2, 0.4), 10))
    return finish("cart", p)


def render(names):
    if not RENDERS:
        return
    clear()
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    x = -14.0
    for n in names:
        bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, n + ".glb"))
        for o in bpy.context.selected_objects:
            o.location.x += x
        x += 4.0 if n != "train_car" else 12.0
    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = 34
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.location = (2, -24, 16)
    cam.rotation_euler = (math.radians(58), 0, 0)
    sc.render.filepath = os.path.join(RENDERS, "props.png")
    bpy.ops.render.render(write_still=True)


ALL = [train_car, vending, ticket_machine, bench, trash_bin, market_stall, clay_pots, car_wreck, pallet_drums, palm_planter, cart]
ONLY = argv[2:] if len(argv) > 2 else []
for f in ALL:
    if not ONLY or f.__name__ in ONLY:
        f()
render([f.__name__ for f in ALL if not ONLY or f.__name__ in ONLY])
