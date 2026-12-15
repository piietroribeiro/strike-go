class_name Character
extends CharacterBody3D
## Soldado top-down. O visual e montado em codigo (sem assets externos).

const RADIUS := 0.42
const GUN_POS := Vector3(0.1, 1.18, -0.3)
const SKIN_TONES := [Color(0.96, 0.76, 0.62), Color(0.78, 0.55, 0.4), Color(0.55, 0.36, 0.25), Color(0.9, 0.68, 0.5)]

# identidade
var slot := 0
var team := 0
var display_name := ""
var peer_id := 0
var is_bot := true
var sim_here := false  # este dispositivo simula o movimento

# estado de jogo
var hp := Game.MAX_HP
var armor := 0.0
var alive := true
var weapon_id := "pistol"
var ammo := 12
var reloading := false
var reload_left := 0.0
var fire_cd := 0.0
var bloom := 0.0
var money := Game.START_MONEY
var kills := 0
var deaths := 0
var has_bomb := false
var spawn_seq := 0
var round_kills := 0
var nades := {"he": 0, "flash": 0, "smoke": 0, "molotov": 0}
var blind_until := 0.0  # tempo (Match.time_now) ate quando a flash cega

# controle
var move_input := Vector2.ZERO
var aim_dir := Vector2(0, -1)
var is_firing := false
var move_speed := 0.0  # m/s medida pela posicao (vale para bots, jogador local e jogadores remotos)
var _spd_last := Vector3.ZERO

# rede
var net_pos := Vector3.ZERO
var net_aim := 0.0
var net_has := false

# visual
var visual: Node3D
var torso_mat: StandardMaterial3D
var gun_pivot: Node3D
var gun_model: Node3D
var model: CharModel
var muzzle: Node3D
var flash: MeshInstance3D
var flashlight: SpotLight3D
var self_light: OmniLight3D
var ring: MeshInstance3D
var bars: Node3D
var hp_fill: MeshInstance3D
var armor_fill: MeshInstance3D
var name_label: Label3D
var bomb_pack: Node3D
var corpse: MeshInstance3D
var viewer_team := 0
var is_viewer := false
var shadows := false

var _vis_alive := true
var _vis_weapon := ""
var _recoil := 0.0
var _flash_t := 0.0
var _hit_t := 0.0
var _death_t := 0.0
var _step_t := 0.0
var _last_pos := Vector3.ZERO
var _speed_vis := 0.0
var _support_z := -0.25


func setup(info: Dictionary) -> void:
	slot = int(info["slot"])
	team = int(info["team"])
	display_name = str(info["name"])
	peer_id = int(info["peer_id"])
	is_bot = bool(info["is_bot"])


func weapon() -> Dictionary:
	return Game.weapon(weapon_id)


func nade_count() -> int:
	var n := 0
	for k in nades:
		n += int(nades[k])
	return n


## Granadas compactadas num inteiro (2 bits por tipo) para o snapshot de rede.
func nades_packed() -> int:
	var v := 0
	for i in Game.NADE_ORDER.size():
		v |= clampi(int(nades[Game.NADE_ORDER[i]]), 0, 3) << (i * 2)
	return v


func set_nades_packed(v: int) -> void:
	for i in Game.NADE_ORDER.size():
		nades[Game.NADE_ORDER[i]] = (v >> (i * 2)) & 3


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 2
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	add_child(col)
	_build_visual()


# ------------------------------------------------------------------ visual
func _mat(c: Color, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_visual() -> void:
	var tc: Color = Game.TEAM_COLORS[team]
	visual = Node3D.new()
	visual.scale = Vector3.ONE * 1.3
	add_child(visual)

	model = CharModel.new()
	visual.add_child(model)
	model.build(team, slot)
	torso_mat = _mat(tc)

	gun_pivot = Node3D.new()
	gun_pivot.position = GUN_POS
	visual.add_child(gun_pivot)
	gun_model = Node3D.new()
	gun_pivot.add_child(gun_model)
	muzzle = Node3D.new()
	gun_pivot.add_child(muzzle)
	# clarao do cano: estrela suave (billboard) + luz curta que ilumina o chao em volta
	flash = MeshInstance3D.new()
	var fm := QuadMesh.new()
	fm.size = Vector2(0.95, 0.95)
	flash.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fmat.albedo_texture = Fx.muzzle_tex()
	fmat.albedo_color = Color(1.0, 0.78, 0.42)
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fmat.billboard_keep_scale = true
	flash.material_override = fmat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.visible = false
	muzzle.add_child(flash)
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.72, 0.38)
	fl.light_energy = 2.2
	fl.omni_range = 4.0
	fl.position = Vector3(0, 0.2, -0.2)
	flash.add_child(fl)

	bomb_pack = WeaponModels.make("c4")
	bomb_pack.scale = Vector3.ONE * 2.2
	bomb_pack.position = Vector3(0, 1.15, 0.2)
	bomb_pack.rotation_degrees = Vector3(80, 0, 0)
	bomb_pack.visible = false
	visual.add_child(bomb_pack)

	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(0.88, 0.93, 1.0)
	flashlight.light_energy = 8.0
	# borda suave: a luz cai devagar do centro para fora (valores > 1 suavizam o recorte)
	flashlight.spot_attenuation = 1.1
	flashlight.spot_angle_attenuation = 3.2
	flashlight.shadow_blur = 2.5
	flashlight.position = Vector3(0, 1.9, -0.2)
	flashlight.rotation_degrees = Vector3(-14, 0, 0)
	flashlight.shadow_enabled = false
	flashlight.shadow_bias = 0.08
	visual.add_child(flashlight)

	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.66
	tm.rings = 28
	tm.ring_segments = 4
	ring.mesh = tm
	ring.scale = Vector3(1, 0.15, 1)
	ring.position.y = 0.05
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	corpse = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.55
	cm.bottom_radius = 0.55
	cm.height = 0.04
	corpse.mesh = cm
	corpse.material_override = Fx.unshaded(Color(tc.r * 0.5, tc.g * 0.5, tc.b * 0.5, 0.75))
	corpse.position.y = 0.03
	corpse.visible = false
	add_child(corpse)

	# barras de vida/colete + nome
	bars = Node3D.new()
	bars.position = Vector3(0, 2.35, 0)
	add_child(bars)
	var bg := _bar_quad(Vector2(1.3, 0.26), Color(0, 0, 0, 0.65), 10)
	bars.add_child(bg)
	hp_fill = _bar_quad(Vector2(1.24, 0.14), Color.WHITE, 11)
	hp_fill.position.y = 0.04
	bars.add_child(hp_fill)
	armor_fill = _bar_quad(Vector2(1.24, 0.06), Color(0.55, 0.75, 1.0), 11)
	armor_fill.position.y = -0.07
	bars.add_child(armor_fill)
	name_label = Label3D.new()
	name_label.text = display_name
	name_label.font_size = 40
	name_label.pixel_size = 0.0085
	name_label.outline_size = 10
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.no_depth_test = true
	name_label.render_priority = 12
	name_label.outline_render_priority = 11
	name_label.position = Vector3(0, 0.32, 0)
	bars.add_child(name_label)

	_apply_weapon_visual()
	set_viewer(viewer_team, is_viewer, shadows)


func _bar_quad(size: Vector2, col: Color, prio: int) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.no_depth_test = true
	m.render_priority = prio
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Define cores (aliado/inimigo) e luzes conforme quem esta olhando.
func set_viewer(vteam: int, viewer: bool, with_shadow: bool) -> void:
	viewer_team = vteam
	is_viewer = viewer
	shadows = with_shadow
	if ring == null:
		return
	var ally := team == vteam
	var rc := Color(1, 1, 1) if viewer else (Game.ALLY_COLOR if ally else Game.ENEMY_COLOR)
	ring.material_override = Fx.unshaded(Color(rc.r, rc.g, rc.b, 0.9))
	(hp_fill.material_override as StandardMaterial3D).albedo_color = Game.ALLY_COLOR if ally else Game.ENEMY_COLOR
	name_label.modulate = Game.ALLY_COLOR if ally else Game.ENEMY_COLOR
	flashlight.shadow_enabled = with_shadow
	if viewer and self_light == null:
		self_light = OmniLight3D.new()
		self_light.light_color = Color(0.8, 0.9, 1.0)
		self_light.light_energy = 0.7
		self_light.omni_range = 3.8
		self_light.position = Vector3(0, 2.2, 0)
		add_child(self_light)


func _apply_weapon_visual() -> void:
	_vis_weapon = weapon_id
	var w := weapon()
	for c in gun_model.get_children():
		c.queue_free()
	var gm := WeaponModels.make(WeaponModels.key_for(weapon_id, team))
	gun_model.add_child(gm)
	var info := WeaponModels.place(gm, weapon_id)
	_support_z = info.y
	muzzle.position = Vector3(0, 0.03, info.x - 0.05)
	var rng: float = w["range"]
	flashlight.spot_range = rng * 1.15 + 2.5
	flashlight.spot_angle = float(w["vision_angle"]) * 0.5 + 22.0


func muzzle_pos() -> Vector3:
	if muzzle and muzzle.is_inside_tree():
		return muzzle.global_position
	return global_position + Vector3(0, 1.1, 0)


# ------------------------------------------------------------------ precisao (estilo CS)
## Mede a velocidade real pela posicao; chamado em todo tick de fisica, em todos os pares.
func track_speed(delta: float) -> void:
	var d := Vector2(position.x - _spd_last.x, position.z - _spd_last.z).length() / maxf(delta, 0.001)
	_spd_last = position
	if d > 14.0 or not alive:
		d = 0.0  # teleporte (inicio de rodada) ou morto
	move_speed = lerpf(move_speed, d, clampf(delta * 12.0, 0.0, 1.0))


## 0 = parado ou andando devagar (tiro certeiro), 1 = correndo (tiro espalha).
## Como no CS, ate ~30% da velocidade maxima nao ha penalidade.
func inaccuracy() -> float:
	var top: float = weapon()["speed"]
	return smoothstep(0.3, 0.85, move_speed / maxf(top, 0.1))


## Espalhamento total do proximo tiro, em graus.
func spread_deg() -> float:
	var w := weapon()
	return float(w["spread"]) * (1.0 + bloom) + float(w.get("move_inacc", 0.0)) * inaccuracy()


# ------------------------------------------------------------------ simulacao
func sim_move(delta: float, can_move: bool) -> void:
	if not alive:
		velocity = Vector3.ZERO
		return
	var spd: float = weapon()["speed"]
	if is_firing:
		spd *= 0.78
	var mv := move_input.limit_length(1.0) if can_move else Vector2.ZERO
	var target := Vector3(mv.x, 0, mv.y) * spd
	velocity = velocity.lerp(target, clampf(delta * 14.0, 0.0, 1.0))
	move_and_slide()
	position.y = 0.0


func interp(delta: float) -> void:
	if not net_has:
		return
	if position.distance_to(net_pos) > 4.0:
		position = net_pos
	else:
		position = position.lerp(net_pos, clampf(delta * 16.0, 0.0, 1.0))
	var cur := aim_dir.angle()
	aim_dir = Vector2.from_angle(lerp_angle(cur, net_aim, clampf(delta * 18.0, 0.0, 1.0)))


func reset_for_round(pos: Vector3, facing: Vector2, died: bool) -> void:
	if died:
		weapon_id = "pistol"
		armor = 0.0
		for k in nades:
			nades[k] = 0
	blind_until = 0.0
	hp = Game.MAX_HP
	alive = true
	collision_layer = 2
	collision_mask = 1 | 2
	ammo = int(weapon()["mag"])
	reloading = false
	reload_left = 0.0
	fire_cd = 0.0
	bloom = 0.0
	has_bomb = false
	is_firing = false
	round_kills = 0
	position = pos
	_spd_last = pos
	move_speed = 0.0
	velocity = Vector3.ZERO
	aim_dir = facing
	move_input = Vector2.ZERO
	spawn_seq += 1
	net_pos = pos
	net_aim = facing.angle()


# ------------------------------------------------------------------ eventos visuais
func on_fire() -> void:
	_recoil = 1.0
	_flash_t = 0.05
	flash.visible = true
	flash.rotation.z = randf() * TAU
	flash.scale = Vector3.ONE * randf_range(0.75, 1.25)


func on_hit() -> void:
	_hit_t = 0.1


func _process(delta: float) -> void:
	if alive != _vis_alive:
		_vis_alive = alive
		# mortos nao bloqueiam tiros nem passagem
		collision_layer = 2 if alive else 0
		collision_mask = (1 | 2) if alive else 1
		if alive:
			visual.visible = true
			visual.rotation = Vector3.ZERO
			visual.position = Vector3.ZERO
			corpse.visible = false
			ring.visible = true
			bars.visible = true
			flashlight.visible = true
			if self_light:
				self_light.visible = true
		else:
			_death_t = 0.0
			ring.visible = false
			bars.visible = false
			flashlight.visible = false
			if self_light:
				self_light.visible = false
	if weapon_id != _vis_weapon:
		_apply_weapon_visual()
	bomb_pack.visible = has_bomb and alive

	if not alive:
		_death_t += delta
		var k := clampf(_death_t / 0.35, 0.0, 1.0)
		visual.rotation.x = lerpf(0.0, -PI * 0.5, k)
		visual.position.y = lerpf(0.0, 0.35, k)
		# o corpo fica caido (a poca de sangue e um efeito no chao); so para de brilhar
		if _death_t > 0.4 and model:
			model.set_flash(0.15)
		return

	visual.rotation.y = atan2(-aim_dir.x, -aim_dir.y)
	# velocidade visual (funciona tambem para personagens interpolados)
	var moved := Vector3(position.x - _last_pos.x, 0, position.z - _last_pos.z).length() / maxf(delta, 0.001)
	_last_pos = position
	_speed_vis = lerpf(_speed_vis, moved, clampf(delta * 10.0, 0.0, 1.0))
	visual.position.y = 0.0

	_recoil = move_toward(_recoil, 0.0, delta * 9.0)
	gun_pivot.position = GUN_POS + Vector3(0, 0, _recoil * 0.1)
	if model:
		# corpo animado primeiro; a arma acompanha o peito e os bracos a seguram por IK
		model.animate(delta, _speed_vis)
		gun_pivot.position += model.chest_offset() * 0.8
		var gp := gun_pivot.position
		model.pose_arms(gp + Vector3(0, -0.05, 0.03), gp + Vector3(-0.02, -0.03, _support_z))
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			flash.visible = false
	if _hit_t > 0.0:
		_hit_t -= delta
		if model:
			model.set_flash(2.2)
	elif model:
		model.set_flash(CharModel.GLOW)

	hp_fill.scale.x = clampf(hp / Game.MAX_HP, 0.001, 1.0)
	hp_fill.position.x = -0.62 * (1.0 - hp_fill.scale.x)
	armor_fill.visible = armor > 0.5
	armor_fill.scale.x = clampf(armor / Game.ARMOR_AMOUNT, 0.001, 1.0)
	armor_fill.position.x = -0.62 * (1.0 - armor_fill.scale.x)
