class_name Glyph
extends Control
## Icones vetoriais desenhados em codigo (nitidos em qualquer resolucao).

@export var kind := "cross":
	set(v):
		kind = v
		queue_redraw()
@export var color := Color.WHITE:
	set(v):
		color = v
		queue_redraw()
## 0..1: usado por "ring" (progresso circular)
var value := 0.0:
	set(v):
		value = v
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _p(x: float, y: float) -> Vector2:
	# coordenadas normalizadas 0..1 dentro de um quadrado centralizado
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) * 0.5
	return o + Vector2(x, y) * s


func _poly(pts: Array, c: Color) -> void:
	var arr := PackedVector2Array()
	for p in pts:
		arr.append(_p(p[0], p[1]))
	draw_colored_polygon(arr, c)


func _line(pts: Array, c: Color, w: float) -> void:
	var arr := PackedVector2Array()
	for p in pts:
		arr.append(_p(p[0], p[1]))
	draw_polyline(arr, c, w * minf(size.x, size.y), true)


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := color
	match kind:
		"cross":
			_poly([[0.36, 0.08], [0.64, 0.08], [0.64, 0.36], [0.92, 0.36], [0.92, 0.64], [0.64, 0.64],
				[0.64, 0.92], [0.36, 0.92], [0.36, 0.64], [0.08, 0.64], [0.08, 0.36], [0.36, 0.36]], c)
		"shield":
			_poly([[0.5, 0.05], [0.9, 0.2], [0.86, 0.55], [0.5, 0.96], [0.14, 0.55], [0.1, 0.2]], c)
			_poly([[0.5, 0.2], [0.75, 0.3], [0.72, 0.53], [0.5, 0.8]], Color(0, 0, 0, 0.25))
		"skull":
			draw_circle(_p(0.5, 0.42), s * 0.36, c)
			_poly([[0.28, 0.6], [0.72, 0.6], [0.68, 0.9], [0.32, 0.9]], c)
			draw_circle(_p(0.36, 0.45), s * 0.1, Color(0, 0, 0, 0.85))
			draw_circle(_p(0.64, 0.45), s * 0.1, Color(0, 0, 0, 0.85))
			_poly([[0.5, 0.56], [0.55, 0.66], [0.45, 0.66]], Color(0, 0, 0, 0.85))
		"c4":
			_poly([[0.08, 0.3], [0.92, 0.3], [0.92, 0.82], [0.08, 0.82]], c)
			for i in 3:
				_poly([[0.14 + i * 0.27, 0.36], [0.32 + i * 0.27, 0.36], [0.32 + i * 0.27, 0.76], [0.14 + i * 0.27, 0.76]], Color(0, 0, 0, 0.3))
			_poly([[0.3, 0.42], [0.7, 0.42], [0.7, 0.62], [0.3, 0.62]], Color(0.08, 0.08, 0.08))
			draw_circle(_p(0.62, 0.52), s * 0.05, RED_LED)
			_line([[0.2, 0.3], [0.3, 0.12], [0.5, 0.18]], c, 0.06)
		"pause":
			_poly([[0.22, 0.15], [0.42, 0.15], [0.42, 0.85], [0.22, 0.85]], c)
			_poly([[0.58, 0.15], [0.78, 0.15], [0.78, 0.85], [0.58, 0.85]], c)
		"list":
			for i in 3:
				var y := 0.2 + i * 0.27
				_poly([[0.12, y], [0.24, y], [0.24, y + 0.14], [0.12, y + 0.14]], c)
				_poly([[0.32, y], [0.9, y], [0.9, y + 0.14], [0.32, y + 0.14]], c)
		"reload":
			var pts := PackedVector2Array()
			for i in 25:
				var a := lerpf(-0.2, 4.6, i / 24.0)
				pts.append(_p(0.5 + cos(a) * 0.34, 0.5 + sin(a) * 0.34))
			draw_polyline(pts, c, s * 0.12, true)
			var tip := 4.6
			var e := _p(0.5 + cos(tip) * 0.34, 0.5 + sin(tip) * 0.34)
			var t := Vector2(-sin(tip), cos(tip))
			var n := Vector2(cos(tip), sin(tip))
			draw_colored_polygon(PackedVector2Array([e + n * s * 0.16, e - n * s * 0.16, e + t * s * 0.2]), c)
		"cart":
			_line([[0.06, 0.18], [0.2, 0.18], [0.3, 0.66], [0.82, 0.66], [0.9, 0.3], [0.24, 0.3]], c, 0.09)
			draw_circle(_p(0.36, 0.82), s * 0.08, c)
			draw_circle(_p(0.76, 0.82), s * 0.08, c)
		"clock":
			draw_arc(_p(0.5, 0.5), s * 0.38, 0, TAU, 32, c, s * 0.1, true)
			_line([[0.5, 0.28], [0.5, 0.52], [0.66, 0.62]], c, 0.09)
		"target":
			draw_arc(_p(0.5, 0.5), s * 0.32, 0, TAU, 32, c, s * 0.09, true)
			draw_circle(_p(0.5, 0.5), s * 0.09, c)
			for d in [[0.5, 0.02, 0.5, 0.2], [0.5, 0.8, 0.5, 0.98], [0.02, 0.5, 0.2, 0.5], [0.8, 0.5, 0.98, 0.5]]:
				_line([[d[0], d[1]], [d[2], d[3]]], c, 0.09)
		"person":
			draw_circle(_p(0.5, 0.28), s * 0.17, c)
			_poly([[0.18, 0.95], [0.24, 0.58], [0.5, 0.5], [0.76, 0.58], [0.82, 0.95]], c)
		"bot":
			_poly([[0.2, 0.3], [0.8, 0.3], [0.8, 0.82], [0.2, 0.82]], c)
			draw_circle(_p(0.38, 0.52), s * 0.07, Color(0, 0, 0, 0.8))
			draw_circle(_p(0.62, 0.52), s * 0.07, Color(0, 0, 0, 0.8))
			_line([[0.5, 0.3], [0.5, 0.12]], c, 0.07)
			draw_circle(_p(0.5, 0.1), s * 0.06, c)
		"close":
			_line([[0.2, 0.2], [0.8, 0.8]], c, 0.13)
			_line([[0.8, 0.2], [0.2, 0.8]], c, 0.13)
		"wifi":
			for i in 3:
				var r := 0.18 + i * 0.16
				draw_arc(_p(0.5, 0.8), s * r, -PI * 0.78, -PI * 0.22, 20, c, s * 0.08, true)
			draw_circle(_p(0.5, 0.8), s * 0.07, c)
		"gear":
			for i in 8:
				var a := i * TAU / 8.0
				var d := Vector2(cos(a), sin(a))
				var p := _p(0.5, 0.5)
				draw_line(p + d * s * 0.2, p + d * s * 0.44, c, s * 0.14)
			draw_circle(_p(0.5, 0.5), s * 0.3, c)
			draw_circle(_p(0.5, 0.5), s * 0.12, Color(0, 0, 0, 0.75))
		"play":
			_poly([[0.25, 0.12], [0.88, 0.5], [0.25, 0.88]], c)
		"chevron":
			_line([[0.32, 0.15], [0.68, 0.5], [0.32, 0.85]], c, 0.14)
		"back":
			_line([[0.66, 0.15], [0.3, 0.5], [0.66, 0.85]], c, 0.14)
		"bolt":
			_poly([[0.58, 0.04], [0.2, 0.56], [0.46, 0.56], [0.38, 0.96], [0.8, 0.4], [0.54, 0.4]], c)
		"ring":
			draw_arc(_p(0.5, 0.5), s * 0.42, 0, TAU, 48, Color(c.r, c.g, c.b, 0.2), s * 0.1, true)
			if value > 0.001:
				draw_arc(_p(0.5, 0.5), s * 0.42, -PI * 0.5, -PI * 0.5 + TAU * clampf(value, 0.0, 1.0), 48, c, s * 0.1, true)
		"stripes":
			# faixas "///" do logo
			var n := 4
			for i in n:
				var x0 := i * 0.25
				var a := Color(c.r, c.g, c.b, c.a * (1.0 - i * 0.2))
				var arr := PackedVector2Array([Vector2(size.x * (x0 + 0.08), 0), Vector2(size.x * (x0 + 0.2), 0),
					Vector2(size.x * (x0 + 0.12), size.y), Vector2(size.x * x0, size.y)])
				draw_colored_polygon(arr, a)

const RED_LED := Color(1.0, 0.15, 0.15)
