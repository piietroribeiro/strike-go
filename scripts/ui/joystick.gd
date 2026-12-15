class_name TouchStick
extends Control
## Joystick virtual multitouch.
## - side = -1: joystick fixo, desenhado na tela.
## - side = 0/1: joystick invisivel e flutuante na metade esquerda/direita da tela:
##   o ponto onde o dedo encosta vira o centro, e arrastar define a direcao.
## Toques sobre controles em "blockers" (botoes, paineis) sao ignorados.
## No PC tambem aceita arrastar com o mouse.

signal released

var radius := 90.0
var knob_radius := 46.0
var zone_scale := 1.75
var tint := Color(1, 1, 1)
var icon := ""
var side := -1
var show_visual := true
var blockers: Array[Control] = []
var output := Vector2.ZERO
var active := false

var _touch := -1  # -1 nenhum, -2 mouse
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func center() -> Vector2:
	if side >= 0:
		return _origin
	return get_global_rect().get_center()


func _blocked(p: Vector2) -> bool:
	for b in blockers:
		if is_instance_valid(b) and b.is_visible_in_tree() and b.get_global_rect().has_point(p):
			return true
	return false


func _in_zone(p: Vector2) -> bool:
	if _blocked(p):
		return false
	if side >= 0:
		var half := get_viewport_rect().size.x * 0.5
		return p.x < half if side == 0 else p.x >= half
	return p.distance_to(center()) <= radius * zone_scale


func _begin(id: int, p: Vector2) -> void:
	_touch = id
	if side >= 0:
		_origin = p
	_move_to(p)
	get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		if active:
			_release()
		return
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if _touch == -1 and _in_zone(e.position):
				_begin(e.index, e.position)
		elif e.index == _touch:
			_release()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch:
			_move_to(d.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed and _touch == -1 and _in_zone(mb.position):
			_begin(-2, mb.position)
		elif not mb.pressed and _touch == -2:
			_release()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _touch == -2 and mm.device != InputEvent.DEVICE_ID_EMULATION:
			_move_to(mm.position)


func _move_to(p: Vector2) -> void:
	var v := p - center()
	if v.length() > radius:
		if side >= 0:
			# o centro acompanha o dedo: nao precisa voltar para "recentrar"
			_origin += v.normalized() * (v.length() - radius)
		v = v.normalized() * radius
	_knob = v
	output = v / radius
	active = true
	queue_redraw()


func _release() -> void:
	_touch = -1
	_knob = Vector2.ZERO
	output = Vector2.ZERO
	active = false
	released.emit()
	queue_redraw()


func _draw() -> void:
	if not show_visual or side >= 0:
		return
	var c := size * 0.5
	draw_circle(c, radius, Color(0, 0, 0, 0.28))
	draw_arc(c, radius, 0, TAU, 64, Color(1, 1, 1, 0.28), 3.0, true)
	var kc := c + _knob
	var alpha := 0.6 if active else 0.38
	draw_circle(kc, knob_radius, Color(tint.r, tint.g, tint.b, alpha))
	draw_arc(kc, knob_radius, 0, TAU, 48, Color(1, 1, 1, 0.7), 2.5, true)
	if icon != "":
		var f := get_theme_default_font()
		var fs := 22
		var ts := f.get_string_size(icon, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(f, kc + Vector2(-ts.x * 0.5, fs * 0.35), icon, HORIZONTAL_ALIGNMENT_CENTER, -1, fs, Color(0, 0, 0, 0.7))
