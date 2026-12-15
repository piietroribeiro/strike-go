extends Node
## Toca efeitos sonoros com pool de players (autoload "Sfx").

const NAMES := ["shot_pistol", "shot_smg", "shot_rifle", "shot_shotgun", "shot_sniper", "reload", "empty", "hit",
	"hurt", "kill", "headshot", "bomb_beep", "plant", "defuse", "explosion", "round_win", "round_lose", "ui_click",
	"buy", "round_start", "step", "pickup", "nade_throw", "nade_bounce", "flash_bang", "smoke_hiss", "fire_ignite"]

var streams := {}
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
