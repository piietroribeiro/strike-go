class_name BotBrain
extends RefCounted
## IA de um bot (roda so no anfitriao). Controla move_input e aim_dir do personagem,
## e o tiro sai sozinho quando o alvo entra na zona vermelha, igual ao jogador.
## As decisoes de time (tatica, site, rotacao) vem do TeamAI; aqui fica o individual:
## navegar, segurar angulo, trocar tiro parando para atirar (counter-strafe) e usar cobertura.

enum Goal {NONE, ROUTE, HOLD, PLANT, DEFUSE, GUARD, FETCH_BOMB, STAGE}

# parametros por dificuldade:
# [giro (rad/s), reacao (s), erro de mira (graus), chance de parar para atirar]
const SKILL := [[3.0, 0.6, 17.0, 0.35], [4.8, 0.36, 10.0, 0.75], [7.6, 0.2, 5.0, 0.95]]
## quanto tempo fica parado atirando antes de dar um passo lateral, por arma [min, max]
const BURST := {"pistol": [0.45, 0.8], "heavy_pistol": [0.6, 1.0], "smg45": [0.5, 0.9], "smg": [0.5, 0.9],
	"shotgun": [0.3, 0.5], "rifle": [0.6, 1.1], "dmr": [0.9, 1.3], "sniper": [1.3, 1.8]}

var m  # Match
var c: Character
var turn_speed := 4.8
var reaction := 0.36
var err_deg := 10.0
var stop_chance := 0.75

var goal := Goal.NONE
var role := ""  # so para depuracao: entry, lurk, fake, anchor, aggro...
var waypoints: Array[Vector3] = []
var wp_i := 0
var hold_pos := Vector3.ZERO
var hold_look := Vector3.ZERO
var hold_area := ""
var site := ""
var quiet := false  # anda devagar: nao faz barulho de passo e atira melhor
var route_end_hold := false  # no fim da rota segura o ultimo ponto em vez de entrar no site

var path := PackedVector3Array()
var path_i := 0
var path_goal := Vector3(INF, 0, INF)
var repath_t := 0.0
var smooth_t := 0.0

var target: Character = null
var react_t := 0.0
var aim_err := 0.0
var lost_t := 0.0
var last_known := Vector3.ZERO
var investigate_t := 0.0
var strafe_dir := 1.0
var strafe_t := 0.0
var retreat_t := 0.0
var noise_pos := Vector3.ZERO
var noise_t := -100.0
var think_t := 0.0
var sweep := 0.0
var stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _arrived := false
var start_delay := 0.0

# troca de tiro
var will_stop := true  # nesta troca, para para atirar?
var planted := false  # parado atirando
var fight_t := 0.0
var cover_pos := Vector3.ZERO
var _cover_hist: Array[Vector3] = []
var _cover_t := 0.0
# granadas
var util_orders: Array = []  # [{type, pos, until}] pedidos do time (execucao, retake)
var _util_cd := 0.0


func _init(match_node, ch: Character, difficulty: int) -> void:
	m = match_node
	c = ch
	var s: Array = SKILL[clampi(difficulty, 0, 2)]
	turn_speed = s[0] * randf_range(0.9, 1.1)
	reaction = s[1] * randf_range(0.85, 1.2)
	err_deg = s[2]
	stop_chance = s[3]
	think_t = randf() * 0.1
	sweep = randf() * TAU


# ------------------------------------------------------------------ ordens (vindas do TeamAI)
func reset_round() -> void:
	util_orders.clear()
	_util_cd = randf_range(0.5, 2.0)
	goal = Goal.NONE
	role = ""
	waypoints.clear()
	target = null
	path = PackedVector3Array()
	path_goal = Vector3(INF, 0, INF)
	investigate_t = 0.0
	retreat_t = 0.0
	noise_t = -100.0
	_arrived = false
	quiet = false
	route_end_hold = false
	planted = false
	_cover_hist.clear()
	cover_pos = c.position


## delay < 0: espera aleatoria curta (entrada escalonada); 0: sai na hora.
func order_route(route_points: Array[Vector3], target_site: String, delay := -1.0) -> void:
	goal = Goal.ROUTE
	waypoints = route_points
	wp_i = 0
	site = target_site
	_arrived = false
	route_end_hold = false
	if delay < 0.0:
		start_delay = randf_range(0.0, 5.0) if randf() < 0.5 else 0.0
	else:
		start_delay = delay


func order_hold(pos: Vector3, look: Vector3, area := "") -> void:
	goal = Goal.HOLD
	hold_pos = pos
	hold_look = look
	hold_area = area
	_arrived = false


## Vai ate um ponto de reuniao e espera a chamada do time.
func order_stage(pos: Vector3, look: Vector3, target_site: String) -> void:
	goal = Goal.STAGE
	hold_pos = pos
	hold_look = look
	site = target_site
	_arrived = false


func order_guard(pos: Vector3, look: Vector3) -> void:
	goal = Goal.GUARD
	hold_pos = pos
	hold_look = look
	_arrived = false


func order_defuse() -> void:
	goal = Goal.DEFUSE
	_arrived = false


func order_fetch_bomb() -> void:
	goal = Goal.FETCH_BOMB


func arrived() -> bool:
	return _arrived and c.alive


func hear(pos: Vector3) -> void:
	if target == null:
		noise_pos = pos
		noise_t = m.time_now


## Pedido do time para jogar uma granada num ponto assim que der (vale por `life` segundos).
func order_util(type: String, pos: Vector3, life := 12.0) -> void:
	if int(c.nades.get(type, 0)) > 0:
		util_orders.append({"type": type, "pos": pos, "until": m.time_now + life})


func on_flashed(dur: float) -> void:
	target = null
	react_t = reaction + dur * 0.3
	planted = false


func on_damaged(attacker: Character) -> void:
	if attacker == null:
		return
	if target == null or target != attacker:
		last_known = attacker.position
		investigate_t = 3.0
		noise_pos = attacker.position
		noise_t = m.time_now


## Um aliado morreu perto: vai trocar a kill mirando onde o inimigo deve estar.
func on_ally_died(pos: Vector3) -> void:
	if target != null or goal == Goal.PLANT or goal == Goal.DEFUSE:
		return
	last_known = pos
	investigate_t = 4.0
	noise_pos = pos
	noise_t = m.time_now


# ------------------------------------------------------------------ loop
func update(delta: float) -> void:
	if not c.alive:
		c.move_input = Vector2.ZERO
		return
	var phase: int = m.phase
	if phase == Defs.Phase.FREEZE or phase == Defs.Phase.WAITING:
		c.move_input = Vector2.ZERO
		var look := _facing_hint()
		_turn_to(look, delta * 0.5)
		return
	if phase == Defs.Phase.MATCH_END:
		c.move_input = Vector2.ZERO
		return

	think_t -= delta
	if think_t <= 0.0:
		think_t = 0.1
		_perceive()

	var move := Vector2.ZERO
	var aim := c.aim_dir
	sweep += delta

	if target != null and target.alive:
		var r := _engage(delta)
		move = r[0]
		aim = r[1]
	else:
		target = null
		planted = false
		_remember_cover(delta)
		var r2 := _objective(delta)
		move = r2[0]
		aim = r2[1]
		if investigate_t > 0.0 and goal != Goal.PLANT and goal != Goal.DEFUSE and not _busy_with_bomb():
			# limpa o angulo devagar e ja mirando: chega pronto para atirar
			investigate_t -= delta
			# quem segura angulo so vira a mira; os outros vao conferir andando
			if not _holding() and c.position.distance_to(last_known) > 1.5:
				move = _move_to(last_known, delta).limit_length(0.55)
			aim = _dir_to(last_known)
		elif m.time_now - noise_t < 2.5:
			aim = _dir_to(noise_pos)
		if quiet:
			move = move.limit_length(0.5)

	move += _separation() * 0.6
	move += _fire_escape() * 1.5
	_utility(delta)
	if move.length() > 1.0:
		move = move.normalized()
	# plantando/desarmando: nao pode se mexer (senao cancela)
	if _busy_with_bomb() or (goal == Goal.PLANT and c.has_bomb and m.map.site_at(c.position) != ""):
		move = Vector2.ZERO
	c.move_input = move
	_turn_to(aim, delta)
	_check_stuck(delta, move)


## Empurrao para fora de um fogo de molotov (ou de nao entrar nele).
func _fire_escape() -> Vector2:
	var out := Vector2.ZERO
	for f in m.nades.fires:
		var fp: Vector3 = f["pos"]
		var d := c.position.distance_to(fp)
		var lim := Nades.FIRE_RADIUS + 0.6
		if d < lim:
			var away := Vector2(c.position.x - fp.x, c.position.z - fp.z)
			if away.length() < 0.05:
				away = Vector2.from_angle(randf() * TAU)
			out += away.normalized() * (1.0 - d / lim + 0.4)
	return out


## Decide e joga granadas: pedidos do time primeiro, depois iniciativa propria.
func _utility(delta: float) -> void:
	_util_cd -= delta
	if _util_cd > 0.0 or c.nade_count() == 0 or m.is_blind(c) or _busy_with_bomb():
		return
	if m.phase != Defs.Phase.LIVE and m.phase != Defs.Phase.PLANTED:
		return
	for i in range(util_orders.size() - 1, -1, -1):
		var o: Dictionary = util_orders[i]
		if m.time_now > float(o["until"]) or int(c.nades.get(o["type"], 0)) <= 0:
			util_orders.remove_at(i)
			continue
		if _can_throw_at(o["pos"]):
			_throw(str(o["type"]), o["pos"])
			util_orders.remove_at(i)
			return
	_util_cd = 0.4
	# TR com a bomba plantada: fogo/explosao em quem esta desarmando
	if c.team == Game.TEAM_ATK and m.defusing_slot >= 0:
		var dz: Character = m.get_char(m.defusing_slot)
		if dz and _can_throw_at(m.bomb_pos):
			for t in ["molotov", "he", "flash"]:
				if int(c.nades[t]) > 0:
					_throw(t, m.bomb_pos)
					return
	# policia indo desarmar: fumaca em cima da bomba para esconder quem desarma
	if c.team == Game.TEAM_DEF and goal == Goal.DEFUSE and m.phase == Defs.Phase.PLANTED and int(c.nades["smoke"]) > 0:
		var db := c.position.distance_to(m.bomb_pos)
		if db > 3.0 and _can_throw_at(m.bomb_pos):
			_throw("smoke", m.bomb_pos)
			return
	if target != null:
		return
	# inimigo que sumiu atras de cobertura (ou foi ouvido) perto: granada nele
	var spot := Vector3.INF
	if investigate_t > 0.0:
		spot = last_known
	elif m.time_now - noise_t < 1.5:
		spot = noise_pos
	if spot == Vector3.INF:
		return
	var d := c.position.distance_to(spot)
	if d < 4.0 or d > Game.THROW_RANGE or not _can_throw_at(spot):
		return
	if randf() > 0.12 + 0.08 * float(m.difficulty):
		return
	var pick := ""
	if int(c.nades["he"]) > 0:
		pick = "he"
	elif int(c.nades["molotov"]) > 0 and (c.team == Game.TEAM_DEF or m.phase == Defs.Phase.PLANTED):
		pick = "molotov"
	elif int(c.nades["flash"]) > 0 and randf() < 0.5:
		pick = "flash"
	if pick != "":
		_throw(pick, spot)


func _can_throw_at(pos: Vector3) -> bool:
	var d := c.position.distance_to(pos)
	if d > Game.THROW_RANGE + 0.3 or d < 1.5:
		return false
	return m.nades.landing(c, pos).distance_to(pos) < 1.8


func _throw(type: String, pos: Vector3) -> void:
	c.aim_dir = _dir_to(pos)
	if m.nades.throw(c, type, c.position.distance_to(pos)):
		_util_cd = randf_range(1.8, 3.0)


func _holding() -> bool:
	return (goal == Goal.HOLD or goal == Goal.GUARD or goal == Goal.STAGE) and _arrived


func _busy_with_bomb() -> bool:
	return m.planting_slot == c.slot or m.defusing_slot == c.slot


## Guarda por onde passou sem inimigo a vista: e para la que volta para recarregar.
func _remember_cover(delta: float) -> void:
	_cover_t -= delta
	if _cover_t > 0.0:
		return
	_cover_t = 0.4
	_cover_hist.append(c.position)
	if _cover_hist.size() > 4:
		_cover_hist.pop_front()
	cover_pos = _cover_hist[0]


# ------------------------------------------------------------------ percepcao
func _perceive() -> void:
	var best: Character = null
	var best_d := INF
	for e in m.chars:
		if e.team == c.team or not e.alive:
			continue
		var d := c.position.distance_to(e.position)
		if d < best_d and m.can_see(c, e):
			best = e
			best_d = d
	if best != null:
		if best != target:
			target = best
			# quem esta parado segurando um angulo reage melhor; quem corre reage pior
			var mult := 1.0
			if (goal == Goal.HOLD or goal == Goal.GUARD or goal == Goal.STAGE) and _arrived:
				mult = 0.45
			elif c.move_speed > float(c.weapon()["speed"]) * 0.6:
				mult = 1.4
			if investigate_t > 0.0 or m.time_now - noise_t < 2.0:
				mult *= 0.75  # ja estava mirando para la
			react_t = reaction * mult
			aim_err = randf_range(-err_deg, err_deg) * mult
			strafe_t = 0.0
			will_stop = randf() < stop_chance
			planted = false
			fight_t = 0.0
		lost_t = 0.0
		last_known = best.position
	elif target != null:
		lost_t += 0.1
		if lost_t > 0.5:
			last_known = target.position
			target = null
			investigate_t = 3.5
	# informacao do time: inimigo avistado por aliados recentemente e perto -> pre-mira
	if target == null and investigate_t <= 0.0:
		var intel: Dictionary = m.intel[c.team]
		var best_p := Vector3.ZERO
		var best_k := INF
		for slot in intel:
			var info: Dictionary = intel[slot]
			if m.time_now - float(info["t"]) < 3.0:
				var p: Vector3 = info["pos"]
				var d := c.position.distance_to(p)
				if d < 15.0 and d < best_k:
					best_k = d
					best_p = p
		if best_k < INF:
			noise_pos = best_p
			noise_t = m.time_now


# ------------------------------------------------------------------ combate
func _prefers_stop(dist: float) -> bool:
	if not will_stop:
		return false
	match c.weapon_id:
		"shotgun":
			return false
		"smg":
			return dist > 5.5
		"pistol", "heavy_pistol":
			return dist > 4.0
		"smg45":
			return dist > 5.5
	return true  # fuzil e sniper: sempre para


func _engage(delta: float) -> Array:
	var to := target.position - c.position
	to.y = 0.0
	var dist := to.length()
	var dir := Vector2(to.x, to.z).normalized()
	var aim := c.aim_dir
	react_t -= delta
	if react_t <= 0.0:
		aim_err = move_toward(aim_err, 0.0, delta * err_deg * 1.6)
		aim = dir.rotated(deg_to_rad(aim_err))
	var w := c.weapon()
	var rng: float = w["range"]
	var perp := Vector2(-dir.y, dir.x) * strafe_dir
	strafe_t -= delta
	if strafe_t <= 0.0:
		strafe_t = randf_range(0.45, 1.2)
		if randf() < 0.7:
			strafe_dir = -strafe_dir
	if _blocked(perp, 1.3):
		strafe_dir = -strafe_dir
		perp = -perp

	var move := Vector2.ZERO
	# plantando/desarmando: fica parado
	if _busy_with_bomb():
		return [Vector2.ZERO, aim]
	var half := deg_to_rad(float(w["fire_angle"])) * 0.5
	var on_target := react_t <= 0.0 and absf(c.aim_dir.angle_to(dir)) < half and dist <= rng
	var to_cover := c.position.distance_to(cover_pos)
	var holding := _holding()

	if c.reloading or c.ammo <= 0:
		# sai da linha de tiro para recarregar
		planted = false
		if to_cover > 0.8:
			move = _move_to(cover_pos, delta)
		else:
			move = perp * 0.4
	elif retreat_t > 0.0:
		retreat_t -= delta
		planted = false
		move = _move_to(cover_pos, delta) if to_cover > 0.8 else -dir * 0.6 + perp * 0.5
	elif c.hp < 35.0 and target.hp > c.hp + 20.0 and randf() < 0.03:
		retreat_t = 1.4
	elif dist > rng * 0.92:
		# fora do alcance: quem segura angulo espera; os outros chegam andando (sem perder precisao)
		planted = false
		if not holding:
			move = _move_to(target.position, delta).limit_length(0.32)
	elif on_target and _prefers_stop(dist):
		# counter-strafe: para, atira uma rajada, da um passo lateral e para de novo
		fight_t -= delta
		if planted:
			move = Vector2.ZERO
			if fight_t <= 0.0:
				planted = false
				fight_t = randf_range(0.18, 0.38)
		elif holding and fight_t <= 0.0 and c.move_speed < 1.0:
			planted = true
			var b0: Array = BURST.get(c.weapon_id, [0.5, 0.9])
			fight_t = randf_range(b0[0], b0[1])
		else:
			move = perp * 0.9
			if fight_t <= 0.0:
				planted = true
				var b: Array = BURST.get(c.weapon_id, [0.5, 0.9])
				fight_t = randf_range(b[0], b[1])
	elif c.weapon_id == "shotgun":
		move = dir * 0.7 + perp * 0.5
	elif dist < rng * 0.3:
		move = -dir * 0.5 + perp * 0.8
	elif will_stop and holding and dist > 4.0 and c.weapon_id != "shotgun":
		# segurando angulo: fica parado mirando (nao estraga a precisao saindo correndo)
		move = Vector2.ZERO
	else:
		# ainda mirando: desvia de lado
		move = perp * 0.85 + dir * 0.1
	if move.length() > 0.1 and _blocked(move.normalized(), 0.9):
		move = perp if not planted else Vector2.ZERO
	return [move, aim]


# ------------------------------------------------------------------ objetivos
func _objective(delta: float) -> Array:
	var move := Vector2.ZERO
	var aim := c.aim_dir

	# bomba no chao: atacante vai buscar
	if c.team == Game.TEAM_ATK and m.bomb_mode == Defs.BombMode.DROPPED and goal == Goal.FETCH_BOMB:
		move = _move_to(m.bomb_pos, delta)
		return [move, _path_aim(move)]

	if c.has_bomb and m.phase == Defs.Phase.LIVE:
		var here: String = m.map.site_at(c.position)
		if here != "" and (goal == Goal.PLANT or (goal == Goal.ROUTE and _route_done())):
			goal = Goal.PLANT
			if m.planting_slot != c.slot:
				m.server_action(c.slot, "plant")
			return [Vector2.ZERO, _sweep_aim(_facing_hint())]

	match goal:
		Goal.ROUTE:
			if start_delay > 0.0 and m.phase == Defs.Phase.LIVE:
				start_delay -= delta
				aim = _sweep_aim(_facing_hint())
			elif wp_i < waypoints.size():
				var wp := waypoints[wp_i]
				if c.position.distance_to(wp) < 1.6:
					wp_i += 1
				move = _move_to(wp, delta)
				aim = _path_aim(move)
			elif route_end_hold and not waypoints.is_empty():
				# finta: segura a porta do site fazendo pressao
				var last := waypoints[waypoints.size() - 1]
				order_hold(last, m.map.site_center[site] if site != "" else last, "fake")
			else:
				# chegou no site
				if c.has_bomb:
					goal = Goal.PLANT
				else:
					var spot := _guard_spot_for(site)
					order_guard(spot[0], spot[1])
		Goal.HOLD, Goal.GUARD, Goal.STAGE:
			if c.position.distance_to(hold_pos) > 0.9:
				move = _move_to(hold_pos, delta)
				aim = _path_aim(move)
				if c.position.distance_to(hold_pos) < 4.0:
					aim = _dir_to(hold_look)
			else:
				_arrived = true
				aim = _sweep_aim(_dir_to(hold_look))
				# pequeno "peek" lateral para parecer vivo (devagar: nao perde precisao)
				if goal != Goal.STAGE:
					move = Vector2.from_angle(sweep * 0.7).normalized() * 0.15
		Goal.PLANT:
			var spot2: Vector3 = m.map.site_center[site] if site != "" else c.position
			if m.map.site_at(c.position) == "":
				move = _move_to(spot2, delta)
				aim = _path_aim(move)
		Goal.DEFUSE:
			var d: float = c.position.distance_to(m.bomb_pos)
			if d > 1.0 and d < 13.0 and _should_wait_retake():
				# retomada em grupo: espera um aliado chegar (ou o tempo apertar)
				aim = _sweep_aim(_dir_to(m.bomb_pos))
			elif d > 1.0:
				move = _move_to(m.bomb_pos, delta)
				aim = _path_aim(move)
				if d < 5.0:
					aim = _sweep_aim(_facing_hint())
			else:
				if m.defusing_slot != c.slot:
					m.server_action(c.slot, "defuse")
				aim = _sweep_aim(_facing_hint())
		_:
			aim = _sweep_aim(_facing_hint())
	return [move, aim]


func _should_wait_retake() -> bool:
	if m.bomb_time < 20.0:
		return false
	var alive_def := 0
	var near := 0
	for o in m.chars:
		if o.team == c.team and o.alive:
			alive_def += 1
			if o != c and o.position.distance_to(m.bomb_pos) < 15.0:
				near += 1
	return alive_def > 1 and near == 0


func _route_done() -> bool:
	return goal != Goal.ROUTE or wp_i >= waypoints.size()


func _guard_spot_for(s: String) -> Array:
	if s == "":
		s = "A"
	var ents: Array = MapData.SITE_ENTRANCES[s]
	var look: Vector3 = m.map.tpos(ents[randi() % ents.size()])
	var pos: Vector3 = m.map.random_site_tile(s)
	return [pos, look]


## Para onde olhar quando nao ha nada acontecendo.
func _facing_hint() -> Vector2:
	if m.phase == Defs.Phase.PLANTED or goal == Goal.DEFUSE:
		if c.team == Game.TEAM_DEF:
			# defensor desarmando: olha para a entrada mais proxima dos atacantes
			var s: String = m.bomb_site if m.bomb_site != "" else "A"
			var ents: Array = MapData.SITE_ENTRANCES[s]
			return _dir_to(m.map.tpos(ents[1]))
		return _dir_to(m.bomb_pos)
	if goal == Goal.HOLD or goal == Goal.GUARD or goal == Goal.STAGE:
		return _dir_to(hold_look)
	return Vector2(0, -1) if c.team == Game.TEAM_ATK else Vector2(0, 1)


func _sweep_aim(base: Vector2) -> Vector2:
	return base.rotated(sin(sweep * 0.9) * 0.35)


func _path_aim(move: Vector2) -> Vector2:
	# perto do site alvo, entra mirando nos cantos do site em vez de olhar para o chao a frente
	if c.team == Game.TEAM_ATK and site != "" and goal == Goal.ROUTE:
		var sc: Vector3 = m.map.site_center[site]
		if c.position.distance_to(sc) < 12.0:
			return _sweep_aim(_dir_to(sc))
	if move.length() > 0.2:
		return move.normalized().rotated(sin(sweep * 1.3) * 0.25)
	return c.aim_dir


func _dir_to(p: Vector3) -> Vector2:
	var v := Vector2(p.x - c.position.x, p.z - c.position.z)
	if v.length() < 0.01:
		return c.aim_dir
	return v.normalized()


# ------------------------------------------------------------------ navegacao
func _move_to(dest: Vector3, delta: float) -> Vector2:
	repath_t -= delta
	if path.is_empty() or dest.distance_to(path_goal) > 1.0 or repath_t <= 0.0:
		path = m.map.find_path(c.position, dest)
		path_goal = dest
		path_i = 0
		repath_t = 1.2
	while path_i < path.size() and Vector2(c.position.x - path[path_i].x, c.position.z - path[path_i].z).length() < 0.55:
		path_i += 1
	smooth_t -= delta
	if smooth_t <= 0.0 and path_i < path.size() - 1:
		smooth_t = 0.2
		if _clear_line(c.position, path[path_i + 1]):
			path_i += 1
	if path_i >= path.size():
		var v := Vector2(dest.x - c.position.x, dest.z - c.position.z)
		return v.normalized() if v.length() > 0.3 else Vector2.ZERO
	var p := path[path_i]
	var to := Vector2(p.x - c.position.x, p.z - c.position.z)
	return to.normalized() if to.length() > 0.05 else Vector2.ZERO


func _clear_line(a: Vector3, b: Vector3) -> bool:
	var dir := Vector3(b.x - a.x, 0, b.z - a.z)
	if dir.length() < 0.01:
		return true
	var side := Vector3(-dir.z, 0, dir.x).normalized() * (Character.RADIUS + 0.05)
	var space := c.get_world_3d().direct_space_state
	for off in [Vector3.ZERO, side, -side]:
		var q := PhysicsRayQueryParameters3D.create(a + off + Vector3(0, 0.5, 0), b + off + Vector3(0, 0.5, 0), 1)
		if not space.intersect_ray(q).is_empty():
			return false
	return true


func _blocked(dir: Vector2, dist: float) -> bool:
	var space := c.get_world_3d().direct_space_state
	var from := c.position + Vector3(0, 0.6, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(dir.x, 0, dir.y) * dist, 1)
	return not space.intersect_ray(q).is_empty()


func _separation() -> Vector2:
	var push := Vector2.ZERO
	for o in m.chars:
		if o == c or not o.alive or o.team != c.team:
			continue
		var v := Vector2(c.position.x - o.position.x, c.position.z - o.position.z)
		var d := v.length()
		if d < 1.3 and d > 0.01:
			push += v / d * (1.3 - d)
	return push


func _check_stuck(delta: float, move: Vector2) -> void:
	if move.length() < 0.3:
		stuck_t = 0.0
		_last_pos = c.position
		return
	stuck_t += delta
	if stuck_t > 0.8:
		if c.position.distance_to(_last_pos) < 0.4:
			path = PackedVector3Array()
			repath_t = 0.0
			strafe_dir = -strafe_dir
		stuck_t = 0.0
		_last_pos = c.position


func _turn_to(desired: Vector2, delta: float) -> void:
	if desired.length() < 0.01:
		return
	var cur := c.aim_dir.angle()
	var diff := wrapf(desired.angle() - cur, -PI, PI)
	var step := turn_speed * delta
	cur += clampf(diff, -step, step)
	c.aim_dir = Vector2.from_angle(cur)
