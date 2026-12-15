class_name Nades
extends Node3D
## Granadas (utilitarios): voo em arco, explosao, flash, fumaca e fogo.
## O servidor decide arremesso, dano e quem foi cegado; todos os aparelhos desenham e
## guardam fumacas/fogos (a fumaca entra no calculo de linha de visao de todo mundo).

const HE_RADIUS := 4.2
const HE_DAMAGE := 90.0
const FLASH_RADIUS := 11.0
const FLASH_MAX := 3.4
const SMOKE_RADIUS := 2.7
const SMOKE_TIME := 15.0
const SMOKE_BLOOM := 0.7  # segundos ate a nuvem fechar
const FIRE_RADIUS := 2.3
const FIRE_TIME := 7.0
const FIRE_DPS := 20.0

var m  # Match
var flying: Array = []  # {type, slot, from, to, t, dur, node}
var smokes: Array = []  # {pos, born, until, node, puffs}
var fires: Array = []  # {pos, until, slot, team, node, light, flames}
var _fire_tick := 0.0
var _fire_voice_t := 0.0

static var _soft_tex: Texture2D


## Previa da mira da granada (so no aparelho de quem esta mirando).
var _aim: Node3D
var _aim_ring: MeshInstance3D
var _aim_dot: MeshInstance3D
var _aim_range: MeshInstance3D
var _aim_arc: Array[MeshInstance3D] = []
const AIM_COLORS := {"he": Color(1.0, 0.42, 0.2), "flash": Color(1.0, 0.95, 0.6), "smoke": Color(0.8, 0.85, 0.9), "molotov": Color(1.0, 0.6, 0.15)}


func _ring(inner: float, outer: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 48
	mi.mesh = tm
	mi.scale = Vector3(1, 0.02, 1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 2
	mat.albedo_color = col
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_aim() -> void:
	_aim = Node3D.new()
	add_child(_aim)
	_aim_range = _ring(Game.THROW_RANGE - 0.06, Game.THROW_RANGE + 0.06, Color(1, 1, 1, 0.25))
	_aim.add_child(_aim_range)
	_aim_ring = _ring(0.94, 1.0, Color.WHITE)
	_aim.add_child(_aim_ring)
	_aim_dot = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.02
	_aim_dot.mesh = cm
	_aim_dot.material_override = (_aim_ring.material_override as StandardMaterial3D).duplicate()
	_aim.add_child(_aim_dot)
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	sm.radial_segments = 8
	sm.rings = 4
	for i in 16:
		var d := MeshInstance3D.new()
		d.mesh = sm
		d.material_override = (_aim_ring.material_override as StandardMaterial3D).duplicate()
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_aim.add_child(d)
		_aim_arc.append(d)


## Mostra onde a granada vai cair; devolve o ponto de queda.
func show_aim(c: Character, type: String, target: Vector3) -> Vector3:
	if _aim == null:
		_build_aim()
	_aim.visible = true
	var to := landing(c, target)
	var from := c.position
	var col: Color = AIM_COLORS.get(type, Color.WHITE)
	var r: float = {"he": HE_RADIUS, "flash": 1.6, "smoke": SMOKE_RADIUS, "molotov": FIRE_RADIUS}.get(type, 2.0)
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.008)
	_aim_range.global_position = from + Vector3(0, 0.05, 0)
	_aim_ring.global_position = to + Vector3(0, 0.07, 0)
	_aim_ring.scale = Vector3(r, 0.02, r)
	(_aim_ring.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.95)
	_aim_dot.global_position = to + Vector3(0, 0.06, 0)
	_aim_dot.scale = Vector3(r * pulse, 1, r * pulse)
	(_aim_dot.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.22)
	for i in _aim_arc.size():
		var k := float(i + 1) / float(_aim_arc.size() + 1)
		var d := _aim_arc[i]
		d.global_position = arc_point(from, to, k)
		(d.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.35 + 0.55 * k)
	return to


func hide_aim() -> void:
	if _aim:
		_aim.visible = false


func reset() -> void:
	for list in [flying, smokes, fires]:
		for e in list:
			if is_instance_valid(e["node"]):
				e["node"].queue_free()
		list.clear()


# ================================================================== consultas
## A fumaca corta a linha entre a e b? (so depois que a nuvem fecha)
func blocks(a: Vector3, b: Vector3) -> bool:
	if smokes.is_empty():
		return false
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	for s in smokes:
		if m.time_now - float(s["born"]) < SMOKE_BLOOM:
			continue
		var p: Vector3 = s["pos"]
		var c2 := Vector2(p.x, p.z)
		var closest := Geometry2D.get_closest_point_to_segment(c2, a2, b2)
		if closest.distance_to(c2) < SMOKE_RADIUS * 0.9:
			return true
	return false


func in_fire(p: Vector3, margin := 0.0) -> bool:
	for f in fires:
		if p.distance_to(f["pos"]) < FIRE_RADIUS + margin:
			return true
	return false


func in_smoke(p: Vector3) -> bool:
	for s in smokes:
		if p.distance_to(s["pos"]) < SMOKE_RADIUS:
			return true
	return false


## Onde cai uma granada que c mira em target: no maximo a THROW_RANGE e voa por cima dos muros.
## Se o ponto cair dentro de parede/caixa (ou fora do mapa), volta em direcao a quem jogou ate achar chao livre.
func landing(c: Character, target: Vector3) -> Vector3:
	var to := target - c.position
	to.y = 0.0
	if to.length() < 0.05:
		to = Vector3(c.aim_dir.x, 0, c.aim_dir.y)
	var dir := to.normalized()
	var dist := clampf(to.length(), 1.0, Game.THROW_RANGE)
	var end := c.position + dir * dist
	while dist > 0.5 and _solid_at(end):
		dist -= 0.2
		end = c.position + dir * dist
	end.y = 0.0
	return end


func _solid_at(p: Vector3) -> bool:
	var md: MapData = m.map
	var t := MapData.TILE
	for o in [Vector2(0, 0), Vector2(0.3, 0), Vector2(-0.3, 0), Vector2(0, 0.3), Vector2(0, -0.3)]:
		if md.is_solid(floori((p.x + o.x) / t), floori((p.z + o.y) / t)):
			return true
	return false


## Altura do arco (alto o bastante para passar por cima dos muros de 2,6 m).
static func arc_height(dist: float) -> float:
	return 2.6 + dist * 0.16


static func arc_point(from: Vector3, to: Vector3, k: float) -> Vector3:
	var h := arc_height(from.distance_to(to))
	return from.lerp(to, k) + Vector3(0, lerpf(1.2, 0.15, k) + sin(k * PI) * h, 0)


static func flight_time(from: Vector3, to: Vector3) -> float:
	return 0.5 + from.distance_to(to) * 0.055


# ================================================================== servidor
## Arremessa a granada `type` de c para cair em `target` (ajustado por landing()).
func throw(c: Character, type: String, target: Vector3) -> bool:
	if not c.alive or int(c.nades.get(type, 0)) <= 0:
		return false
	if m.phase != Defs.Phase.LIVE and m.phase != Defs.Phase.PLANTED:
		return false
	c.nades[type] = int(c.nades[type]) - 1
	var to := landing(c, target)
	var dir := (to - c.position).normalized()
	var from := c.position + dir * 0.4
	m._s2c_nade.rpc("throw", [c.slot, type, from.x, from.z, to.x, to.z, flight_time(from, to)])
	m._noise(c, 8.0)
	return true


func server_tick(delta: float) -> void:
	for f in flying:
		if not f["done"] and float(f["t"]) >= float(f["dur"]):
			f["done"] = true
			_detonate(f)
	# fogo queima quem estiver dentro (so inimigos de quem jogou)
	_fire_tick -= delta
	if _fire_tick <= 0.0:
		_fire_tick = 0.25
		for f in fires:
			var owner: Character = m.get_char(int(f["slot"]))
			for c: Character in m.chars:
				if not c.alive or c.team == int(f["team"]):
					continue
				if c.position.distance_to(f["pos"]) < FIRE_RADIUS:
					m._apply_damage(c, FIRE_DPS * 0.25, owner, "molotov")


func _detonate(f: Dictionary) -> void:
	var p: Vector3 = f["to"]
	var owner: Character = m.get_char(int(f["slot"]))
	var team: int = owner.team if owner else -1
	match str(f["type"]):
		"he":
			m._s2c_nade.rpc("pop", ["he", p.x, p.z])
			for c: Character in m.chars:
				if not c.alive or c.team == team:
					continue
				var d := c.position.distance_to(p)
				if d < HE_RADIUS and m.los_raw(p, c.position):
					m._apply_damage(c, maxf(HE_DAMAGE * (1.0 - d / HE_RADIUS), 6.0), owner, "he")
		"flash":
			var slots := PackedInt32Array()
			var durs := PackedFloat32Array()
			for c: Character in m.chars:
				# quem jogou ja sabe e desvia o olhar
				if not c.alive or c.slot == int(f["slot"]):
					continue
				var d := c.position.distance_to(p)
				if d > FLASH_RADIUS or not m.los_raw(p, c.position) or blocks(p, c.position):
					continue
				var to := Vector2(p.x - c.position.x, p.z - c.position.z)
				var ang := absf(rad_to_deg(c.aim_dir.angle_to(to))) if to.length() > 0.3 else 0.0
				var k := 1.0 - d / FLASH_RADIUS
				var dur := FLASH_MAX * pow(k, 0.5) if ang < 65.0 else (0.9 * k if ang < 120.0 else 0.0)
				if dur < 0.3:
					continue
				c.blind_until = maxf(c.blind_until, m.time_now + dur)
				slots.append(c.slot)
				durs.append(dur)
				if m.brains.has(c.slot):
					m.brains[c.slot].on_flashed(dur)
			m._s2c_nade.rpc("pop", ["flash", p.x, p.z, slots, durs])
		"smoke":
			m._s2c_nade.rpc("pop", ["smoke", p.x, p.z])
		"molotov":
			if in_smoke(p):
				m._s2c_nade.rpc("pop", ["fizzle", p.x, p.z])
			else:
				m._s2c_nade.rpc("pop", ["molotov", p.x, p.z, int(f["slot"]), team])


# ================================================================== todos (eventos)
func on_throw(slot: int, type: String, from: Vector3, to: Vector3, dur: float) -> void:
	var node := Node3D.new()
	var model := WeaponModels.make(type)
	model.scale = Vector3.ONE * (2.2 if type != "molotov" else 1.8)
	node.add_child(model)
	add_child(node)
	node.global_position = from + Vector3(0, 1.2, 0)
	flying.append({"type": type, "slot": slot, "from": from, "to": to, "t": 0.0, "dur": dur, "node": node, "done": false})
	var c: Character = m.get_char(slot)
	if c and (c.team == m.local_team or m.local_visible.has(slot)):
		Sfx.at("nade_throw", from, -4.0)
	if c and c.team == m.local_team and type == "he":
		Sfx.voice("fire_in_hole", 1)


func on_pop(args: Array) -> void:
	var type := str(args[0])
	var p := Vector3(float(args[1]), 0, float(args[2]))
	# a granada que estava voando para la some
	for i in range(flying.size() - 1, -1, -1):
		var f: Dictionary = flying[i]
		if f["type"] == type or (type == "fizzle" and f["type"] == "molotov"):
			if (f["to"] as Vector3).distance_to(p) < 0.6:
				if is_instance_valid(f["node"]):
					f["node"].queue_free()
				flying.remove_at(i)
				break
	match type:
		"he":
			_fx_he(p)
		"flash":
			_fx_flash(p)
			var slots: PackedInt32Array = args[3]
			var durs: PackedFloat32Array = args[4]
			for i in slots.size():
				var c: Character = m.get_char(slots[i])
				if c == null:
					continue
				c.blind_until = maxf(c.blind_until, m.time_now + durs[i])
				if c == m.local_char:
					m.hud.flashbang(durs[i])
					Sfx.voice("blind", 2)
		"smoke":
			_add_smoke(p)
			Sfx.at("smoke_hiss", p, -2.0)
		"molotov":
			_add_fire(p, int(args[3]), int(args[4]))
		"fizzle":
			Fx.burst(p + Vector3(0, 0.4, 0), Color(0.6, 0.6, 0.6), 10, 2.0, 0.2, 0.6)
			Sfx.at("smoke_hiss", p, -10.0)


func _process(delta: float) -> void:
	var now: float = m.time_now
	# voo em arco (some sozinha no cliente se o "pop" atrasar)
	for i in range(flying.size() - 1, -1, -1):
		var f: Dictionary = flying[i]
		f["t"] = float(f["t"]) + delta
		var k := clampf(float(f["t"]) / float(f["dur"]), 0.0, 1.0)
		var node: Node3D = f["node"]
		if is_instance_valid(node):
			node.global_position = arc_point(f["from"], f["to"], k)
			node.rotation.x += delta * 14.0
			node.rotation.y += delta * 5.0
		if not m.is_server and float(f["t"]) > float(f["dur"]) + 1.0:
			if is_instance_valid(node):
				node.queue_free()
			flying.remove_at(i)
	# fumacas
	for i in range(smokes.size() - 1, -1, -1):
		var s: Dictionary = smokes[i]
		var age := now - float(s["born"])
		var left := float(s["until"]) - now
		var node: Node3D = s["node"]
		if left <= 0.0:
			node.queue_free()
			smokes.remove_at(i)
			continue
		var grow := clampf(age / SMOKE_BLOOM, 0.0, 1.0)
		var fade := clampf(left / 2.0, 0.0, 1.0)
		for puff: MeshInstance3D in s["puffs"]:
			var base: Vector3 = puff.get_meta("base")
			var drift: float = puff.get_meta("drift")
			puff.position = base * (0.35 + 0.65 * ease(grow, 0.4)) + Vector3(sin(now * 0.4 + drift) * 0.15, 0, cos(now * 0.3 + drift) * 0.15)
			var sc: float = puff.get_meta("size") * (0.4 + 0.6 * ease(grow, 0.4))
			puff.scale = Vector3.ONE * sc
			puff.transparency = 1.0 - fade
	# fogos
	var lc: Character = m.local_char
	if lc and lc.alive and now > _fire_voice_t and in_fire(lc.position):
		_fire_voice_t = now + 4.0
		Sfx.voice("on_fire", 2)
	for i in range(fires.size() - 1, -1, -1):
		var f: Dictionary = fires[i]
		var left := float(f["until"]) - now
		var node: Node3D = f["node"]
		if left <= 0.0 or in_smoke(f["pos"]):
			if left > 0.0:
				Fx.burst((f["pos"] as Vector3) + Vector3(0, 0.4, 0), Color(0.55, 0.55, 0.55), 14, 2.5, 0.25, 0.8)
			node.queue_free()
			fires.remove_at(i)
			continue
		var fade := clampf(left / 1.2, 0.0, 1.0)
		var light: OmniLight3D = f["light"]
		light.light_energy = (2.2 + sin(now * 23.0) * 0.5 + sin(now * 37.0) * 0.35) * fade
		for fl: MeshInstance3D in f["flames"]:
			var ph: float = fl.get_meta("phase")
			var sz: float = fl.get_meta("size")
			var flick := 0.75 + 0.25 * sin(now * 13.0 + ph) + 0.15 * sin(now * 29.0 + ph * 2.0)
			fl.scale = Vector3(sz, sz * (1.0 + 0.4 * flick), sz) * flick * fade
			fl.position.y = fl.get_meta("y") + 0.1 * sin(now * 9.0 + ph)


# ================================================================== visuais
static func soft_texture() -> Texture2D:
	if _soft_tex:
		return _soft_tex
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var d := Vector2(x - s * 0.5 + 0.5, y - s * 0.5 + 0.5).length() / (s * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * (3.0 - 2.0 * a)))
	img.generate_mipmaps()
	_soft_tex = ImageTexture.create_from_image(img)
	return _soft_tex


func _billboard_mat(col: Color, additive := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = soft_texture()
	mat.albedo_color = col
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return mat


func _quad(mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	mi.mesh = qm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _add_smoke(p: Vector3) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = p
	var puffs: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.x * 1000.0) ^ int(p.z * 7919.0)
	for i in 30:
		var g := rng.randf_range(0.5, 0.68)
		var mat := _billboard_mat(Color(g, g * 1.02, g * 1.06, 0.97))
		var puff := _quad(mat)
		var ang := rng.randf() * TAU
		var r := sqrt(rng.randf()) * SMOKE_RADIUS * 0.8
		var base := Vector3(cos(ang) * r, rng.randf_range(0.6, 3.2), sin(ang) * r)
		puff.set_meta("base", base)
		puff.set_meta("drift", rng.randf() * TAU)
		puff.set_meta("size", rng.randf_range(3.2, 4.6))
		puff.position = base * 0.3
		puff.scale = Vector3.ONE * 0.5
		node.add_child(puff)
		puffs.append(puff)
	smokes.append({"pos": p, "born": m.time_now, "until": m.time_now + SMOKE_TIME, "node": node, "puffs": puffs})
	# a fumaca apaga fogo
	for f in fires:
		if (f["pos"] as Vector3).distance_to(p) < SMOKE_RADIUS + FIRE_RADIUS * 0.5:
			f["until"] = m.time_now


func _add_fire(p: Vector3, slot: int, team: int) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = p
	# mancha queimada/brilhante no chao
	var disc := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * FIRE_RADIUS * 2.3
	disc.mesh = pm
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.albedo_texture = soft_texture()
	dm.albedo_color = Color(1.0, 0.42, 0.08, 0.85)
	disc.material_override = dm
	disc.position.y = 0.03
	node.add_child(disc)
	var flames: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p.x * 997.0) ^ int(p.z * 131.0)
	for i in 16:
		var hot := rng.randf()
		var col := Color(1.0, lerpf(0.35, 0.8, hot), lerpf(0.05, 0.25, hot), 0.9)
		var fl := _quad(_billboard_mat(col, true))
		var ang := rng.randf() * TAU
		var r := sqrt(rng.randf()) * FIRE_RADIUS * 0.85
		var y := rng.randf_range(0.25, 0.7)
		fl.position = Vector3(cos(ang) * r, y, sin(ang) * r)
		fl.set_meta("phase", rng.randf() * TAU)
		fl.set_meta("size", rng.randf_range(0.7, 1.3))
		fl.set_meta("y", y)
		node.add_child(fl)
		flames.append(fl)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.omni_range = 6.0
	light.light_energy = 2.2
	light.position.y = 1.2
	node.add_child(light)
	fires.append({"pos": p, "until": m.time_now + FIRE_TIME, "slot": slot, "team": team, "node": node, "light": light,
		"flames": flames})
	Sfx.at("fire_ignite", p, 0.0)


func _fx_he(p: Vector3) -> void:
	# clarao suave (billboard) em vez de esfera de borda dura
	for spec in [[Color(1.0, 0.75, 0.35, 1.0), HE_RADIUS * 2.6, 0.35], [Color(1.0, 0.95, 0.8, 1.0), HE_RADIUS * 1.2, 0.18]]:
		var fl := _quad(_billboard_mat(spec[0], true))
		add_child(fl)
		fl.global_position = p + Vector3(0, 1.0, 0)
		fl.scale = Vector3.ONE * 0.5
		var tw := fl.create_tween()
		tw.set_parallel(true)
		tw.tween_property(fl, "scale", Vector3.ONE * float(spec[1]), float(spec[2])).set_ease(Tween.EASE_OUT)
		tw.tween_property(fl, "transparency", 1.0, float(spec[2]) + 0.15).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(fl.queue_free)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.65, 0.3)
	light.light_energy = 6.0
	light.omni_range = 9.0
	add_child(light)
	light.global_position = p + Vector3(0, 1.5, 0)
	var tl := light.create_tween()
	tl.tween_property(light, "light_energy", 0.0, 0.5)
	tl.tween_callback(light.queue_free)
	Fx.burst(p + Vector3(0, 0.4, 0), Color(1.0, 0.75, 0.3), 26, 10.0, 0.22, 0.6)
	Fx.burst(p + Vector3(0, 0.4, 0), Color(0.3, 0.3, 0.3), 14, 4.0, 0.4, 1.0)
	Sfx.at("explosion", p, -3.0)
	var d: float = m.cam.global_position.distance_to(p)
	m.add_shake(clampf(0.7 - d / 60.0, 0.1, 0.6))


func _fx_flash(p: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(0.95, 0.97, 1.0)
	light.light_energy = 12.0
	light.omni_range = 11.0
	add_child(light)
	light.global_position = p + Vector3(0, 1.4, 0)
	var tl := light.create_tween()
	tl.tween_property(light, "light_energy", 0.0, 0.35)
	tl.tween_callback(light.queue_free)
	Fx.burst(p + Vector3(0, 0.8, 0), Color(1, 1, 1), 18, 8.0, 0.14, 0.35)
	Sfx.at("flash_bang", p, 0.0)
