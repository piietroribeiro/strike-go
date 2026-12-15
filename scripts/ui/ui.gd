class_name Ui
## Kit visual do Strike Go: paleta, fontes, caixas inclinadas (como o logo) e botoes.

const INK := Color(0.035, 0.045, 0.06)
const PANEL := Color(0.055, 0.07, 0.095, 0.86)
const PANEL_SOLID := Color(0.07, 0.085, 0.11, 0.97)
const PANEL_HI := Color(0.11, 0.135, 0.17, 0.95)
const LINE := Color(1, 1, 1, 0.1)
const TEXT := Color(0.96, 0.97, 1.0)
const MUTED := Color(0.62, 0.67, 0.75)
const DIM := Color(1, 1, 1, 0.32)
const LIME := Color(0.5, 1.0, 0.16)
const RED := Color(1.0, 0.2, 0.24)
const AMBER := Color(1.0, 0.76, 0.18)
const MONEY := Color(0.55, 1.0, 0.35)
const SKEW := 0.2

static var _display: FontVariation
static var _body: FontVariation
static var _theme: Theme


static func _base_font() -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Bahnschrift", "Roboto Condensed", "Roboto", "Arial", "Noto Sans", "sans-serif"])
	f.font_weight = 700
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f


## Fonte de titulos e numeros: pesada e inclinada, como o logo.
static func display() -> FontVariation:
	if _display == null:
		_display = FontVariation.new()
		_display.base_font = _base_font()
		_display.variation_embolden = 0.9
		_display.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.18, 1), Vector2.ZERO)
		_display.spacing_glyph = 1
	return _display


static func body() -> FontVariation:
	if _body == null:
		_body = FontVariation.new()
		_body.base_font = _base_font()
		_body.variation_embolden = 0.2
	return _body


## Caixa em paralelogramo (skew) com borda e "aba" colorida opcional embaixo.
static func slant(bg: Color, border := Color(0, 0, 0, 0), skew := SKEW, bw := 0, margin := 14.0, accent := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.skew = Vector2(skew, 0)
	s.border_color = border
	s.set_border_width_all(bw)
	if accent.a > 0.0:
		s.border_color = accent
		s.border_width_bottom = 4
	s.set_corner_radius_all(3)
	s.content_margin_left = margin + 6.0
	s.content_margin_right = margin + 6.0
	s.content_margin_top = margin * 0.55
	s.content_margin_bottom = margin * 0.55
	s.anti_aliasing = true
	return s


static func flat(bg: Color, border := Color(0, 0, 0, 0), bw := 0, radius := 6, margin := 14.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.6
	s.content_margin_bottom = margin * 0.6
	s.anti_aliasing = true
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = body()
	t.default_font_size = 22
	_style_button(t, "Button", "secondary")
	t.set_constant("outline_size", "Label", 0)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_stylebox("panel", "PanelContainer", slant(PANEL_SOLID, LINE, 0.0, 1, 22.0))
	t.set_stylebox("panel", "Panel", flat(PANEL_SOLID))
	t.set_stylebox("normal", "LineEdit", slant(Color(0.02, 0.025, 0.035, 0.9), Color(1, 1, 1, 0.16), SKEW, 2, 12.0))
	t.set_stylebox("focus", "LineEdit", slant(Color(0.02, 0.025, 0.035, 0.95), LIME, SKEW, 2, 12.0))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", DIM)
	t.set_color("caret_color", "LineEdit", LIME)
	t.set_stylebox("background", "ProgressBar", flat(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), 0, 2, 0))
	t.set_stylebox("fill", "ProgressBar", flat(LIME, Color(0, 0, 0, 0), 0, 2, 0))
	_theme = t
	return t


static func _style_button(t: Theme, type: String, kind: String) -> void:
	var st := button_styles(kind)
	for k in st:
		if k.begins_with("font"):
			t.set_color(k, type, st[k])
		else:
			t.set_stylebox(k, type, st[k])


static func button_styles(kind: String) -> Dictionary:
	var d := {}
	match kind:
		"primary":
			d["normal"] = slant(LIME, Color(0, 0, 0, 0), SKEW, 0, 14.0, LIME.darkened(0.45))
			d["hover"] = slant(LIME.lightened(0.18), Color(0, 0, 0, 0), SKEW, 0, 14.0, LIME.darkened(0.3))
			d["pressed"] = slant(LIME.darkened(0.2), Color(0, 0, 0, 0), SKEW, 0, 14.0, LIME.darkened(0.6))
			d["disabled"] = slant(Color(0.25, 0.3, 0.22, 0.6))
			d["font_color"] = INK
			d["font_hover_color"] = INK
			d["font_pressed_color"] = INK
			d["font_focus_color"] = INK
			d["font_disabled_color"] = Color(0, 0, 0, 0.45)
		"danger":
			d["normal"] = slant(RED, Color(0, 0, 0, 0), SKEW, 0, 14.0, RED.darkened(0.45))
			d["hover"] = slant(RED.lightened(0.15))
			d["pressed"] = slant(RED.darkened(0.25))
			d["disabled"] = slant(Color(0.3, 0.15, 0.15, 0.6))
			d["font_color"] = Color.WHITE
			d["font_hover_color"] = Color.WHITE
			d["font_pressed_color"] = Color.WHITE
			d["font_focus_color"] = Color.WHITE
			d["font_disabled_color"] = DIM
		"ghost":
			d["normal"] = slant(Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.22), SKEW, 2)
			d["hover"] = slant(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.5), SKEW, 2)
			d["pressed"] = slant(Color(1, 1, 1, 0.14), LIME, SKEW, 2)
			d["disabled"] = slant(Color(0, 0, 0, 0), Color(1, 1, 1, 0.08), SKEW, 2)
			d["font_color"] = TEXT
			d["font_hover_color"] = Color.WHITE
			d["font_pressed_color"] = LIME
			d["font_focus_color"] = TEXT
			d["font_disabled_color"] = DIM
		_:
			d["normal"] = slant(PANEL, Color(1, 1, 1, 0.12), SKEW, 1)
			d["hover"] = slant(PANEL_HI, Color(LIME.r, LIME.g, LIME.b, 0.7), SKEW, 2)
			d["pressed"] = slant(Color(LIME.r, LIME.g, LIME.b, 0.25), LIME, SKEW, 2)
			d["disabled"] = slant(Color(0.04, 0.05, 0.065, 0.6), Color(1, 1, 1, 0.04), SKEW, 1)
			d["font_color"] = TEXT
			d["font_hover_color"] = Color.WHITE
			d["font_pressed_color"] = Color.WHITE
			d["font_focus_color"] = TEXT
			d["font_disabled_color"] = DIM
	d["focus"] = StyleBoxEmpty.new()
	return d


static func set_kind(b: Button, kind: String) -> void:
	var st := button_styles(kind)
	for k in st:
		if k.begins_with("font"):
			b.add_theme_color_override(k, st[k])
		else:
			b.add_theme_stylebox_override(k, st[k])


static func btn(text: String, kind := "secondary", size := 24, min_size := Vector2(220, 64), use_display := true) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	if use_display:
		b.add_theme_font_override("font", display())
	if kind != "secondary":
		set_kind(b, kind)
	b.pressed.connect(func(): Sfx.ui("ui_click", -4.0))
	b.button_down.connect(func():
		b.pivot_offset = b.size * 0.5
		b.scale = Vector2(0.96, 0.96))
	b.button_up.connect(func(): b.scale = Vector2.ONE)
	return b


static func lbl(text: String, size := 22, color := TEXT, use_display := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if use_display:
		l.add_theme_font_override("font", display())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Painel decorativo (nao bloqueia toques) atras de um Control.
static func backdrop(c: Control, sb: StyleBox) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(p)
	c.move_child(p, 0)
	return p


static func glyph(kind: String, size := 28.0, color := TEXT) -> Glyph:
	var g := Glyph.new()
	g.kind = kind
	g.color = color
	g.custom_minimum_size = Vector2(size, size)
	return g


## Icone centralizado dentro de um controle (ex.: botao so com icone).
static func icon_in(parent: Control, kind: String, px: float, color := TEXT) -> Glyph:
	var g := glyph(kind, px, color)
	g.custom_minimum_size = Vector2.ZERO
	parent.add_child(g)
	g.anchor_left = 0.5
	g.anchor_right = 0.5
	g.anchor_top = 0.5
	g.anchor_bottom = 0.5
	g.offset_left = -px * 0.5
	g.offset_right = px * 0.5
	g.offset_top = -px * 0.5
	g.offset_bottom = px * 0.5
	return g


static func money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return "$" + s + out


static func hbox(sep := 10, align := BoxContainer.ALIGNMENT_BEGIN) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.alignment = align
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func vbox(sep := 10, align := BoxContainer.ALIGNMENT_BEGIN) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.alignment = align
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v
