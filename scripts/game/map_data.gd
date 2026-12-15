class_name MapData
extends RefCounted
## Mapa "Porto Neon": grid ASCII + navegacao A* + pontos taticos para os bots.
## Legenda: # parede | c caixa | A/B bombsite | T spawn atacante | D spawn defensor | . chao

const TILE := 2.0
const NAV_RES := 2  # celulas de navegacao por tile
const MAP_NAME := "PORTO NEON"

const LAYOUT := [
	"####################################",
	"#...........#..........#...........#",
	"#.AAAAAA.c..#..DDDDDD..#..c.BBBBBB.#",
	"#.AAcAAA....#..DDDDDD..#....BBBcBB.#",
	"#.AAAAAA..c.#..........#.c..BBBBBB.#",
	"#.AAAAcA.......c....c.......BcBBBB.#",
	"#.AAAAAA...................BBBBBB..#",
	"#...........##........##...........#",
	"#..cc.......#..........#.......cc..#",
	"#...........#..........#...........#",
	"#...####..######....######..####...#",
	"#...#.........#......#.........#...#",
	"#...#..##.....#......#.....##..#...#",
	"#...#..##..c..#..cc..#..c..##..#...#",
	"#...#....c................c....#...#",
	"#...#..........................#...#",
	"#...#.##....###......###....##.#...#",
	"#...#.##......#..##..#......##.#...#",
	"#...#.........#......#.........#...#",
	"#...####..######....######..####...#",
	"#..................................#",
	"#...c......##..........##......c...#",
	"#..........##..........##..........#",
	"#..............TTTTTT..............#",
	"#.....c........TTTTTT........c.....#",
	"#..............TTTTTT..............#",
	"#..................................#",
	"####################################",
]

## Rotas dos atacantes (coordenadas de tile, aceitam .5) ate cada bombsite.
const ROUTES := {
	"A": [
		[Vector2(2, 20), Vector2(2, 10), Vector2(3, 6)],
		[Vector2(8.5, 20), Vector2(8.5, 15), Vector2(8.5, 10), Vector2(6, 7)],
		[Vector2(17.5, 20), Vector2(17.5, 15), Vector2(12, 14.5), Vector2(8.5, 10), Vector2(5, 6)],
	],
	"B": [
		[Vector2(33, 20), Vector2(33, 10), Vector2(32, 6)],
		[Vector2(26.5, 20), Vector2(26.5, 15), Vector2(26.5, 10), Vector2(29, 7)],
		[Vector2(17.5, 20), Vector2(17.5, 15), Vector2(23, 14.5), Vector2(26.5, 10), Vector2(30, 6)],
	],
}

## Posicoes de defesa: [posicao, ponto para onde olhar]
const HOLDS := {
	"A": [[Vector2(3, 4), Vector2(2, 10)], [Vector2(9, 6), Vector2(8.5, 10)], [Vector2(6, 1), Vector2(5, 8)],
		[Vector2(10, 8), Vector2(8.5, 12)]],
	"B": [[Vector2(32, 4), Vector2(33, 10)], [Vector2(26, 6), Vector2(26.5, 10)], [Vector2(29, 1), Vector2(30, 8)],
		[Vector2(25, 8), Vector2(26.5, 12)]],
	"MID": [[Vector2(17, 7), Vector2(17.5, 13)], [Vector2(15, 3), Vector2(17.5, 10)], [Vector2(20, 3), Vector2(17.5, 10)]],
}

## Por onde os defensores chegam em cada site (para os atacantes vigiarem).
const SITE_ENTRANCES := {
	"A": [Vector2(12, 5.5), Vector2(8.5, 10), Vector2(2, 10)],
	"B": [Vector2(23, 5.5), Vector2(26.5, 10), Vector2(33, 10)],
}

## Pontos de reuniao dos atacantes antes de entrar num site, por acesso:
## "lane" = corredor lateral, "mid" = meio do lado do site, "ct" = pelo meio ate o spawn da policia.
## Cada um: {"at": ponto de espera, "look": para onde vigiar, "entry": caminho ate o site}
const STAGING := {
	"A": {
		"lane": {"at": Vector2(2, 13), "look": Vector2(2, 9), "entry": [Vector2(2, 10), Vector2(3, 6)]},
		"mid": {"at": Vector2(10, 12), "look": Vector2(8.5, 9), "entry": [Vector2(8.5, 10), Vector2(6, 7)]},
		"ct": {"at": Vector2(17.5, 12), "look": Vector2(17.5, 8), "entry": [Vector2(17.5, 9), Vector2(13, 5.5), Vector2(8, 5)]},
	},
	"B": {
		"lane": {"at": Vector2(33, 13), "look": Vector2(33, 9), "entry": [Vector2(33, 10), Vector2(32, 6)]},
		"mid": {"at": Vector2(25, 12), "look": Vector2(26.5, 9), "entry": [Vector2(26.5, 10), Vector2(29, 7)]},
		"ct": {"at": Vector2(17.5, 12), "look": Vector2(17.5, 8), "entry": [Vector2(17.5, 9), Vector2(22, 5.5), Vector2(27, 5)]},
	},
}

## Posicoes de controle do mapa para o "padrao" (default) dos atacantes: [posicao, para onde olhar]
const CONTROL := [
	[Vector2(2, 15), Vector2(2, 10)], [Vector2(10, 15), Vector2(8.5, 10)], [Vector2(17.5, 14), Vector2(17.5, 10)],
	[Vector2(25, 15), Vector2(26.5, 10)], [Vector2(33, 15), Vector2(33, 10)],
]

## Push agressivo da policia para pegar informacao: [posicao, para onde olhar]
const AGGRO := {
	"A": [[Vector2(2, 12), Vector2(2, 18)], [Vector2(9, 12), Vector2(9, 18)]],
	"B": [[Vector2(33, 12), Vector2(33, 18)], [Vector2(26, 12), Vector2(26, 18)]],
	"MID": [[Vector2(17.5, 12), Vector2(17.5, 18)]],
}

## Onde a policia recua e se reagrupa para retomar o site: [posicao, para onde olhar]
const FALLBACK := {
	"A": [Vector2(14, 4), Vector2(7, 5)],
	"B": [Vector2(21, 4), Vector2(28, 5)],
}

## Angulos alternativos (off-angles) dentro dos sites: [posicao, para onde olhar]
const OFF_ANGLES := {
	"A": [[Vector2(1, 1), Vector2(3, 9)], [Vector2(10, 3), Vector2(8.5, 10)], [Vector2(11, 1), Vector2(5, 9)]],
	"B": [[Vector2(34, 1), Vector2(32, 9)], [Vector2(25, 3), Vector2(26.5, 10)], [Vector2(24, 1), Vector2(30, 9)]],
}

## Luzes decorativas: [tile, cor]
const LAMPS := [
	[Vector2(4.5, 4.5), Color(1.0, 0.8, 0.35)], [Vector2(30.5, 4.5), Color(0.35, 0.9, 1.0)],
	[Vector2(17.5, 2.5), Color(0.4, 0.6, 1.0)], [Vector2(17.5, 24), Color(1.0, 0.55, 0.25)],
	[Vector2(17.5, 15), Color(1.0, 0.25, 0.3)], [Vector2(2, 15), Color(0.6, 1.0, 0.5)],
	[Vector2(33, 15), Color(0.9, 0.4, 1.0)], [Vector2(9, 21), Color(1.0, 0.75, 0.3)],
	[Vector2(26, 21), Color(1.0, 0.75, 0.3)],
]

var rows: PackedStringArray
var w := 0
var h := 0
var spawns: Array = [[], []]
var sites := {"A": [], "B": []}
var site_center := {}
var astar: AStarGrid2D


func _init() -> void:
	rows = PackedStringArray(LAYOUT)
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
	var c := char_at(x, y)
	return c == "#" or c == "c"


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
