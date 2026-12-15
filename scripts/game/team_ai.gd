class_name TeamAI
extends RefCounted
## Coordenador tatico dos bots, como o IGL de um time de CS (roda so no anfitriao).
## No inicio de cada rodada escolhe a economia e a tatica de cada time, distribui papeis
## e, durante a rodada, faz as chamadas: hora de entrar, rotacao, recuo e retomada.
##
## Terroristas: RUSH, EXECUTE (reunir e entrar juntos), PADRAO (espalhar, pegar info e decidir),
## SPLIT (mesmo site por dois acessos), FINTA (pressao num site, bomba no outro) + LURK.
## Policia: 2-1-2, STACK (empilhar num site lendo o adversario), AGRESSIVO (push por informacao)
## e RETAKE (ceder o site e voltar juntos). Quando ficam em desvantagem, seguram e recuam (delay).

enum Atk {RUSH, EXECUTE, DEFAULT, SPLIT, FAKE}
enum Def {STANDARD, STACK, AGGRO, RETAKE}
const ATK_NAMES := ["RUSH", "EXECUTE", "PADRAO", "SPLIT", "FINTA"]
const DEF_NAMES := ["2-1-2", "STACK", "AGRESSIVO", "RETAKE"]
const ATK := 0
const DEF := 1
const SITE_R := 15.0  # raio que conta como "no site"

var m  # Match

# ---- terroristas
var atk := Atk.DEFAULT
var site := "A"
var fake_site := ""
var stage := 0  # 0 = espalhar/posicionar, 1 = reunir, 2 = entrar, 3 = pos-plant
var stage_t := 0.0
var go_t := -1.0
var called_switch := false
var lurker := -1
var fakers: Array[int] = []
var fake_contact_t := -1.0
var access := {}  # slot -> "lane" / "mid" / "ct"
var losses_at := {"A": 0, "B": 0}
var kills_at := {"A": 0, "B": 0}
var last_ct_stack := ""  # site onde a policia empilhou na rodada anterior (lido pelos TR)
var _ct_seen_max := {"A": 0, "B": 0}

# ---- policia
var def := Def.STANDARD
var stack_site := ""
var home := {}  # slot -> [pos, look, area]
var aggro_slot := -1
var aggro_until := 0.0
var hit_site := ""  # site que a policia acha que esta sendo atacado
var hit_t := -100.0
var fell_back := {}  # sites onde ja recuou nesta rodada (recua uma vez so)
var falling_back := false
var regroup_t := -1.0
var retake_called := false
var history: Array[String] = []  # onde os TR jogaram nas ultimas rodadas (lido pela policia)

var t := 0.0  # segundos desde o inicio da rodada (fase viva)
var mode := ["full", "full"]  # economia de cada time


func _init(match_node) -> void:
	m = match_node


# ================================================================== utilitarios
func _bots(team: int) -> Array[BotBrain]:
	var out: Array[BotBrain] = []
	for c in m.chars:
		if c.team == team and c.alive and m.brains.has(c.slot):
			out.append(m.brains[c.slot])
	return out


func _alive(team: int) -> int:
	return m.alive_count(team)


func _other(s: String) -> String:
	return "B" if s == "A" else "A"


func _p(v: Vector2, jitter := 0.5) -> Vector3:
	return m.map.tpos(v) + Vector3(randf_range(-jitter, jitter), 0, randf_range(-jitter, jitter))


func radio(team: int, text: String, voice := "") -> void:
	m._s2c_event.rpc("radio", [team, text, voice])


## Inimigos de `team` vistos (ou ouvidos) recentemente perto do site s.
func _threat(team: int, s: String, window := 4.0) -> int:
	var center: Vector3 = m.map.site_center[s]
	var n := 0
	var intel: Dictionary = m.intel[team]
	for slot in intel:
		var info: Dictionary = intel[slot]
		if m.time_now - float(info["t"]) < window and (info["pos"] as Vector3).distance_to(center) < SITE_R:
			n += 1
	# passos e tiros ouvidos somam meia pessoa cada
	var heard := 0
	for h in m.heard[team]:
		if m.time_now - float(h[1]) < window and (h[0] as Vector3).distance_to(center) < SITE_R:
			heard += 1
	return n + heard / 2


func _near_site(p: Vector3) -> String:
	for s in ["A", "B"]:
		if p.distance_to(m.map.site_center[s]) < SITE_R + 3.0:
			return s
	return ""


# ================================================================== economia
func buy_mode(team: int) -> String:
	if m.round_no <= 1:
		return "pistol"
	var total := 0
	var n := 0
	for c in m.chars:
		if c.team == team:
			total += c.money
			n += 1
	var avg := float(total) / maxf(n, 1)
	if avg >= 3300.0:
		return "full"
	var desperate: bool = m.score[1 - team] >= m.rounds_to_win - 1
	if avg >= 1900.0 and (desperate or m.loss_streak[team] >= 2 or randf() < 0.3):
		return "force"
	return "eco"


func buy_for(c: Character) -> void:
	var md: String = mode[c.team]
	if md == "eco" and c.money >= 5000:
		md = "full"  # quem esta rico compra mesmo assim
	match md:
		"pistol":
			if c.money >= Game.ARMOR_PRICE and randf() < 0.7:
				m._buy(c, "armor")
			elif c.money >= 700 and randf() < 0.5:
				m._buy(c, "heavy_pistol")
			_buy_nades(c, 1)
		"eco":
			if c.money >= 1400 and randf() < 0.35:
				m._buy(c, "heavy_pistol")
			_buy_nades(c, 1 if randf() < 0.4 else 0)
		"force":
			if c.money >= 2700 + 650:
				m._buy(c, "rifle")
			elif c.money >= 1600 and randf() < 0.35:
				m._buy(c, "shotgun")
			elif c.money >= 1250 and randf() < 0.5:
				m._buy(c, "smg")
			elif c.money >= 1050:
				m._buy(c, "smg45")
			if c.money >= Game.ARMOR_PRICE and c.armor < 20.0:
				m._buy(c, "armor")
			_buy_nades(c, 2)
		_:
			var r := randf()
			if c.money >= 4200 + 650 and r < 0.18:
				m._buy(c, "sniper")
			elif c.money >= 3300 + 650 and r < 0.32:
				m._buy(c, "dmr")
			elif c.money >= 2700:
				m._buy(c, "rifle")
			elif c.money >= 1250:
				m._buy(c, "smg")
			if c.money >= Game.ARMOR_PRICE and c.armor < 20.0:
				m._buy(c, "armor")
			_buy_nades(c, 4)


## Compra ate `n` granadas com o que sobrou, na ordem de utilidade para o lado.
func _buy_nades(c: Character, n: int) -> void:
	var wish: Array = ["smoke", "flash", "molotov", "he", "flash"] if c.team == ATK else ["flash", "molotov", "he", "smoke", "flash"]
	var got := 0
	for t in wish:
		if got >= n:
			return
		if c.money - int(Game.NADES[t]["price"]) < 0:
			continue
		if m._buy(c, t):
			got += 1


# ================================================================== inicio da rodada
func start_round() -> void:
	t = 0.0
	mode = [buy_mode(ATK), buy_mode(DEF)]
	_plan_attack()
	_plan_defense()
	if Game.autotest:
		print("[tatica] rodada %d  TR=%s site=%s%s lurker=%d eco=%s  |  POL=%s%s eco=%s" % [m.round_no,
			ATK_NAMES[atk], site, (" finta=" + fake_site) if fake_site != "" else "", lurker, mode[ATK],
			DEF_NAMES[def], (" " + stack_site) if def == Def.STACK else "", mode[DEF]])


func end_round() -> void:
	# a policia lembra onde os TR jogaram; os TR lembram se a policia empilhou num site
	var played: String = m.bomb_site if m.bomb_site != "" else (site if stage >= 2 else "")
	if played != "":
		history.append(played)
		if history.size() > 5:
			history.pop_front()
	last_ct_stack = ""
	for s in ["A", "B"]:
		if int(_ct_seen_max[s]) >= 3:
			last_ct_stack = s


# ---------------------------------------------------------------- terroristas
func _plan_attack() -> void:
	stage = 0
	stage_t = 0.0
	go_t = -1.0
	called_switch = false
	lurker = -1
	fakers.clear()
	fake_site = ""
	fake_contact_t = -1.0
	access.clear()
	losses_at = {"A": 0, "B": 0}
	kills_at = {"A": 0, "B": 0}
	_ct_seen_max = {"A": 0, "B": 0}

	site = "A" if randf() < 0.5 else "B"
	if last_ct_stack == site and randf() < 0.75:
		site = _other(site)  # leitura: nao bate de frente no stack da rodada passada
	var bots := _bots(ATK)
	var n := bots.size()
	var w := {Atk.RUSH: 14, Atk.EXECUTE: 24, Atk.DEFAULT: 26, Atk.SPLIT: 18, Atk.FAKE: 18}
	if mode[ATK] == "eco":
		w[Atk.RUSH] = 60
	if _alive(ATK) < 4:
		w[Atk.SPLIT] = 4
		w[Atk.FAKE] = 6
	atk = _weighted(w) as Atk
	if n == 0:
		m.atk_site = site
		return
	if atk == Atk.FAKE:
		fake_site = _other(site)

	# lurk: um jogador sozinho pelo outro lado para pegar rotacoes e costas
	if atk != Atk.RUSH and n >= 4 and randf() < 0.6:
		for b in bots:
			if not b.c.has_bomb:
				lurker = b.c.slot
				break
	if atk == Atk.FAKE:
		var want := 2 if n >= 4 else 1
		for b in bots:
			if fakers.size() < want and not b.c.has_bomb and b.c.slot != lurker:
				fakers.append(b.c.slot)

	var i := 0
	for b in bots:
		var slot := b.c.slot
		if slot == lurker:
			b.role = "lurk"
			b.quiet = true
			var ls: Dictionary = MapData.STAGING[_other(site)]["lane"]
			b.order_stage(_p(ls["at"]), m.map.tpos(ls["look"]), site)
			continue
		if fakers.has(slot):
			b.role = "fake"
			var fs: Dictionary = MapData.STAGING[fake_site]["lane" if fakers.find(slot) == 0 else "mid"]
			var pts: Array[Vector3] = [_p(fs["at"]), _p(fs["entry"][0], 0.3)]
			b.order_route(pts, fake_site, 0.0)
			b.route_end_hold = true
			continue
		match atk:
			Atk.RUSH:
				b.role = "rush"
				b.order_route(_entry_route(site, "mid" if (i % 2 == 0) else "lane"), site, randf_range(0.0, 0.6))
			Atk.DEFAULT:
				b.role = "default"
				var spot: Array = MapData.CONTROL[(i + (2 if b.c.has_bomb else 0)) % MapData.CONTROL.size()]
				if b.c.has_bomb:
					spot = MapData.CONTROL[2]  # bomba fica no meio, protegida
				b.order_hold(_p(spot[0]), m.map.tpos(spot[1]), "ctrl")
			Atk.SPLIT:
				b.role = "split"
				var acc := "lane" if (i % 2 == 0) else "ct"
				if b.c.has_bomb:
					acc = "lane"
				_stage(b, acc)
			_:  # EXECUTE e o grupo principal da FINTA
				b.role = "exec"
				_stage(b, "mid" if (i % 2 == 0 or b.c.has_bomb) else "lane")
				b.quiet = atk == Atk.FAKE  # na finta o grupo principal espera em silencio
		i += 1
	m.atk_site = site
	match atk:
		Atk.RUSH:
			radio(ATK, "Rush no %s! Todo mundo junto, sem parar." % site)
		Atk.EXECUTE:
			radio(ATK, "Execute no %s: reunir na entrada e entrar juntos." % site)
		Atk.DEFAULT:
			radio(ATK, "Padrao: espalhar, pegar informacao e decidir o site.")
		Atk.SPLIT:
			radio(ATK, "Split no %s: metade pelo corredor, metade pelo meio." % site)
		Atk.FAKE:
			radio(ATK, "Finta no %s, o resto espera em silencio no %s." % [fake_site, site])
	if lurker >= 0:
		radio(ATK, "%s vai de lurk pelo %s." % [m.get_char(lurker).display_name, _other(site)])


func _stage(b: BotBrain, acc: String) -> void:
	var st: Dictionary = MapData.STAGING[site][acc]
	access[b.c.slot] = acc
	b.order_stage(_p(st["at"], 0.7), m.map.tpos(st["look"]), site)


func _entry_route(s: String, acc: String, from_staging := true) -> Array[Vector3]:
	var st: Dictionary = MapData.STAGING[s][acc]
	var pts: Array[Vector3] = []
	if from_staging:
		pts.append(_p(st["at"]))
	for v in st["entry"]:
		pts.append(_p(v, 0.4))
	pts.append(m.map.random_site_tile(s))
	return pts


func _closest_access(c: Character, s: String) -> String:
	var best := "mid"
	var bd := INF
	for acc in ["lane", "mid", "ct"]:
		var d: float = c.position.distance_to(m.map.tpos(MapData.STAGING[s][acc]["at"]))
		if d < bd:
			bd = d
			best = acc
	return best


func _go(text: String) -> void:
	stage = 2
	go_t = t
	for b in _bots(ATK):
		var slot := b.c.slot
		if slot == lurker or fakers.has(slot):
			continue
		var acc: String = access.get(slot, _closest_access(b.c, site))
		b.quiet = false
		b.order_route(_entry_route(site, acc, b.goal != BotBrain.Goal.STAGE or not b.arrived()), site,
			randf_range(0.0, 0.35))
	_execute_utility(site)
	radio(ATK, text)


## Granadas da entrada: fumaca no lado da policia, flash e molotov dentro do site.
func _execute_utility(s: String) -> void:
	var center: Vector3 = m.map.site_center[s]
	var ct_side: Vector3 = m.map.tpos(MapData.FALLBACK[s][0])
	var smoke_at := center.lerp(ct_side, 0.55)
	var did := {}
	for b in _bots(ATK):
		var c := b.c
		if b.c.slot == lurker or fakers.has(b.c.slot):
			continue
		if not did.has("smoke") and int(c.nades["smoke"]) > 0:
			b.order_util("smoke", smoke_at)
			did["smoke"] = true
		elif int(c.nades["flash"]) > 0 and int(did.get("flash", 0)) < 2:
			b.order_util("flash", center + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)))
			did["flash"] = int(did.get("flash", 0)) + 1
		elif not did.has("molotov") and int(c.nades["molotov"]) > 0:
			b.order_util("molotov", m.map.random_site_tile(s))
			did["molotov"] = true


func _tick_attack() -> void:
	if _bots(ATK).is_empty():
		return
	stage_t += 0.5
	# a policia empilhada aparece na informacao dos TR: lembra para a proxima rodada
	for s in ["A", "B"]:
		_ct_seen_max[s] = maxi(int(_ct_seen_max[s]), _threat(ATK, s, 2.0))

	if m.phase == Defs.Phase.PLANTED:
		if stage != 3:
			stage = 3
		return

	var time_left: float = m.phase_time
	match stage:
		0:
			if atk == Atk.DEFAULT:
				var decide := stage_t > randf_range(16.0, 26.0) or time_left < 60.0
				if decide:
					# leitura: vai no site com menos policia vista (ou onde ja abriu kill)
					var ta := _threat(ATK, "A", 12.0) - int(kills_at["A"])
					var tb := _threat(ATK, "B", 12.0) - int(kills_at["B"])
					var prev := site
					if ta != tb:
						site = "A" if ta < tb else "B"
					m.atk_site = site
					for b in _bots(ATK):
						if b.c.slot != lurker:
							var acc := _closest_access(b.c, site)
							access[b.c.slot] = acc
							var st: Dictionary = MapData.STAGING[site][acc]
							b.order_stage(_p(st["at"], 0.7), m.map.tpos(st["look"]), site)
					stage = 1
					stage_t = 0.0
					if ta != tb:
						radio(ATK, "Info: mais policia no %s. Vamos de %s!" % [_other(site), site])
					else:
						radio(ATK, "Sem info clara. Vamos de %s, reunir na entrada." % site)
					if prev != site and lurker >= 0:
						_relurk()
			elif atk == Atk.RUSH:
				stage = 2
				go_t = t
			else:
				stage = 1
				stage_t = 0.0
		1:
			var main := 0
			var ready := 0
			var contact := false
			for b in _bots(ATK):
				if b.c.slot == lurker or fakers.has(b.c.slot):
					continue
				main += 1
				if b.arrived():
					ready += 1
				if b.target != null:
					contact = true
			var frac := float(ready) / maxf(main, 1)
			if atk == Atk.FAKE:
				if fake_contact_t < 0.0:
					for f in fakers:
						if m.intel[DEF].has(f) and m.time_now - float(m.intel[DEF][f]["t"]) < 2.0:
							fake_contact_t = t
					if fake_contact_t < 0.0 and m.time_now - _last_shot(fakers) < 1.0:
						fake_contact_t = t
				var fake_ok := fake_contact_t >= 0.0 and t - fake_contact_t > 5.0
				if (fake_ok and frac >= 0.6) or stage_t > 32.0 or time_left < 45.0 or contact:
					_go("Eles giraram pro %s? Agora: bomba no %s, vai vai vai!" % [fake_site, site])
			elif frac >= 0.75 or stage_t > 24.0 or time_left < 42.0 or contact:
				_go("Vai, vai, vai! Entrando no %s juntos." % site)
		2:
			# chamada no meio da rodada: muito pesado no site -> rotaciona uma vez
			var alive_bots := _bots(ATK).size()
			if not called_switch and int(losses_at[site]) >= 2 and int(kills_at[site]) == 0 and alive_bots >= 2 \
					and time_left > 35.0 and m.bomb_mode != Defs.BombMode.PLANTED:
				called_switch = true
				site = _other(site)
				m.atk_site = site
				for b in _bots(ATK):
					b.quiet = false
					var acc := _closest_access(b.c, site)
					b.order_route(_entry_route(site, acc), site, 0.0)
				radio(ATK, "Muito pesado! Rotaciona pro %s, rapido!" % site, "on_my_way")
	# lurker: sai do esconderijo quando a entrada comeca, para pegar quem rotaciona
	if lurker >= 0 and stage >= 2 and go_t >= 0.0 and t - go_t > 6.0:
		var lb: BotBrain = m.brains.get(lurker)
		if lb and lb.c.alive and lb.goal == BotBrain.Goal.STAGE:
			var os := _other(site)
			var pts: Array[Vector3] = []
			for v in MapData.STAGING[os]["lane"]["entry"]:
				pts.append(_p(v, 0.3))
			pts.append(_p(Vector2(17.5, 4)))
			pts.append(_p(MapData.FALLBACK[site][0]))
			pts.append(m.map.random_site_tile(site))
			lb.order_route(pts, site, 0.0)
	# fakers: depois da entrada principal, seguem para o site da bomba pelo caminho dos rotacionadores
	if atk == Atk.FAKE and stage >= 2 and go_t >= 0.0 and t - go_t > 8.0:
		for f in fakers:
			var fb: BotBrain = m.brains.get(f)
			if fb and fb.c.alive and fb.goal == BotBrain.Goal.HOLD and fb.hold_area == "fake":
				var pts2: Array[Vector3] = [_p(Vector2(17.5, 5)), _p(MapData.FALLBACK[site][0]), m.map.random_site_tile(site)]
				fb.order_route(pts2, site, randf_range(0.0, 2.0))
	_fetch_bomb()


func _relurk() -> void:
	var lb: BotBrain = m.brains.get(lurker)
	if lb and lb.c.alive:
		var ls: Dictionary = MapData.STAGING[_other(site)]["lane"]
		lb.order_stage(_p(ls["at"]), m.map.tpos(ls["look"]), site)


func _last_shot(slots: Array[int]) -> float:
	var best := -100.0
	for s in slots:
		best = maxf(best, float(m.last_shot_t.get(s, -100.0)))
	return best


func _fetch_bomb() -> void:
	if m.bomb_mode != Defs.BombMode.DROPPED:
		return
	var best: BotBrain = null
	var best_d := INF
	for b in _bots(ATK):
		var d: float = b.c.position.distance_to(m.bomb_pos)
		if d < best_d:
			best_d = d
			best = b
	if best and best.goal != BotBrain.Goal.FETCH_BOMB:
		best.order_fetch_bomb()
		radio(ATK, "%s, pega a bomba!" % best.c.display_name)


# ---------------------------------------------------------------- policia
func _plan_defense() -> void:
	home.clear()
	aggro_slot = -1
	hit_site = ""
	hit_t = -100.0
	fell_back = {}
	falling_back = false
	regroup_t = -1.0
	retake_called = false
	var recent := history.slice(maxi(0, history.size() - 3))
	var ca := recent.count("A")
	var cb := recent.count("B")
	var w := {Def.STANDARD: 40, Def.STACK: 14, Def.AGGRO: 24, Def.RETAKE: 18}
	stack_site = "A" if randf() < 0.5 else "B"
	if ca >= 2 or cb >= 2:
		# leitura: os TR insistem num site
		w[Def.STACK] += 40
		stack_site = "A" if ca >= cb else "B"
	if mode[DEF] == "eco":
		w[Def.STACK] += 25
		w[Def.AGGRO] += 10
	def = _weighted(w) as Def

	var size := 0
	for c in m.chars:
		if c.team == DEF:
			size += 1
	var areas: Array
	if def == Def.STACK:
		var o := _other(stack_site)
		areas = [stack_site, stack_site, "MID", stack_site, o] if size >= 5 else [stack_site, stack_site, o]
	else:
		areas = ["A", "B", "A", "B", "MID"] if size >= 5 else ["A", "B", "MID"]
	var used := {"A": [], "B": [], "MID": []}
	var di := 0
	var bots_list: Array[BotBrain] = []
	for c in m.chars:
		if c.team != DEF:
			continue
		var area: String = areas[di % areas.size()]
		di += 1
		if not m.brains.has(c.slot):
			continue
		var b: BotBrain = m.brains[c.slot]
		var spot := _pick_hold(area, used[area])
		home[c.slot] = [spot[0], spot[1], area]
		b.role = "anchor" if area != "MID" else "mid"
		b.order_hold(spot[0], spot[1], area)
		bots_list.append(b)
	if def == Def.AGGRO and not bots_list.is_empty():
		var pick: BotBrain = bots_list[0]
		for b in bots_list:
			if b.hold_area == "MID":
				pick = b
		var area2: String = pick.hold_area
		var opts: Array = MapData.AGGRO[area2]
		var a: Array = opts[randi() % opts.size()]
		aggro_slot = pick.c.slot
		aggro_until = randf_range(14.0, 22.0)
		pick.role = "aggro"
		pick.order_hold(_p(a[0], 0.4), m.map.tpos(a[1]), area2)
	match def:
		Def.STANDARD:
			radio(DEF, "2-1-2: dois no A, um no meio, dois no B.")
		Def.STACK:
			radio(DEF, "Stack no %s: eles estao vindo muito por la." % stack_site)
		Def.AGGRO:
			if aggro_slot >= 0:
				radio(DEF, "%s vai dar um push por informacao." % m.get_char(aggro_slot).display_name)
		Def.RETAKE:
			radio(DEF, "Se entrarem pesado, recua: a gente retoma junto.")


func _pick_hold(area: String, used: Array) -> Array:
	var opts: Array = MapData.HOLDS[area].duplicate()
	if MapData.OFF_ANGLES.has(area) and randf() < 0.4:
		opts = MapData.OFF_ANGLES[area].duplicate() + opts  # angulo pouco obvio primeiro
	for o in opts:
		if not used.has(o[0]):
			used.append(o[0])
			return [_p(o[0], 0.3), m.map.tpos(o[1])]
	var h: Array = opts[randi() % opts.size()]
	return [_p(h[0], 0.6), m.map.tpos(h[1])]


func _tick_defense() -> void:
	var bots := _bots(DEF)
	if bots.is_empty():
		return
	# push por informacao: volta para casa depois de um tempo ou de achar alguem
	if aggro_slot >= 0 and t > aggro_until:
		var ab: BotBrain = m.brains.get(aggro_slot)
		if ab and ab.c.alive and ab.target == null and home.has(aggro_slot):
			var h: Array = home[aggro_slot]
			ab.order_hold(h[0], h[1], h[2])
			ab.role = "anchor"
		aggro_slot = -1

	if m.phase == Defs.Phase.PLANTED:
		_tick_retake(bots)
		return

	# leitura do site atacado (visto + ouvido). So muda de ideia com evidencia clara (histerese).
	var ths := {}
	var best_s := ""
	var best_th := 0
	for s in ["A", "B"]:
		var th := _threat(DEF, s)
		var carrier: Character = m.get_char(m.bomb_carrier)
		if carrier and m.bomb_mode == Defs.BombMode.CARRIED and m.intel[DEF].has(carrier.slot) \
				and m.time_now - float(m.intel[DEF][carrier.slot]["t"]) < 4.0 \
				and carrier.position.distance_to(m.map.site_center[s]) < SITE_R:
			th += 1
		ths[s] = th
		if th > best_th:
			best_th = th
			best_s = s
	if best_th >= 2 and best_s != hit_site:
		if hit_site == "" or (best_th >= int(ths[hit_site]) + 2 and t - hit_t > 8.0):
			_site_hit(best_s, best_th)
	# reagrupados no recuo: voltam juntos para o site
	if falling_back and hit_site != "":
		var fb: Vector3 = m.map.tpos(MapData.FALLBACK[hit_site][0])
		var at := 0
		for b in bots:
			if b.c.position.distance_to(fb) < 4.0:
				at += 1
		if (at >= mini(3, bots.size()) or t - regroup_t > 10.0) and m.phase == Defs.Phase.LIVE:
			falling_back = false
			var used := []
			for b in bots:
				var spot := _pick_hold(hit_site, used)
				b.order_hold(spot[0], spot[1], hit_site)
			radio(DEF, "Agrupamos. Retomando o %s juntos!" % hit_site, "go")


func site_threat_for_debug(s: String) -> int:
	return _threat(DEF, s)


func _site_hit(s: String, th: int) -> void:
	var prev := hit_site
	hit_site = s
	hit_t = t
	var bots := _bots(DEF)
	var anchors := 0
	for b in bots:
		if b.hold_area == s:
			anchors += 1
	var outnumbered := th >= anchors + 3
	if (def == Def.RETAKE or outnumbered) and not fell_back.has(s):
		fell_back[s] = true
		# delay/retake: quem esta no site recua para o ponto de reagrupamento, o resto vem para la
		falling_back = true
		regroup_t = t
		var fb: Array = MapData.FALLBACK[s]
		for b in bots:
			b.order_hold(_p(fb[0], 1.0), m.map.tpos(fb[1]), s)
		if def == Def.RETAKE:
			radio(DEF, "Entraram no %s! Recua e espera, retake juntos." % s, "fallback")
		else:
			radio(DEF, "Sao muitos no %s! Segura atrasando e recua, todos para la." % s, "fallback")
		return
	# rotacao normal: deixa um no outro site (a nao ser que seja muito pesado)
	var other := _other(s)
	var keep_one := th < 4 and prev == ""
	var used := []
	for b in bots:
		if b.hold_area == s:
			continue
		if keep_one and b.hold_area == other:
			keep_one = false
			continue
		var spot := _pick_hold(s, used)
		b.order_hold(spot[0], spot[1], s)
	radio(DEF, "Estao no %s! Rotacionando." % s, "on_my_way")


func _tick_retake(bots: Array[BotBrain]) -> void:
	if retake_called:
		for b in bots:
			if b.goal != BotBrain.Goal.DEFUSE:
				b.order_defuse()
		return
	# reune no ponto de reagrupamento e entra junto (ou vai direto se o tempo apertar / estiver sozinho)
	var fb: Array = MapData.FALLBACK[m.bomb_site if m.bomb_site != "" else "A"]
	var fp: Vector3 = m.map.tpos(fb[0])
	var at := 0
	for b in bots:
		if b.goal != BotBrain.Goal.HOLD or b.hold_area != "retake":
			b.order_hold(_p(fb[0], 1.0), m.map.tpos(fb[1]), "retake")
		if b.c.position.distance_to(fp) < 5.0:
			at += 1
	if regroup_t < 0.0:
		regroup_t = t
		radio(DEF, "Bomba no %s. Junta no spawn e retoma junto!" % m.bomb_site, "regroup")
	if bots.size() <= 1 or at >= mini(3, bots.size()) or m.bomb_time < 22.0 or t - regroup_t > 9.0:
		retake_called = true
		var flashed := 0
		for b in bots:
			b.order_defuse()
			if flashed < 2 and int(b.c.nades["flash"]) > 0:
				b.order_util("flash", m.bomb_pos + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), 8.0)
				flashed += 1
		radio(DEF, "Retake agora! Flash e entra!" if flashed > 0 else "Retake agora! Vai vai vai!", "go")


# ================================================================== eventos
func tick() -> void:
	if m.phase != Defs.Phase.LIVE and m.phase != Defs.Phase.PLANTED:
		return
	t += 0.5
	_tick_attack()
	_tick_defense()
	# bomba plantada: atacantes guardam a bomba em volta (cada um num angulo)
	if m.phase == Defs.Phase.PLANTED:
		for b in _bots(ATK):
			if b.goal != BotBrain.Goal.GUARD:
				var ang := randf() * TAU
				var p: Vector3 = m.bomb_pos + Vector3(cos(ang), 0, sin(ang)) * randf_range(3.5, 7.0)
				if not m.map.is_walkable_world(p) or not m.los(p, m.bomb_pos):
					p = m.bomb_pos + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
					if not m.map.is_walkable_world(p):
						p = m.bomb_pos
				b.quiet = false
				b.order_guard(p, m.bomb_pos)


func on_planted() -> void:
	regroup_t = -1.0
	retake_called = false
	radio(ATK, "Bomba plantada! Segura os angulos da bomba.", "guard_bomb")


func on_kill(v: Character, killer: Character) -> void:
	var s := _near_site(v.position)
	if s != "":
		if v.team == ATK:
			losses_at[s] = int(losses_at[s]) + 1
		else:
			kills_at[s] = int(kills_at[s]) + 1
	# troca de kill: aliados perto vao pra cima de quem matou
	var pos: Vector3 = killer.position if killer else v.position
	for b in _bots(v.team):
		if b.c.position.distance_to(v.position) < 16.0:
			b.on_ally_died(pos)
	# policial morto num site: o time trata como site atacado
	if v.team == DEF and m.phase == Defs.Phase.LIVE and s != "" and hit_site == "":
		_site_hit(s, 2)


func _weighted(w: Dictionary) -> int:
	var total := 0
	for k in w:
		total += maxi(int(w[k]), 0)
	var r := randi() % maxi(total, 1)
	for k in w:
		r -= maxi(int(w[k]), 0)
		if r < 0:
			return int(k)
	return int(w.keys()[0])
