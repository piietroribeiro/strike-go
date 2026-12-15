class_name MapBuilder
extends RefCounted
## Gera a geometria 3D do mapa a partir do MapData.
## A malha e dividida em blocos (chunks) porque o renderer Mobile limita
## quantas luzes afetam cada malha.

const WALL_H := 2.6
const CRATE_H := 1.3
const CHUNK := 6
const BAND := 0.14

## Cores padrao (Porto Neon); cada mapa pode trocar pelo "theme" do json.
static var FLOOR_BASE := Color(0.58, 0.6, 0.68)
static var ZONE_A := Color(0.66, 0.6, 0.52)
static var ZONE_B := Color(0.5, 0.6, 0.7)
static var WALL_SIDE := Color(0.62, 0.66, 0.76)
static var FLOOR_REP := 4.0
static var ROOFS := false  # miolo dos blocos de parede vira telhado mais alto (cidades)
static var _zone_box := {}
const SITE_A := Color(0.95, 0.78, 0.55)
const SITE_B := Color(0.6, 0.82, 0.98)
const SPAWN_T := Color(1.0, 0.85, 0.75)
const SPAWN_D := Color(0.8, 0.88, 1.0)
const WALL_TOP := Color(1, 1, 1)
static var WALL_EDGE := Color(0.75, 0.8, 0.9)
static var ROOF_TINT := Color(1, 1, 1)
const CRATE_COLORS := [Color(0.55, 0.22, 0.2), Color(0.5, 0.36, 0.2), Color(0.3, 0.36, 0.26), Color(0.42, 0.18, 0.22)]


static func build(parent: Node3D, map: MapData) -> void:
	var root := Node3D.new()
	root.name = "Map"
	parent.add_child(root)

	FLOOR_BASE = map.theme_color("floor_tint", Color(0.58, 0.6, 0.68))
	ZONE_A = map.theme_color("zone_a", Color(0.66, 0.6, 0.52))
	ZONE_B = map.theme_color("zone_b", Color(0.5, 0.6, 0.7))
	WALL_SIDE = map.theme_color("wall_tint", Color(0.62, 0.66, 0.76))
	FLOOR_REP = map.theme_f("floor_rep", 4.0)
	ROOFS = bool(map.theme.get("roofs", false))
	WALL_EDGE = map.theme_color("trim", Color(0.75, 0.8, 0.9))
	ROOF_TINT = map.theme_color("roof_tint", Color(1, 1, 1))
	# area de cada site (com folga) para tingir o chao em volta
	_zone_box = {}
	for s in ["A", "B"]:
		var r := Rect2i(map.sites[s][0], Vector2i.ONE)
		for tt in map.sites[s]:
			r = r.expand(tt).expand(tt + Vector2i.ONE)
		_zone_box[s] = r.grow(2)
	# materiais com texturas proprias (tools/gen_textures*.py); a cor de vertice tinge cada zona
	var site_tex := map.theme_s("site", "site_plate")
	var mats := {
		"floor": _mat(map.theme_s("floor", "floor_concrete"), 0.0, true),
		"site": _mat(site_tex, 0.55 if site_tex == "site_plate" else 0.0, true),
		"spawn": _mat(map.theme_s("spawn", "asphalt"), 0.0, true),
		"wall": _mat(map.theme_s("wall", "wall"), 0.3 if map.theme_s("wall", "") == "metal_wall" else 0.0, false, 0.82),
		"top": _mat(map.theme_s("top", "wall_top"), 0.4 if map.theme_s("top", "wall_top") == "wall_top" else 0.0, false, 0.6 if map.theme_s("top", "wall_top") == "wall_top" else 0.9),
		"roof": _mat(map.theme_s("roof", "wall_top"), 0.0, false, 0.9),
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
						var top_key := _add_wall(sts, map, tx, ty)
						used[top_key] = true
						if _height(map, tx, ty) > 0.0 and _has_low_neighbor(map, tx, ty):
							used["wall"] = true
							used["trim"] = true
						continue
					if map.char_at(tx, ty) == "/":
						if _add_diag(sts, map, tx, ty):
							used["wall"] = true
							used["top"] = true
							used["trim"] = true
							used["ao"] = true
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
	if rough_map and _tex(base + "_rough") != null:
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
	if (_zone_box["A"] as Rect2i).has_point(Vector2i(x, y)):
		base = ZONE_A
	elif (_zone_box["B"] as Rect2i).has_point(Vector2i(x, y)):
		base = ZONE_B
	var n := float((x * 73856093) ^ (y * 19349663)) / 2147483647.0
	return base * (0.94 + fmod(absf(n), 1.0) * 0.1)


static func _add_floor(st: SurfaceTool, map: MapData, x: int, y: int) -> void:
	var t := MapData.TILE
	var x0 := x * t
	var z0 := y * t
	var col := _floor_color(map, x, y)
	# UV em coordenadas de mundo: concreto/asfalto repetem a cada 4 m, chapa a cada 2 m
	var kind := _floor_kind(map, x, y)
	var rep := 2.0 if kind == "site" else (FLOOR_REP if kind == "floor" else 4.0)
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
		if map.char_at(nx, ny) == "/":
			continue  # a diagonal tem a propria sombra
		var wall := map.is_tall(nx, ny)
		if not wall and not map.is_solid(nx, ny):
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
		return c2 == ch or map.is_solid(cx, cy)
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


## Altura de um tile solido: paredes normais WALL_H; com ROOFS, o miolo dos blocos (8 vizinhos parede)
## sobe como telhado, em degraus de 3x3 tiles com alturas diferentes (parece um casario).
static func _height(map: MapData, x: int, y: int) -> float:
	var ch := map.char_at(x, y)
	if ch == "/":
		return WALL_H
	if ch != "#":
		return 0.0
	if not ROOFS:
		return WALL_H
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			if map.char_at(x + ox, y + oy) != "#":
				return WALL_H
	var hsh := absi((floori(x / 3.0) * 92821) ^ (floori(y / 3.0) * 68917)) % 3
	return WALL_H + [0.8, 1.3, 1.8][hsh]


## v da textura da parede: andar de baixo usa a textura toda (sujeira no pe), andares de cima a parte limpa.
static func _wall_v(y: float) -> float:
	if y <= WALL_H + 0.001:
		return 1.0 - y / WALL_H
	return 0.45 * (1.0 - (y - WALL_H) / 2.0)


## Face vertical de p0 a p1 (no chao, xz) entre as alturas y0 e y1, com faixa clara no topo.
static func _side(sts: Dictionary, p0: Vector2, p1: Vector2, n: Vector3, y0: float, y1: float) -> void:
	var R := 4.0
	var t := (p1 - p0).normalized()
	var u0 := p0.dot(t) / R
	var u1 := p1.dot(t) / R
	var hb := y1 - BAND
	var a := Vector3(p0.x, y0, p0.y)
	var b := Vector3(p1.x, y0, p1.y)
	_quad(sts["wall"], a, b, Vector3(p1.x, hb, p1.y), Vector3(p0.x, hb, p0.y), n, WALL_SIDE,
		Vector2(u0, _wall_v(y0)), Vector2(u1, _wall_v(hb)))
	_quad(sts["trim"], Vector3(p0.x, hb, p0.y), Vector3(p1.x, hb, p1.y), Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y), n, WALL_EDGE)


static func _has_low_neighbor(map: MapData, x: int, y: int) -> bool:
	var hh := _height(map, x, y)
	for d: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var nx := x + d.x
		var ny := y + d.y
		if nx < 0 or ny < 0 or nx >= map.w or ny >= map.h:
			continue
		if _height(map, nx, ny) < hh - 0.01:
			return true
	return false


## Devolve a superficie usada no topo ("top" ou "roof").
static func _add_wall(sts: Dictionary, map: MapData, x: int, y: int) -> String:
	var t := MapData.TILE
	var x0 := x * t
	var z0 := y * t
	var x1 := x0 + t
	var z1 := z0 + t
	var hh := _height(map, x, y)
	# vizinho mais baixo -> face daquele lado (fora do mapa nao precisa)
	var sides := [
		[0, -1, Vector2(x1, z0), Vector2(x0, z0), Vector3.FORWARD],
		[0, 1, Vector2(x0, z1), Vector2(x1, z1), Vector3.BACK],
		[-1, 0, Vector2(x0, z0), Vector2(x0, z1), Vector3.LEFT],
		[1, 0, Vector2(x1, z1), Vector2(x1, z0), Vector3.RIGHT],
	]
	for sd in sides:
		var nx: int = x + sd[0]
		var ny: int = y + sd[1]
		if nx < 0 or ny < 0 or nx >= map.w or ny >= map.h:
			continue
		var hn := _height(map, nx, ny)
		if hn < hh - 0.01:
			_side(sts, sd[2], sd[3], sd[4], hn, hh)
	var raised := hh > WALL_H + 0.01
	_quad(sts["roof" if raised else "top"], Vector3(x0, hh, z0), Vector3(x1, hh, z0), Vector3(x1, hh, z1), Vector3(x0, hh, z1),
		Vector3.UP, ROOF_TINT if raised else WALL_TOP, Vector2(x0, z0) / (4.0 if raised else 2.0), Vector2(x1, z1) / (4.0 if raised else 2.0))
	return "roof" if raised else "top"


## Canto solido de uma parede diagonal "/": 0 = NO, 1 = NE, 2 = SE, 3 = SO; -1 se nao der para saber.
## Escolhe o canto entre dois vizinhos solidos perpendiculares cujo tile diagonal oposto e livre.
static func diag_corner(map: MapData, x: int, y: int) -> int:
	if map.char_at(x, y) != "/":
		return -1
	var n := map.is_tall(x, y - 1)
	var e := map.is_tall(x + 1, y)
	var s := map.is_tall(x, y + 1)
	var w := map.is_tall(x - 1, y)
	# [canto, vizinho 1, vizinho 2, tile oposto]
	var cands := [[0, n and w, Vector2i(x + 1, y + 1)], [1, n and e, Vector2i(x - 1, y + 1)],
		[2, s and e, Vector2i(x - 1, y - 1)], [3, s and w, Vector2i(x + 1, y - 1)]]
	var fallback := -1
	for c in cands:
		if not c[1]:
			continue
		var o: Vector2i = c[2]
		if not map.is_solid(o.x, o.y):
			return c[0]
		if fallback < 0:
			fallback = c[0]
	return fallback


## Triangulo solido de uma diagonal (pontos no plano xz, na ordem NO-NE-SE-SO sem o canto oposto).
static func diag_tri(map: MapData, x: int, y: int) -> PackedVector2Array:
	var c := diag_corner(map, x, y)
	var t := MapData.TILE
	var p := [Vector2(x * t, y * t), Vector2((x + 1) * t, y * t), Vector2((x + 1) * t, (y + 1) * t), Vector2(x * t, (y + 1) * t)]
	if c < 0:
		return PackedVector2Array(p)
	var opp := (c + 2) % 4
	var out := PackedVector2Array()
	for i in 4:
		if i != opp:
			out.append(p[i])
	return out


static func _add_diag(sts: Dictionary, map: MapData, x: int, y: int) -> bool:
	var c := diag_corner(map, x, y)
	var tri := diag_tri(map, x, y)
	if c < 0 or tri.size() != 3:
		return false
	# hipotenusa = os dois pontos que nao sao o canto solido
	var t := MapData.TILE
	var corners: Array[Vector2] = [Vector2(x * t, y * t), Vector2((x + 1) * t, y * t), Vector2((x + 1) * t, (y + 1) * t), Vector2(x * t, (y + 1) * t)]
	var corner: Vector2 = corners[c]
	var hyp: Array[Vector2] = []
	for p in tri:
		if not p.is_equal_approx(corner):
			hyp.append(p)
	var mid := (hyp[0] + hyp[1]) * 0.5
	var out2: Vector2 = (mid - corner).normalized()
	var n := Vector3(out2.x, 0, out2.y)
	_side(sts, hyp[0], hyp[1], n, 0.0, WALL_H)
	# topo
	var st: SurfaceTool = sts["top"]
	for p in tri:
		st.set_color(WALL_TOP)
		st.set_normal(Vector3.UP)
		st.set_uv(p / 2.0)
		st.add_vertex(Vector3(p.x, WALL_H, p.y))
	# sombra de contato ao longo da diagonal
	var ao: SurfaceTool = sts["ao"]
	var w := 0.8
	var dark := Color(0.0, 0.0, 0.02, 0.55)
	var clear := Color(0.0, 0.0, 0.02, 0.0)
	var a0 := Vector3(hyp[0].x, 0.006, hyp[0].y)
	var a1 := Vector3(hyp[1].x, 0.006, hyp[1].y)
	var b0 := a0 + n * w
	var b1 := a1 + n * w
	var verts := [a0, a1, b1, a0, b1, b0]
	var cols := [dark, dark, clear, dark, clear, clear]
	for i in 6:
		ao.set_color(cols[i])
		ao.set_normal(Vector3.UP)
		ao.add_vertex(verts[i])
	return true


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
				var ch := map.char_at(x, y)
				if ch == "k" or ch == "r":
					# conteiner/vagao: bloqueia em toda a altura, como parede
					var s2 := x
					while x < map.w and map.char_at(x, y) == ch:
						x += 1
					_add_box_shape(body, Vector3(s2 * t + 0.05, 0, y * t), Vector3(x * t - 0.05, WALL_H, (y + 1) * t))
					continue
				if ch == "v":
					_add_box_shape(body, Vector3(x * t + 0.05, 0, y * t + 0.1), Vector3((x + 1) * t - 0.05, CRATE_H, (y + 1) * t - 0.1))
				elif map.is_crate(x, y):
					_add_box_shape(body, Vector3(x * t + 0.14, 0, y * t + 0.14), Vector3((x + 1) * t - 0.14, CRATE_H, (y + 1) * t - 0.14))
				x += 1
	# diagonais: prisma triangular
	for y in map.h:
		for x in map.w:
			if map.char_at(x, y) != "/":
				continue
			var tri := diag_tri(map, x, y)
			var pts := PackedVector3Array()
			for p in tri:
				pts.append(Vector3(p.x, 0, p.y))
				pts.append(Vector3(p.x, WALL_H, p.y))
			var cs := CollisionShape3D.new()
			var cp := ConvexPolygonShape3D.new()
			cp.points = pts
			cs.shape = cp
			body.add_child(cs)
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
	for entry in map.LAMPS:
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


## Instancia um prop, deixa em pe, centraliza no chao e ajusta ao tamanho pedido (x, y, z).
## "Nome" = assets/props/Nome.fbx (pacote Military Base); "custom/nome" = assets/props/custom/nome.glb (nossos).
static func _prop(name: String, size: Vector3, upright_z := false) -> Node3D:
	if not _prop_cache.has(name):
		var path := "res://assets/props/%s.%s" % [name, "glb" if name.begins_with("custom/") else "fbx"]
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
	var style := map.theme_s("crates", "military")
	for y in map.h:
		for x in map.w:
			if not map.is_crate(x, y):
				continue
			var center := Vector3((x + 0.5) * t, 0, (y + 0.5) * t)
			var node := Node3D.new()
			node.position = center
			node.rotation.y = float(absi(x * 3 + y * 5) % 4) * PI * 0.5
			root.add_child(node)
			var v := absi(x * 7 + y * 13) % 3
			match style:
				"metro":
					_props_metro(node, v)
				"market":
					_props_market(node, absi(x * 7 + y * 13) % 5)
				"town":
					_props_town(node, absi(x * 7 + y * 13) % 4)
				"cargo":
					if v == 2:
						node.add_child(_prop("custom/pallet_drums", Vector3(1.6, 1.2, 1.6)))
					else:
						_props_military(node, v, x, y)
				_:
					_props_military(node, v, x, y)
	_build_blocks(root, map)


static func _props_military(node: Node3D, v: int, x: int, y: int) -> void:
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


## Metro: maquinas de bilhete, de refrigerante e banco com lixeira.
static func _props_metro(node: Node3D, v: int) -> void:
	if v == 0:
		var a := _prop("custom/vending", Vector3(0.9, 1.9, 0.8))
		a.position = Vector3(-0.45, 0, 0)
		node.add_child(a)
		var b := _prop("custom/vending", Vector3(0.9, 1.9, 0.8))
		b.position = Vector3(0.48, 0, 0)
		node.add_child(b)
	elif v == 1:
		for i in 2:
			var m := _prop("custom/ticket_machine", Vector3(0.75, 1.65, 0.65))
			m.position = Vector3(-0.42 + i * 0.84, 0, -0.2)
			node.add_child(m)
		var bin := _prop("custom/trash_bin", Vector3(0.6, 0.95, 0.6))
		bin.position = Vector3(0.3, 0, 0.6)
		node.add_child(bin)
	else:
		var b1 := _prop("custom/bench", Vector3(1.8, 0.85, 0.6))
		b1.position = Vector3(0, 0, -0.45)
		node.add_child(b1)
		var b2 := _prop("custom/bench", Vector3(1.8, 0.85, 0.6))
		b2.position = Vector3(0, 0, 0.45)
		b2.rotation.y = PI
		node.add_child(b2)
		# caixa de concreto atras dos bancos para dar a altura de cobertura
		var c := _prop("ConcreteBlock", Vector3(1.7, CRATE_H, 0.3))
		node.add_child(c)


## Vila: caixas, sacos de areia, carroca e palmeira em canteiro.
static func _props_town(node: Node3D, v: int) -> void:
	match v:
		0:
			node.add_child(_prop("WoodenBox", Vector3(1.6, CRATE_H, 1.6)))
		1:
			node.add_child(_prop("custom/cart", Vector3(1.9, 1.35, 1.35)))
		2:
			node.add_child(_prop("custom/palm_planter", Vector3(1.6, 3.0, 1.6)))
		_:
			var s := _prop("SandsSack", Vector3(1.85, CRATE_H, 0.9))
			s.position = Vector3(0, 0, -0.35)
			node.add_child(s)
			var a := _prop("WoodenBox", Vector3(0.9, 0.9, 0.9))
			a.position = Vector3(0.4, 0, 0.45)
			node.add_child(a)


## Medina: barracas do mercado, potes de barro, carroca, palmeira e caixas.
static func _props_market(node: Node3D, v: int) -> void:
	if v == 3:
		node.add_child(_prop("custom/palm_planter", Vector3(1.6, 3.0, 1.6)))
		return
	if v == 4:
		node.add_child(_prop("custom/cart", Vector3(1.9, 1.35, 1.35)))
		return
	if v == 0:
		node.add_child(_prop("custom/market_stall", Vector3(1.85, 2.3, 1.85)))
	elif v == 1:
		node.add_child(_prop("custom/clay_pots", Vector3(1.6, 1.2, 1.6)))
	else:
		var a := _prop("WoodenBox", Vector3(0.95, 0.95, 0.95))
		a.position = Vector3(-0.42, 0, -0.38)
		node.add_child(a)
		var s := _prop("SandsSack", Vector3(1.8, 0.9, 0.8))
		s.position = Vector3(0, 0, 0.45)
		node.add_child(s)
		var p := _prop("custom/clay_pots", Vector3(0.9, 1.2, 0.9))
		p.position = Vector3(0.45, 0, -0.4)
		node.add_child(p)


## Blocos de varios tiles: conteineres (k), vagoes de metro (r) e carros abandonados (v).
## Junta tiles iguais em retangulos e poe um objeto (ou varios, se o bloco for comprido) em cada um.
static func _build_blocks(root: Node3D, map: MapData) -> void:
	var t := MapData.TILE
	var seen := {}
	for y in map.h:
		for x in map.w:
			var ch := map.char_at(x, y)
			if not "krv".contains(ch) or seen.has(Vector2i(x, y)):
				continue
			var x1 := x
			while x1 + 1 < map.w and map.char_at(x1 + 1, y) == ch and not seen.has(Vector2i(x1 + 1, y)):
				x1 += 1
			var y1 := y
			while y1 + 1 < map.h:
				var ok := true
				for xx in range(x, x1 + 1):
					if map.char_at(xx, y1 + 1) != ch or seen.has(Vector2i(xx, y1 + 1)):
						ok = false
						break
				if not ok:
					break
				y1 += 1
			for yy in range(y, y1 + 1):
				for xx in range(x, x1 + 1):
					seen[Vector2i(xx, yy)] = true
			var sx := (x1 - x + 1) * t
			var sz := (y1 - y + 1) * t
			var center := Vector3(x * t + sx * 0.5, 0, y * t + sz * 0.5)
			# eixo comprido do objeto = X do modelo
			var along_x := sx >= sz
			var length := sx if along_x else sz
			var width := sz if along_x else sx
			var holder := Node3D.new()
			holder.position = center
			if not along_x:
				holder.rotation.y = PI * 0.5
			root.add_child(holder)
			match ch:
				"k":
					# conteineres de ~6 m; empilha dois quando o bloco e largo
					var n := maxi(1, roundi(length / 6.5))
					var seg := length / n
					for i in n:
						var nm := "Container_01" if (x + y + i) % 2 == 0 else "Container_02"
						var c := _prop(nm, Vector3(seg - 0.15, WALL_H, width - 0.12))
						c.position.x = -length * 0.5 + seg * (i + 0.5)
						holder.add_child(c)
				"r":
					var n := maxi(1, roundi(length / 10.0))
					var seg := length / n
					for i in n:
						var c := _prop("custom/train_car", Vector3(seg - 0.3, 3.0, minf(width - 0.4, 3.0)))
						c.position.x = -length * 0.5 + seg * (i + 0.5)
						holder.add_child(c)
				"v":
					var c := _prop("custom/car_wreck", Vector3(length - 0.2, 1.45, minf(width - 0.2, 1.8)))
					c.rotation.y = 0.06 * float((x * 5 + y * 3) % 3 - 1)
					holder.add_child(c)
