extends Control
## Tela de carregamento inicial: arte de fundo, logo animado e barra de progresso.
## Carrega o menu, a partida e os modelos em segundo plano (ResourceLoader em thread) e so entao abre o menu.
## Flags de teste: --splashshot (salva user://autotest/splash.png no meio do carregamento),
##                 --mapthumbs (em vez do menu, renderiza a imagem de cada mapa em user://mapthumbs/).

const MIN_TIME := 3.2  # segundos minimos na tela (para a animacao respirar)
const LOADS := [
	["res://scenes/menu.tscn", "Preparando o menu"],
	["res://assets/characters/police.glb", "Equipando a policia"],
	["res://assets/characters/terror.glb", "Equipando os terroristas"],
	["res://scenes/match.tscn", "Montando a partida"],
]
const TIPS := [
	"Parado ou andando devagar, o tiro e certeiro.",
	"Arraste o dedo do botao da granada ate onde ela deve cair.",
	"Correr faz barulho: os inimigos ouvem seus passos.",
	"A policia chega aos bombsites antes. Use as rotas longas para surpreender.",
	"Fumaca no estrangulamento e o caminho para entrar no site.",
]

var bg: TextureRect
var logo: TextureRect
var fill: Panel
var pct: Label
var status: Label
var tip: Label
var _t := 0.0
var _shown := 0.0  # progresso mostrado (suavizado)
var _done := false
var _skip_wait := false
var _shot_taken := false
var _logo_mat: ShaderMaterial


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var args := OS.get_cmdline_user_args()
	_skip_wait = Game.autotest or _has_prefix(args, "--menushot") or args.has("--mapthumbs")
	_build()
	for l in LOADS:
		ResourceLoader.load_threaded_request(l[0], "", true)
	if args.has("--mapthumbs"):
		set_process(false)
		var mt := MapThumbs.new()
		get_tree().root.add_child.call_deferred(mt)


func _has_prefix(args: PackedStringArray, p: String) -> bool:
	for a in args:
		if a.begins_with(p):
			return true
	return false


# ------------------------------------------------------------------ montagem
func _build() -> void:
	var base := ColorRect.new()
	base.color = Color(0.039, 0.047, 0.067)
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(base)

	bg = TextureRect.new()
	bg.texture = load("res://assets/ui/splash_bg.jpg")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# escurece embaixo (barra) e um pouco em cima (logo), para ler bem sobre a arte
	var shade := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.28, 0.62, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.15), Color(0.02, 0.025, 0.04, 0.92)])
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

	logo = TextureRect.new()
	logo.texture = load("res://assets/ui/logo_hd.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.anchor_left = 0.5
	logo.anchor_right = 0.5
	logo.anchor_top = 0.0
	logo.offset_left = -330
	logo.offset_right = 330
	logo.offset_top = 40
	logo.offset_bottom = 340
	logo.pivot_offset = Vector2(330, 150)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo_mat = ShaderMaterial.new()
	_logo_mat.shader = _shine_shader()
	logo.material = _logo_mat
	add_child(logo)

	# --- barra de carregamento (estilo inclinado do menu)
	var bar_box := Control.new()
	bar_box.anchor_left = 0.5
	bar_box.anchor_right = 0.5
	bar_box.anchor_top = 1.0
	bar_box.anchor_bottom = 1.0
	bar_box.offset_left = -360
	bar_box.offset_right = 360
	bar_box.offset_top = -118
	bar_box.offset_bottom = -24
	bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar_box)

	var row := Ui.hbox(10)
	row.position = Vector2(0, 0)
	row.size = Vector2(720, 30)
	bar_box.add_child(row)
	status = Ui.lbl("Carregando", 18, Ui.TEXT, true)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(status)
	pct = Ui.lbl("0%", 22, Ui.LIME, true)
	row.add_child(pct)

	var track := Panel.new()
	track.add_theme_stylebox_override("panel", Ui.slant(Color(0, 0, 0, 0.6), Color(1, 1, 1, 0.22), Ui.SKEW, 2, 0.0))
	track.position = Vector2(0, 34)
	track.size = Vector2(720, 26)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_box.add_child(track)
	fill = Panel.new()
	fill.add_theme_stylebox_override("panel", Ui.slant(Ui.LIME, Color(0, 0, 0, 0), Ui.SKEW, 0, 0.0))
	fill.position = Vector2(4, 38)
	fill.size = Vector2(0, 18)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_box.add_child(fill)

	tip = Ui.lbl("DICA: " + str(TIPS[randi() % TIPS.size()]), 15, Color(1, 1, 1, 0.7))
	tip.position = Vector2(0, 66)
	tip.size = Vector2(720, 24)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar_box.add_child(tip)

	# entrada: arte aparece, logo cai com impacto
	bg.modulate.a = 0.0
	create_tween().tween_property(bg, "modulate:a", 1.0, 0.5)
	logo.modulate.a = 0.0
	logo.scale = Vector2(1.6, 1.6)
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_property(logo, "modulate:a", 1.0, 0.25)
	tw.parallel().tween_property(logo, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Faixa de brilho que atravessa o logo de tempos em tempos (so onde o logo e opaco).
func _shine_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float pos = -1.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float d = abs((UV.x + UV.y * 0.35) - pos);
	float band = smoothstep(0.09, 0.0, d);
	float lum = max(c.r, max(c.g, c.b));
	c.rgb += band * 0.5 * c.a * smoothstep(0.35, 0.8, lum);  // so nas letras claras, nao no fundo escuro
	COLOR = c;
}
"""
	return sh


# ------------------------------------------------------------------ progresso
func _process(delta: float) -> void:
	_t += delta
	# fundo com zoom bem lento; logo respira e o brilho passa a cada 2,4 s
	var z := 1.0 + minf(_t, 12.0) * 0.006
	bg.scale = Vector2(z, z)
	bg.pivot_offset = size * 0.5
	if _t > 0.75:
		var s := 1.0 + sin((_t - 0.75) * 2.4) * 0.018
		logo.scale = Vector2(s, s)
	_logo_mat.set_shader_parameter("pos", fmod(_t * 0.75, 1.8) * 1.4 - 0.6)

	var real := 0.0
	var cur := ""
	for l in LOADS:
		var prog := []
		var st := ResourceLoader.load_threaded_get_status(l[0], prog)
		var p := 1.0 if st == ResourceLoader.THREAD_LOAD_LOADED else (float(prog[0]) if prog.size() > 0 else 0.0)
		if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			p = 1.0
		real += p / LOADS.size()
		if cur == "" and p < 1.0:
			cur = l[1]
	# a barra nunca passa do tempo minimo (anda junto com a animacao) nem do progresso real
	var cap := 1.0 if _skip_wait else clampf(_t / MIN_TIME, 0.0, 1.0)
	var target := minf(real, cap)
	_shown = move_toward(_shown, target, delta * 1.4)
	fill.size.x = maxf(0.0, (720.0 - 8.0) * _shown)
	pct.text = "%d%%" % roundi(_shown * 100.0)
	status.text = (cur if cur != "" else ("Pronto" if _shown >= 0.99 else "Entrando no jogo")) + ("." if fmod(_t, 0.9) < 0.3 else ".." if fmod(_t, 0.9) < 0.6 else "...")

	if not _shot_taken and _t > 1.9 and OS.get_cmdline_user_args().has("--splashshot"):
		_shot_taken = true
		DirAccess.make_dir_recursive_absolute("user://autotest")
		get_viewport().get_texture().get_image().save_png("user://autotest/splash.png")
		print("[splashshot] ok")

	if not _done and _shown >= 0.999 and real >= 0.999:
		_done = true
		_go()


func _go() -> void:
	var menu: PackedScene = ResourceLoader.load_threaded_get("res://scenes/menu.tscn")
	for l in LOADS:
		if l[0] != "res://scenes/menu.tscn":
			Game.preloaded.append(ResourceLoader.load_threaded_get(l[0]))
	var fade := ColorRect.new()
	fade.color = Color(0.02, 0.025, 0.035, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fade)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.0 if _skip_wait else 0.35)
	tw.tween_callback(func(): get_tree().change_scene_to_packed(menu))
