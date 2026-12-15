extends Node
## Toca efeitos sonoros com pool de players (autoload "Sfx").

const NAMES := ["shot_pistol", "shot_smg", "shot_rifle", "shot_shotgun", "shot_sniper", "reload", "empty", "hit",
	"hurt", "kill", "headshot", "bomb_beep", "plant", "defuse", "explosion", "round_win", "round_lose", "ui_click",
	"buy", "round_start", "step", "pickup", "nade_throw", "nade_bounce", "flash_bang", "smoke_hiss", "fire_ignite"]

## Falas dubladas (assets/voice/<grupo>_<n>.wav, geradas por tools/import_voices.py): grupo -> quantidade.
const VOICE_GROUPS := {"go": 5, "planted": 1, "defused": 1, "enemy_down": 8, "one_left": 3, "fire_in_hole": 1,
	"blind": 4, "on_fire": 1, "pain": 7, "time_low": 2, "win": 5, "lose": 4, "fallback": 1, "regroup": 1,
	"on_my_way": 3, "guard_bomb": 2}

var streams := {}
var voices := {}  # grupo -> Array[AudioStream]
var _voice: AudioStreamPlayer
var _voice_prio := 0
var _voice_last := ""
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _i3 := 0
var _i2 := 0
var volume_db := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		var path := "res://assets/sfx/%s.wav" % n
		if ResourceLoader.exists(path):
			streams[n] = load(path)
	for g in VOICE_GROUPS:
		var list: Array[AudioStream] = []
		for i in int(VOICE_GROUPS[g]):
			var vp := "res://assets/voice/%s_%d.wav" % [g, i]
			if ResourceLoader.exists(vp):
				list.append(load(vp))
		voices[g] = list
	_voice = AudioStreamPlayer.new()
	add_child(_voice)
	for i in 28:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 9.0
		p.max_distance = 40.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 0.6
		add_child(p)
		_pool3d.append(p)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool2d.append(p)


func ui(sname: String, vol := 0.0, pitch := 1.0) -> void:
	var s: AudioStream = streams.get(sname)
	if s == null:
		return
	var p := _pool2d[_i2]
	_i2 = (_i2 + 1) % _pool2d.size()
	p.stream = s
	p.volume_db = vol + volume_db
	p.pitch_scale = pitch
	p.play()


func at(sname: String, pos: Vector3, vol := 0.0, pitch_var := 0.06, pitch := 1.0) -> void:
	var s: AudioStream = streams.get(sname)
	if s == null:
		return
	var p := _pool3d[_i3]
	_i3 = (_i3 + 1) % _pool3d.size()
	p.stream = s
	p.global_position = pos
	p.volume_db = vol + volume_db
	p.pitch_scale = pitch + randf_range(-pitch_var, pitch_var)
	p.play()


## Fala de radio/voz (uma por vez). prio maior interrompe a atual; menor ou igual espera acabar (e e descartada).
func voice(group: String, prio := 1, chance := 1.0, vol := 0.0) -> void:
	var list: Array = voices.get(group, [])
	if list.is_empty() or randf() > chance:
		return
	if _voice.playing and prio <= _voice_prio:
		return
	var pick: AudioStream = list[randi() % list.size()]
	if list.size() > 1 and str(pick.resource_path) == _voice_last:
		pick = list[(list.find(pick) + 1) % list.size()]
	_voice_last = str(pick.resource_path)
	_voice_prio = prio
	if Game.autotest:
		print("[voz] ", _voice_last.get_file())
	_voice.stream = pick
	_voice.volume_db = vol + volume_db + 2.0
	_voice.play()
