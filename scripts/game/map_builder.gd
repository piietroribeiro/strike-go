class_name MapBuilder
extends RefCounted
## Gera a geometria 3D do mapa a partir do MapData.
## A malha e dividida em blocos (chunks) porque o renderer Mobile limita
## quantas luzes afetam cada malha.

const WALL_H := 2.6
const CRATE_H := 1.3
const CHUNK := 6
const BAND := 0.14

const FLOOR_BASE := Color(0.58, 0.6, 0.68)
const ZONE_A := Color(0.66, 0.6, 0.52)
const ZONE_B := Color(0.5, 0.6, 0.7)
const SITE_A := Color(0.95, 0.78, 0.55)
const SITE_B := Color(0.6, 0.82, 0.98)
const SPAWN_T := Color(1.0, 0.85, 0.75)
const SPAWN_D := Color(0.8, 0.88, 1.0)
const WALL_SIDE := Color(0.62, 0.66, 0.76)
const WALL_TOP := Color(1, 1, 1)
const WALL_EDGE := Color(0.75, 0.8, 0.9)
const CRATE_COLORS := [Color(0.55, 0.22, 0.2), Color(0.5, 0.36, 0.2), Color(0.3, 0.36, 0.26), Color(0.42, 0.18, 0.22)]


static func build(parent: Node3D, map: MapData) -> void:
	var root := Node3D.new()
	root.name = "Map"
	parent.add_child(root)

	# materiais com texturas proprias (tools/gen_textures.py); a cor de vertice tinge cada zona
	var mats := {
		"floor": _mat("floor_concrete", 0.0, true),
		"site": _mat("site_plate", 0.55, true),
		"spawn": _mat("asphalt", 0.0, true),
		"wall": _mat("wall", 0.0, false, 0.82),
		"top": _mat("wall_top", 0.4, false, 0.6),
		"trim": _flat_mat(0.5),
		"hazard": _decal_mat("hazard_albedo", false),
		"paint": _decal_mat("paint_line", true),
		"ao": _ao_mat(),
	}
	(mats["wall"] as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	(mats["trim"] as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED

	var cx_count := ceili(float(map.w) / CHUNK)
	var cy_count := ceili(float(map.h) / CHUNK)
	for cy in cy_count:
		for cx in cx_count:
			var sts := {}
			for k in mats:
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				sts[k] = st
			var used := {}
			for ty in range(cy * CHUNK, mini((cy + 1) * CHUNK, map.h)):
				for tx in range(cx * CHUNK, mini((cx + 1) * CHUNK, map.w)):
					if map.is_wall(tx, ty):
						_add_wall(sts, map, tx, ty)
						used["wall"] = true
						used["top"] = true
						used["trim"] = true
						continue
					var kind := _floor_kind(map, tx, ty)
					_add_floor(sts[kind], map, tx, ty)
					used[kind] = true
					if _add_ao(sts["ao"], map, tx, ty):
						used["ao"] = true
					if _add_markings(sts, map, tx, ty):
						used["hazard"] = true
						used["paint"] = true
			var mesh := ArrayMesh.new()
			for k in mats:
				if not used.has(k):
					continue
				var st: SurfaceTool = sts[k]
				if k != "trim" and k != "hazard" and k != "paint" and k != "ao":
					st.generate_tangents()
				var before := mesh.get_surface_count()
				st.commit(mesh)
				if mesh.get_surface_count() > before:
					mesh.surface_set_material(before, mats[k])
			if mesh.get_surface_count() > 0:
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mi)

	_build_props(root, map)
	_build_collision(root, map)
	_build_labels(root, map)
	_build_lamps(root, map)


# ------------------------------------------------------------------ materiais
static var _tex_cache := {}


static func _tex(name: String) -> Texture2D:
	if not _tex_cache.has(name):
		var path := "res://assets/textures/%s.png" % name
		_tex_cache[name] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[name]


static func _mat(base: String, metal: float, rough_map: bool, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(base + "_albedo")
	m.vertex_color_use_as_albedo = true
	m.normal_enabled = true
	m.normal_texture = _tex(base + "_normal")
	m.normal_scale = 1.0
	m.metallic = metal
	m.roughness = rough
	if rough_map:
		m.roughness = 1.0
		m.roughness_texture = _tex(base + "_rough")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _flat_mat(rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	return m


static func _decal_mat(tex: String, alpha: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(tex)
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.7
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	return m


static func _ao_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color.WHITE
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = -1
	return m


# ------------------------------------------------------------------ geometria
## Quad com UV explicito (u0,v0)-(u1,v1) para a, b, c, d.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color,
		uv0 := Vector2.ZERO, uv1 := Vector2.ONE) -> void:
	var verts := [a, b, c, a, c, d]
	var uvs := [uv0, Vector2(uv1.x, uv0.y), uv1, uv0, uv1, Vector2(uv0.x, uv1.y)]
	for i in 6:
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(uvs[i])
		st.add_vertex(verts[i])


static func _floor_kind(map: MapData, x: int, y: int) -> String:
	var ch := map.char_at(x, y)
	if ch == "A" or ch == "B":
		return "site"
	if ch == "T" or ch == "D":
		return "spawn"
	return "floor"


static func _floor_color(map: MapData, x: int, y: int) -> Color:
	var ch := map.char_at(x, y)
	match ch:
		"A":
			return SITE_A
		"B":
			return SITE_B
		"T":
			return SPAWN_T
		"D":
			return SPAWN_D
	var base := FLOOR_BASE
	if y < 10 and x < 12:
		base = ZONE_A
	elif y < 10 and x > 23:
		base = ZONE_B
	var n := float((x * 73856093) ^ (y * 19349663)) / 2147483647.0
	return base * (0.94 + fmod(absf(n), 1.0) * 0.1)


static func _add_floor(st: SurfaceTool, map: MapData, x: int, y: int) -> void:
	var t := MapData.TILE
	var x0 := x * t
	var z0 := y * t
	var col := _floor_color(map, x, y)
	# UV em coordenadas de mundo: concreto/asfalto repetem a cada 4 m, chapa a cada 2 m
	var rep := 2.0 if _floor_kind(map, x, y) == "site" else 4.0
	var uv0 := Vector2(x0, z0) / rep
	var uv1 := Vector2(x0 + t, z0 + t) / rep
	_quad(st, Vector3(x0, 0, z0), Vector3(x0 + t, 0, z0), Vector3(x0 + t, 0, z0 + t), Vector3(x0, 0, z0 + t), Vector3.UP, col,
		uv0, uv1)


## Sombra de contato (oclusao falsa) no chao junto a paredes e caixas: faixa com alfa em degrade.
static func _add_ao(st: SurfaceTool, map: MapData, x: int, y: int) -> bool:
	var t := MapData.TILE
	var x0 := x * t
	var z0 := y * t
	var x1 := x0 + t
	var z1 := z0 + t
	var hgt := 0.006
	var any := false
	var dirs := [[0, -1], [0, 1], [-1, 0], [1, 0]]
	for d in dirs:
		var nx: int = x + d[0]
		var ny: int = y + d[1]
		var wall := map.is_wall(nx, ny)
		if not wall and not map.is_crate(nx, ny):
			continue
		var w := 0.9 if wall else 0.55
		var a := 0.55 if wall else 0.4
		var dark := Color(0.0, 0.0, 0.02, a)
		var clear := Color(0.0, 0.0, 0.02, 0.0)
		var p: Array
		match d:
			[0, -1]:
				p = [Vector3(x0, hgt, z0), Vector3(x1, hgt, z0), Vector3(x1, hgt, z0 + w), Vector3(x0, hgt, z0 + w)]
			[0, 1]:
				p = [Vector3(x1, hgt, z1), Vector3(x0, hgt, z1), Vector3(x0, hgt, z1 - w), Vector3(x1, hgt, z1 - w)]
			[-1, 0]:
				p = [Vector3(x0, hgt, z1), Vector3(x0, hgt, z0), Vector3(x0 + w, hgt, z0), Vector3(x0 + w, hgt, z1)]
			_:
				p = [Vector3(x1, hgt, z0), Vector3(x1, hgt, z1), Vector3(x1 - w, hgt, z1), Vector3(x1 - w, hgt, z0)]
		var cols := [dark, dark, clear, dark, clear, clear]
		var verts := [p[0], p[1], p[2], p[0], p[2], p[3]]
		for i in 6:
			st.set_color(cols[i])
			st.set_normal(Vector3.UP)
			st.add_vertex(verts[i])
		any = true
	return any


## Faixas de perigo na borda dos bombsites e linhas pintadas na borda dos spawns.
static func _add_markings(sts: Dictionary, map: MapData, x: int, y: int) -> bool:
	var ch := map.char_at(x, y)
	var is_site := ch == "A" or ch == "B"
	var is_spawn := ch == "T" or ch == "D"
	if not is_site and not is_spawn:
		return false
	var t := MapData.TILE
	var x0 := x * t
	var z0 := y * t
	var w := 0.26 if is_site else 0.12
	var hgt := 0.012
	var st: SurfaceTool = sts["hazard" if is_site else "paint"]
	var col := Color.WHITE if is_site else Color(1, 1, 1, 0.8)
	var rep := 1.0 if is_site else 2.0
	var any := false
	# borda com qualquer coisa que nao seja da mesma zona (paredes e caixas incluidas: so chao)
	var same := func(cx: int, cy: int) -> bool:
		var c2 := map.char_at(cx, cy)
		return c2 == ch or map.is_wall(cx, cy) or map.is_crate(cx, cy)
	if not same.call(x, y - 1):
		_quad(st, Vector3(x0, hgt, z0), Vector3(x0 + t, hgt, z0), Vector3(x0 + t, hgt, z0 + w), Vector3(x0, hgt, z0 + w),
			Vector3.UP, col, Vector2(x0 / rep, 0), Vector2((x0 + t) / rep, 1))
		any = true
	if not same.call(x, y + 1):
		_quad(st, Vector3(x0, hgt, z0 + t - w), Vector3(x0 + t, hgt, z0 + t - w), Vector3(x0 + t, hgt, z0 + t), Vector3(x0, hgt, z0 + t),
			Vector3.UP, col, Vector2(x0 / rep, 0), Vector2((x0 + t) / rep, 1))
		any = true
	if not same.call(x - 1, y):
		_quad(st, Vector3(x0, hgt, z0), Vector3(x0 + w, hgt, z0), Vector3(x0 + w, hgt, z0 + t), Vector3(x0, hgt, z0 + t),
			Vector3.UP, col, Vector2(z0 / rep, 0), Vector2((z0 + t) / rep, 1))
		any = true
	if not same.call(x + 1, y):
		_quad(st, Vector3(x0 + t - w, hgt, z0), Vector3(x0 + t, hgt, z0), Vector3(x0 + t, hgt, z0 + t), Vector3(x0 + t - w, hgt, z0 + t),
			Vector3.UP, col, Vector2(z0 / rep, 0), Vector2((z0 + t) / rep, 1))
		any = true
	return any


## Lados de uma parede: textura de paineis (u ao longo da parede, v na altura), faixa clara no topo.
static func _add_wall_sides(sts: Dictionary, x0: float, z0: float, x1: float, z1: float, h: float, faces: Array) -> void:
	var hb := h - BAND
	var st: SurfaceTool = sts["wall"]
	var tr: SurfaceTool = sts["trim"]
	var vb := hb / h
	var R := 4.0  # metros por repeticao horizontal
	if faces[0]:
		_quad(st, Vector3(x1, 0, z0), Vector3(x0, 0, z0), Vector3(x0, hb, z0), Vector3(x1, hb, z0), Vector3.FORWARD, WALL_SIDE,
			Vector2(-x1 / R, 1.0), Vector2(-x0 / R, 1.0 - vb))
		_quad(tr, Vector3(x1, hb, z0), Vector3(x0, hb, z0), Vector3(x0, h, z0), Vector3(x1, h, z0), Vector3.FORWARD, WALL_EDGE)
	if faces[1]:
		_quad(st, Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x1, hb, z1), Vector3(x0, hb, z1), Vector3.BACK, WALL_SIDE,
			Vector2(x0 / R, 1.0), Vector2(x1 / R, 1.0 - vb))
		_quad(tr, Vector3(x0, hb, z1), Vector3(x1, hb, z1), Vector3(x1, h, z1), Vector3(x0, h, z1), Vector3.BACK, WALL_EDGE)
	if faces[2]:
		_quad(st, Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3(x0, hb, z1), Vector3(x0, hb, z0), Vector3.LEFT, WALL_SIDE,
			Vector2(z0 / R, 1.0), Vector2(z1 / R, 1.0 - vb))
		_quad(tr, Vector3(x0, hb, z0), Vector3(x0, hb, z1), Vector3(x0, h, z1), Vector3(x0, h, z0), Vector3.LEFT, WALL_EDGE)
	if faces[3]:
		_quad(st, Vector3(x1, 0, z1), Vector3(x1, 0, z0), Vector3(x1, hb, z0), Vector3(x1, hb, z1), Vector3.RIGHT, WALL_SIDE,
			Vector2(-z1 / R, 1.0), Vector2(-z0 / R, 1.0 - vb))
		_quad(tr, Vector3(x1, hb, z1), Vector3(x1, hb, z0), Vector3(x1, h, z0), Vector3(x1, h, z1), Vector3.RIGHT, WALL_EDGE)


static func _add_wall(sts: Dictionary, map: MapData, x: int, y: int) -> void:
	var t := MapData.TILE
	var x0 := x * t
	var z0 := y * t
	var x1 := x0 + t
	var z1 := z0 + t
	var faces := [not map.is_wall(x, y - 1), not map.is_wall(x, y + 1), not map.is_wall(x - 1, y), not map.is_wall(x + 1, y)]
	# borda externa do mapa nao precisa de faces voltadas para fora
	if y == 0: faces[0] = false
	if y == map.h - 1: faces[1] = false
	if x == 0: faces[2] = false
	if x == map.w - 1: faces[3] = false
	_add_wall_sides(sts, x0, z0, x1, z1, WALL_H, faces)
	_quad(sts["top"], Vector3(x0, WALL_H, z0), Vector3(x1, WALL_H, z0), Vector3(x1, WALL_H, z1), Vector3(x0, WALL_H, z1),
		Vector3.UP, WALL_TOP, Vector2(x0, z0) / 2.0, Vector2(x1, z1) / 2.0)


# ------------------------------------------------------------------ colisao
static func _build_collision(root: Node3D, map: MapData) -> void:
	var body := StaticBody3D.new()
	body.name = "WorldCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	var t := MapData.TILE
	for y in map.h:
		var x := 0
		while x < map.w:
			if map.is_wall(x, y):
				var start := x
				while x < map.w and map.is_wall(x, y):
					x += 1
				_add_box_shape(body, Vector3(start * t, 0, y * t), Vector3(x * t, WALL_H, (y + 1) * t))
			else:
				if map.is_crate(x, y):
					_add_box_shape(body, Vector3(x * t + 0.14, 0, y * t + 0.14), Vector3((x + 1) * t - 0.14, CRATE_H, (y + 1) * t - 0.14))
				x += 1
	# chao (para raycasts que descem)
	_add_box_shape(body, Vector3(0, -0.5, 0), Vector3(map.w * t, 0.0, map.h * t))


static func _add_box_shape(body: StaticBody3D, a: Vector3, b: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = b - a
	cs.shape = bs
	cs.position = (a + b) * 0.5
	body.add_child(cs)


# ------------------------------------------------------------------ decoracao
static func _build_labels(root: Node3D, map: MapData) -> void:
	for s in ["A", "B"]:
		var l := Label3D.new()
		l.text = s
		l.font_size = 512
		l.pixel_size = 0.012
		l.outline_size = 0
		l.modulate = Color(1.0, 0.75, 0.4, 0.13) if s == "A" else Color(0.45, 0.8, 1.0, 0.13)
		l.rotation_degrees = Vector3(-90, 0, 0)
		var c: Vector3 = map.site_center[s]
		l.position = Vector3(c.x, 0.03, c.z)
		l.shaded = false
		l.double_sided = true
		root.add_child(l)


static func _build_lamps(root: Node3D, map: MapData) -> void:
	for entry in MapData.LAMPS:
		var p := map.tpos(entry[0])
		var col: Color = entry[1]
		var light := OmniLight3D.new()
		light.light_color = col
		light.light_energy = 1.6
		light.omni_range = 7.5
		light.omni_attenuation = 1.2
		light.shadow_enabled = false
		light.position = p + Vector3(0, 2.4, 0)
		root.add_child(light)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.18
		sm.height = 0.36
		sm.radial_segments = 10
		sm.rings = 6
		bulb.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = col
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 3.0
		bulb.material_override = mat
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bulb.position = p + Vector3(0, 2.9, 0)
		root.add_child(bulb)


# ------------------------------------------------------------------ props 3D (Military Base Pack de Zsky, CC BY 4.0)
static var _prop_cache := {}


## Instancia um prop .fbx, deixa em pe, centraliza no chao e ajusta ao tamanho pedido (x, y, z).
static func _prop(name: String, size: Vector3, upright_z := false) -> Node3D:
	if not _prop_cache.has(name):
		var path := "res://assets/props/%s.fbx" % name
		_prop_cache[name] = load(path) if ResourceLoader.exists(path) else null
	var holder := Node3D.new()
	var ps: PackedScene = _prop_cache[name]
	if ps == null:
		return holder
	var inst: Node3D = ps.instantiate()
	var pivot := Node3D.new()
	holder.add_child(pivot)
	pivot.add_child(inst)
	if upright_z:
		pivot.rotation_degrees.x = -90.0
	var box := AABB()
	var first := true
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := pivot.transform * WeaponModels._rel_xform(m, pivot)
		var b := xf * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first or box.size.x <= 0.0:
		return holder
	var sc := Vector3(size.x / box.size.x, size.y / box.size.y, size.z / box.size.z)
	holder.scale = sc
	# centro da base na origem
	var c := box.get_center()
	pivot.position -= Vector3(c.x, box.position.y, c.z)
	return holder


static func _build_props(root: Node3D, map: MapData) -> void:
	var t := MapData.TILE
	for y in map.h:
		for x in map.w:
			if not map.is_crate(x, y):
				continue
			var center := Vector3((x + 0.5) * t, 0, (y + 0.5) * t)
			var v := absi(x * 7 + y * 13) % 3
			var node := Node3D.new()
			node.position = center
			node.rotation.y = float(absi(x * 3 + y * 5) % 4) * PI * 0.5
			root.add_child(node)
			if v == 0:
				# caixa grande de madeira
				node.add_child(_prop("WoodenBox", Vector3(1.72, CRATE_H, 1.72)))
			elif v == 1:
				# duas caixas + barril
				var a := _prop("WoodenBox", Vector3(0.95, 0.95, 0.95))
				a.position = Vector3(-0.4, 0, -0.4)
				node.add_child(a)
				var b := _prop("WoodenBox", Vector3(0.95, CRATE_H, 0.95))
				b.position = Vector3(0.4, 0, -0.35)
				b.rotation.y = 0.3
				node.add_child(b)
				var c := _prop("Explosive_Barrel", Vector3(0.75, 1.1, 0.75))
				c.position = Vector3(0.1, 0, 0.45)
				node.add_child(c)
			else:
				# grupo de barris
				var pts := [Vector3(-0.42, 0, -0.42), Vector3(0.42, 0, -0.42), Vector3(-0.42, 0, 0.42), Vector3(0.42, 0, 0.42)]
				for i in pts.size():
					var nm := "Explosive_Barrel" if i == (x + y) % 4 else "Barrel"
					var br := _prop(nm, Vector3(0.82, 1.2, 0.82))
					br.position = pts[i]
					node.add_child(br)