class_name Hud
extends CanvasLayer
## Interface da partida. Linguagem visual do logo: blocos inclinados, fonte pesada em italico,
## verde-limao para acao/dinheiro, vermelho para perigo. Paineis informativos sao desenhados
## em codigo e nao bloqueiam os joysticks invisiveis; so botoes e janelas bloqueiam toques.

var m  # Match

var root: Control
var move_stick: TouchStick
var aim_stick: TouchStick

var score_bar: ScoreBar
var vitals: Vitals
var weapon_panel: WeaponPanel
var banner_w: Banner
var vignette: TextureRect

var obj_panel: Control
var obj_team: Label
var obj_text: Label
var obj_glyph: Glyph
var btn_buy: Button
var lbl_buy_time: Label
var lbl_money: Label
var lbl_money_pop: Label
var btn_reload: Button
var btn_action: Button
var action_glyph: Glyph
var killfeed: VBoxContainer
var minimap: Minimap
var prog_box: Control
var prog_label: Label
var prog_bar: ProgressBar
var spec_box: Control
var spec_name: Label
var hitmark: Glyph
var hint: Label
var radio_box: VBoxContainer
var nade_btns := {}  # tipo -> {"button", "icon", "count"}
var nade_hint: Label
var _nade_hint_t := 0.0
var _nade_mouse_btn := false  # mira comecou clicando num botao com o mouse
var flash_rect: ColorRect
var _flash_tw: Tween

var buy_modal: Control
var buy_cards := {}
var buy_money: Label
var buy_time: Label
var score_modal: Control
var score_cols: Array[VBoxContainer] = []
var score_heads: Array[Label] = []
var pause_modal: Control
var end_modal: Control
var end_title: Label
var end_score: Label
var end_mvp: Label

var _flash := 0.0
var _hit_t := 0.0
var _last_act := ""
var _streak_names := {2: "ABATE DUPLO", 3: "ABATE TRIPLO", 4: "QUADRA", 5: "ACE"}

## compatibilidade: match.gd verifica visibilidade da loja
var buy_panel: Control:
	get:
		return buy_modal


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Ui.theme()
	add_child(root)

	_build_vignette()
	_build_sticks()
	_build_top()
	_build_bottom()
	_build_center()
	_build_nades()
	_build_buy()
	_build_score()
	_build_pause()
	_build_end()

	var bl: Array[Control] = []
	_collect_blockers(root, bl)
	for mod in [buy_modal, score_modal, pause_modal, end_modal]:
		bl.append(mod)
	move_stick.blockers = bl
	aim_stick.blockers = bl
	Icons.icons_ready.connect(_on_icons_ready)
	# teste automatico: --hudmodal=buy@2,score@8 abre janelas em instantes definidos
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hudmodal="):
			for part in a.substr(11).split(","):
				var kv := part.split("@")
				var t := float(kv[1]) if kv.size() > 1 else 2.0
				get_tree().create_timer(t).timeout.connect(_debug_modal.bind(kv[0]))


func _debug_modal(which: String) -> void:
	for mod in [buy_modal, score_modal, pause_modal]:
		mod.visible = false
	match which:
		"buy":
			buy_modal.visible = true
			_refresh_buy()
		"score":
			toggle_scoreboard()
		"pause":
			pause_modal.visible = true
		"end":
			on_match_end(m.local_team)


func _collect_blockers(n: Node, out: Array[Control]) -> void:
	for ch in n.get_children():
		if ch is BaseButton:
			out.append(ch)
		elif ch is Control:
			_collect_blockers(ch, out)


# ================================================================== construcao
func _build_vignette() -> void:
	vignette = TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.05, 0.08, 0.0))
	g.set_color(1, Color(1, 0.05, 0.08, 1.0))
	g.add_point(0.55, Color(1, 0.05, 0.08, 0.0))
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 1.05)
	gt.width = 256
	gt.height = 256
	vignette.texture = gt
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.modulate.a = 0.0
	root.add_child(vignette)


func _build_sticks() -> void:
	# controles invisiveis: metade esquerda da tela anda, metade direita mira
	move_stick = TouchStick.new()
	move_stick.side = 0
	move_stick.show_visual = false
	move_stick.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(move_stick)
	aim_stick = TouchStick.new()
	aim_stick.side = 1
	aim_stick.show_visual = false
	aim_stick.radius = 70.0
	aim_stick.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(aim_stick)


func _build_top() -> void:
	score_bar = ScoreBar.new()
	score_bar.hud = self
	Game.place(score_bar, Vector2(0.5, 0), Vector2(-280, 10), Vector2(560, 96))
	root.add_child(score_bar)

	# objetivo (canto superior esquerdo)
	var tc: Color = Game.TEAM_COLORS[m.local_team]
	obj_panel = Control.new()
	obj_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.place(obj_panel, Vector2(0, 0), Vector2(16, 12), Vector2(360, 62))
	root.add_child(obj_panel)
	Ui.backdrop(obj_panel, Ui.slant(Ui.PANEL, Color(0, 0, 0, 0), Ui.SKEW, 0, 10.0, tc))
	var oh := Ui.hbox(10)
	Game.place(oh, Vector2(0, 0), Vector2(20, 6), Vector2(330, 50))
	obj_panel.add_child(oh)
	obj_glyph = Ui.glyph("c4" if m.local_team == Game.TEAM_ATK else "shield", 30, tc)
	obj_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	oh.add_child(obj_glyph)
	var ov := Ui.vbox(-4, BoxContainer.ALIGNMENT_CENTER)
	ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	oh.add_child(ov)
	obj_team = Ui.lbl(str(Game.TEAM_NAMES[m.local_team]), 18, tc, true)
	ov.add_child(obj_team)
	obj_text = Ui.lbl("", 15, Ui.TEXT)
	obj_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	obj_text.clip_text = true
	ov.add_child(obj_text)

	# loja
	btn_buy = Ui.btn("", "primary", 22, Vector2(196, 58))
	Game.place(btn_buy, Vector2(0, 0), Vector2(16, 84), Vector2(196, 58))
	btn_buy.pressed.connect(toggle_buy)
	root.add_child(btn_buy)
	var bh := Ui.hbox(8, BoxContainer.ALIGNMENT_CENTER)
	bh.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn_buy.add_child(bh)
	bh.add_child(Ui.glyph("cart", 26, Ui.INK))
	bh.add_child(Ui.lbl("LOJA", 24, Ui.INK, true))
	lbl_buy_time = Ui.lbl("", 16, Color(0, 0, 0, 0.6), true)
	bh.add_child(lbl_buy_time)

	hint = Ui.lbl("", 15, Color(1, 1, 1, 0.75))
	Game.place(hint, Vector2(0, 0), Vector2(22, 150), Vector2(560, 50))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	# radio do time: as chamadas taticas dos bots aliados
	radio_box = Ui.vbox(4)
	Game.place(radio_box, Vector2(0, 0), Vector2(20, 206), Vector2(520, 110))
	root.add_child(radio_box)

	# botoes do canto direito
	var btn_score := _icon_button("list")
	Game.place(btn_score, Vector2(1, 0), Vector2(-146, 12), Vector2(60, 56))
	btn_score.pressed.connect(toggle_scoreboard)
	root.add_child(btn_score)
	var btn_pause := _icon_button("pause")
	Game.place(btn_pause, Vector2(1, 0), Vector2(-78, 12), Vector2(60, 56))
	btn_pause.pressed.connect(toggle_pause)
	root.add_child(btn_pause)

	killfeed = Ui.vbox(6)
	Game.place(killfeed, Vector2(1, 0), Vector2(-762, 80), Vector2(482, 240))
	root.add_child(killfeed)

	# minimapa no canto de cima a direita (abaixo dos botoes de placar/pausa)
	minimap = Minimap.new()
	minimap.setup(m)
	Game.place(minimap, Vector2(1, 0), Vector2(-266, 76), Vector2(250, 204))
	root.add_child(minimap)


func _icon_button(kind: String) -> Button:
	var b := Ui.btn("", "secondary", 20, Vector2(60, 56))
	Ui.icon_in(b, kind, 26)
	return b


func _build_bottom() -> void:
	vitals = Vitals.new()
	vitals.hud = self
	Game.place(vitals, Vector2(0, 1), Vector2(16, -94), Vector2(400, 80))
	root.add_child(vitals)
	lbl_money = Ui.lbl("$0", 28, Ui.MONEY, true)
	Game.place(lbl_money, Vector2(0, 1), Vector2(26, -138), Vector2(220, 40))
	root.add_child(lbl_money)
	lbl_money_pop = Ui.lbl("", 22, Ui.LIME, true)
	Game.place(lbl_money_pop, Vector2(0, 1), Vector2(180, -136), Vector2(200, 36))
	lbl_money_pop.modulate.a = 0.0
	root.add_child(lbl_money_pop)

	weapon_panel = WeaponPanel.new()
	weapon_panel.hud = self
	Game.place(weapon_panel, Vector2(1, 1), Vector2(-416, -110), Vector2(400, 96))
	root.add_child(weapon_panel)

	btn_reload = Ui.btn("", "secondary", 20, Vector2(84, 76))
	Game.place(btn_reload, Vector2(1, 1), Vector2(-112, -200), Vector2(92, 80))
	Ui.icon_in(btn_reload, "reload", 38)
	btn_reload.pressed.connect(func(): m.request_action("reload"))
	root.add_child(btn_reload)

	btn_action = Ui.btn("", "primary", 26, Vector2(250, 84))
	Game.place(btn_action, Vector2(1, 1), Vector2(-380, -206), Vector2(250, 86))
	btn_action.pressed.connect(_on_action_pressed)
	btn_action.visible = false
	root.add_child(btn_action)
	var ah := Ui.hbox(10, BoxContainer.ALIGNMENT_CENTER)
	ah.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn_action.add_child(ah)
	action_glyph = Ui.glyph("c4", 34, Ui.INK)
	ah.add_child(action_glyph)
	var al := Ui.lbl("", 28, Ui.INK, true)
	al.name = "Text"
	ah.add_child(al)

	# espectador
	spec_box = Control.new()
	spec_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.place(spec_box, Vector2(0.5, 1), Vector2(-250, -176), Vector2(500, 64))
	spec_box.visible = false
	root.add_child(spec_box)
	Ui.backdrop(spec_box, Ui.slant(Ui.PANEL, Color(1, 1, 1, 0.12), Ui.SKEW, 1, 10.0))
	var sh := Ui.hbox(12, BoxContainer.ALIGNMENT_CENTER)
	Game.place(sh, Vector2(0, 0), Vector2(20, 4), Vector2(360, 56))
	spec_box.add_child(sh)
	sh.add_child(Ui.glyph("person", 22, Ui.MUTED))
	sh.add_child(Ui.lbl("ASSISTINDO", 15, Ui.MUTED, true))
	spec_name = Ui.lbl("", 24, Ui.TEXT, true)
	sh.add_child(spec_name)
	var nb := Ui.btn("", "primary", 18, Vector2(110, 48))
	Game.place(nb, Vector2(1, 0), Vector2(-126, 8), Vector2(110, 48))
	var ng := Ui.hbox(4, BoxContainer.ALIGNMENT_CENTER)
	ng.set_anchors_preset(Control.PRESET_FULL_RECT)
	nb.add_child(ng)
	ng.add_child(Ui.lbl("PROX", 18, Ui.INK, true))
	ng.add_child(Ui.glyph("chevron", 18, Ui.INK))
	nb.pressed.connect(func(): m.cycle_spectate())
	spec_box.add_child(nb)


func _build_center() -> void:
	banner_w = Banner.new()
	Game.place(banner_w, Vector2(0, 0.27), Vector2(0, -56), Vector2(0, 112))
	banner_w.anchor_right = 1.0
	root.add_child(banner_w)

	prog_box = Control.new()
	prog_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.place(prog_box, Vector2(0.5, 0.66), Vector2(-210, 0), Vector2(420, 70))
	prog_box.visible = false
	root.add_child(prog_box)
	Ui.backdrop(prog_box, Ui.slant(Ui.PANEL, Color(0, 0, 0, 0), Ui.SKEW, 0, 8.0))
	prog_label = Ui.lbl("", 18, Ui.AMBER, true)
	prog_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Game.place(prog_label, Vector2(0, 0), Vector2(0, 6), Vector2(420, 28))
	prog_box.add_child(prog_label)
	prog_bar = ProgressBar.new()
	prog_bar.show_percentage = false
	prog_bar.max_value = 1.0
	prog_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog_bar.add_theme_stylebox_override("fill", Ui.slant(Ui.AMBER, Color(0, 0, 0, 0), Ui.SKEW, 0, 0.0))
	prog_bar.add_theme_stylebox_override("background", Ui.slant(Color(0, 0, 0, 0.6), Color(0, 0, 0, 0), Ui.SKEW, 0, 0.0))
	Game.place(prog_bar, Vector2(0, 0), Vector2(30, 40), Vector2(360, 16))
	prog_box.add_child(prog_bar)

	hitmark = Ui.glyph("close", 26, Color.WHITE)
	Game.place(hitmark, Vector2(0.5, 0.5), Vector2(-13, -110), Vector2(26, 26))
	hitmark.modulate.a = 0.0
	root.add_child(hitmark)


# ------------------------------------------------------------------ janelas
func _modal(size: Vector2, title: String, accent: Color, closable := true) -> Array:
	var mod := Control.new()
	mod.set_anchors_preset(Control.PRESET_FULL_RECT)
	mod.mouse_filter = Control.MOUSE_FILTER_STOP
	mod.visible = false
	root.add_child(mod)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mod.add_child(dim)
	var panel := Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.place(panel, Vector2(0.5, 0.5), -size * 0.5, size)
	mod.add_child(panel)
	Ui.backdrop(panel, Ui.flat(Ui.PANEL_SOLID, Color(1, 1, 1, 0.08), 1, 4))
	# aba de titulo inclinada
	var tab := Control.new()
	tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.place(tab, Vector2(0, 0), Vector2(-10, -26), Vector2(300, 58))
	panel.add_child(tab)
	Ui.backdrop(tab, Ui.slant(accent, Color(0, 0, 0, 0), Ui.SKEW, 0, 8.0))
	var tl := Ui.lbl(title, 30, Ui.INK, true)
	Game.place(tl, Vector2(0, 0), Vector2(28, 6), Vector2(260, 46))
	tab.add_child(tl)
	var stripes := Ui.glyph("stripes", 10, Color(accent.r, accent.g, accent.b, 0.8))
	Game.place(stripes, Vector2(0, 0), Vector2(300, -14), Vector2(80, 30))
	panel.add_child(stripes)
	if closable:
		var close := Ui.btn("", "ghost", 18, Vector2(56, 50))
		Game.place(close, Vector2(1, 0), Vector2(-72, 14), Vector2(56, 50))
		Ui.icon_in(close, "close", 22)
		close.pressed.connect(func(): mod.visible = false)
		panel.add_child(close)
	return [mod, panel]


func _build_buy() -> void:
	var r := _modal(Vector2(1180, 630), "LOJA", Ui.LIME)
	buy_modal = r[0]
	var panel: Control = r[1]
	buy_money = Ui.lbl("$0", 40, Ui.MONEY, true)
	buy_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Game.place(buy_money, Vector2(1, 0), Vector2(-420, 12), Vector2(330, 54))
	panel.add_child(buy_money)
	var th := Ui.hbox(8)
	Game.place(th, Vector2(0, 0), Vector2(330, 22), Vector2(300, 36))
	panel.add_child(th)
	th.add_child(Ui.glyph("clock", 20, Ui.MUTED))
	buy_time = Ui.lbl("", 18, Ui.MUTED, true)
	th.add_child(buy_time)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	Game.place(grid, Vector2(0, 0), Vector2(28, 78), Vector2(1124, 380))
	panel.add_child(grid)
	for id in Game.WEAPON_ORDER:
		grid.add_child(_buy_card(id))

	var gl := Ui.lbl("EQUIPAMENTO", 16, Ui.MUTED, true)
	Game.place(gl, Vector2(0, 0), Vector2(30, 456), Vector2(400, 24))
	panel.add_child(gl)
	var gl2 := Ui.lbl("ate %d granadas" % Game.MAX_NADES, 14, Ui.DIM, true)
	Game.place(gl2, Vector2(0, 0), Vector2(180, 458), Vector2(300, 22))
	panel.add_child(gl2)
	var gear := Ui.hbox(13)
	Game.place(gear, Vector2(0, 0), Vector2(28, 486), Vector2(1124, 120))
	panel.add_child(gear)
	gear.add_child(_gear_card("armor"))
	for id in Game.NADE_ORDER:
		gear.add_child(_gear_card(id))


func _buy_card(id: String) -> Button:
	var b := Ui.btn("", "secondary", 20, Vector2(270, 180))
	b.pressed.connect(_on_buy.bind(id))
	var v := Ui.vbox(2)
	Game.place(v, Vector2(0, 0), Vector2(18, 10), Vector2(234, 164))
	b.add_child(v)
	var head := Ui.hbox(6)
	v.add_child(head)
	var name_l := Ui.lbl(str(Game.WEAPONS[id]["name"]).to_upper(), 19, Ui.TEXT, true)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	head.add_child(name_l)
	var price: int = int(Game.WEAPONS[id]["price"])
	var price_l := Ui.lbl("GRATIS" if price == 0 else Ui.money(price), 19, Ui.MONEY, true)
	head.add_child(price_l)
	var art := Control.new()
	art.custom_minimum_size = Vector2(234, 66)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art)
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.add_child(tr)
	var stats := Ui.vbox(2)
	v.add_child(stats)
	var w: Dictionary = Game.WEAPONS[id]
	var vals := {"DANO": float(w["damage"]) * int(w["pellets"]) / 115.0, "CADENCIA": float(w["rate"]) / 8.5,
		"ALCANCE": float(w["range"]) / Game.MAX_RANGE}
	for k in vals:
		var row := Ui.hbox(8)
		stats.add_child(row)
		var kl := Ui.lbl(k, 11, Ui.MUTED, true)
		kl.custom_minimum_size = Vector2(70, 0)
		row.add_child(kl)
		var pb := ProgressBar.new()
		pb.show_percentage = false
		pb.max_value = 1.0
		pb.value = clampf(vals[k], 0.06, 1.0)
		pb.custom_minimum_size = Vector2(150, 6)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pb.add_theme_stylebox_override("fill", Ui.flat(Ui.TEXT, Color(0, 0, 0, 0), 0, 1, 0))
		pb.add_theme_stylebox_override("background", Ui.flat(Color(1, 1, 1, 0.1), Color(0, 0, 0, 0), 0, 1, 0))
		row.add_child(pb)
	var tag := _card_tag(b)
	buy_cards[id] = {"button": b, "price": price_l, "icon": tr, "tag": tag, "name": name_l, "cost": price, "kind": "weapon"}
	return b


## Colete e granadas: cartao baixo com icone, nome, preco e quantidade.
func _gear_card(id: String) -> Button:
	var b := Ui.btn("", "secondary", 20, Vector2(214, 116))
	b.pressed.connect(_on_buy.bind(id))
	var h := Ui.hbox(8)
	Game.place(h, Vector2(0, 0), Vector2(12, 10), Vector2(192, 96))
	b.add_child(h)
	var icon: Control
	if id == "armor":
		icon = Ui.glyph("shield", 52, Color(0.45, 0.7, 1.0))
		icon.custom_minimum_size = Vector2(64, 64)
	else:
		var tr := TextureRect.new()
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.custom_minimum_size = Vector2(64, 76)
		icon = tr
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(icon)
	var v := Ui.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var nm := "COLETE" if id == "armor" else str(Game.NADES[id]["name"]).to_upper()
	var name_l := Ui.lbl(nm, 18, Ui.TEXT, true)
	v.add_child(name_l)
	var cost: int = Game.ARMOR_PRICE if id == "armor" else int(Game.NADES[id]["price"])
	var price_l := Ui.lbl(Ui.money(cost), 18, Ui.MONEY, true)
	v.add_child(price_l)
	var info := Ui.lbl("+50 protecao" if id == "armor" else "0/%d" % int(Game.NADES[id]["max"]), 13, Ui.MUTED, true)
	v.add_child(info)
	var tag := _card_tag(b)
	buy_cards[id] = {"button": b, "price": price_l, "icon": icon, "tag": tag, "name": name_l, "cost": cost,
		"kind": "armor" if id == "armor" else "nade", "info": info}
	return b


func _card_tag(b: Button) -> Label:
	var tag := Ui.lbl("", 13, Ui.INK, true)
	tag.add_theme_stylebox_override("normal", Ui.slant(Ui.LIME, Color(0, 0, 0, 0), Ui.SKEW, 0, 4.0))
	Game.place(tag, Vector2(1, 0), Vector2(-112, -12), Vector2(104, 26))
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.visible = false
	b.add_child(tag)
	return tag


## Botoes de granada (coluna no canto direito) + tela branca da flash.
func _build_nades() -> void:
	var i := 0
	for t in Game.NADE_ORDER:
		var b := Ui.btn("", "secondary", 16, Vector2(76, 62))
		Game.place(b, Vector2(1, 1), Vector2(-100, -294 - i * 70), Vector2(80, 64))
		b.visible = false
		var tr := TextureRect.new()
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Game.place(tr, Vector2(0, 0), Vector2(8, 6), Vector2(52, 52))
		b.add_child(tr)
		var cl := Ui.lbl("", 16, Ui.LIME, true)
		cl.add_theme_constant_override("outline_size", 4)
		cl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		Game.place(cl, Vector2(1, 1), Vector2(-26, -26), Vector2(22, 22))
		b.add_child(cl)
		root.add_child(b)
		nade_btns[t] = {"button": b, "icon": tr, "count": cl}
		i += 1
	nade_hint = Ui.lbl("", 20, Ui.TEXT, true)
	nade_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nade_hint.add_theme_constant_override("outline_size", 6)
	nade_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	nade_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.place(nade_hint, Vector2(0.5, 0), Vector2(-400, 118), Vector2(800, 30))
	root.add_child(nade_hint)
	flash_rect = ColorRect.new()
	flash_rect.color = Color(1, 1, 1, 1)
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.modulate.a = 0.0
	root.add_child(flash_rect)


## Texto de ajuda da mira de granada ("" apaga). dur > 0: some sozinho.
func show_nade_hint(text: String, dur := 0.0) -> void:
	nade_hint.text = text
	nade_hint.modulate.a = 1.0
	_nade_hint_t = dur


func _nade_at(p: Vector2) -> String:
	for t in nade_btns:
		var b: Button = nade_btns[t]["button"]
		if b.is_visible_in_tree() and b.get_global_rect().grow(6).has_point(p):
			return t
	return ""


## Granadas: encosta no botao e arrasta ate onde quer que caia; soltar em cima de um botao cancela.
func _input(event: InputEvent) -> void:
	if m == null or m.local_char == null:
		return
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			var t := _nade_at(e.position)
			if t != "" and m.nade_aim == "":
				m.begin_nade_aim(t, e.position, e.index)
				get_viewport().set_input_as_handled()
		elif m.nade_aim != "" and e.index == m.nade_aim_ptr:
			var back := _nade_at(e.position) != ""
			m.end_nade_aim(not back)
			if back:
				show_nade_hint("Arraste o dedo ate onde a granada deve cair", 2.0)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if m.nade_aim != "" and d.index == m.nade_aim_ptr:
			m.move_nade_aim(d.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed and m.nade_aim == "":
			var t := _nade_at(mb.position)
			if t != "":
				m.begin_nade_aim(t, mb.position, -2)
				_nade_mouse_btn = true
				get_viewport().set_input_as_handled()
		elif not mb.pressed and _nade_mouse_btn:
			_nade_mouse_btn = false
			# arrastou para fora do botao e soltou: lanca; so clicou: continua mirando ate o proximo clique
			if m.nade_aim != "" and _nade_at(mb.position) == "":
				m.move_nade_aim(mb.position)
				m.end_nade_aim(true)
				get_viewport().set_input_as_handled()


## Cegado pela flash: tela branca que dura `dur` segundos e some no fim.
func flashbang(dur: float) -> void:
	if _flash_tw:
		_flash_tw.kill()
	flash_rect.modulate.a = 1.0
	_flash_tw = flash_rect.create_tween()
	_flash_tw.tween_interval(dur * 0.55)
	_flash_tw.tween_property(flash_rect, "modulate:a", 0.0, dur * 0.45).set_ease(Tween.EASE_IN)


func _update_nades() -> void:
	var c: Character = m.local_char
	for t in nade_btns:
		var d: Dictionary = nade_btns[t]
		var n: int = int(c.nades.get(t, 0)) if c and c.alive else 0
		var b: Button = d["button"]
		b.visible = n > 0
		if n > 0:
			(d["count"] as Label).text = str(n)
			var tr: TextureRect = d["icon"]
			if tr.texture == null:
				tr.texture = Icons.get_icon(t, false)


func _build_score() -> void:
	var r := _modal(Vector2(1040, 560), "PLACAR", Ui.TEXT)
	score_modal = r[0]
	var panel: Control = r[1]
	var cols := Ui.hbox(20)
	Game.place(cols, Vector2(0, 0), Vector2(26, 70), Vector2(988, 470))
	panel.add_child(cols)
	for t in 2:
		var col := Ui.vbox(4)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(col)
		var head := Control.new()
		head.custom_minimum_size = Vector2(0, 64)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(head)
		var tc: Color = Game.TEAM_COLORS[t]
		Ui.backdrop(head, Ui.slant(Color(tc.r, tc.g, tc.b, 0.18), Color(0, 0, 0, 0), Ui.SKEW, 0, 8.0, tc))
		var hl := Ui.lbl(str(Game.TEAM_NAMES[t]), 26, tc, true)
		Game.place(hl, Vector2(0, 0), Vector2(24, 10), Vector2(300, 44))
		head.add_child(hl)
		var sc := Ui.lbl("0", 40, Ui.TEXT, true)
		sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		Game.place(sc, Vector2(1, 0), Vector2(-120, 4), Vector2(96, 54))
		head.add_child(sc)
		score_heads.append(sc)
		var legend := _score_row(["JOGADOR", "A", "M", "$"], Ui.MUTED, 13, false)
		col.add_child(legend)
		var rows := Ui.vbox(4)
		col.add_child(rows)
		score_cols.append(rows)


func _score_row(cells: Array, col: Color, fs: int, display_name := true) -> HBoxContainer:
	var h := Ui.hbox(8)
	h.custom_minimum_size = Vector2(0, 30 if fs < 18 else 52)
	var widths := [0, 50, 50, 92]
	for i in cells.size():
		var l := Ui.lbl(str(cells[i]), fs, col, i > 0 or display_name)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if i == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
		else:
			l.custom_minimum_size = Vector2(widths[i], 0)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(l)
	return h


func _build_pause() -> void:
	var r := _modal(Vector2(480, 330), "PAUSA", Ui.TEXT)
	pause_modal = r[0]
	var panel: Control = r[1]
	var v := Ui.vbox(16, BoxContainer.ALIGNMENT_CENTER)
	Game.place(v, Vector2(0, 0), Vector2(60, 70), Vector2(360, 230))
	panel.add_child(v)
	var cont := Ui.btn("CONTINUAR", "primary", 28, Vector2(360, 78))
	cont.pressed.connect(func(): pause_modal.visible = false)
	v.add_child(cont)
	var quit := Ui.btn("SAIR DA PARTIDA", "danger", 24, Vector2(360, 70))
	quit.pressed.connect(func(): m.leave_match())
	v.add_child(quit)


func _build_end() -> void:
	var r := _modal(Vector2(760, 440), "FIM DE JOGO", Ui.LIME, false)
	end_modal = r[0]
	var panel: Control = r[1]
	var v := Ui.vbox(10, BoxContainer.ALIGNMENT_CENTER)
	Game.place(v, Vector2(0, 0), Vector2(40, 50), Vector2(680, 370))
	panel.add_child(v)
	end_title = Ui.lbl("", 96, Ui.LIME, true)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_title)
	end_score = Ui.lbl("", 34, Ui.TEXT, true)
	end_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_score)
	end_mvp = Ui.lbl("", 20, Ui.AMBER, true)
	end_mvp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_mvp)
	var h := Ui.hbox(16, BoxContainer.ALIGNMENT_CENTER)
	h.custom_minimum_size = Vector2(0, 90)
	v.add_child(h)
	if not Net.is_online() or Net.is_host():
		var again := Ui.btn("JOGAR DE NOVO" if not Net.is_online() else "VOLTAR A SALA", "primary", 26, Vector2(300, 76))
		again.pressed.connect(func(): m.restart_match())
		h.add_child(again)
	var menu := Ui.btn("MENU", "secondary", 24, Vector2(200, 76))
	menu.pressed.connect(func(): m.leave_match())
	h.add_child(menu)


# ================================================================== acoes
func context_action() -> String:
	var c: Character = m.local_char
	if c == null or not c.alive:
		return ""
	if m.planting_slot == c.slot or m.defusing_slot == c.slot:
		return "cancel"
	if c.has_bomb and m.phase == Defs.Phase.LIVE and m.map.site_at(c.position) != "":
		return "plant"
	if c.team == Game.TEAM_DEF and m.phase == Defs.Phase.PLANTED and c.position.distance_to(m.bomb_pos) < 1.8:
		return "defuse"
	return ""


func _on_action_pressed() -> void:
	var a := context_action()
	if a != "":
		m.request_action(a)


func _on_buy(id: String) -> void:
	m.request_action("buy:" + id)


func toggle_buy() -> void:
	if m.buy_open() and m.local_char and m.local_char.alive:
		buy_modal.visible = not buy_modal.visible
		if buy_modal.visible:
			_refresh_buy()
	else:
		buy_modal.visible = false


func toggle_scoreboard() -> void:
	score_modal.visible = not score_modal.visible
	if score_modal.visible:
		_fill_score()


func toggle_pause() -> void:
	pause_modal.visible = not pause_modal.visible


func damage_flash() -> void:
	_flash = 0.55


func hit_marker(heavy := false) -> void:
	_hit_t = 0.22
	hitmark.color = Ui.RED if heavy else Color.WHITE


## Mensagem de radio de um aliado (chamada tatica). Some sozinha depois de alguns segundos.
func radio(text: String) -> void:
	var row := Ui.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag := Ui.lbl("RADIO", 15, Ui.AMBER, true)
	tag.add_theme_constant_override("outline_size", 5)
	tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	row.add_child(tag)
	var l := Ui.lbl(text, 16, Ui.TEXT)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	row.add_child(l)
	radio_box.add_child(row)
	while radio_box.get_child_count() > 3:
		var old := radio_box.get_child(0)
		radio_box.remove_child(old)
		old.queue_free()
	row.modulate.a = 0.0
	var tw := row.create_tween()
	tw.tween_property(row, "modulate:a", 1.0, 0.2)
	tw.tween_interval(5.5)
	tw.tween_property(row, "modulate:a", 0.0, 0.6)
	tw.tween_callback(row.queue_free)


func banner(title: String, sub: String, col: Color, dur := 2.0) -> void:
	banner_w.show_banner(title, sub, col, dur)


func on_round_start(rn: int, carrier_slot: int) -> void:
	var c: Character = m.local_char
	var sub := ""
	if c:
		if c.team == Game.TEAM_ATK:
			sub = "VOCE ESTA COM A C4 - plante no A ou B" if carrier_slot == c.slot else "Plante a C4 no bombsite A ou B"
		else:
			sub = "Impeca o atentado: defenda os bombsites A e B"
	banner("RODADA %d" % rn, sub, Ui.TEXT, 2.6)
	end_modal.visible = false
	if c and c.alive and c.money >= 1250:
		buy_modal.visible = false


func on_round_end(winner: int, reason: String) -> void:
	var reasons := {"elim": "Time adversario eliminado", "time": "Tempo esgotado", "bomb": "A C4 explodiu",
		"defuse": "C4 desarmada"}
	var title := "VITORIA" if winner == m.local_team else "DERROTA"
	var who := "Os terroristas venceram" if winner == Game.TEAM_ATK else "A policia venceu"
	banner(title, "%s  -  %s" % [who, reasons.get(reason, "")], Game.TEAM_COLORS[winner], 3.5)
	buy_modal.visible = false


func on_kill(killer: Character, victim: Character, widx: int, streak: int) -> void:
	if victim == null:
		return
	_add_feed(killer, victim, widx)
	if killer == m.local_char and victim.team != m.local_team:
		var reward := 300
		if widx < Game.WEAPON_ORDER.size():
			reward = int(Game.WEAPONS[Game.WEAPON_ORDER[maxi(widx, 0)]]["reward"])
		_money_pop(reward)
		hit_marker(true)
		if _streak_names.has(streak):
			banner(_streak_names[streak], "", Ui.LIME, 1.4)
	if victim == m.local_char:
		banner("ABATIDO", "por " + (killer.display_name if killer else "explosao"), Ui.RED, 2.2)
		buy_modal.visible = false


func _add_feed(killer: Character, victim: Character, widx: int) -> void:
	var row := Ui.hbox(0, BoxContainer.ALIGNMENT_END)
	row.custom_minimum_size = Vector2(0, 40)
	var mine: bool = killer == m.local_char or victim == m.local_char
	var bg := Ui.slant(Color(0.03, 0.04, 0.05, 0.78), Ui.LIME if mine else Color(0, 0, 0, 0), Ui.SKEW, 2 if mine else 0, 6.0)
	var h := Ui.hbox(10, BoxContainer.ALIGNMENT_CENTER)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", bg)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_END
	pc.add_child(h)
	row.add_child(pc)
	if killer:
		h.add_child(Ui.lbl(killer.display_name, 19, Game.TEAM_COLORS[killer.team], true))
		var nw := Game.WEAPON_ORDER.size()
		var wid: String = Game.WEAPON_ORDER[clampi(widx, 0, nw - 1)]
		var tex: Texture2D
		if widx >= nw:
			wid = Game.NADE_ORDER[clampi(widx - nw, 0, Game.NADE_ORDER.size() - 1)]
			tex = Icons.get_icon(wid)
		else:
			tex = Icons.for_weapon(wid, killer.team)
		if tex:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(clampf(tex.get_width() * 24.0 / maxf(tex.get_height(), 1.0), 30, 96), 24)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(tr)
		else:
			h.add_child(Ui.lbl(wid.to_upper(), 14, Ui.MUTED, true))
	else:
		h.add_child(Ui.glyph("c4", 24, Ui.RED))
	h.add_child(Ui.lbl(victim.display_name, 19, Game.TEAM_COLORS[victim.team], true))
	killfeed.add_child(row)
	if killfeed.get_child_count() > 5:
		killfeed.get_child(0).queue_free()
	row.modulate.a = 0.0
	var tw := row.create_tween()
	tw.tween_property(row, "modulate:a", 1.0, 0.15)
	tw.tween_interval(5.5)
	tw.tween_property(row, "modulate:a", 0.0, 0.6)
	tw.tween_callback(row.queue_free)


func _money_pop(amount: int) -> void:
	lbl_money_pop.text = "+" + Ui.money(amount)
	lbl_money_pop.modulate.a = 1.0
	lbl_money_pop.position.y = lbl_money.position.y + 2
	var tw := lbl_money_pop.create_tween()
	tw.tween_property(lbl_money_pop, "position:y", lbl_money.position.y - 26, 1.2).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(lbl_money_pop, "modulate:a", 0.0, 1.2).set_delay(0.5)


func on_match_end(winner: int) -> void:
	var win: bool = winner == m.local_team
	end_title.text = "VITORIA" if win else "DERROTA"
	end_title.add_theme_color_override("font_color", Ui.LIME if win else Ui.RED)
	var mvp: Character = null
	for c in m.chars:
		if mvp == null or c.kills > mvp.kills:
			mvp = c
	end_score.text = "%s  %d  x  %d  %s" % [Game.TEAM_SHORT[0], m.score[0], m.score[1], Game.TEAM_SHORT[1]]
	end_mvp.text = "MVP  %s  -  %d abates" % [mvp.display_name, mvp.kills] if mvp else ""
	end_modal.visible = true
	buy_modal.visible = false
	Sfx.ui("round_win" if win else "round_lose")


func _fill_score() -> void:
	for t in 2:
		score_heads[t].text = str(m.score[t])
		for ch in score_cols[t].get_children():
			ch.queue_free()
	var list: Array = m.chars.duplicate()
	list.sort_custom(func(a: Character, b: Character): return a.kills > b.kills)
	for c: Character in list:
		var me: bool = c == m.local_char
		var col: Color = Ui.TEXT if c.alive else Ui.DIM
		var money_txt: String = Ui.money(c.money) if c.team == m.local_team else "-"
		var row := _score_row([c.display_name, c.kills, c.deaths, money_txt], col, 21)
		var bg := Ui.slant(Color(1, 1, 1, 0.07) if me else Color(1, 1, 1, 0.025), Ui.LIME if me else Color(0, 0, 0, 0), Ui.SKEW, 2 if me else 0, 6.0)
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", bg)
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var inner := Ui.hbox(8)
		pc.add_child(inner)
		var g := Ui.glyph("skull" if not c.alive else ("bot" if c.is_bot else "person"), 18,
			Ui.DIM if not c.alive else Game.TEAM_COLORS[c.team])
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inner.add_child(g)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_child(row)
		var mcol: Color = Ui.MONEY if c.team == m.local_team else Ui.MUTED
		(row.get_child(3) as Label).add_theme_color_override("font_color", mcol if c.alive else Ui.DIM)
		score_cols[c.team].add_child(pc)


func _refresh_buy() -> void:
	var c: Character = m.local_char
	if c == null:
		return
	buy_money.text = Ui.money(c.money)
	var left: float = Defs.BUY_TIME - (Defs.ROUND_TIME - m.phase_time) if m.phase == Defs.Phase.LIVE else m.phase_time + Defs.BUY_TIME
	buy_time.text = "TEMPO DE COMPRA  %s" % Game.fmt_time(left)
	for id in buy_cards:
		var d: Dictionary = buy_cards[id]
		var b: Button = d["button"]
		var cost: int = d["cost"]
		var owned := false
		var blocked := false
		match str(d["kind"]):
			"armor":
				owned = c.armor >= Game.ARMOR_AMOUNT - 0.5
			"nade":
				var have := int(c.nades[id])
				var mx := int(Game.NADES[id]["max"])
				owned = have >= mx
				blocked = c.nade_count() >= Game.MAX_NADES
				(d["info"] as Label).text = "%d/%d" % [have, mx]
			_:
				owned = c.weapon_id == id
		var afford: bool = c.money >= cost
		b.disabled = owned or blocked or not afford
		var tag: Label = d["tag"]
		tag.visible = owned
		tag.text = "CHEIO" if d["kind"] == "nade" else "EQUIPADO"
		(d["price"] as Label).visible = not owned
		(d["price"] as Label).add_theme_color_override("font_color", Ui.MONEY if afford else Ui.RED)
		b.modulate = Color.WHITE if ((afford and not blocked) or owned) else Color(1, 1, 1, 0.55)
		if d["kind"] == "weapon":
			var tr := d["icon"] as TextureRect
			if tr.texture == null:
				tr.texture = Icons.for_weapon(id, c.team, false)
		elif d["kind"] == "nade":
			var tn := d["icon"] as TextureRect
			if tn.texture == null:
				tn.texture = Icons.get_icon(id, false)


func _on_icons_ready() -> void:
	if buy_modal.visible:
		_refresh_buy()


# ================================================================== atualizacao
func _process(delta: float) -> void:
	if _nade_hint_t > 0.0:
		_nade_hint_t -= delta
		nade_hint.modulate.a = clampf(_nade_hint_t / 0.4, 0.0, 1.0)
		if _nade_hint_t <= 0.0:
			nade_hint.text = ""
	var c: Character = m.local_char
	score_bar.queue_redraw()
	vitals.queue_redraw()
	weapon_panel.queue_redraw()

	# objetivo
	if c:
		var txt := ""
		if m.phase == Defs.Phase.WAITING:
			txt = "Aguardando jogadores..."
		elif m.phase == Defs.Phase.FREEZE:
			txt = "Prepare-se e compre equipamento"
		elif m.phase == Defs.Phase.PLANTED:
			txt = "Proteja a C4 no " + m.bomb_site if c.team == Game.TEAM_ATK else "DESARME A C4 NO " + m.bomb_site
		elif c.team == Game.TEAM_ATK:
			if c.has_bomb:
				txt = "Voce esta com a C4: plante no A ou B"
			elif m.bomb_mode == Defs.BombMode.DROPPED:
				txt = "C4 no chao! Recupere"
			else:
				txt = "Escolte a C4 ate o A ou B"
		else:
			txt = "Defenda os bombsites A e B"
		obj_text.text = txt
		var urgent: bool = m.phase == Defs.Phase.PLANTED or (c.team == Game.TEAM_ATK and m.bomb_mode == Defs.BombMode.DROPPED)
		obj_text.add_theme_color_override("font_color", Ui.RED if urgent else Ui.TEXT)
		obj_glyph.modulate.a = 0.55 + 0.45 * absf(sin(m.time_now * 5.0)) if urgent else 1.0

	# dica de controles so nas primeiras rodadas
	if m.round_no <= 1 and m.phase == Defs.Phase.LIVE:
		hint.text = "Esquerda anda, direita mira. Inimigo na zona vermelha = tiro automatico.\nPare para atirar: correndo, o tiro espalha. Granadas: arraste do botao ate o ponto (PC: segure G F C V e mire)."
		hint.modulate.a = 1.0
	else:
		hint.modulate.a = move_toward(hint.modulate.a, 0.0, delta)

	var buyable: bool = m.buy_open() and c != null and c.alive
	btn_buy.visible = buyable
	if buyable:
		var left: float = Defs.BUY_TIME - (Defs.ROUND_TIME - m.phase_time) if m.phase == Defs.Phase.LIVE else m.phase_time + Defs.BUY_TIME
		lbl_buy_time.text = Game.fmt_time(left)
	if not buyable and buy_modal.visible:
		buy_modal.visible = false
	if buy_modal.visible and Engine.get_process_frames() % 6 == 0:
		_refresh_buy()

	if c:

		lbl_money.text = Ui.money(c.money)
		_update_nades()
		var alive := c.alive
		move_stick.visible = alive
		aim_stick.visible = alive
		btn_reload.visible = alive
		weapon_panel.visible = alive
		vitals.visible = alive
		lbl_money.visible = alive or m.buy_open()
		var spec: Character = m.get_char(m.spectate_slot)
		spec_box.visible = not alive and spec != null and m.phase != Defs.Phase.MATCH_END
		if spec:
			spec_name.text = spec.display_name
			spec_name.add_theme_color_override("font_color", Game.TEAM_COLORS[spec.team])
		var act := context_action()
		btn_action.visible = act != "" and alive
		if btn_action.visible:
			var al: Label = btn_action.find_child("Text", true, false)
			al.text = {"plant": "PLANTAR", "defuse": "DESARMAR", "cancel": "CANCELAR"}.get(act, "")
			if act != _last_act:
				_last_act = act
				action_glyph.kind = "close" if act == "cancel" else "c4"
				Ui.set_kind(btn_action, "danger" if act == "cancel" else "primary")
				var col: Color = Color.WHITE if act == "cancel" else Ui.INK
				al.add_theme_color_override("font_color", col)
				action_glyph.color = col
			btn_action.pivot_offset = btn_action.size * 0.5
			if act != "cancel":
				var k := 1.0 + 0.04 * sin(m.time_now * 8.0)
				btn_action.scale = Vector2(k, k)

	# progresso de plantar/desarmar
	var show_prog := false
	if c and m.planting_slot >= 0 and m.planting_slot == c.slot:
		show_prog = true
		prog_bar.value = m.plant_prog / Defs.PLANT_TIME
		prog_label.text = "PLANTANDO A C4  -  NAO SE MEXA"
	elif c and m.defusing_slot >= 0 and m.defusing_slot == c.slot:
		show_prog = true
		prog_bar.value = m.defuse_prog / Defs.DEFUSE_TIME
		prog_label.text = "DESARMANDO  -  NAO SE MEXA"
	elif m.defusing_slot >= 0 and m.local_team == Game.TEAM_DEF:
		show_prog = true
		prog_bar.value = m.defuse_prog / Defs.DEFUSE_TIME
		prog_label.text = "ALIADO DESARMANDO"
	prog_box.visible = show_prog

	# vinheta de dano / vida baixa
	_flash = maxf(0.0, _flash - delta * 1.6)
	var low := 0.0
	if c and c.alive and c.hp < 35.0:
		low = 0.35 + 0.2 * sin(m.time_now * 5.0)
	vignette.modulate.a = clampf(maxf(_flash, low), 0.0, 1.0)

	if _hit_t > 0.0:
		_hit_t -= delta
		hitmark.modulate.a = clampf(_hit_t / 0.22, 0.0, 1.0)
		var s := 1.0 + (1.0 - hitmark.modulate.a) * 0.4
		hitmark.pivot_offset = hitmark.size * 0.5
		hitmark.scale = Vector2(s, s)
	else:
		hitmark.modulate.a = 0.0

	if score_modal.visible and Engine.get_process_frames() % 30 == 0:
		_fill_score()


# ================================================================== widgets desenhados
static func seg(ci: CanvasItem, x: float, y: float, w: float, h: float, col: Color, k := -1.0) -> void:
	if k < 0.0:
		k = h * Ui.SKEW
	ci.draw_colored_polygon(PackedVector2Array([Vector2(x + k, y), Vector2(x + w, y), Vector2(x + w - k, y + h), Vector2(x, y + h)]), col)


static func text(ci: CanvasItem, s: String, x: float, cy: float, w: float, fs: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = null) -> void:
	if font == null:
		font = Ui.display()
	var base := cy + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	ci.draw_string(font, Vector2(x + 1, base + 2), s, align, w, fs, Color(0, 0, 0, 0.5 * col.a))
	ci.draw_string(font, Vector2(x, base), s, align, w, fs, col)


class ScoreBar extends Control:
	var hud: Hud

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var m = hud.m
		var h := 58.0
		var t0: Color = Game.TEAM_COLORS[0]
		var t1: Color = Game.TEAM_COLORS[1]
		# blocos dos times
		Hud.seg(self, 0, 0, 210, h, Ui.PANEL)
		Hud.seg(self, 4, h - 5, 204, 5, t0)
		Hud.seg(self, 350, 0, 210, h, Ui.PANEL)
		Hud.seg(self, 352, h - 5, 204, 5, t1)
		Hud.text(self, str(Game.TEAM_SHORT[0]), 26, 20, 80, 15, Color(t0.r, t0.g, t0.b, 0.85))
		Hud.text(self, str(m.score[0]), 60, 28, 126, 44, t0, HORIZONTAL_ALIGNMENT_RIGHT)
		Hud.text(self, str(Game.TEAM_SHORT[1]), 448, 20, 80, 15, Color(t1.r, t1.g, t1.b, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
		Hud.text(self, str(m.score[1]), 372, 28, 126, 44, t1)
		# relogio
		var planted: bool = m.phase == Defs.Phase.PLANTED
		var center_col := Color(0.015, 0.02, 0.03, 0.94)
		if planted:
			var p := 0.55 + 0.45 * absf(sin(m.time_now * (4.0 + 8.0 * (1.0 - m.bomb_time / Defs.BOMB_TIME))))
			center_col = Color(Ui.RED.r * p, Ui.RED.g * p, Ui.RED.b * p, 0.95)
		Hud.seg(self, 200, -4, 160, h + 8, center_col)
		var tcol := Ui.TEXT
		var ttxt: String = Game.fmt_time(m.phase_time)
		if m.phase == Defs.Phase.FREEZE:
			tcol = Ui.AMBER
		if planted:
			ttxt = Game.fmt_time(m.bomb_time)
			tcol = Color.WHITE
		Hud.text(self, ttxt, 200, 26, 160, 38, tcol, HORIZONTAL_ALIGNMENT_CENTER)
		# aba da rodada
		Hud.seg(self, 214, h + 4, 132, 24, Ui.PANEL)
		var sub: String = ("C4  -  BOMBSITE " + str(m.bomb_site)) if planted else ("RODADA %d  /  MD%d" % [m.round_no, m.rounds_to_win * 2 - 1])
		Hud.text(self, sub, 214, h + 16, 132, 13, Ui.RED if planted else Ui.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		# jogadores vivos (pips)
		for t in 2:
			var total := 0
			var alive := 0
			for c in m.chars:
				if c.team == t:
					total += 1
					if c.alive:
						alive += 1
			var tc: Color = Game.TEAM_COLORS[t]
			for i in total:
				var col := tc if i < alive else Color(1, 1, 1, 0.14)
				var x := 186.0 - (i + 1) * 17.0 if t == 0 else 370.0 + i * 17.0
				Hud.seg(self, x, h + 8, 13, 11, col)


class Vitals extends Control:
	var hud: Hud
	var _ghost := 100.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Character = hud.m.local_char
		if c == null:
			return
		var hp := clampf(c.hp, 0.0, Game.MAX_HP)
		_ghost = maxf(hp, move_toward(_ghost, hp, get_process_delta_time() * 40.0))
		Hud.seg(self, 0, 0, size.x, size.y, Ui.PANEL)
		var hcol := Ui.LIME if hp > 50.0 else (Ui.AMBER if hp > 25.0 else Ui.RED)
		# cruz
		var cx := 30.0
		var cy := 30.0
		draw_rect(Rect2(cx - 4, cy - 11, 8, 22), hcol)
		draw_rect(Rect2(cx - 11, cy - 4, 22, 8), hcol)
		Hud.text(self, "%d" % ceili(hp), 50, 30, 90, 40, hcol)
		# barra segmentada
		var x0 := 140.0
		var w := size.x - x0 - 22.0
		var n := 10
		var gap := 4.0
		var sw := (w - gap * (n - 1)) / n
		for i in n:
			var lo := i * 10.0
			var x := x0 + i * (sw + gap)
			Hud.seg(self, x, 18, sw, 24, Color(1, 1, 1, 0.08))
			var gf := clampf((_ghost - lo) / 10.0, 0.0, 1.0)
			if gf > 0.0:
				Hud.seg(self, x, 18, sw * gf, 24, Color(1, 1, 1, 0.55), 4.8)
			var f := clampf((hp - lo) / 10.0, 0.0, 1.0)
			if f > 0.0:
				Hud.seg(self, x, 18, sw * f, 24, hcol, 4.8)
		# colete
		var acol := Color(0.45, 0.72, 1.0)
		var ar := clampf(c.armor, 0.0, Game.ARMOR_AMOUNT)
		var sx := 30.0
		var sy := 62.0
		draw_colored_polygon(PackedVector2Array([Vector2(sx, sy - 9), Vector2(sx + 8, sy - 6), Vector2(sx + 7, sy + 2),
			Vector2(sx, sy + 9), Vector2(sx - 7, sy + 2), Vector2(sx - 8, sy - 6)]), acol if ar > 0.5 else Ui.DIM)
		Hud.text(self, "%d" % roundi(ar), 50, 62, 80, 18, acol if ar > 0.5 else Ui.DIM)
		Hud.seg(self, x0, 56, w, 10, Color(1, 1, 1, 0.08))
		if ar > 0.5:
			Hud.seg(self, x0, 56, w * ar / Game.ARMOR_AMOUNT, 10, acol)


class WeaponPanel extends Control:
	var hud: Hud
	var icon: TextureRect
	var _icon_key := ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon = TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(26, 10)
		icon.size = Vector2(150, 50)
		add_child(icon)

	func _draw() -> void:
		var c: Character = hud.m.local_char
		if c == null:
			return
		var w := c.weapon()
		var key := WeaponModels.key_for(c.weapon_id, c.team)
		if key != _icon_key or icon.texture == null:
			icon.texture = Icons.get_icon(key, true)
			_icon_key = key
		Hud.seg(self, 0, 0, size.x, size.y, Ui.PANEL)
		var mag := int(w["mag"])
		var low := c.ammo <= int(ceil(mag * 0.25))
		var name_txt := str(w["name"]).to_upper()
		if c.reloading:
			name_txt = "RECARREGANDO"
		Hud.text(self, name_txt, 28, 76, 170, 15, Ui.AMBER if c.reloading else Ui.MUTED)
		var acol := Ui.RED if (low and not c.reloading) else Ui.TEXT
		Hud.text(self, "--" if c.reloading else str(c.ammo), 190, 34, 118, 46, acol, HORIZONTAL_ALIGNMENT_RIGHT)
		Hud.text(self, "/" + str(mag), 312, 40, 70, 20, Ui.MUTED)
		# pentes
		var x0 := 196.0
		var x1 := size.x - 24.0
		var n := mini(mag, 30)
		var gap := 2.0 if n > 15 else 4.0
		var tw := minf(10.0, (x1 - x0 - gap * (n - 1)) / n)
		for i in n:
			var filled := i < int(round(float(c.ammo) / mag * n))
			Hud.seg(self, x0 + i * (tw + gap), 66, tw, 16, (acol if filled else Color(1, 1, 1, 0.12)), 3.0)
		# mira de precisao: abre e fica ambar quando esta correndo (tiro espalha)
		var k := c.inaccuracy()
		var ctr := Vector2(size.x - 36.0, 24.0)
		var cgap := 3.0 + 10.0 * k
		var ccol := Ui.TEXT.lerp(Ui.AMBER, k)
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(ctr + d * cgap, ctr + d * (cgap + 7.0), ccol, 2.0)
		draw_circle(ctr, 1.8, ccol)
		if c.reloading:
			var total := float(w["reload"])
			var p := clampf(1.0 - c.reload_left / maxf(total, 0.01), 0.0, 1.0)
			Hud.seg(self, 6, size.y - 7, (size.x - 12) * p, 5, Ui.AMBER, 1.0)


class Banner extends Control:
	var title_l: Label
	var sub_l: Label
	var col := Color.WHITE
	var reveal := 0.0
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_l = Ui.lbl("", 64, Ui.TEXT, true)
		title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
		title_l.offset_top = 6
		title_l.offset_bottom = 80
		add_child(title_l)
		sub_l = Ui.lbl("", 20, Ui.TEXT)
		sub_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
		sub_l.offset_top = 74
		sub_l.offset_bottom = 104
		add_child(sub_l)
		modulate.a = 0.0

	func show_banner(t: String, s: String, c: Color, dur: float) -> void:
		title_l.text = t
		sub_l.text = s
		sub_l.visible = s != ""
		col = c
		_t = dur
		reveal = 0.0
		modulate.a = 1.0
		title_l.pivot_offset = Vector2(size.x * 0.5, 40)
		title_l.scale = Vector2(1.25, 1.25)
		var tw := create_tween()
		tw.tween_property(self, "reveal", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(title_l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _process(delta: float) -> void:
		if _t > 0.0:
			_t -= delta
			if _t < 0.35:
				modulate.a = maxf(0.0, _t / 0.35)
			queue_redraw()

	func _draw() -> void:
		if reveal <= 0.0:
			return
		var w := size.x * reveal
		var x := (size.x - w) * 0.5
		var h := size.y
		var light := col.get_luminance() > 0.75
		var band := Color(0.02, 0.025, 0.035, 0.82) if light else Color(col.r * 0.35, col.g * 0.35, col.b * 0.35, 0.85)
		var k := h * 0.35
		draw_colored_polygon(PackedVector2Array([Vector2(x + k, 0), Vector2(x + w, 0), Vector2(x + w - k, h), Vector2(x, h)]), band)
		# linhas de destaque
		var accent := Ui.LIME if light else col
		draw_rect(Rect2(x + k, 0, w - k, 3), accent)
		draw_rect(Rect2(x, h - 3, w - k, 3), accent)
		title_l.add_theme_color_override("font_color", Color.WHITE if light else col.lightened(0.25))
