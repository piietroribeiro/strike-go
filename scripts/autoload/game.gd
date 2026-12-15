extends Node
## Dados globais, configuracoes e utilidades (autoload "Game").

const TEAM_ATK := 0
const TEAM_DEF := 1
const TEAM_NAMES := ["TERRORISTAS", "POLICIA"]
const TEAM_SHORT := ["TR", "POL"]
const TEAM_COLORS := [Color(1.0, 0.55, 0.18), Color(0.28, 0.62, 1.0)]
const ALLY_COLOR := Color(0.36, 1.0, 0.42)
const ENEMY_COLOR := Color(1.0, 0.3, 0.35)
const ACCENT := Color(0.5, 1.0, 0.16)
const DANGER := Color(1.0, 0.3, 0.35)

const START_MONEY := 800
const MAX_MONEY := 16000
const WIN_REWARD := 3250
const LOSS_REWARD := 1900
const LOSS_STREAK_BONUS := 500
const PLANT_REWARD := 300
const ARMOR_PRICE := 650
const ARMOR_AMOUNT := 50.0
const ARMOR_ABSORB := 0.35
const MAX_HP := 100.0

## move_inacc: graus de imprecisao somados ao spread com o personagem correndo (como no CS:
## parado ou andando devagar o tiro e certeiro; correndo, espalha).
## range: alcance do tiro automatico (e da visao). Curto de proposito: a briga e de perto.
const WEAPONS := {
	"pistol": {"name": "Pistola", "price": 0, "damage": 16.0, "pellets": 1, "rate": 3.2, "mag": 12, "reload": 1.3,
		"range": 8.0, "fire_angle": 16.0, "vision_angle": 62.0, "spread": 2.5, "speed": 5.6, "move_inacc": 7.0, "reward": 300,
		"sound": "shot_pistol", "pitch": 1.0, "shake": 0.12, "length": 0.32},
	"heavy_pistol": {"name": "Pistola Pesada", "price": 700, "damage": 34.0, "pellets": 1, "rate": 1.6, "mag": 7, "reload": 1.6,
		"range": 9.0, "fire_angle": 12.0, "vision_angle": 58.0, "spread": 1.6, "speed": 5.5, "move_inacc": 12.0, "reward": 300,
		"sound": "shot_pistol", "pitch": 0.78, "shake": 0.3, "length": 0.4},
	"smg45": {"name": "SMG .45", "price": 1050, "damage": 11.0, "pellets": 1, "rate": 6.5, "mag": 25, "reload": 1.9,
		"range": 8.0, "fire_angle": 18.0, "vision_angle": 66.0, "spread": 5.0, "speed": 5.5, "move_inacc": 5.0, "reward": 600,
		"sound": "shot_smg", "pitch": 0.85, "shake": 0.12, "length": 0.48},
	"smg": {"name": "SMG", "price": 1250, "damage": 9.0, "pellets": 1, "rate": 8.5, "mag": 30, "reload": 2.0,
		"range": 7.5, "fire_angle": 18.0, "vision_angle": 66.0, "spread": 6.0, "speed": 5.4, "move_inacc": 5.0, "reward": 600,
		"sound": "shot_smg", "pitch": 1.0, "shake": 0.1, "length": 0.5},
	"shotgun": {"name": "Escopeta", "price": 1600, "damage": 8.5, "pellets": 8, "rate": 1.1, "mag": 6, "reload": 2.4,
		"range": 5.5, "fire_angle": 26.0, "vision_angle": 70.0, "spread": 13.0, "speed": 5.2, "move_inacc": 5.0, "reward": 900,
		"sound": "shot_shotgun", "pitch": 1.0, "shake": 0.45, "length": 0.7},
	"rifle": {"name": "Fuzil", "price": 2700, "damage": 14.0, "pellets": 1, "rate": 6.8, "mag": 30, "reload": 2.3,
		"range": 10.5, "fire_angle": 10.0, "vision_angle": 56.0, "spread": 2.2, "speed": 5.0, "move_inacc": 13.0, "reward": 300,
		"sound": "shot_rifle", "pitch": 1.0, "shake": 0.18, "length": 0.78},
	"dmr": {"name": "DMR", "price": 3300, "damage": 48.0, "pellets": 1, "rate": 1.9, "mag": 10, "reload": 2.6,
		"range": 12.5, "fire_angle": 7.0, "vision_angle": 46.0, "spread": 0.7, "speed": 4.8, "move_inacc": 20.0, "reward": 300,
		"sound": "shot_sniper", "pitch": 1.25, "shake": 0.32, "length": 0.9},
	"sniper": {"name": "Sniper", "price": 4200, "damage": 115.0, "pellets": 1, "rate": 0.7, "mag": 5, "reload": 3.0,
		"range": 15.5, "fire_angle": 4.0, "vision_angle": 34.0, "spread": 0.3, "speed": 4.4, "move_inacc": 26.0, "reward": 100,
		"sound": "shot_sniper", "pitch": 1.0, "shake": 0.6, "length": 1.0},
}
const WEAPON_ORDER := ["pistol", "heavy_pistol", "smg45", "smg", "shotgun", "rifle", "dmr", "sniper"]
const MAX_RANGE := 15.5

## Granadas (utilitarios). Arremesso de ate THROW_RANGE metros na direcao da mira.
const NADES := {
	"he": {"name": "Granada", "price": 300, "max": 1, "desc": "Explode e causa ate 90 de dano em volta."},
	"flash": {"name": "Flash", "price": 200, "max": 2, "desc": "Cega quem estiver olhando para ela."},
	"smoke": {"name": "Fumaca", "price": 300, "max": 1, "desc": "Nuvem que bloqueia a visao por 15 s."},
	"molotov": {"name": "Molotov", "price": 400, "max": 1, "desc": "Fogo no chao por 7 s. A fumaca apaga."},
}
const NADE_ORDER := ["he", "flash", "smoke", "molotov"]
const MAX_NADES := 4
const THROW_RANGE := 11.0

const BOT_NAMES := ["Raposa", "Trovao", "Sombra", "Falcao", "Vulto", "Zangado", "Coruja", "Neon", "Turbo",
	"Faisca", "Bala", "Ninja", "Cobra", "Lobo", "Tigre", "Furia", "Ciclone", "Pixel", "Radar", "Bigode"]
const DIFFICULTY_NAMES := ["FACIL", "NORMAL", "DIFICIL"]

# --- configuracoes persistentes ---
var player_name := "Jogador"
var difficulty := 1
var team_size := 5
var preferred_team := -1
var rounds_to_win := 5
var map_id := "porto"  # ver MapData.IDS
var quality := 1  # 0 = baixa (so sua lanterna com sombra), 1 = alta

# --- partida atual ---
var config := {}
var roster: Array = []
var last_message := ""
var preloaded: Array = []  # recursos carregados na tela de abertura (ficam em cache)
var autotest := false

var _theme: Theme


func _ready() -> void:
	_load_settings()
	_setup_input()
	var args := OS.get_cmdline_user_args()
	autotest = args.has("--autotest")
	for a in args:
		if a.begins_with("--map="):
			map_id = a.substr(6)  # so para testes; nao e salvo
		if a.begins_with("--team="):
			preferred_team = int(a.substr(7))  # so para testes; nao e salvo


func weapon(id: String) -> Dictionary:
	return WEAPONS.get(id, WEAPONS["pistol"])


func _setup_input() -> void:
	var keys := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"reload": [KEY_R], "buy": [KEY_B], "action": [KEY_E, KEY_SPACE], "scoreboard": [KEY_TAB],
		"pause": [KEY_ESCAPE],
		"nade_he": [KEY_G], "nade_flash": [KEY_F], "nade_smoke": [KEY_C], "nade_molotov": [KEY_V],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") != OK:
		player_name = "Jogador%d" % randi_range(10, 99)
		quality = 0 if OS.has_feature("mobile") else 1
		return
	player_name = str(cf.get_value("player", "name", player_name))
	difficulty = int(cf.get_value("game", "difficulty", difficulty))
	team_size = int(cf.get_value("game", "team_size", team_size))
	preferred_team = int(cf.get_value("game", "team", preferred_team))
	rounds_to_win = int(cf.get_value("game", "rounds", rounds_to_win))
	map_id = str(cf.get_value("game", "map", map_id))
	if not MapData.IDS.has(map_id):
		map_id = "porto"
	quality = int(cf.get_value("video", "quality", quality))


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("player", "name", player_name)
	cf.set_value("game", "difficulty", difficulty)
	cf.set_value("game", "team_size", team_size)
	cf.set_value("game", "team", preferred_team)
	cf.set_value("game", "rounds", rounds_to_win)
	cf.set_value("game", "map", map_id)
	cf.set_value("video", "quality", quality)
	cf.save("user://settings.cfg")


func make_config() -> Dictionary:
	return {"team_size": team_size, "difficulty": difficulty, "rounds_to_win": rounds_to_win, "seed": randi(), "map": map_id}


## humans: Array de {"peer_id": int, "name": String, "team": int}
func build_roster(humans: Array, size: int) -> Array:
	var teams: Array = [[], []]
	for h in humans:
		var t := int(h["team"])
		if teams[t].size() >= size:
			t = 1 - t
		if teams[t].size() >= size:
			continue
		teams[t].append({"name": str(h["name"]), "peer_id": int(h["peer_id"]), "is_bot": false})
	var names := BOT_NAMES.duplicate()
	names.shuffle()
	var ni := 0
	for t in 2:
		while teams[t].size() < size:
			teams[t].append({"name": names[ni % names.size()], "peer_id": 0, "is_bot": true})
			ni += 1
	var out: Array = []
	for t in 2:
		for e in teams[t]:
			var d: Dictionary = e
			d["team"] = t
			d["slot"] = out.size()
			out.append(d)
	return out


func start_offline_match() -> void:
	Net.close()
	var team := preferred_team
	if team < 0:
		team = randi() % 2
	config = make_config()
	roster = build_roster([{"peer_id": 1, "name": player_name, "team": team}], team_size)
	get_tree().change_scene_to_file("res://scenes/match.tscn")


func go_to_menu(message := "") -> void:
	last_message = message
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


# ------------------------------------------------------------------ UI theme
func get_theme() -> Theme:
	return Ui.theme()


func box(bg: Color, border: Color, radius := 14, margin := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2 if border.a > 0.0 else 0)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.6
	s.content_margin_bottom = margin * 0.6
	s.anti_aliasing = true
	return s


func label(text: String, size := 24, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func button(text: String, size := 26, min_size := Vector2(220, 64)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func(): Sfx.ui("ui_click"))
	return b


func set_button_color(b: Button, c: Color) -> void:
	b.add_theme_stylebox_override("normal", box(Color(c.r, c.g, c.b, 0.9), c.lightened(0.3)))
	b.add_theme_stylebox_override("hover", box(c.lightened(0.15), Color.WHITE))
	b.add_theme_stylebox_override("pressed", box(c.darkened(0.25), Color.WHITE))
	b.add_theme_color_override("font_color", Color(0.04, 0.05, 0.07))
	b.add_theme_color_override("font_hover_color", Color(0.04, 0.05, 0.07))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))


## Posiciona um Control relativo a uma ancora (0..1) com offset em pixels.
func place(c: Control, anchor: Vector2, pos: Vector2, size: Vector2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = pos.x
	c.offset_top = pos.y
	c.offset_right = pos.x + size.x
	c.offset_bottom = pos.y + size.y


func fmt_time(t: float) -> String:
	var s := maxi(0, ceili(t))
	return "%d:%02d" % [s / 60, s % 60]
