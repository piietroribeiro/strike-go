extends Node3D
## Partida no modo Bomba (estilo CS). O anfitriao (ou o jogo offline) e a autoridade:
## roda rodadas, bots, tiros e dano. Clientes enviam a propria posicao/mira e recebem snapshots.

const SNAP_INTERVAL := 1.0 / 30.0
const VIS_INTERVAL := 1.0 / 12.0
const HEADER_N := 15
const PER_CHAR := 15
const CLOSE_SENSE := 3.2

var map: MapData
var chars: Array[Character] = []
var brains := {}  # slot -> BotBrain
var local_char: Character
var local_team := 0
var is_server := true
var difficulty := 1
var rounds_to_win := 5

var cam: Camera3D
var listener: AudioListener3D
var hud  # Hud
var cone: AimCone
var nades: Nades
var fx_root: Node3D
var chars_root: Node3D
var bomb_node: Node3D
var bomb_light: OmniLight3D

# estado da rodada (sincronizado)
var phase := Defs.Phase.WAITING
var phase_time := 0.0
var round_no := 0
var score := [0, 0]
var bomb_mode := Defs.BombMode.CARRIED
var bomb_pos := Vector3.ZERO
var bomb_carrier := -1
var bomb_site := ""
var bomb_time := 0.0
var plant_prog := 0.0
var defuse_prog := 0.0
var planting_slot := -1
var defusing_slot := -1
var match_winner := -1

var time_now := 0.0
var team_visible: Array = [{}, {}]
var intel: Array = [{}, {}]
var local_visible := {}
var atk_site := "A"
var tactics: TeamAI
var heard: Array = [[], []]  # [[posicao, tempo], ...] sons de passos/tiros ouvidos por cada time
var last_shot_t := {}  # slot -> tempo do ultimo tiro
var _step_noise_t := 0.0
var loss_streak := [0, 0]
var spectate_slot := -1
var autopilot := false

var _snap_t := 0.0
var _vis_t := 0.0
var _send_t := 0.0
var _ai_t := 0.0
var _wait_t := 0.0
var _beep_t := 0.0
var _said_time_low := false
var _pain_voice_t := 0.0
var _shake := 0.0
var _cam_target := Vector3.ZERO
var _mouse_aim_t := -10.0
## Mira de granada do jogador local: tipo ("" = nao esta mirando), ponto no chao e quem controla
## (indice do dedo; -2 = mouse/tecla).
var nade_aim := ""
var nade_aim_target := Vector3.ZERO
var nade_aim_ptr := -1
var _autotest_t := 0.0
var _nadetest_t := 0.0
var _nadetest_done := {}
var _autotest_shots := [3.0, 10.0, 22.0, 40.0]


func _ready() -> void:
	is_server = multiplayer.is_server()
	difficulty = int(Game.config.get("difficulty", 1))
	rounds_to_win = int(Game.config.get("rounds_to_win", 5))
	if Game.config.has("seed"):
		seed(int(Game.config["seed"]) + (0 if is_server else 7))
	map = MapData.new(str(Game.config.get("map", "porto")))
	_setup_environment()
	MapBuilder.build(self, map)

	fx_root = Node3D.new()
	fx_root.name = "Fx"
	add_child(fx_root)
	Fx.root = fx_root
	Fx.warmup.call_deferred()

	nades = Nades.new()
	nades.name = "Nades"
	nades.m = self
	add_child(nades)

	chars_root = Node3D.new()
	chars_root.name = "Chars"
	add_child(chars_root)
	var my_id := multiplayer.get_unique_id()
	for info in Game.roster:
		var c := Character.new()
		c.setup(info)
		c.name = "C%d" % c.slot
		chars.append(c)
		if not c.is_bot and c.peer_id == my_id:
			local_char = c
	chars.sort_custom(func(a: Character, b: Character): return a.slot < b.slot)
	local_team = local_char.team if local_char else 0
	for c in chars:
		c.sim_here = (c.is_bot and is_server) or c == local_char
		var shadow := c == local_char or (Game.quality >= 1 and c.team == local_team)
		c.set_viewer(local_team, c == local_char, shadow)
		chars_root.add_child(c)

	cone = AimCone.new()
	add_child(cone)
	_build_bomb_node()
	_setup_camera()

	hud = Hud.new()
	hud.m = self
	add_child(hud)

	autopilot = Game.autotest
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_autotest_shots = []
			for s in a.substr(8).split(","):
				_autotest_shots.append(float(s))
	if is_server:
		for c in chars:
			if c.is_bot or (autopilot and c == local_char):
				brains[c.slot] = BotBrain.new(self, c, difficulty)
		tactics = TeamAI.new(self)
		_place_at_spawns(true)
	else:
		Net.send_ready()
	Net.peer_left.connect(_on_peer_left)
	if local_char:
		_cam_target = local_char.position
		cam.global_position = _cam_target + _cam_offset()


func _exit_tree() -> void:
	Fx.root = null


# ------------------------------------------------------------------ cena
func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = map.theme_color("background", Color(0.02, 0.025, 0.035))
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = map.theme_color("ambient", Color(0.5, 0.52, 0.6))
	env.ambient_light_energy = map.theme_f("ambient_energy", 0.46)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# luz direcional fraca so para dar volume (sem sombras = barato)
	var moon := DirectionalLight3D.new()
	moon.light_color = map.theme_color("moon", Color(0.7, 0.74, 0.9))
	moon.light_energy = map.theme_f("moon_energy", 0.34)
	moon.rotation_degrees = Vector3(-62, 28, 0)
	moon.shadow_enabled = false
	add_child(moon)


func _setup_camera() -> void:
	cam = Camera3D.new()
	cam.fov = 46.0
	cam.near = 1.0
	cam.far = 80.0
	cam.rotation_degrees = Vector3(-68, 0, 0)
	add_child(cam)
	cam.make_current()
	listener = AudioListener3D.new()
	add_child(listener)
	listener.make_current()


func _cam_offset() -> Vector3:
	var dist := 25.0
	var t := _view_char()
	if t and t.weapon_id == "sniper":
		dist = 28.0
	var pitch := deg_to_rad(68.0)
	return Vector3(0, sin(pitch) * dist, cos(pitch) * dist)


func _build_bomb_node() -> void:
	bomb_node = Node3D.new()
	add_child(bomb_node)
	# C4 (modelo 3D) ampliada para ser lida de longe
	var body := WeaponModels.make("c4")
	body.scale = Vector3.ONE * 3.2
	body.position.y = 0.05
	bomb_node.add_child(body)
	var led := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.08
	lm.height = 0.16
	led.mesh = lm
	led.material_override = Fx.unshaded(Color(1, 0.15, 0.15))
	led.position = Vector3(0.12, 0.33, 0)
	bomb_node.add_child(led)
	bomb_light = OmniLight3D.new()
	bomb_light.light_color = Color(1, 0.15, 0.15)
	bomb_light.light_energy = 0.0
	bomb_light.omni_range = 4.0
	bomb_light.position.y = 0.8
	bomb_node.add_child(bomb_light)
	bomb_node.visible = false


# ------------------------------------------------------------------ utilidades
func get_char(slot: int) -> Character:
	if slot >= 0 and slot < chars.size():
		return chars[slot]
	return null


func alive_count(team: int) -> int:
	var n := 0
	for c in chars:
		if c.team == team and c.alive:
			n += 1
	return n


func can_move() -> bool:
	return phase == Defs.Phase.LIVE or phase == Defs.Phase.PLANTED or phase == Defs.Phase.ROUND_END


func buy_open() -> bool:
	return phase == Defs.Phase.FREEZE or (phase == Defs.Phase.LIVE and Defs.ROUND_TIME - phase_time < Defs.BUY_TIME)


## Linha de visao entre dois pontos: paredes e fumaca bloqueiam.
func los(a: Vector3, b: Vector3) -> bool:
	return los_raw(a, b) and not nades.blocks(a, b)


## So paredes (para explosao e flash).
func los_raw(a: Vector3, b: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(a + Vector3(0, 1.15, 0), b + Vector3(0, 1.15, 0), 1)
	return space.intersect_ray(q).is_empty()


func is_blind(c: Character) -> bool:
	return c.blind_until > time_now


## O personagem a enxerga o personagem e? (cone da lanterna + raio curto em volta)
func can_see(a: Character, e: Character) -> bool:
	var to := e.position - a.position
	to.y = 0.0
	var d := to.length()
	var w := a.weapon()
	var vrange: float = float(w["range"]) * 1.15 + 1.5
	if d > vrange:
		return false
	# cego pela flash: so percebe quem encosta
	if is_blind(a) and d > 1.2:
		return false
	if d > CLOSE_SENSE:
		var ang := absf(rad_to_deg(a.aim_dir.angle_to(Vector2(to.x, to.z))))
		if ang > float(w["vision_angle"]) * 0.5 + 4.0:
			return false
	return los(a.position, e.position)


func compute_visible(team: int) -> Dictionary:
	var seen := {}
	for e in chars:
		if e.team == team or not e.alive:
			continue
		for a in chars:
			if a.team != team or not a.alive:
				continue
			if can_see(a, e):
				seen[e.slot] = true
				break
	return seen


func _view_char() -> Character:
	if local_char and local_char.alive:
		return local_char
	var s := get_char(spectate_slot)
	if s and s.alive:
		return s
	return local_char


func cycle_spectate() -> void:
	var start := spectate_slot
	for i in chars.size():
		var idx := (maxi(start, 0) + 1 + i) % chars.size()
		var c := chars[idx]
		if c.alive and c.team == local_team:
			spectate_slot = idx
			return
	for c in chars:
		if c.alive:
			spectate_slot = c.slot
			return


# ------------------------------------------------------------------ loop
func _physics_process(delta: float) -> void:
	time_now += delta
	for c in chars:
		c.track_speed(delta)
	if local_char and local_char.alive and not autopilot:
		_local_input(delta)
	if is_server:
		_server_tick(delta)
	else:
		_client_tick(delta)


func _process(delta: float) -> void:
	_update_nade_aim()
	_vis_t -= delta
	if _vis_t <= 0.0:
		_vis_t = VIS_INTERVAL
		if is_server:
			team_visible[0] = compute_visible(0)
			team_visible[1] = compute_visible(1)
			for t in 2:
				for slot in team_visible[t]:
					intel[t][slot] = {"pos": chars[slot].position, "t": time_now}
			local_visible = team_visible[local_team]
		else:
			local_visible = compute_visible(local_team)
	for c in chars:
		if c.team == local_team or not c.alive:
			c.visible = true
		else:
			c.visible = local_visible.has(c.slot) or phase == Defs.Phase.MATCH_END
	if local_char and not local_char.alive and (spectate_slot < 0 or not chars[spectate_slot].alive):
		cycle_spectate()
	var vc := _view_char()
	if vc and vc.alive and vc.team == local_team:
		cone.update_cone(vc, delta)
	else:
		cone.clear()
	_update_camera(delta)
	_update_bomb_visual(delta)
	if Game.autotest:
		_autotest(delta)


func _update_camera(delta: float) -> void:
	var t := _view_char()
	if t:
		var ahead := Vector3(t.aim_dir.x, 0, t.aim_dir.y) * 3.2
		var goal := t.position + ahead
		_cam_target = _cam_target.lerp(goal, clampf(delta * 5.0, 0.0, 1.0))
	var shake_off := Vector3.ZERO
	if _shake > 0.0:
		_shake = move_toward(_shake, 0.0, delta * 2.5)
		shake_off = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * _shake * 0.5
	cam.global_position = _cam_target + _cam_offset() + shake_off
	if t:
		listener.global_position = t.position + Vector3(0, 2.0, 0)


func add_shake(v: float) -> void:
	_shake = clampf(_shake + v, 0.0, 1.2)


func _update_bomb_visual(delta: float) -> void:
	var show := bomb_mode == Defs.BombMode.DROPPED or bomb_mode == Defs.BombMode.PLANTED
	bomb_node.visible = show
	if not show:
		bomb_light.light_energy = 0.0
		return
	bomb_node.global_position = bomb_pos
	if bomb_mode == Defs.BombMode.PLANTED:
		var interval := clampf(bomb_time / Defs.BOMB_TIME, 0.08, 1.0) * 1.0
		_beep_t -= delta
		if _beep_t <= 0.0:
			_beep_t = interval
			bomb_light.light_energy = 3.0
			if bomb_time < 10.0 and not _said_time_low and local_team == Game.TEAM_DEF:
				_said_time_low = true
				Sfx.voice("time_low", 2)
			Sfx.at("bomb_beep", bomb_pos, -4.0, 0.0)
		bomb_light.light_energy = move_toward(bomb_light.light_energy, 0.3, delta * 10.0)
	else:
		bomb_light.light_energy = 0.8 + sin(time_now * 4.0) * 0.4


# ------------------------------------------------------------------ input local
func _local_input(delta: float) -> void:
	var c := local_char
	var mv: Vector2 = hud.move_stick.output
	var k := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if k.length() > 0.1:
		mv = k
	c.move_input = mv
	var aim_stick: Vector2 = hud.aim_stick.output
	var desired := Vector2.ZERO
	var fast := false
	if aim_stick.length() > 0.2:
		desired = aim_stick.normalized()
		fast = true
	elif time_now - _mouse_aim_t < 1.5:
		var mp := get_viewport().get_mouse_position()
		var origin := cam.project_ray_origin(mp)
		var normal := cam.project_ray_normal(mp)
		if absf(normal.y) > 0.01:
			var tt := (1.0 - origin.y) / normal.y
			var hit := origin + normal * tt
			var v := Vector2(hit.x - c.position.x, hit.z - c.position.z)
			if v.length() > 0.5:
				desired = v.normalized()
				fast = true
	elif mv.length() > 0.25:
		desired = mv.normalized()
	if desired != Vector2.ZERO:
		var cur := c.aim_dir.angle()
		var diff := wrapf(desired.angle() - cur, -PI, PI)
		var spd := 22.0 if fast else 9.0
		cur += clampf(diff, -spd * delta, spd * delta)
		c.aim_dir = Vector2.from_angle(cur)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).device != InputEvent.DEVICE_ID_EMULATION:
		if not DisplayServer.is_touchscreen_available():
			_mouse_aim_t = time_now
	# mirando granada no PC: o mouse escolhe o ponto, botao direito ou Esc cancela
	if nade_aim != "" and nade_aim_ptr == -2:
		if event is InputEventMouseMotion and (event as InputEventMouseMotion).device != InputEvent.DEVICE_ID_EMULATION:
			move_nade_aim((event as InputEventMouseMotion).position)
		elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
				and (event as InputEventMouseButton).device != InputEvent.DEVICE_ID_EMULATION:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				end_nade_aim(false)
				get_viewport().set_input_as_handled()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				move_nade_aim(mb.position)
				end_nade_aim(true)
				get_viewport().set_input_as_handled()
				return
		elif event.is_action_pressed("pause"):
			end_nade_aim(false)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("reload"):
		request_action("reload")
	elif event.is_action_pressed("action"):
		var a: String = hud.context_action()
		if a != "":
			request_action(a)
	elif event.is_action_pressed("buy"):
		hud.toggle_buy()
	elif event.is_action_pressed("scoreboard"):
		hud.toggle_scoreboard()
	elif event.is_action_pressed("pause"):
		hud.toggle_pause()
	else:
		for t in Game.NADE_ORDER:
			if event.is_action_pressed("nade_" + t) and nade_aim == "":
				begin_nade_aim(t, get_viewport().get_mouse_position(), -2)
			elif event.is_action_released("nade_" + t) and nade_aim == t and nade_aim_ptr == -2:
				end_nade_aim(true)


func request_action(action: String) -> void:
	if local_char == null:
		return
	if is_server:
		server_action(local_char.slot, action)
	else:
		_c2s_action.rpc_id(1, local_char.slot, action)


# ------------------------------------------------------------------ cliente
func _client_tick(delta: float) -> void:
	if local_char and local_char.alive:
		local_char.sim_move(delta, can_move())
	_send_t -= delta
	if _send_t <= 0.0 and local_char:
		_send_t = SNAP_INTERVAL
		_c2s_state.rpc_id(1, local_char.slot, local_char.spawn_seq, local_char.position.x, local_char.position.z,
			local_char.aim_dir.angle(), local_char.move_input.length())
	for c in chars:
		if c != local_char:
			c.interp(delta)
	if phase != Defs.Phase.MATCH_END:
		phase_time = maxf(0.0, phase_time - delta)
	if bomb_mode == Defs.BombMode.PLANTED:
		bomb_time = maxf(0.0, bomb_time - delta)


@rpc("any_peer", "unreliable_ordered")
func _c2s_state(slot: int, seq: int, x: float, z: float, aim: float, mv: float) -> void:
	if not is_server:
		return
	var c := get_char(slot)
	if c == null or c.peer_id != multiplayer.get_remote_sender_id() or not c.alive or seq != c.spawn_seq:
		return
	c.position = Vector3(x, 0, z)
	c.aim_dir = Vector2.from_angle(aim)
	c.move_input = Vector2(mv, 0)


@rpc("any_peer", "reliable")
func _c2s_action(slot: int, action: String) -> void:
	if not is_server:
		return
	var c := get_char(slot)
	if c == null or c.peer_id != multiplayer.get_remote_sender_id():
		return
	server_action(slot, action)


@rpc("authority", "unreliable_ordered")
func _s2c_snapshot(d: PackedFloat32Array) -> void:
	if is_server or d.size() < HEADER_N + PER_CHAR * chars.size():
		return
	phase = int(d[0]) as Defs.Phase
	phase_time = d[1]
	round_no = int(d[2])
	score[0] = int(d[3])
	score[1] = int(d[4])
	bomb_mode = int(d[5]) as Defs.BombMode
	bomb_pos = Vector3(d[6], 0, d[7])
	bomb_carrier = int(d[8])
	plant_prog = d[9]
	defuse_prog = d[10]
	bomb_time = d[11]
	bomb_site = "A" if int(d[12]) == 0 else "B"
	planting_slot = int(d[13])
	defusing_slot = int(d[14])
	for i in chars.size():
		var b := HEADER_N + i * PER_CHAR
		var c := chars[i]
		var p := Vector3(d[b], 0, d[b + 1])
		var seq := int(d[b + 10])
		if c == local_char:
			if seq != c.spawn_seq:
				c.position = p
				c.velocity = Vector3.ZERO
				c.aim_dir = Vector2.from_angle(d[b + 2])
				c.spawn_seq = seq
		else:
			c.net_pos = p
			c.net_aim = d[b + 2]
			if seq != c.spawn_seq or not c.net_has:
				c.position = p
				c.aim_dir = Vector2.from_angle(d[b + 2])
				c.spawn_seq = seq
				c.net_has = true
		c.hp = d[b + 3]
		c.armor = d[b + 4]
		c.alive = d[b + 5] > 0.5
		c.weapon_id = Game.WEAPON_ORDER[clampi(int(d[b + 6]), 0, Game.WEAPON_ORDER.size() - 1)]
		c.ammo = int(d[b + 7])
		var flags := int(d[b + 8])
		c.reloading = (flags & 1) != 0
		c.is_firing = (flags & 2) != 0
		c.money = int(d[b + 9])
		c.has_bomb = d[b + 11] > 0.5
		c.kills = int(d[b + 12])
		c.deaths = int(d[b + 13])
		c.set_nades_packed(int(d[b + 14]))


# ------------------------------------------------------------------ servidor
func _server_tick(delta: float) -> void:
	_round_tick(delta)
	_ai_t -= delta
	if _ai_t <= 0.0:
		_ai_t = 0.5
		tactics.tick()
	_footsteps(delta)
	if phase != Defs.Phase.MATCH_END:
		nades.server_tick(delta)
	for slot in brains:
		brains[slot].update(delta)
	for c in chars:
		if c.sim_here:
			c.sim_move(delta, can_move())
	if phase != Defs.Phase.MATCH_END:
		for c in chars:
			_server_combat(c, delta)
		_bomb_tick(delta)
	_snap_t -= delta
	if _snap_t <= 0.0:
		_snap_t = SNAP_INTERVAL
		_send_snapshot()


func _send_snapshot() -> void:
	if Net.ready_peers.is_empty():
		return
	var arr: Array = [phase, phase_time, round_no, score[0], score[1], bomb_mode, bomb_pos.x, bomb_pos.z,
		bomb_carrier, plant_prog, defuse_prog, bomb_time, 0 if bomb_site != "B" else 1, planting_slot, defusing_slot]
	for c in chars:
		var flags := (1 if c.reloading else 0) | (2 if c.is_firing else 0)
		arr.append_array([c.position.x, c.position.z, c.aim_dir.angle(), c.hp, c.armor, 1.0 if c.alive else 0.0,
			Game.WEAPON_ORDER.find(c.weapon_id), c.ammo, flags, c.money, c.spawn_seq, 1.0 if c.has_bomb else 0.0,
			c.kills, c.deaths, c.nades_packed()])
	var d := PackedFloat32Array(arr)
	for pid in Net.ready_peers:
		_s2c_snapshot.rpc_id(pid, d)


func _all_ready() -> bool:
	for c in chars:
		if not c.is_bot and c.peer_id != 1 and not Net.ready_peers.has(c.peer_id):
			return false
	return true


func _round_tick(delta: float) -> void:
	match phase:
		Defs.Phase.WAITING:
			_wait_t += delta
			if (_all_ready() and _wait_t > 0.6) or _wait_t > 10.0:
				_start_round()
		Defs.Phase.FREEZE:
			phase_time -= delta
			if phase_time <= 0.0:
				phase = Defs.Phase.LIVE
				phase_time = Defs.ROUND_TIME
				_s2c_event.rpc("live", [])
		Defs.Phase.LIVE:
			phase_time -= delta
			if alive_count(Game.TEAM_ATK) == 0:
				_end_round(Game.TEAM_DEF, "elim")
			elif alive_count(Game.TEAM_DEF) == 0:
				_end_round(Game.TEAM_ATK, "elim")
			elif phase_time <= 0.0:
				_end_round(Game.TEAM_DEF, "time")
		Defs.Phase.PLANTED:
			phase_time = bomb_time
			if alive_count(Game.TEAM_DEF) == 0:
				_end_round(Game.TEAM_ATK, "elim")
		Defs.Phase.ROUND_END:
			phase_time -= delta
			if phase_time <= 0.0:
				if score[0] >= rounds_to_win or score[1] >= rounds_to_win:
					phase = Defs.Phase.MATCH_END
					match_winner = 0 if score[0] > score[1] else 1
					_s2c_event.rpc("match_end", [match_winner])
				else:
					_start_round()


func _place_at_spawns(died_all: bool) -> void:
	for t in 2:
		var tiles: Array = map.spawns[t].duplicate()
		tiles.shuffle()
		var i := 0
		for c in chars:
			if c.team != t:
				continue
			var tile: Vector2i = tiles[i % tiles.size()]
			i += 1
			var p := map.tile_center(tile) + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
			var facing := Vector2(0, -1) if t == Game.TEAM_ATK else Vector2(0, 1)
			c.reset_for_round(p, facing, died_all or not c.alive)


func _start_round() -> void:
	round_no += 1
	var died := {}
	for c in chars:
		died[c.slot] = not c.alive or round_no == 1
	for t in 2:
		var tiles: Array = map.spawns[t].duplicate()
		tiles.shuffle()
		var i := 0
		for c in chars:
			if c.team != t:
				continue
			var tile: Vector2i = tiles[i % tiles.size()]
			i += 1
			var p := map.tile_center(tile) + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
			var facing := Vector2(0, -1) if t == Game.TEAM_ATK else Vector2(0, 1)
			c.reset_for_round(p, facing, died[c.slot])
	# bomba para um atacante aleatorio
	var atks: Array[Character] = []
	for c in chars:
		if c.team == Game.TEAM_ATK:
			atks.append(c)
	var carrier: Character = atks[randi() % atks.size()]
	carrier.has_bomb = true
	bomb_carrier = carrier.slot
	bomb_mode = Defs.BombMode.CARRIED
	bomb_pos = carrier.position
	bomb_site = ""
	bomb_time = 0.0
	plant_prog = 0.0
	defuse_prog = 0.0
	planting_slot = -1
	defusing_slot = -1
	intel = [{}, {}]
	heard = [[], []]
	last_shot_t = {}
	phase = Defs.Phase.FREEZE
	phase_time = Defs.FREEZE_TIME
	for slot in brains:
		brains[slot].reset_round()
	tactics.start_round()
	_s2c_event.rpc("round_start", [round_no, carrier.slot])
	# bots compram
	for slot in brains:
		tactics.buy_for(chars[slot])


func _end_round(winner: int, reason: String) -> void:
	if phase == Defs.Phase.ROUND_END or phase == Defs.Phase.MATCH_END:
		return
	score[winner] += 1
	var loser := 1 - winner
	loss_streak[winner] = 0
	loss_streak[loser] = mini(loss_streak[loser] + 1, 4)
	for c in chars:
		var streak: int = loss_streak[loser]
		var bonus: int = Game.WIN_REWARD if c.team == winner else Game.LOSS_REWARD + Game.LOSS_STREAK_BONUS * (streak - 1)
		if c.team == Game.TEAM_ATK and winner == Game.TEAM_DEF and bomb_mode == Defs.BombMode.DEFUSED:
			bonus += 800
		c.money = mini(c.money + bonus, Game.MAX_MONEY)
		c.is_firing = false
	planting_slot = -1
	defusing_slot = -1
	phase = Defs.Phase.ROUND_END
	phase_time = Defs.END_TIME
	if tactics:
		tactics.end_round()
	_s2c_event.rpc("round_end", [winner, reason, score[0], score[1]])


# ------------------------------------------------------------------ sons para a IA
## Registra um som de c ouvido pelo time inimigo (passos, tiros), usado na leitura de site.
func _noise(c: Character, radius: float) -> void:
	var other := 1 - c.team
	var list: Array = heard[other]
	list.append([c.position, time_now])
	if list.size() > 40:
		list.pop_front()
	for slot in brains:
		var b: BotBrain = brains[slot]
		if b.c.team == other and b.c.alive and b.c.position.distance_to(c.position) < radius:
			b.hear(c.position)


## Correr faz barulho de passo (como no CS); andar devagar e silencioso.
func _footsteps(delta: float) -> void:
	_step_noise_t -= delta
	if _step_noise_t > 0.0 or (phase != Defs.Phase.LIVE and phase != Defs.Phase.PLANTED):
		return
	_step_noise_t = 0.35
	for c in chars:
		if c.alive and c.move_speed > float(c.weapon()["speed"]) * 0.62:
			_noise(c, 9.0)


# ------------------------------------------------------------------ acoes
func server_action(slot: int, action: String) -> void:
	var c := get_char(slot)
	if c == null or not c.alive:
		return
	if action == "reload":
		_start_reload(c)
	elif action.begins_with("buy:"):
		_buy(c, action.substr(4))
	elif action.begins_with("throw:"):
		var parts := action.split(":")
		if parts.size() >= 4 and Game.NADES.has(parts[1]):
			nades.throw(c, parts[1], Vector3(float(parts[2]), 0, float(parts[3])))
	elif action == "plant":
		if c.has_bomb and phase == Defs.Phase.LIVE and map.site_at(c.position) != "" and planting_slot < 0:
			planting_slot = slot
			plant_prog = 0.0
			_s2c_event.rpc("planting", [slot])
	elif action == "defuse":
		if c.team == Game.TEAM_DEF and phase == Defs.Phase.PLANTED and defusing_slot < 0 \
				and c.position.distance_to(bomb_pos) < 1.8:
			defusing_slot = slot
			defuse_prog = 0.0
			_s2c_event.rpc("defusing", [slot])
	elif action == "cancel":
		if planting_slot == slot:
			planting_slot = -1
		if defusing_slot == slot:
			defusing_slot = -1


func _buy(c: Character, item: String) -> bool:
	if not buy_open() or not c.alive:
		return false
	if item == "armor":
		if c.armor >= Game.ARMOR_AMOUNT - 0.5 or c.money < Game.ARMOR_PRICE:
			return false
		c.money -= Game.ARMOR_PRICE
		c.armor = Game.ARMOR_AMOUNT
	elif Game.NADES.has(item):
		var nd: Dictionary = Game.NADES[item]
		if int(c.nades[item]) >= int(nd["max"]) or c.nade_count() >= Game.MAX_NADES or c.money < int(nd["price"]):
			return false
		c.money -= int(nd["price"])
		c.nades[item] = int(c.nades[item]) + 1
	else:
		if not Game.WEAPONS.has(item) or c.weapon_id == item:
			return false
		var price: int = Game.WEAPONS[item]["price"]
		if c.money < price:
			return false
		c.money -= price
		c.weapon_id = item
		c.ammo = int(Game.WEAPONS[item]["mag"])
		c.reloading = false
	_s2c_event.rpc("buy", [c.slot, item])
	return true


func _start_reload(c: Character) -> void:
	var w := c.weapon()
	if c.reloading or c.ammo >= int(w["mag"]):
		return
	c.reloading = true
	c.reload_left = float(w["reload"])
	_s2c_event.rpc("reload", [c.slot])


# ------------------------------------------------------------------ combate (servidor)
func _server_combat(c: Character, delta: float) -> void:
	if not c.alive:
		c.is_firing = false
		return
	var w := c.weapon()
	c.fire_cd = maxf(0.0, c.fire_cd - delta)
	c.bloom = maxf(0.0, c.bloom - delta * 2.5)
	if c.reloading:
		c.is_firing = false
		c.reload_left -= delta
		if c.reload_left <= 0.0:
			c.reloading = false
			c.ammo = int(w["mag"])
		return
	if c.ammo <= 0:
		c.is_firing = false
		_start_reload(c)
		return
	if (phase != Defs.Phase.LIVE and phase != Defs.Phase.PLANTED) or planting_slot == c.slot or defusing_slot == c.slot:
		c.is_firing = false
		return
	if is_blind(c):
		c.is_firing = false
		return
	var target := _fire_target(c)
	c.is_firing = target != null
	if target and c.fire_cd <= 0.0:
		_fire(c, target)
	elif target == null and c.ammo < int(w["mag"]) * 0.25 and c.fire_cd <= 0.0 and c.bloom <= 0.0:
		# recarrega sozinho quando esta com pouca bala e sem alvo
		if brains.has(c.slot):
			_start_reload(c)


## Inimigo dentro da zona vermelha, no alcance e sem parede no caminho.
func _fire_target(c: Character) -> Character:
	var w := c.weapon()
	var rng: float = w["range"]
	var half := deg_to_rad(float(w["fire_angle"])) * 0.5
	var best: Character = null
	var best_d := INF
	for e in chars:
		if e.team == c.team or not e.alive:
			continue
		var to := Vector2(e.position.x - c.position.x, e.position.z - c.position.z)
		var d := to.length()
		if d > rng + Character.RADIUS or d < 0.01:
			continue
		var ang := absf(c.aim_dir.angle_to(to))
		var allow := atan2(Character.RADIUS * 0.8, d)
		if ang - allow > half:
			continue
		if d < best_d and los(c.position, e.position):
			best = e
			best_d = d
	return best


func _fire(c: Character, target: Character) -> void:
	var w := c.weapon()
	c.fire_cd = 1.0 / float(w["rate"])
	c.ammo -= 1
	var origin := c.position + Vector3(0, 1.1, 0)
	var to := target.position - c.position
	var base := Vector2(to.x, to.z).normalized()
	# precisao estilo CS: parado acerta, correndo espalha (ver Character.spread_deg)
	var spread := c.spread_deg()
	last_shot_t[c.slot] = time_now
	c.bloom = minf(c.bloom + 0.22, 2.0)
	var rng: float = float(w["range"]) * 1.08
	var space := get_world_3d().direct_space_state
	var ends := PackedVector3Array()
	var hit_slots := PackedInt32Array()
	var hit_dmg := PackedFloat32Array()
	var damage_by := {}
	for i in int(w["pellets"]):
		var dir2 := base.rotated(deg_to_rad(randfn(0.0, spread * 0.5)))
		var dir := Vector3(dir2.x, 0, dir2.y)
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * rng, 1 | 2, [c.get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			ends.append(origin + dir * rng)
			continue
		ends.append(hit["position"])
		var col = hit["collider"]
		if col is Character:
			var v := col as Character
			if v.team != c.team and v.alive:
				var dist := origin.distance_to(hit["position"])
				var dmg: float = w["damage"]
				if dist > rng * 0.7:
					dmg *= 0.85
				damage_by[v.slot] = float(damage_by.get(v.slot, 0.0)) + dmg
	for slot in damage_by:
		hit_slots.append(slot)
		hit_dmg.append(damage_by[slot])
	_s2c_shot.rpc(c.slot, ends, hit_slots, hit_dmg)
	# ouvido pelo time inimigo
	_noise(c, 22.0)
	for i in hit_slots.size():
		_apply_damage(chars[hit_slots[i]], hit_dmg[i], c)


## via: "" = arma do atacante; ou o tipo de granada ("he", "molotov").
func _apply_damage(v: Character, amount: float, attacker: Character, via := "") -> void:
	if not v.alive:
		return
	var absorb := 0.0
	if v.armor > 0.0:
		absorb = minf(v.armor, amount * Game.ARMOR_ABSORB)
		v.armor -= absorb
	v.hp -= amount - absorb
	if brains.has(v.slot):
		brains[v.slot].on_damaged(attacker)
	if v.hp <= 0.0:
		v.hp = 0.0
		_kill(v, attacker, via)


func _kill(v: Character, killer: Character, via := "") -> void:
	v.alive = false
	v.is_firing = false
	v.collision_layer = 0
	v.deaths += 1
	v.velocity = Vector3.ZERO
	if planting_slot == v.slot:
		planting_slot = -1
	if defusing_slot == v.slot:
		defusing_slot = -1
	var widx := 0
	var kslot := -1
	if killer:
		kslot = killer.slot
		widx = Game.WEAPON_ORDER.find(killer.weapon_id)
		var reward := int(killer.weapon()["reward"])
		if via != "":
			widx = Game.WEAPON_ORDER.size() + Game.NADE_ORDER.find(via)
			reward = 300
		if killer.team != v.team:
			killer.kills += 1
			killer.round_kills += 1
			killer.money = mini(killer.money + reward, Game.MAX_MONEY)
	if Game.autotest and killer:
		var vb: BotBrain = brains.get(v.slot)
		var kb: BotBrain = brains.get(killer.slot)
		print("[kill] t%d %s(%.1fm/s %s hp%d) -> t%d %s(%.1fm/s %s alvo=%s) dist=%.1f" % [killer.team, killer.weapon_id,
			killer.move_speed, kb.role if kb else "-", int(killer.hp), v.team, v.weapon_id, v.move_speed,
			vb.role if vb else "-", (vb.target.display_name if vb and vb.target else "-"), killer.position.distance_to(v.position)])
	# IA de time: troca de kill, leitura do site atacado, contagem de perdas
	if tactics:
		tactics.on_kill(v, killer)
	if v.has_bomb:
		v.has_bomb = false
		bomb_mode = Defs.BombMode.DROPPED
		bomb_pos = v.position
		bomb_carrier = -1
	_s2c_event.rpc("kill", [kslot, v.slot, widx, killer.round_kills if killer else 0])


# ------------------------------------------------------------------ bomba (servidor)
func _bomb_tick(delta: float) -> void:
	match bomb_mode:
		Defs.BombMode.CARRIED:
			var c := get_char(bomb_carrier)
			if c:
				bomb_pos = c.position
		Defs.BombMode.DROPPED:
			if phase == Defs.Phase.LIVE:
				for c in chars:
					if c.team == Game.TEAM_ATK and c.alive and c.position.distance_to(bomb_pos) < 1.3:
						c.has_bomb = true
						bomb_carrier = c.slot
						bomb_mode = Defs.BombMode.CARRIED
						if brains.has(c.slot):
							var pts: Array[Vector3] = [map.random_site_tile(atk_site)]
							brains[c.slot].order_route(pts, atk_site)
							brains[c.slot].start_delay = 0.0
						_s2c_event.rpc("pickup", [c.slot])
						break
		Defs.BombMode.PLANTED:
			bomb_time -= delta
			if bomb_time <= 0.0:
				_explode()
				return
			var d := get_char(defusing_slot)
			if d:
				if not d.alive or d.position.distance_to(bomb_pos) > 1.9 or d.move_input.length() > 0.3:
					defusing_slot = -1
					defuse_prog = 0.0
				else:
					defuse_prog += delta
					if defuse_prog >= Defs.DEFUSE_TIME:
						bomb_mode = Defs.BombMode.DEFUSED
						defusing_slot = -1
						_s2c_event.rpc("defused", [d.slot])
						_end_round(Game.TEAM_DEF, "defuse")
	# plantando
	var p := get_char(planting_slot)
	if p:
		if not p.alive or not p.has_bomb or map.site_at(p.position) == "" or p.move_input.length() > 0.3 or phase != Defs.Phase.LIVE:
			planting_slot = -1
			plant_prog = 0.0
		else:
			plant_prog += delta
			if plant_prog >= Defs.PLANT_TIME:
				bomb_site = map.site_at(p.position)
				bomb_mode = Defs.BombMode.PLANTED
				bomb_pos = p.position
				bomb_time = Defs.BOMB_TIME
				p.has_bomb = false
				p.money = mini(p.money + Game.PLANT_REWARD, Game.MAX_MONEY)
				bomb_carrier = -1
				planting_slot = -1
				plant_prog = 0.0
				phase = Defs.Phase.PLANTED
				phase_time = bomb_time
				_s2c_event.rpc("planted", [p.slot, bomb_site])
				if tactics:
					tactics.on_planted()


func _explode() -> void:
	bomb_mode = Defs.BombMode.EXPLODED
	_s2c_event.rpc("exploded", [bomb_pos.x, bomb_pos.z])
	for c in chars:
		if not c.alive:
			continue
		var d := c.position.distance_to(bomb_pos)
		if d < Defs.BOMB_RADIUS:
			_apply_damage(c, 160.0 * (1.0 - d / Defs.BOMB_RADIUS) + 10.0, null)
	_end_round(Game.TEAM_ATK, "bomb")


# ------------------------------------------------------------------ granadas (todos)
@rpc("authority", "call_local", "reliable")
func _s2c_nade(kind: String, args: Array) -> void:
	if kind == "throw":
		nades.on_throw(int(args[0]), str(args[1]), Vector3(float(args[2]), 0, float(args[3])),
			Vector3(float(args[4]), 0, float(args[5])), float(args[6]))
	elif kind == "pop":
		if Game.autotest:
			print("[nade %.1f] %s" % [time_now, str(args[0])])
		nades.on_pop(args)


## Mira de granada do jogador local. Toque: arrasta o dedo do botao ate onde quer que caia e solta.
## PC: segura a tecla (ou clica no botao), aponta com o mouse e solta/clica. Passa por cima dos muros.
func begin_nade_aim(type: String, screen_pos: Vector2, ptr: int) -> void:
	var c := local_char
	if c == null or not c.alive or int(c.nades.get(type, 0)) <= 0:
		return
	if phase != Defs.Phase.LIVE and phase != Defs.Phase.PLANTED:
		hud.show_nade_hint("Granadas so depois que a rodada comecar")
		return
	nade_aim = type
	nade_aim_ptr = ptr
	# comeca mirando a 6 m na direcao da mira; o dedo/mouse assume ao mexer
	nade_aim_target = c.position + Vector3(c.aim_dir.x, 0, c.aim_dir.y) * 6.0
	if ptr == -2 and time_now - _mouse_aim_t < 1.5:
		move_nade_aim(screen_pos)
	hud.show_nade_hint("Solte para lancar  -  volte ao botao para cancelar" if ptr >= 0 else "Solte/clique para lancar  -  botao direito cancela")


func move_nade_aim(screen_pos: Vector2) -> void:
	var p := screen_to_ground(screen_pos)
	if p != Vector3.INF:
		nade_aim_target = p


func end_nade_aim(do_throw: bool) -> void:
	if nade_aim == "":
		return
	var type := nade_aim
	nade_aim = ""
	nade_aim_ptr = -1
	nades.hide_aim()
	hud.show_nade_hint("")
	var c := local_char
	if do_throw and c and c.alive and int(c.nades.get(type, 0)) > 0:
		var to := nades.landing(c, nade_aim_target)
		c.aim_dir = Vector2(to.x - c.position.x, to.z - c.position.z).normalized()
		request_action("throw:%s:%.2f:%.2f" % [type, to.x, to.z])


func _update_nade_aim() -> void:
	if nade_aim == "":
		return
	var c := local_char
	if c == null or not c.alive or int(c.nades.get(nade_aim, 0)) <= 0 \
			or (phase != Defs.Phase.LIVE and phase != Defs.Phase.PLANTED):
		end_nade_aim(false)
		return
	nades.show_aim(c, nade_aim, nade_aim_target)


## Ponto do chao (y = 0) sob uma posicao da tela; Vector3.INF se a camera nao enxerga o chao ali.
func screen_to_ground(sp: Vector2) -> Vector3:
	var origin := cam.project_ray_origin(sp)
	var normal := cam.project_ray_normal(sp)
	if normal.y > -0.01:
		return Vector3.INF
	return origin + normal * (-origin.y / normal.y)


# ------------------------------------------------------------------ eventos (todos)
@rpc("authority", "call_local", "unreliable")
func _s2c_shot(slot: int, ends: PackedVector3Array, hit_slots: PackedInt32Array, hit_dmg: PackedFloat32Array) -> void:
	var c := get_char(slot)
	if c == null:
		return
	var w := c.weapon()
	var visible_shooter := c.team == local_team or local_visible.has(c.slot)
	var from := c.muzzle_pos()
	if visible_shooter:
		c.on_fire()
		var aim3 := Vector3(c.aim_dir.x, 0, c.aim_dir.y)
		Fx.shell(from - aim3 * 0.25, Vector3(-aim3.z, 0, aim3.x), str(w.get("sound", "")) == "shot_shotgun")
		for e in ends:
			Fx.tracer(from, e, Color(1.0, 0.85, 0.45) if c.team == local_team else Color(1.0, 0.45, 0.4))
			var sd := (e - from).normalized()
			var probe := e + sd * 0.3
			if map.is_solid(floori(probe.x / MapData.TILE), floori(probe.z / MapData.TILE)):
				Fx.wall_impact(e, sd)
	else:
		Fx.ping(c.position, Game.ENEMY_COLOR)
	Sfx.at(str(w["sound"]), c.position, 0.0 if c == local_char else -3.0, 0.06, float(w.get("pitch", 1.0)))
	if c == local_char:
		add_shake(float(w["shake"]) * 0.35)
	for i in hit_slots.size():
		var v := get_char(hit_slots[i])
		if v == null:
			continue
		v.on_hit()
		var col := Color(1.0, 0.3, 0.35) if v.team == local_team else Color(1.0, 0.95, 0.4)
		if c == local_char or v == local_char or c.team == local_team:
			Fx.damage_number(v.position, hit_dmg[i], col, hit_dmg[i] >= 50.0)
		Fx.blood_hit(v.position + Vector3(0, 1.1, 0), v.position - c.position, hit_dmg[i] >= 50.0)
		if c == local_char:
			Sfx.ui("hit", -6.0, randf_range(0.95, 1.08))
			hud.hit_marker(hit_dmg[i] >= 50.0)
		if v == local_char:
			Sfx.ui("hurt", -4.0)
			if time_now > _pain_voice_t:
				_pain_voice_t = time_now + 2.5
				Sfx.voice("pain", 0, 0.6, -3.0)
			hud.damage_flash()
			add_shake(0.35)


@rpc("authority", "call_local", "reliable")
func _s2c_event(kind: String, args: Array) -> void:
	if Game.autotest and kind != "reload" and kind != "buy":
		print("[ev %.1f] %s %s" % [time_now, kind, str(args)])
	match kind:
		"round_start":
			if not is_server:
				round_no = int(args[0])
			spectate_slot = -1
			nades.reset()
			Fx.clear_decals()
			hud.on_round_start(int(args[0]), int(args[1]))
			Sfx.ui("round_start", -4.0)
			_said_time_low = false
		"live":
			hud.banner("VAI!", "", Game.ACCENT, 1.2)
			Sfx.voice("go", 1)
		"round_end":
			if not is_server:
				score[0] = int(args[2])
				score[1] = int(args[3])
			var winner := int(args[0])
			hud.on_round_end(winner, str(args[1]))
			Sfx.ui("round_win" if winner == local_team else "round_lose", -2.0)
			Sfx.voice("win" if winner == local_team else "lose", 2)
		"kill":
			var killer := get_char(int(args[0]))
			var victim := get_char(int(args[1]))
			if victim:
				victim.alive = false
				victim.has_bomb = false
			hud.on_kill(killer, victim, int(args[2]), int(args[3]))
			if killer == local_char and victim and victim.team != local_team:
				Sfx.ui("kill", -2.0)
			if killer and victim and killer.team == local_team and victim.team != local_team:
				var left := alive_count(victim.team)
				if left == 1:
					Sfx.voice("one_left", 2)
				elif left > 1:
					Sfx.voice("enemy_down", 1, 0.7)
			if victim:
				Fx.blood_death(victim.position, victim.position - killer.position if killer else Vector3.FORWARD)
		"buy":
			var b := get_char(int(args[0]))
			if b == local_char:
				Sfx.ui("buy", -3.0)
		"reload":
			var r := get_char(int(args[0]))
			if r and (r == local_char or (r.team == local_team)):
				Sfx.at("reload", r.position, -6.0)
		"planting":
			var pl := get_char(int(args[0]))
			if pl and (pl.team == local_team or local_visible.has(pl.slot)):
				Sfx.at("plant", pl.position, -6.0)
		"defusing":
			var de := get_char(int(args[0]))
			if de:
				Sfx.at("defuse", de.position, -6.0)
		"planted":
			if not is_server:
				bomb_mode = Defs.BombMode.PLANTED
				bomb_site = str(args[1])
				bomb_time = Defs.BOMB_TIME
			_beep_t = 0.0
			hud.banner("BOMBA PLANTADA", "BOMBSITE " + str(args[1]), Game.DANGER, 2.5)
			Sfx.ui("plant", -2.0)
			Sfx.voice("planted", 3)
		"defused":
			hud.banner("BOMBA DESARMADA", "", Game.TEAM_COLORS[Game.TEAM_DEF], 2.5)
			Sfx.ui("defuse", -2.0)
			Sfx.voice("defused", 3)
		"exploded":
			var pos := Vector3(float(args[0]), 0, float(args[1]))
			Fx.explosion(pos)
			Sfx.at("explosion", pos, 4.0, 0.0)
			add_shake(1.2)
		"pickup":
			var pk := get_char(int(args[0]))
			if pk and pk.team == local_team:
				Sfx.at("pickup", pk.position, -4.0)
		"match_end":
			match_winner = int(args[0])
			phase = Defs.Phase.MATCH_END
			hud.on_match_end(match_winner)
		"radio":
			if int(args[0]) == local_team and local_char:
				hud.radio(str(args[1]))
				if args.size() > 2 and str(args[2]) != "":
					Sfx.voice(str(args[2]), 1)
		"bot_takeover":
			var bt := get_char(int(args[0]))
			if bt:
				bt.is_bot = true
				bt.peer_id = 0
				bt.display_name += " (BOT)"
				bt.name_label.text = bt.display_name


func _on_peer_left(pid: int) -> void:
	if not is_server:
		return
	for c in chars:
		if not c.is_bot and c.peer_id == pid:
			c.is_bot = true
			c.peer_id = 0
			c.sim_here = true
			var b := BotBrain.new(self, c, difficulty)
			brains[c.slot] = b
			_s2c_event.rpc("bot_takeover", [c.slot])


func restart_match() -> void:
	if Net.is_host():
		Net.back_to_lobby()
	elif not Net.is_online():
		Game.start_offline_match()


func leave_match() -> void:
	Net.close()
	Game.go_to_menu()


# ------------------------------------------------------------------ teste automatico
## Ponto livre do outro lado de um muro, ao alcance (para testar o arremesso por cima).
func _autotest_over_wall(c: Character) -> Vector3:
	for i in 32:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 32.0)
		var seen_wall := false
		for step in range(2, int(Game.THROW_RANGE * 2.0)):
			var p := c.position + dir * step * 0.5
			if map.is_wall(floori(p.x / MapData.TILE), floori(p.z / MapData.TILE)):
				seen_wall = true
			elif seen_wall and step * 0.5 > 4.0 and p.x > 2.5 and p.z > 2.5 and p.x < map.size_world().x - 2.5 and p.z < map.size_world().y - 2.5:
				return p
	return c.position + Vector3(0, 0, -6)


func _autotest(delta: float) -> void:
	_autotest_t += delta
	# --nadetest: o jogador automatico joga as 4 granadas na frente da camera
	if OS.get_cmdline_user_args().has("--nadetest") and is_server and local_char and local_char.alive \
			and phase == Defs.Phase.LIVE:
		_nadetest_t += delta
		for e in [["smoke", 0.5, 7.0], ["molotov", 3.0, 3.5], ["he", 5.5, 5.0], ["flash", 7.5, 5.0]]:
			if not _nadetest_done.has(e[0]) and _nadetest_t >= float(e[1]):
				_nadetest_done[e[0]] = true
				local_char.nades[e[0]] = 1
				var aim3 := Vector3(local_char.aim_dir.x, 0, local_char.aim_dir.y)
				nades.throw(local_char, e[0], local_char.position + aim3 * float(e[2]))
	# --fxtest: sangue, morte, explosao e impactos perto da camera
	if OS.get_cmdline_user_args().has("--fxtest") and is_server and local_char and local_char.alive \
			and phase == Defs.Phase.LIVE:
		_nadetest_t += delta
		var mate: Character = null
		var foe: Character = null
		for ch: Character in chars:
			if ch != local_char and ch.alive and ch.team == local_team and mate == null:
				mate = ch
			if ch.team != local_team and foe == null:
				foe = ch
		var lp := local_char.position
		if mate and not _nadetest_done.has("place"):
			_nadetest_done["place"] = true
			autopilot = false
			mate.position = lp + Vector3(2.2, 0, 0.4)
		for e in [["h1", 0.6], ["h2", 0.9], ["h3", 1.2], ["h4", 1.5]]:
			if mate and foe and not _nadetest_done.has(e[0]) and _nadetest_t >= float(e[1]):
				_nadetest_done[e[0]] = true
				var tp := mate.position + Vector3(0, 1.0, 0)
				_s2c_shot(foe.slot, PackedVector3Array([tp]), PackedInt32Array([mate.slot]), PackedFloat32Array([25.0]))
		if mate and foe and not _nadetest_done.has("kill") and _nadetest_t >= 1.8:
			_nadetest_done["kill"] = true
			_apply_damage(mate, 500.0, foe)
		if not _nadetest_done.has("walls") and _nadetest_t >= 1.0:
			_nadetest_done["walls"] = true
			# tiros do jogador na parede mais proxima
			for i in 16:
				var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
				for step in range(2, 24):
					var q := lp + dir * step * 0.5
					if map.is_solid(floori(q.x / MapData.TILE), floori(q.z / MapData.TILE)):
						local_char.aim_dir = Vector2(dir.x, dir.z)
						_s2c_shot(local_char.slot, PackedVector3Array([q - dir * 0.25]), PackedInt32Array(), PackedFloat32Array())
						break
		if not _nadetest_done.has("blast") and _nadetest_t >= 2.6:
			_nadetest_done["blast"] = true
			Fx.blast(lp + Vector3(-4.0, 0, 1.5), Nades.HE_RADIUS * 0.55)
	# --nadeaim: mostra a previa da mira por 2,5 s (por cima do muro mais proximo) e lanca
	if OS.get_cmdline_user_args().has("--nadeaim") and is_server and local_char and local_char.alive \
			and phase == Defs.Phase.LIVE:
		_nadetest_t += delta
		if not _nadetest_done.has("aim") and _nadetest_t >= 0.5:
			_nadetest_done["aim"] = true
			local_char.nades["smoke"] = 1
			begin_nade_aim("smoke", Vector2.ZERO, 0)
			nade_aim_target = _autotest_over_wall(local_char)
			print("[nadeaim] alvo ", nade_aim_target, " cai em ", nades.landing(local_char, nade_aim_target))
		elif not _nadetest_done.has("throw") and _nadetest_t >= 3.0:
			_nadetest_done["throw"] = true
			end_nade_aim(true)
	if not _autotest_shots.is_empty() and _autotest_t >= float(_autotest_shots[0]):
		var t: float = _autotest_shots.pop_front()
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute("user://autotest")
		img.save_png("user://autotest/shot_%02d.png" % int(t))
		print("[autotest] screenshot t=%d fps=%d phase=%d round=%d score=%d-%d alive=%d/%d" % [int(t), Engine.get_frames_per_second(), phase, round_no,
			score[0], score[1], alive_count(0), alive_count(1)])
		print("   bomb mode=%d carrier=%d pos=%s planting=%d" % [bomb_mode, bomb_carrier, bomb_pos, planting_slot])
		for c in chars:
			if c.alive and brains.has(c.slot):
				var b: BotBrain = brains[c.slot]
				print("   %s t%d %s goal=%d wp=%d/%d delay=%.1f bomb=%s pos=%s tgt=%s inv=%.1f site=%s" % [c.display_name,
					c.team, b.role, b.goal, b.wp_i, b.waypoints.size(), b.start_delay, c.has_bomb, c.position.snapped(Vector3.ONE * 0.1),
					b.target.display_name if b.target else "-", b.investigate_t, map.site_at(c.position)])
		if _autotest_shots.is_empty():
			get_tree().quit()
