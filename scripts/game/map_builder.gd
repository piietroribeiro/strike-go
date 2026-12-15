class_name MapBuilder
extends RefCounted
## Gera a geometria 3D do mapa a partir do MapData.
## A malha e dividida em blocos (chunks) porque o renderer Mobile limita
## quantas luzes afetam cada malha.

const WALL_H := 2.6
const CRATE_H := 1.3
const CHUNK := 6
const BAND := 0.14

const FLOOR_BASE := Color(0.62, 0.64, 0.7)
const ZONE_A := Color(0.72, 0.64, 0.52)
const ZONE_B := Color(0.5, 0.62, 0.72)
const SITE_A := Color(1.0, 0.72, 0.35)
const SITE_B := Color(0.4, 0.8, 1.0)
const SPAWN_T := Color(0.95, 0.55, 0.35)
const SPAWN_D := Color(0.45, 0.6, 1.0)
const WALL_SIDE := Color(0.2, 0.22, 0.28)
const WALL_TOP := Color(0.05, 0.055, 0.07)
const WALL_EDGE := Color(0.75, 0.8, 0.9)
const CRATE_COLORS := [Color(0.55, 0.22, 0.2), Color(0.5, 0.36, 0.2), Color(0.3, 0.36, 0.26), Color(0.42, 0.18, 0.22)]


static func build(parent: Node3D, map: MapData) -> void:
	var root := Node3D.new()
	root.name = "Map"
	parent.add_child(root)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = _floor_texture()
	floor_mat.vertex_color_use_as_albedo = true
	floor_mat.roughness = 0.85
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	var solid_mat := StandardMaterial3D.new()
	solid_mat.vertex_color_use_as_albedo = true
	solid_mat.roughness = 0.75
	solid_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var cx_count := ceili(float(map.w) / CHUNK)
	var cy_count := ceili(float(map.h) / CHUNK)
	for cy in cy_count:
		for cx in cx_count:
			var fl := SurfaceTool.new()
			fl.begin(Mesh.PRIMITIVE_TRIANGLES)
			var so := SurfaceTool.new()
			so.begin(Mesh.PRIMITIVE_TRIANGLES)
			var has_floor := false
			var has_solid := false
			for ty in range(cy * CHUNK, mini((cy + 1) * CHUNK, map.h)):
				for tx in range(cx * CHUNK, mini((cx + 1) * CHUNK, map.w)):
					if map.is_wall(tx, ty):
						_add_wall(so, map, tx, ty)
						has_solid = true
						continue
					_add_floor(fl, map, tx, ty)
					has_floor = true
			if has_floor:
				var mi := MeshInstance3D.new()
				mi.mesh = fl.commit()
				mi.material_override = floor_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mi)
			if has_solid:
				var ms := MeshInstance3D.new()
				ms.mesh = so.commit()
				ms.material_override = solid_mat
				root.add_child(ms)

	_build_props(root, map)
	_build_collision(root, map)
	_build_labels(root, map)
	_build_lamps(root, map)


# ------------------------------------------------------------------ geometria
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, uv := false) -> void:
	var verts := [a, b, c, a, c, d]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	for i in 6:
		st.set_color(col)
		st.set_normal(n)
		if uv:
			st.set_uv(uvs[i])
		st.add_vertex(verts[i])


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
	return base * (0.92 + fmod(absf(n), 1.0) * 0.12)


static func _add_floor(st: SurfaceTool, map: MapData, x: int, y: int) -> void:
	var t := MapData.TILE
	var x0 := x * t
	var z0 := y * t
	var col := _floor_color(map, x, y)
	_quad(st, Vector3(x0, 0, z0), Vector3(x0 + t, 0, z0), Vector3(x0 + t, 0, z0 + t), Vector3(x0, 0, z0 + t), Vector3.UP, col, true)


static func _add_box_sides(st: SurfaceTool, x0: float, z0: float, x1: float, z1: float, h: float, col: Color, edge: Color,
		faces: Array) -> void:
	# faces: [norte(-z), sul(+z), oeste(-x), leste(+x)]
	var hb := h - BAND
	if faces[0]:
		_quad(st, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, hb, z0), Vector3(x0, hb, z0), Vector3.FORWARD, col)
		_quad(st, Vector3(x0, hb, z0), Vector3(x1, hb, z0), Vector3(x1, h, z0), Vector3(x0, h, z0), Vector3.FORWARD, edge)
	if faces[1]:
		_quad(st, Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3(x0, hb, z1), Vector3(x1, hb, z1), Vector3.BACK, col)
		_quad(st, Vector3(x1, hb, z1), Vector3(x0, hb, z1), Vector3(x0, h, z1), Vector3(x1, h, z1), Vector3.BACK, edge)
	if faces[2]:
		_quad(st, Vector3(x0, 0, z1), Vector3(x0, 0, z0), Vector3(x0, hb, z0), Vector3(x0, hb, z1), Vector3.LEFT, col)
		_quad(st, Vector3(x0, hb, z1), Vector3(x0, hb, z0), Vector3(x0, h, z0), Vector3(x0, h, z1), Vector3.LEFT, edge)
	if faces[3]:
		_quad(st, Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x1, hb, z1), Vector3(x1, hb, z0), Vector3.RIGHT, col)
		_quad(st, Vector3(x1, hb, z0), Vector3(x1, hb, z1), Vector3(x1, h, z1), Vector3(x1, h, z0), Vector3.RIGHT, edge)


static func _add_wall(st: SurfaceTool, map: MapData, x: int, y: int) -> void:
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
	_add_box_sides(st, x0, z0, x1, z1, WALL_H, WALL_SIDE, WALL_EDGE, faces)
	_quad(st, Vector3(x0, WALL_H, z0), Vector3(x1, WALL_H, z0), Vector3(x1, WALL_H, z1), Vector3(x0, WALL_H, z1), Vector3.UP, WALL_TOP)


static func _add_crate(st: SurfaceTool, x: int, y: int) -> void:
	var t := MapData.TILE
	var inset := 0.14
	var x0 := x * t + inset
	var z0 := y * t + inset
	var x1 := (x + 1) * t - inset
	var z1 := (y + 1) * t - inset
	var col: Color = CRATE_COLORS[absi(x * 7 + y * 13) % CRATE_COLORS.size()]
	_add_box_sides(st, x0, z0, x1, z1, CRATE_H, col, col.lightened(0.35), [true, true, true, true])
	var top := col.lightened(0.12)
	_quad(st, Vector3(x0, CRATE_H, z0), Vector3(x1, CRATE_H, z0), Vector3(x1, CRATE_H, z1), Vector3(x0, CRATE_H, z1), Vector3.UP, top)
	# tampa interna (detalhe)
	var m := 0.3
	_quad(st, Vector3(x0 + m, CRATE_H + 0.01, z0 + m), Vector3(x1 - m, CRATE_H + 0.01, z0 + m),
		Vector3(x1 - m, CRATE_H + 0.01, z1 - m), Vector3(x0 + m, CRATE_H + 0.01, z1 - m), Vector3.UP, col.darkened(0.2))


static func _floor_texture() -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for y in s:
		for x in s:
			var v := 0.21 + rng.randf() * 0.035
			if x < 2 or y < 2:
				v = 0.13
			elif x < 3 or y < 3:
				v = 0.17
			img.set_pixel(x, y, Color(v, v * 1.02, v * 1.1))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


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