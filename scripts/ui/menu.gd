extends Control
## Menu principal: jogar contra bots, criar/entrar em sala local (Wi-Fi) e lobby.
## Lado esquerdo: navegacao. Lado direito: vitrine 3D com um terrorista e um policial.

var logo: TextureRect
var pages := {}
var msg_box: Control
var msg_label: Label
var name_edit: LineEdit
var hosts_box: VBoxContainer
var ip_edit: LineEdit
var lobby_cols: Array[VBoxContainer] = []
var lobby_counts: Array[Label] = []
var lobby_info: Label
var lobby_ip: Label
var lobby_settings: VBoxContainer
var btn_start: Button
var showcase: Showcase
var vs_label: Control
var _option_refreshers: Array[Callable] = []
var ver_label: Label
var map_sub: Label
var map_card: Control
var map_img: TextureRect
var map_title: Label
var map_info: Label
var lobby_thumb: TextureRect
var _t := 0.0
var _page_key := ""


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_showcase()
	_build_map_card()
	_build_pages()
	Net.lobby_changed.connect(_refresh_lobby)
	Net.hosts_changed.connect(_refresh_hosts)
	Net.joined.connect(func(): _show("lobby"))
	Net.failed.connect(_on_failed)
	if Game.last_message == "__lobby__" and Net.is_online():
		Game.last_message = ""
		_show("lobby")
		_refresh_lobby()
	else:
		if Net.is_online():
			Net.close()
		_show("home")
		if Game.last_message != "":
			_message(Game.last_message)
			Game.last_message = ""
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--menushot="):
			_menu_shots.call_deferred(a.substr(11).split(","))
			return
	if Game.autotest:
		var join_ip := ""
		for a in args:
			if a.begins_with("--autojoin="):
				join_ip = a.substr(11)
		if args.has("--autohost"):
			Game.player_name = "Anfitriao"
			_on_host()
			get_tree().create_timer(6.0).timeout.connect(func(): Net.host_start_match())
		elif join_ip != "":
			Game.player_name = "Cliente"
			_join.call_deferred(join_ip)
		else:
			Game.team_size = 5
			Game.start_offline_match.call_deferred()


## Captura de tela de cada pagina do menu (para conferir o layout sem abrir o jogo).
func _menu_shots(keys: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute("user://autotest")
	for k in keys:
		if k == "lobby":
			_fake_lobby()
		_show(k)
		for i in 40:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("user://autotest/menu_%s.png" % k)
		print("[menushot] ", k)
	get_tree().quit()


func _fake_lobby() -> void:
	Net.lobby = {1: {"name": "Anfitriao", "team": 0}, 2: {"name": "Rafa", "team": 1}, 3: {"name": "Bia", "team": 0}}
	_refresh_lobby()


# ================================================================== fundo
func _build_background() -> void:
	var bg := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.075, 0.095, 0.12))
	g.set_color(1, Color(0.012, 0.016, 0.022))
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.72, 0.45)
	gt.fill_to = Vector2(1.35, 1.25)
	bg.texture = gt
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var deco := Control.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(func(): _draw_deco(deco))
	add_child(deco)
	set_meta("deco", deco)


func _draw_deco(c: Control) -> void:
	var s := c.size
	# grade tatica sutil
	var step := 64.0
	var gx := 0.0
	while gx < s.x:
		c.draw_line(Vector2(gx, 0), Vector2(gx, s.y), Color(1, 1, 1, 0.018), 1.0)
		gx += step
	var gy := fmod(_t * 6.0, step)
	while gy < s.y:
		c.draw_line(Vector2(0, gy), Vector2(s.x, gy), Color(1, 1, 1, 0.018), 1.0)
		gy += step
	# faixas diagonais das cores dos times atras da vitrine
	var cx := s.x * 0.72
	var t0: Color = Game.TEAM_COLORS[0]
	var t1: Color = Game.TEAM_COLORS[1]
	var k := s.y * 0.35
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx - 40, 0), Vector2(cx + 10, 0), Vector2(cx + 10 - k * 2.9, s.y), Vector2(cx - 40 - k * 2.9, s.y)]),
		Color(t0.r, t0.g, t0.b, 0.07))
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx + 30, 0), Vector2(cx + 80, 0), Vector2(cx + 80 - k * 2.9, s.y), Vector2(cx + 30 - k * 2.9, s.y)]),
		Color(t1.r, t1.g, t1.b, 0.07))
	# painel escuro da navegacao (lado esquerdo), inclinado
	var w := 640.0 if _page_key != "lobby" else 0.0
	if w > 0.0:
		c.draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w - s.y * Ui.SKEW, s.y), Vector2(0, s.y)]),
			Color(0.01, 0.014, 0.02, 0.62))
		c.draw_line(Vector2(w, 0), Vector2(w - s.y * Ui.SKEW, s.y), Color(Ui.LIME.r, Ui.LIME.g, Ui.LIME.b, 0.5), 2.0)
	# barra inferior
	c.draw_rect(Rect2(0, s.y - 46, s.x, 46), Color(0, 0, 0, 0.55))
	c.draw_rect(Rect2(0, s.y - 46, s.x, 2), Color(1, 1, 1, 0.06))


func _process(delta: float) -> void:
	_t += delta
	var deco: Control = get_meta("deco")
	deco.queue_redraw()
	if logo and logo.visible:
		var k := 1.0 + sin(_t * 2.2) * 0.012
		logo.pivot_offset = logo.size * 0.5
		logo.scale = Vector2(k, k)


# ================================================================== vitrine 3D
func _build_showcase() -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.anchor_left = 0.42
	holder.anchor_right = 1.0
	holder.anchor_top = 0.0
	holder.anchor_bottom = 1.0
	holder.offset_bottom = -46
	add_child(holder)
	showcase = Showcase.new()
	holder.add_child(showcase)

	vs_label = Control.new()
	vs_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs_label.anchor_left = 0.42
	vs_label.anchor_right = 1.0
	vs_label.anchor_top = 1.0
	vs_label.anchor_bottom = 1.0
	vs_label.offset_top = -118
	vs_label.offset_bottom = -52
	add_child(vs_label)
	var h := Ui.hbox(22, BoxContainer.ALIGNMENT_CENTER)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	vs_label.add_child(h)
	h.add_child(_team_tag(0))
	h.add_child(Ui.lbl("VS", 40, Ui.TEXT, true))
	h.add_child(_team_tag(1))


func _team_tag(t: int) -> Control:
	var tc: Color = Game.TEAM_COLORS[t]
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", Ui.slant(Color(0.02, 0.025, 0.035, 0.85), Color(0, 0, 0, 0), Ui.SKEW, 0, 10.0, tc))
	var l := Ui.lbl(str(Game.TEAM_NAMES[t]), 26, tc, true)
	p.add_child(l)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p


class Showcase extends SubViewport:
	var models: Array[CharModel] = []
	var guns: Array[Vector3] = []
	var supports: Array[float] = []
	var gun_nodes: Array[Node3D] = []
	var roots: Array[Node3D] = []
	var _t := 0.0

	func _ready() -> void:
		transparent_bg = true
		own_world_3d = true
		msaa_3d = Viewport.MSAA_4X
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.45, 0.5, 0.6)
		env.ambient_light_energy = 0.45
		var we := WorldEnvironment.new()
		we.environment = env
		add_child(we)
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-30, 20, 0)
		key.light_energy = 1.1
		add_child(key)
		var cam := Camera3D.new()
		cam.fov = 30.0
		cam.position = Vector3(0, 1.9, 7.2)
		add_child(cam)
		cam.look_at(Vector3(0, 1.35, 0), Vector3.UP)
		for t in 2:
			var root := Node3D.new()
			root.position = Vector3(-0.95 if t == 0 else 0.95, 0, 0.3 if t == 0 else 0.0)
			root.rotation.y = PI + (0.4 if t == 0 else -0.4)
			add_child(root)
			roots.append(root)
			var vis := Node3D.new()
			vis.scale = Vector3.ONE * 1.3
			root.add_child(vis)
			var m := CharModel.new()
			vis.add_child(m)
			m.build(t, 2 + t * 3)
			m.set_flash(0.0)  # no menu a luz ja e boa; sem brilho proprio (a textura desbota)
			models.append(m)
			var gp := Node3D.new()
			gp.position = Character.GUN_POS + Vector3(0, 0, 0.05)
			vis.add_child(gp)
			var weapon := "rifle" if t == 0 else "smg"
			var gm := WeaponModels.make(WeaponModels.key_for(weapon, t))
			gp.add_child(gm)
			var info := WeaponModels.place(gm, weapon)
			guns.append(gp.position)
			gun_nodes.append(gp)
			supports.append(info.y)
			# luz de recorte na cor do time
			var rim := OmniLight3D.new()
			var tc: Color = Game.TEAM_COLORS[t]
			rim.light_color = tc
			rim.light_energy = 1.3
			rim.omni_range = 4.0
			rim.position = Vector3(-1.4 if t == 0 else 1.4, 2.2, -1.2)
			root.add_child(rim)
			# anel no chao
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.62
			tm.outer_radius = 0.7
			ring.mesh = tm
			var rm := StandardMaterial3D.new()
			rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rm.albedo_color = Color(tc.r, tc.g, tc.b, 0.8)
			rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ring.material_override = rm
			ring.scale = Vector3(1, 0.05, 1)
			root.add_child(ring)
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-15, 180, 0)
		fill.light_energy = 0.55
		fill.light_color = Color(0.85, 0.9, 1.0)
		add_child(fill)

	func _process(delta: float) -> void:
		_t += delta
		for i in models.size():
			var gp: Vector3 = guns[i]
			models[i].animate(delta, 0.0)
			var g := gp + models[i].chest_offset() * 0.8
			gun_nodes[i].position = g
			models[i].pose_arms(g + Vector3(0, -0.05, 0.03), g + Vector3(-0.02, -0.03, supports[i]))
			roots[i].rotation.y = PI + (0.4 if i == 0 else -0.4) + sin(_t * 0.5 + i) * 0.05


# ================================================================== paginas
func _page(key: String, title := "") -> VBoxContainer:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var v := Ui.vbox(14)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.place(v, Vector2(0, 0), Vector2(56, 40), Vector2(520, 600))
	root.add_child(v)
	if title != "":
		var head := Ui.hbox(14)
		v.add_child(head)
		var back := Ui.btn("", "ghost", 18, Vector2(64, 56))
		Ui.icon_in(back, "back", 22)
		back.pressed.connect(_go_back)
		head.add_child(back)
		var tv := Ui.vbox(-6)
		head.add_child(tv)
		tv.add_child(Ui.lbl(title, 38, Ui.TEXT, true))
		var st := Ui.glyph("stripes", 10, Ui.LIME)
		st.custom_minimum_size = Vector2(80, 22)
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(st)
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(0, 6)
		v.add_child(sp)
	pages[key] = root
	return v


func _go_back() -> void:
	if _page_key == "lobby":
		_on_leave_lobby()
	else:
		_show("home")


func _show(key: String) -> void:
	_page_key = key
	for k in pages:
		pages[k].visible = k == key
	logo.visible = key == "home"
	var lobby := key == "lobby"
	var bots := key == "bots"
	showcase.get_parent().visible = not lobby and not bots
	vs_label.visible = not lobby and not bots
	map_card.visible = bots
	if bots:
		map_card.modulate.a = 0.0
		map_card.create_tween().tween_property(map_card, "modulate:a", 1.0, 0.25)
	if key == "lan":
		Net.start_discovery()
		_refresh_hosts()
	else:
		Net.stop_discovery()
	for r in _option_refreshers:
		r.call()
	# entrada suave
	var p: Control = pages[key]
	p.modulate.a = 0.0
	p.position.x = -24
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(p, "position:x", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _message(t: String) -> void:
	msg_label.text = t
	msg_box.visible = true
	msg_box.modulate.a = 1.0
	var tw := msg_box.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(msg_box, "modulate:a", 0.0, 0.8)
	tw.tween_callback(func(): msg_box.visible = false)


## Linha de opcoes em "chips" (segmentado): a opcao atual fica acesa.
func _options(parent: Control, title: String, values: Array, names: Array, getter: Callable, setter: Callable, enabled := Callable(), font := 17) -> void:
	var box := Ui.vbox(6)
	parent.add_child(box)
	box.add_child(Ui.lbl(title, 15, Ui.MUTED, true))
	var row := Ui.hbox(8)
	box.add_child(row)
	var buttons: Array[Button] = []
	for i in values.size():
		var b := Ui.btn(str(names[i]), "secondary", font, Vector2(0, 52))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		row.add_child(b)
		buttons.append(b)
	var refresh := func():
		var cur = getter.call()
		var can: bool = enabled.call() if enabled.is_valid() else true
		for i in buttons.size():
			var on: bool = values[i] == cur
			Ui.set_kind(buttons[i], "primary" if on else "secondary")
			buttons[i].disabled = not can and not on
			if not can and on:
				buttons[i].disabled = false
				buttons[i].mouse_filter = Control.MOUSE_FILTER_IGNORE
			else:
				buttons[i].mouse_filter = Control.MOUSE_FILTER_STOP
	for i in buttons.size():
		buttons[i].pressed.connect(func():
			setter.call(values[i])
			refresh.call())
	refresh.call()
	_option_refreshers.append(refresh)


## Imagem do mapa (assets/ui/maps/<id>.jpg, gerada por --mapthumbs) ou null.
func _map_thumb(id: String) -> Texture2D:
	var path := "res://assets/ui/maps/%s.jpg" % id
	return load(path) if ResourceLoader.exists(path) else null


## Cartao do mapa escolhido (pagina CONTRA BOTS): imagem, nome, tamanho e descricao.
func _build_map_card() -> void:
	map_card = Control.new()
	map_card.anchor_left = 0.45
	map_card.anchor_right = 1.0
	map_card.anchor_top = 0.0
	map_card.anchor_bottom = 1.0
	map_card.offset_left = 10
	map_card.offset_right = -44
	map_card.offset_top = 70
	map_card.offset_bottom = -70
	map_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_card.visible = false
	add_child(map_card)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", Ui.slant(Color(0.03, 0.04, 0.06, 0.85), Color(1, 1, 1, 0.12), 0.06, 2, 14.0, Ui.LIME))
	map_card.add_child(panel)
	var v := Ui.vbox(10)
	panel.add_child(v)
	map_img = TextureRect.new()
	map_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	map_img.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(map_img)
	var h := Ui.hbox(14)
	v.add_child(h)
	map_title = Ui.lbl("", 36, Ui.TEXT, true)
	h.add_child(map_title)
	map_info = Ui.lbl("", 17, Ui.MUTED)
	map_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	map_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(map_info)


## Seletor com setas (para listas compridas, como os mapas): < NOME >
func _cycler(parent: Control, title: String, values: Array, names: Array, getter: Callable, setter: Callable, enabled := Callable(), on_refresh := Callable()) -> void:
	var box := Ui.vbox(6)
	parent.add_child(box)
	box.add_child(Ui.lbl(title, 15, Ui.MUTED, true))
	var row := Ui.hbox(8)
	box.add_child(row)
	var prev := Ui.btn("<", "secondary", 22, Vector2(64, 52))
	var mid := Ui.btn("", "primary", 18, Vector2(0, 52))
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nxt := Ui.btn(">", "secondary", 22, Vector2(64, 52))
	row.add_child(prev)
	row.add_child(mid)
	row.add_child(nxt)
	var refresh := func():
		var i := maxi(values.find(getter.call()), 0)
		mid.text = "%s   %d/%d" % [names[i], i + 1, values.size()]
		var can: bool = enabled.call() if enabled.is_valid() else true
		prev.disabled = not can
		nxt.disabled = not can
		if on_refresh.is_valid():
			on_refresh.call(values[i])
	var step := func(d: int):
		var i := maxi(values.find(getter.call()), 0)
		setter.call(values[(i + d + values.size()) % values.size()])
		refresh.call()
	prev.pressed.connect(step.bind(-1))
	nxt.pressed.connect(step.bind(1))
	refresh.call()
	_option_refreshers.append(refresh)


func _build_pages() -> void:
	logo = TextureRect.new()
	logo.texture = load("res://assets/ui/logo_hd.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	Game.place(logo, Vector2(0, 0), Vector2(40, 22), Vector2(500, 228))
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)

	# rodape
	var ver := Ui.lbl("", 14, Ui.DIM, true)
	ver_label = ver
	_update_map_labels()
	Game.place(ver, Vector2(0, 1), Vector2(24, -36), Vector2(420, 28))
	add_child(ver)
	var credits := Ui.lbl("Personagens: do autor  /  Armas: Guns & Explosives (3DModelsCC0)  /  Cenario: Military Base (Zsky, CC BY 4.0)  /  Sons: Capbuu Games, Toolbox SFX (arcadeuiforge), RootsForce", 11, Ui.DIM)
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credits.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	credits.anchor_left = 0.36
	credits.anchor_right = 1.0
	credits.anchor_top = 1.0
	credits.anchor_bottom = 1.0
	credits.offset_left = 0
	credits.offset_right = -20
	credits.offset_top = -44
	credits.offset_bottom = -2
	add_child(credits)

	# aviso
	msg_box = PanelContainer.new()
	msg_box.add_theme_stylebox_override("panel", Ui.slant(Color(0.1, 0.07, 0.02, 0.95), Ui.AMBER, Ui.SKEW, 2, 12.0))
	msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.place(msg_box, Vector2(0.5, 1), Vector2(-360, -120), Vector2(720, 56))
	msg_box.visible = false
	add_child(msg_box)
	msg_label = Ui.lbl("", 20, Ui.AMBER, true)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_box.add_child(msg_label)

	_build_home()
	_build_bots()
	_build_lan()
	_build_lobby()


func _build_home() -> void:
	var home := _page("home")
	var top := Control.new()
	top.custom_minimum_size = Vector2(0, 210)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(top)

	# nome do jogador
	var nrow := Ui.hbox(10)
	home.add_child(nrow)
	var ng := Ui.glyph("person", 24, Ui.MUTED)
	ng.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nrow.add_child(ng)
	name_edit = LineEdit.new()
	name_edit.text = Game.player_name
	name_edit.max_length = 14
	name_edit.placeholder_text = "Seu nome"
	name_edit.custom_minimum_size = Vector2(0, 54)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_size_override("font_size", 22)
	name_edit.add_theme_font_override("font", Ui.display())
	name_edit.text_changed.connect(func(t: String):
		Game.player_name = t.strip_edges() if t.strip_edges() != "" else "Jogador"
		Game.save_settings())
	nrow.add_child(name_edit)

	var play := _big_button("JOGAR", "Partida offline contra bots", "play", "primary", Vector2(0, 104))
	play.pressed.connect(func(): _show("bots"))
	home.add_child(play)
	var lan := _big_button("MULTIPLAYER LOCAL", "Mesma rede Wi-Fi, ate 10 jogadores", "wifi", "secondary", Vector2(0, 84))
	lan.pressed.connect(func(): _show("lan"))
	home.add_child(lan)

	var row := Ui.hbox(10)
	home.add_child(row)
	var q := Ui.btn("", "ghost", 17, Vector2(0, 52))
	q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var qr := func(): q.text = "GRAFICOS:  " + ("ALTO" if Game.quality == 1 else "LEVE")
	qr.call()
	q.pressed.connect(func():
		_set_setting(1 - Game.quality, "quality")
		qr.call())
	row.add_child(q)
	if OS.get_name() in ["Windows", "Linux", "macOS"]:
		var quit := Ui.btn("SAIR", "ghost", 17, Vector2(150, 52))
		quit.pressed.connect(func(): get_tree().quit())
		row.add_child(quit)


func _big_button(title: String, sub: String, icon: String, kind: String, min_size: Vector2) -> Button:
	var b := Ui.btn("", kind, 20, min_size)
	var fg := Ui.INK if kind == "primary" else Ui.TEXT
	var h := Ui.hbox(18)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 34
	h.offset_right = -24
	b.add_child(h)
	var g := Ui.glyph(icon, 40 if kind == "primary" else 32, fg)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(g)
	var v := Ui.vbox(-2, BoxContainer.ALIGNMENT_CENTER)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(Ui.lbl(title, 40 if kind == "primary" else 28, fg, true))
	v.add_child(Ui.lbl(sub, 15, Color(fg.r, fg.g, fg.b, 0.7)))
	var ch := Ui.glyph("chevron", 24, fg)
	ch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ch)
	return b


func _build_bots() -> void:
	var bots := _page("bots", "CONTRA BOTS")
	_options(bots, "SEU TIME", [-1, 0, 1], ["ALEATORIO", "TERRORISTAS", "POLICIA"],
		func(): return Game.preferred_team, _set_setting.bind("preferred_team"))
	_options(bots, "TAMANHO DOS TIMES", [3, 5], ["3 x 3", "5 x 5"],
		func(): return Game.team_size, _set_setting.bind("team_size"))
	_options(bots, "DIFICULDADE DOS BOTS", [0, 1, 2], Game.DIFFICULTY_NAMES,
		func(): return Game.difficulty, _set_setting.bind("difficulty"))
	_options(bots, "DURACAO", [3, 5, 8], ["MD5", "MD9", "MD15"],
		func(): return Game.rounds_to_win, _set_setting.bind("rounds_to_win"))
	_cycler(bots, "MAPA", MapData.IDS, _map_short_names(),
		func(): return Game.map_id, func(val):
			_set_setting(val, "map_id")
			_update_map_labels())
	var go := _big_button("COMECAR", "", "play", "primary", Vector2(0, 84))
	go.pressed.connect(func(): Game.start_offline_match())
	bots.add_child(go)
	for l in go.find_children("*", "Label", true, false):
		map_sub = l  # o ultimo e o subtitulo
	_update_map_labels()


## Nomes curtos para caber nos botoes de opcao.
func _map_short_names() -> Array:
	var out := []
	for id in MapData.IDS:
		out.append(MapData.map_name(id))
	return out


func _update_map_labels() -> void:
	var d := MapData.info(Game.map_id)
	if map_sub:
		map_sub.text = "%s (%s)  -  %s" % [MapData.map_name(Game.map_id), str(d.get("size", "")), str(d.get("desc", ""))]
		map_sub.autowrap_mode = TextServer.AUTOWRAP_OFF
		map_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		map_sub.clip_text = true
	if map_img:
		map_img.texture = _map_thumb(Game.map_id)
		map_title.text = MapData.map_name(Game.map_id)
		map_info.text = "%s  -  %s" % [str(d.get("size", "")), str(d.get("desc", ""))]
	if ver_label:
		ver_label.text = "v" + str(ProjectSettings.get_setting("application/config/version", "0.1"))


func _build_lan() -> void:
	var lan := _page("lan", "MULTIPLAYER LOCAL")
	var info := Ui.lbl("Todos no mesmo Wi-Fi. Um jogador cria a sala e os outros entram por ela.", 17, Ui.MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lan.add_child(info)
	var host := _big_button("CRIAR SALA", "Voce sera o anfitriao", "wifi", "primary", Vector2(0, 92))
	host.pressed.connect(_on_host)
	lan.add_child(host)
	var hr := Ui.hbox(10)
	lan.add_child(hr)
	hr.add_child(Ui.lbl("SALAS NA REDE", 15, Ui.MUTED, true))
	var dot := Ui.glyph("ring", 14, Ui.LIME)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.value = 0.25
	dot.set_meta("spin", true)
	hr.add_child(dot)
	dot.set_process(true)
	var tw := dot.create_tween().set_loops()
	tw.tween_property(dot, "rotation", TAU, 1.0).from(0.0)
	dot.pivot_offset = Vector2(7, 7)
	hosts_box = Ui.vbox(8)
	hosts_box.custom_minimum_size = Vector2(0, 132)
	lan.add_child(hosts_box)
	lan.add_child(Ui.lbl("OU ENTRE PELO IP", 15, Ui.MUTED, true))
	var hip := Ui.hbox(10)
	lan.add_child(hip)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "ex: 192.168.0.10"
	ip_edit.custom_minimum_size = Vector2(0, 56)
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_edit.add_theme_font_size_override("font_size", 20)
	hip.add_child(ip_edit)
	var b_join := Ui.btn("ENTRAR", "secondary", 20, Vector2(150, 56))
	b_join.pressed.connect(func(): _join(ip_edit.text.strip_edges()))
	hip.add_child(b_join)


func _build_lobby() -> void:
	var v := _page("lobby", "SALA")
	var root: Control = pages["lobby"]
	Game.place(v, Vector2(0, 0), Vector2(56, 40), Vector2(1168, 620))
	v.anchor_right = 1.0
	v.offset_right = -56

	var info_row := Ui.hbox(16)
	v.add_child(info_row)
	lobby_ip = Ui.lbl("", 22, Ui.LIME, true)
	info_row.add_child(lobby_ip)
	lobby_info = Ui.lbl("", 17, Ui.MUTED)
	lobby_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_row.add_child(lobby_info)

	var body := Ui.hbox(24)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	for t in 2:
		var col := Ui.vbox(6)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(col)
		var tc: Color = Game.TEAM_COLORS[t]
		var head := PanelContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_theme_stylebox_override("panel", Ui.slant(Color(tc.r, tc.g, tc.b, 0.16), Color(0, 0, 0, 0), Ui.SKEW, 0, 10.0, tc))
		col.add_child(head)
		var hh := Ui.hbox(10)
		head.add_child(hh)
		var hl := Ui.lbl(str(Game.TEAM_NAMES[t]), 26, tc, true)
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hh.add_child(hl)
		var cnt := Ui.lbl("", 18, Ui.MUTED, true)
		cnt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hh.add_child(cnt)
		lobby_counts.append(cnt)
		var list := Ui.vbox(6)
		col.add_child(list)
		lobby_cols.append(list)
	# configuracoes da sala
	lobby_settings = Ui.vbox(10)
	lobby_settings.custom_minimum_size = Vector2(470, 0)
	body.add_child(lobby_settings)
	var host_ok := func() -> bool: return Net.is_host()
	var rs_get := func(key: String, def: int) -> int: return int(Net.room_settings.get(key, def))
	_options(lobby_settings, "TIMES", [3, 5], ["3 x 3", "5 x 5"], rs_get.bind("team_size", 5),
		func(val): Net.set_room_setting("team_size", val), host_ok)
	_options(lobby_settings, "BOTS", [0, 1, 2], Game.DIFFICULTY_NAMES, rs_get.bind("difficulty", 1),
		func(val): Net.set_room_setting("difficulty", val), host_ok)
	_options(lobby_settings, "DURACAO", [3, 5, 8], ["MD5", "MD9", "MD15"], rs_get.bind("rounds_to_win", 5),
		func(val): Net.set_room_setting("rounds_to_win", val), host_ok)
	lobby_thumb = TextureRect.new()
	lobby_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lobby_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	lobby_thumb.custom_minimum_size = Vector2(0, 120)
	lobby_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cycler(lobby_settings, "MAPA", range(MapData.IDS.size()), _map_short_names(), rs_get.bind("map", 0),
		func(val): Net.set_room_setting("map", val), host_ok,
		func(val): lobby_thumb.texture = _map_thumb(MapData.IDS[clampi(int(val), 0, MapData.IDS.size() - 1)]))
	lobby_settings.add_child(lobby_thumb)

	var foot := Ui.hbox(14, BoxContainer.ALIGNMENT_END)
	v.add_child(foot)
	var swap := Ui.btn("TROCAR TIME", "secondary", 22, Vector2(250, 72))
	swap.pressed.connect(func(): Net.request_team_swap())
	foot.add_child(swap)
	btn_start = Ui.btn("INICIAR PARTIDA", "primary", 28, Vector2(360, 72))
	btn_start.pressed.connect(func(): Net.host_start_match())
	foot.add_child(btn_start)
	root.move_child(v, -1)


func _set_setting(value, key: String) -> void:
	Game.set(key, value)
	Game.save_settings()


func _on_failed(msg: String) -> void:
	_show("lan")
	_message(msg)


func _on_leave_lobby() -> void:
	Net.close()
	_show("lan")


func _on_host() -> void:
	var err := Net.host_room()
	if err != OK:
		_message("Nao foi possivel criar a sala (erro %d)." % err)
		return
	_show("lobby")
	_refresh_lobby()


func _join(ip: String) -> void:
	if ip == "":
		_message("Digite o IP do anfitriao.")
		return
	var err := Net.join_room(ip)
	if err != OK:
		_message("Falha ao conectar (erro %d)." % err)
		return
	_message("Conectando a %s..." % ip)


func _refresh_hosts() -> void:
	if hosts_box == null:
		return
	for ch in hosts_box.get_children():
		ch.queue_free()
	if Net.found_hosts.is_empty():
		var p := PanelContainer.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", Ui.slant(Color(0, 0, 0, 0), Color(1, 1, 1, 0.1), Ui.SKEW, 1, 14.0))
		p.custom_minimum_size = Vector2(0, 64)
		var l := Ui.lbl("Procurando salas na rede...", 17, Ui.DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p.add_child(l)
		hosts_box.add_child(p)
		return
	for ip in Net.found_hosts:
		var h: Dictionary = Net.found_hosts[ip]
		var b := Ui.btn("", "secondary", 20, Vector2(0, 62))
		var row := Ui.hbox(12)
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 26
		row.offset_right = -20
		b.add_child(row)
		var nm := Ui.lbl(str(h["name"]), 22, Ui.TEXT, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(nm)
		var pl := Ui.lbl("%d JOG.  %s" % [int(h["players"]), ip], 15, Ui.MUTED, true)
		pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pl)
		var cg := Ui.glyph("chevron", 18, Ui.LIME)
		cg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(cg)
		b.pressed.connect(_join.bind(str(ip)))
		hosts_box.add_child(b)


func _slot(text: String, sub: String, col: Color, icon: String, me: bool) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(0, 54)
	p.add_theme_stylebox_override("panel", Ui.slant(Color(1, 1, 1, 0.07) if me else Color(1, 1, 1, 0.03),
		Ui.LIME if me else Color(0, 0, 0, 0), Ui.SKEW, 2 if me else 0, 10.0))
	var h := Ui.hbox(12)
	p.add_child(h)
	var g := Ui.glyph(icon, 22, col)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(g)
	var l := Ui.lbl(text, 22, col, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	if sub != "":
		var s := Ui.lbl(sub, 13, Ui.INK if me else Ui.MUTED, true)
		s.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if me:
			s.add_theme_stylebox_override("normal", Ui.slant(Ui.LIME, Color(0, 0, 0, 0), Ui.SKEW, 0, 4.0))
		h.add_child(s)
	return p


func _refresh_lobby() -> void:
	if lobby_cols.is_empty():
		return
	for list in lobby_cols:
		for ch in list.get_children():
			ch.queue_free()
	var counts := [0, 0]
	for id in Net.lobby:
		var p: Dictionary = Net.lobby[id]
		var t := int(p["team"])
		counts[t] += 1
		var me: bool = int(id) == multiplayer.get_unique_id()
		var sub := "VOCE" if me else ("ANFITRIAO" if int(id) == 1 else "")
		if me and int(id) == 1:
			sub = "VOCE - ANFITRIAO"
		lobby_cols[t].add_child(_slot(str(p["name"]), sub, Ui.TEXT, "person", me))
	var tsize := int(Net.room_settings.get("team_size", 5))
	for t in 2:
		lobby_counts[t].text = "%d / %d" % [counts[t], tsize]
		for i in tsize - counts[t]:
			lobby_cols[t].add_child(_slot("BOT", "", Ui.DIM, "bot", false))
	var host := Net.is_host()
	var ips := Net.local_ips()
	lobby_ip.text = "IP  " + (ips[0] if not ips.is_empty() else "?")
	lobby_info.text = "Voce e o anfitriao. Passe o IP para quem vai entrar." if host else "Aguardando o anfitriao iniciar a partida..."
	btn_start.visible = host
	for r in _option_refreshers:
		r.call()
