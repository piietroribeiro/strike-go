class_name Minimap
extends Control
## Minimapa (radar) no canto da tela: o mapa inteiro, norte para cima (igual a camera).
## Mostra voce (seta na direcao da mira), seu time, os inimigos que o seu time esta vendo agora
## (mesma regra de visao do jogo, nada de informacao a mais), a bomba plantada e, para os TR, a bomba no chao.

const PX := 4  # pixels por tile na textura de fundo
const PAD := 6.0

var m  # Match
var tex: ImageTexture
var _scale := 1.0
var _origin := Vector2.ZERO
var _t := 0.0
var _font: Font


func setup(match_node) -> void:
	m = match_node
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = Ui.display()
	_build_texture()


func _build_texture() -> void:
	var map: MapData = m.map
	var img := Image.create(map.w * PX, map.h * PX, false, Image.FORMAT_RGBA8)
	var floor_c := Color(0.16, 0.18, 0.22, 0.88)
	var wall_c := Color(0.5, 0.54, 0.62, 0.95)
	var cover_c := Color(0.36, 0.38, 0.44, 0.92)
	var site_c := {"A": Color(0.85, 0.55, 0.2, 0.9), "B": Color(0.25, 0.55, 0.95, 0.9)}
	var spawn_c := [Color(0.6, 0.32, 0.18, 0.85), Color(0.2, 0.3, 0.6, 0.85)]
	for y in map.h:
		for x in map.w:
			var ch := map.char_at(x, y)
			var c := floor_c
			var outside := false
			if ch == "#":
				# so mostra a "casca" das paredes; o miolo dos blocos fica transparente
				outside = true
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						var n := map.char_at(x + ox, y + oy)
						if n != "#" and n != "/":
							outside = false
				c = Color(0, 0, 0, 0) if outside else wall_c
			elif ch == "A" or ch == "B":
				c = site_c[ch]
			elif ch == "T":
				c = spawn_c[0]
			elif ch == "D":
				c = spawn_c[1]
			elif "ckrv".contains(ch):
				c = cover_c
			img.fill_rect(Rect2i(x * PX, y * PX, PX, PX), c)
			if ch == "/":
				# meia parede: pinta o triangulo do lado solido
				var corner := MapBuilder.diag_corner(map, x, y)
				for py in PX:
					for px in PX:
						var u := (px + 0.5) / PX
						var v := (py + 0.5) / PX
						var solid := false
						match corner:
							0: solid = u + v < 1.0
							1: solid = u > v
							2: solid = u + v > 1.0
							3: solid = u < v
						if solid:
							img.set_pixel(x * PX + px, y * PX + py, wall_c)
	tex = ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _tile_to_screen(p: Vector3) -> Vector2:
	return _origin + Vector2(p.x, p.z) / MapData.TILE * PX * _scale


func _draw() -> void:
	if m == null or tex == null:
		return
	var map: MapData = m.map
	var avail := size - Vector2(PAD, PAD) * 2.0
	_scale = minf(avail.x / (map.w * PX), avail.y / (map.h * PX))
	var dim := Vector2(map.w * PX, map.h * PX) * _scale
	_origin = (size - dim) * 0.5
	# fundo e moldura
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.025, 0.035, 0.55))
	draw_texture_rect(tex, Rect2(_origin, dim), false)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.18), false, 1.5)
	# letras dos sites
	for s in ["A", "B"]:
		var c: Vector3 = map.site_center[s]
		var sp := _tile_to_screen(c)
		draw_string(_font, sp + Vector2(-6, 7), s, HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(1, 1, 1, 0.9))

	var me = m._view_char()
	var my_team: int = m.local_team
	# bomba
	var bm: int = m.bomb_mode
	if bm == Defs.BombMode.PLANTED or (bm == Defs.BombMode.DROPPED and my_team == Game.TEAM_ATK):
		var blink := 0.5 + 0.5 * sin(_t * (9.0 if bm == Defs.BombMode.PLANTED else 4.0))
		var bp := _tile_to_screen(m.bomb_pos)
		draw_circle(bp, 5.5, Color(1.0, 0.2, 0.15, 0.35 + blink * 0.6))
		draw_circle(bp, 2.5, Color(1, 0.9, 0.3))
	# jogadores
	for c: Character in m.chars:
		if not c.alive:
			if c.team == my_team:
				var dp := _tile_to_screen(c.position)
				draw_line(dp + Vector2(-3, -3), dp + Vector2(3, 3), Color(1, 1, 1, 0.35), 1.5)
				draw_line(dp + Vector2(-3, 3), dp + Vector2(3, -3), Color(1, 1, 1, 0.35), 1.5)
			continue
		if c == me:
			continue
		var p := _tile_to_screen(c.position)
		if c.team == my_team:
			draw_circle(p, 5.0, Color(0, 0, 0, 0.6))
			draw_circle(p, 3.8, Game.TEAM_COLORS[c.team])
			if c.has_bomb and my_team == Game.TEAM_ATK:
				draw_circle(p, 1.4, Color(1, 0.9, 0.3))
		elif c.visible:
			draw_circle(p, 5.5, Color(0, 0, 0, 0.6))
			draw_circle(p, 4.3, Color(1.0, 0.22, 0.2))
	# voce: seta na direcao da mira
	if me and me.alive:
		var p := _tile_to_screen(me.position)
		var d: Vector2 = me.aim_dir.normalized()
		if d == Vector2.ZERO:
			d = Vector2(0, -1)
		var side := Vector2(-d.y, d.x)
		var pulse := 1.0 + 0.25 * sin(_t * 5.0)
		draw_circle(p, 9.0 * pulse, Color(Ui.LIME.r, Ui.LIME.g, Ui.LIME.b, 0.22))
		var pts := PackedVector2Array([p + d * 10.0, p - d * 5.5 + side * 6.5, p - d * 2.0, p - d * 5.5 - side * 6.5])
		draw_colored_polygon(pts, Color(0, 0, 0, 0.75))
		var inner := PackedVector2Array([p + d * 8.0, p - d * 4.0 + side * 4.8, p - d * 1.2, p - d * 4.0 - side * 4.8])
		draw_colored_polygon(inner, Ui.LIME)
