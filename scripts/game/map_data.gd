class_name MapData
extends RefCounted
## Mapa: grid ASCII + navegacao A* + pontos taticos para os bots, lido de assets/maps/<id>.json.
## Legenda: # parede | / parede em diagonal (meio tile; o lado solido sai dos vizinhos) | c caixa
##          k conteiner (alto) | r vagao (alto) | v carro (baixo)
##          A/B bombsite | T spawn atacante | D spawn defensor | . chao
## Todos os mapas seguem a mesma orientacao: policia em cima, terroristas embaixo, A a esquerda, B a direita.
## Coordenadas dos pontos sao de tile (aceitam .5). Ferramenta: tools/maps/check_maps.py (valida e gera previa).

const TILE := 2.0
const NAV_RES := 2  # celulas de navegacao por tile
const IDS := ["porto", "vila", "medina", "deposito", "metro"]
const TALL := "#kr/"  # bloqueiam visao e tiro em toda a altura
const SOLID := "#ckrv/"

static var _info_cache := {}

var id := "porto"
var MAP_NAME := ""
var theme := {}
## Pontos taticos (ver assets/maps/porto.json para a descricao de cada um)
var SITE_ENTRANCES := {}
var STAGING := {}
var CONTROL := []
var AGGRO := {}
var FALLBACK := {}
var OFF_ANGLES := {}
var HOLDS := {}
var LAMPS := []
var MID_CT := Vector2.ZERO

var rows: PackedStringArray
var w := 0
var h := 0
var spawns: Array = [[], []]
var sites := {"A": [], "B": []}
var site_center := {}
var astar: AStarGrid2D


func _init(map_id := "porto") -> void:
	var d := MapData.info(map_id)
	if d.is_empty():
		map_id = "porto"
		d = MapData.info(map_id)
	id = map_id
	MAP_NAME = str(d.get("name", map_id)).to_upper()
	theme = d.get("theme", {})
	SITE_ENTRANCES = _vec(d["site_entrances"])
	STAGING = _vec(d["staging"])
	CONTROL = _vec(d["control"])
	AGGRO = _vec(d["aggro"])
	FALLBACK = _vec(d["fallback"])
	OFF_ANGLES = _vec(d["off_angles"])
	HOLDS = _vec(d["holds"])
	MID_CT = _vec(d["mid_ct"])
	LAMPS = []
	for l in d.get("lamps", []):
		var c: Array = l[1]
		LAMPS.append([_vec(l[0]), Color(float(c[0]), float(c[1]), float(c[2]))])
	rows = PackedStringArray(d["layout"])
	h = rows.size()
	w = rows[0].length()
	for y in h:
		for x in w:
			var ch := rows[y][x]
			if ch == "T":
				spawns[0].append(Vector2i(x, y))
			elif ch == "D":
				spawns[1].append(Vector2i(x, y))
			elif ch == "A" or ch == "B":
				sites[ch].append(Vector2i(x, y))
	for s in sites:
		var sum := Vector3.ZERO
		for t in sites[s]:
			sum += tile_center(t)
		site_center[s] = sum / float(sites[s].size())
	_build_astar()


func size_world() -> Vector2:
	return Vector2(w * TILE, h * TILE)


func char_at(x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= w or y >= h:
		return "#"
	return rows[y][x]


func is_wall(x: int, y: int) -> bool:
	return char_at(x, y) == "#"


func is_crate(x: int, y: int) -> bool:
	return char_at(x, y) == "c"


func is_solid(x: int, y: int) -> bool:
	return SOLID.contains(char_at(x, y))


func tile_center(t: Vector2i) -> Vector3:
	return Vector3((t.x + 0.5) * TILE, 0.0, (t.y + 0.5) * TILE)


## Converte coordenada de tile (com .5) em posicao no mundo.
func tpos(v: Vector2) -> Vector3:
	return Vector3((v.x + 0.5) * TILE, 0.0, (v.y + 0.5) * TILE)


func world_to_tile(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.z / TILE))


func site_at(p: Vector3) -> String:
	var t := world_to_tile(p)
	var c := char_at(t.x, t.y)
	if c == "A" or c == "B":
		return c
	return ""


func random_site_tile(s: String) -> Vector3:
	var list: Array = sites[s]
	var t: Vector2i = list[randi() % list.size()]
	return tile_center(t)


# ------------------------------------------------------------------ navegacao
func _build_astar() -> void:
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, w * NAV_RES, h * NAV_RES)
	astar.cell_size = Vector2(TILE / NAV_RES, TILE / NAV_RES)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for y in h:
		for x in w:
			if is_solid(x, y):
				for sy in NAV_RES:
					for sx in NAV_RES:
						astar.set_point_solid(Vector2i(x * NAV_RES + sx, y * NAV_RES + sy), true)
	# celulas coladas em paredes custam mais: bots andam pelo meio dos corredores
	for cy in h * NAV_RES:
		for cx in w * NAV_RES:
			var c := Vector2i(cx, cy)
			if astar.is_point_solid(c):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + d
				if not astar.is_in_boundsv(n) or astar.is_point_solid(n):
					astar.set_point_weight_scale(c, 3.0)
					break


func world_to_cell(p: Vector3) -> Vector2i:
	var cs := TILE / NAV_RES
	return Vector2i(clampi(floori(p.x / cs), 0, w * NAV_RES - 1), clampi(floori(p.z / cs), 0, h * NAV_RES - 1))


func cell_to_world(c: Vector2i) -> Vector3:
	var cs := TILE / NAV_RES
	return Vector3((c.x + 0.5) * cs, 0.0, (c.y + 0.5) * cs)


func _nearest_open(c: Vector2i) -> Vector2i:
	if not astar.is_point_solid(c):
		return c
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if astar.is_in_boundsv(n) and not astar.is_point_solid(n):
					return n
	return c


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := _nearest_open(world_to_cell(from))
	var b := _nearest_open(world_to_cell(to))
	var out := PackedVector3Array()
	var ids := astar.get_id_path(a, b)
	# mantem so os pontos onde a direcao muda
	for i in range(1, ids.size()):
		var c: Vector2i = ids[i]
		if i < ids.size() - 1:
			var prev: Vector2i = ids[i - 1]
			var nxt: Vector2i = ids[i + 1]
			if c - prev == nxt - c:
				continue
		out.append(cell_to_world(c))
	if not out.is_empty() and is_walkable_world(to):
		out[out.size() - 1] = Vector3(to.x, 0.0, to.z)
	return out


func is_walkable_world(p: Vector3) -> bool:
	var t := world_to_tile(p)
	return not is_solid(t.x, t.y)


## Le o mapa (com cache): nome, tamanho, descricao, layout e pontos. {} se nao existir.
static func info(map_id: String) -> Dictionary:
	if _info_cache.has(map_id):
		return _info_cache[map_id]
	var path := "res://assets/maps/%s.json" % map_id
	var d := {}
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			d = parsed
	_info_cache[map_id] = d
	return d


static func map_name(map_id: String) -> String:
	return str(MapData.info(map_id).get("name", map_id)).to_upper()


## [x, y] -> Vector2 (recursivo em listas e dicionarios).
static func _vec(v: Variant) -> Variant:
	if v is Array:
		var a: Array = v
		if a.size() == 2 and (a[0] is float or a[0] is int) and (a[1] is float or a[1] is int):
			return Vector2(float(a[0]), float(a[1]))
		var out := []
		for e in a:
			out.append(_vec(e))
		return out
	if v is Dictionary:
		var o := {}
		for k in v:
			o[k] = _vec(v[k])
		return o
	return v


## Cor do tema do mapa (lista [r, g, b] no json) ou o padrao.
func theme_color(key: String, def: Color) -> Color:
	var v = theme.get(key)
	if v is Array and v.size() >= 3:
		return Color(float(v[0]), float(v[1]), float(v[2]))
	return def


func theme_f(key: String, def: float) -> float:
	return float(theme.get(key, def))


func theme_s(key: String, def: String) -> String:
	return str(theme.get(key, def))


func is_tall(x: int, y: int) -> bool:
	return TALL.contains(char_at(x, y))
