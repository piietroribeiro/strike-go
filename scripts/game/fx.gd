class_name Fx
extends RefCounted
## Efeitos visuais simples e baratos (mobile).

static var root: Node3D
static var _mats := {}
static var _tracer_mesh: BoxMesh
static var _spark_mesh: SphereMesh
static var _ring_mesh: TorusMesh


static func unshaded(col: Color, additive := false, no_depth := false) -> StandardMaterial3D:
	var key := "%s_%s_%s" % [col.to_html(), additive, no_depth]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.no_depth_test = no_depth
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	_mats[key] = m
	return m


static func _ok() -> bool:
	return root != null and is_instance_valid(root) and root.is_inside_tree()


static func tracer(from: Vector3, to: Vector3, col := Color(1.0, 0.9, 0.5)) -> void:
	if not _ok():
		return
	var length := from.distance_to(to)
	if length < 0.1:
		return
	if _tracer_mesh == null:
		_tracer_mesh = BoxMesh.new()
		_tracer_mesh.size = Vector3(0.035, 0.035, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_mesh
	mi.material_override = unshaded(col, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	mi.scale = Vector3(1, 1, length)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(0.2, 0.2, length), 0.07)
	tw.tween_callback(mi.queue_free)


static func burst(pos: Vector3, col: Color, amount := 8, speed := 4.0, size := 0.09, life := 0.35) -> void:
	if not _ok():
		return
	if _spark_mesh == null:
		_spark_mesh = SphereMesh.new()
		_spark_mesh.radius = 0.5
		_spark_mesh.height = 1.0
		_spark_mesh.radial_segments = 6
		_spark_mesh.rings = 3
	var p := CPUParticles3D.new()
	p.mesh = _spark_mesh
	p.material_override = unshaded(Color.WHITE)
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.3
	p.color = col
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	root.get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)


static func damage_number(pos: Vector3, amount: float, col := Color(1, 1, 1), big := false) -> void:
	if not _ok():
		return
	var l := Label3D.new()
	l.text = str(roundi(amount))
	l.font_size = 72 if big else 52
	l.pixel_size = 0.01
	l.outline_size = 14
	l.modulate = col
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 20
	l.outline_render_priority = 19
	l.fixed_size = false
	root.add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.4, 0.4), 2.2, randf_range(-0.2, 0.2))
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position", l.position + Vector3(0, 0.8, -0.6), 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.7).set_delay(0.25)
	tw.chain().tween_callback(l.queue_free)


static func ping(pos: Vector3, col := Color(1, 0.3, 0.35)) -> void:
	if not _ok():
		return
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.42
		_ring_mesh.outer_radius = 0.55
		_ring_mesh.rings = 24
		_ring_mesh.ring_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	mi.material_override = unshaded(col, false, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = Vector3(pos.x, 0.1, pos.z)
	mi.scale = Vector3(0.6, 0.2, 0.6)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(2.4, 0.2, 2.4), 0.7)
	tw.tween_property(mi, "transparency", 1.0, 0.7)
	tw.chain().tween_callback(mi.queue_free)


static func explosion(pos: Vector3) -> void:
	blast(pos, 5.0)


# ================================================================== efeitos realistas
## Marcas no chao (sangue, queimado): quads deitados, limitados e apagados a cada rodada.
const MAX_DECALS := 70
static var _decals: Array[Node3D] = []
static var _decal_n := 0
static var _tex := {}
static var _quad_mesh: QuadMesh
static var _plane_mesh: PlaneMesh
static var _shell_mesh: BoxMesh
const BLOOD := Color(0.42, 0.02, 0.03)


## Gera as texturas no inicio da partida (senao o primeiro tiro trava um instante).
static func warmup() -> void:
	for k in ["soft", "splat0", "splat1", "splat2", "splat3", "pool", "scorch", "star"]:
		tex(k)
	# dispara cada efeito uma vez longe do mapa: os shaders compilam agora, nao no primeiro tiro
	if _ok():
		var far := Vector3(-400, 0, -400)
		blood_hit(far, Vector3.FORWARD)
		wall_impact(far, Vector3.FORWARD)
		shell(far, Vector3.RIGHT)
		blast(far, 1.0)
		tracer(far, far + Vector3(0, 0, 3))
		clear_decals()


static func clear_decals() -> void:
	for d in _decals:
		if is_instance_valid(d):
			d.queue_free()
	_decals.clear()


## Texturas geradas no jogo (nada para baixar): "soft", "splat0..3", "pool", "scorch", "star".
static func tex(key: String) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.045
	var blobs: Array = []  # [centro, raio]
	if key.begins_with("splat"):
		blobs.append([Vector2(64, 64), rng.randf_range(20, 28)])
		for i in rng.randi_range(5, 8):
			var a := rng.randf() * TAU
			var d := rng.randf_range(14, 34)
			blobs.append([Vector2(64, 64) + Vector2.from_angle(a) * d, rng.randf_range(6, 14)])
		for i in rng.randi_range(8, 14):
			var a := rng.randf() * TAU
			var d := rng.randf_range(34, 58)
			blobs.append([Vector2(64, 64) + Vector2.from_angle(a) * d, rng.randf_range(1.5, 4.5)])
	elif key == "pool":
		blobs.append([Vector2(64, 64), 44.0])
		for i in 6:
			blobs.append([Vector2(64, 64) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(22, 36), rng.randf_range(12, 22)])
	for y in s:
		for x in s:
			var p := Vector2(x + 0.5, y + 0.5)
			var a := 0.0
			var shade := 1.0
			match key:
				"soft":
					var d := p.distance_to(Vector2(64, 64)) / 64.0
					var k := clampf(1.0 - d, 0.0, 1.0)
					a = k * k * (3.0 - 2.0 * k)
				"scorch":
					var d := p.distance_to(Vector2(64, 64)) / 64.0
					var n := noise.get_noise_2d(x, y) * 0.35
					a = clampf((1.0 - d + n) * 1.6, 0.0, 1.0) * 0.9
					shade = 0.6 + 0.4 * (noise.get_noise_2d(x * 3.0, y * 3.0) * 0.5 + 0.5)
				"star":
					var v := p - Vector2(64, 64)
					var d := v.length() / 64.0
					var ang := v.angle()
					var spikes := pow(absf(cos(ang * 3.0)), 6.0) * 0.6 + pow(absf(cos(ang * 2.0 + 0.4)), 10.0) * 0.4
					a = clampf((1.0 - d / (0.35 + spikes * 0.65)) * 1.5, 0.0, 1.0)
					a = maxf(a, clampf(1.0 - d * 3.0, 0.0, 1.0))
				_:
					var n := noise.get_noise_2d(x, y) * 5.0
					for b in blobs:
						var d: float = p.distance_to(b[0]) - float(b[1]) + n * minf(float(b[1]) / 10.0, 1.0)
						a = maxf(a, clampf(1.0 - d / 2.0, 0.0, 1.0))
					# sangue: mais escuro nas bordas e no meio fica uma lamina mais clara (molhada)
					shade = 0.75 + 0.25 * (noise.get_noise_2d(x * 2.0, y * 2.0) * 0.5 + 0.5)
			img.set_pixel(x, y, Color(shade, shade, shade, a))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t


static func _soft_mat(col: Color, additive: bool, texkey := "soft") -> StandardMaterial3D:
	var key := "soft_%s_%s_%s" % [col.to_html(), additive, texkey]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex(texkey)
	m.albedo_color = col
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mats[key] = m
	return m


## Nuvem/clarao suave que cresce, sobe e some.
static func puff(pos: Vector3, col: Color, size0: float, size1: float, life: float, additive := false, rise := 0.0) -> void:
	if not _ok():
		return
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _quad_mesh
	mi.material_override = _soft_mat(col, additive)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size0
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size1, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mi, "transparency", 1.0, life).set_ease(Tween.EASE_IN)
	if rise != 0.0:
		tw.tween_property(mi, "position:y", pos.y + rise, life).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(mi.queue_free)


## Marca deitada no chao. grow > 0: cresce ate o tamanho final nesse tempo (poca de sangue).
static func decal(pos: Vector3, texkey: String, col: Color, size: float, grow := 0.0, lit := true) -> void:
	if not _ok():
		return
	if _plane_mesh == null:
		_plane_mesh = PlaneMesh.new()
		_plane_mesh.size = Vector2.ONE
	var key := "decal_%s_%s_%s" % [texkey, col.to_html(), lit]
	var m: StandardMaterial3D = _mats.get(key)
	if m == null:
		m = StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = tex(texkey)
		m.albedo_color = col
		if lit:
			m.roughness = 0.18  # sangue molhado brilha na lanterna
			m.metallic_specular = 0.7
		else:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.render_priority = -1
		_mats[key] = m
	var mi := MeshInstance3D.new()
	mi.mesh = _plane_mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	_decal_n = (_decal_n + 1) % 40
	mi.global_position = Vector3(pos.x, 0.012 + _decal_n * 0.0004, pos.z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(size, 1, size)
	if grow > 0.0:
		mi.scale = Vector3(size * 0.15, 1, size * 0.15)
		mi.create_tween().tween_property(mi, "scale", Vector3(size, 1, size), grow).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_decals.append(mi)
	while _decals.size() > MAX_DECALS:
		var old: Node3D = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


## Particulas que voam numa direcao (gotas, destrocos, faiscas).
static func spray(pos: Vector3, dir: Vector3, col: Color, amount: int, speed: float, spread: float, size: float, life: float,
		gravity := 12.0, mesh: Mesh = null) -> void:
	if not _ok():
		return
	if _spark_mesh == null:
		burst(Vector3(0, -100, 0), Color.BLACK, 1)  # cria a malha
	var p := CPUParticles3D.new()
	p.mesh = mesh if mesh else _spark_mesh
	p.material_override = unshaded(Color.WHITE)
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -gravity, 0)
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size * 1.3
	p.color = col
	p.particle_flag_align_y = mesh != null
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(0.7, 0.8))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	root.get_tree().create_timer(life + 0.2).timeout.connect(p.queue_free)


## Acerto: gotas na direcao do tiro, nevoa vermelha e respingo no chao atras da vitima.
static func blood_hit(pos: Vector3, dir: Vector3, big := false) -> void:
	dir.y = 0.0
	dir = dir.normalized()
	spray(pos, dir + Vector3(0, 0.35, 0), Color(0.55, 0.03, 0.04), 18 if big else 10, 5.5, 32.0, 0.075, 0.55)
	puff(pos, Color(0.6, 0.04, 0.05, 0.75), 0.25, 0.9 if big else 0.6, 0.28)
	if randf() < 0.85:
		decal(pos + dir * randf_range(0.5, 1.5) + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2)),
			"splat%d" % (randi() % 4), BLOOD, randf_range(0.75, 1.25) * (1.4 if big else 1.0))


## Morte: jato maior e poca de sangue que cresce embaixo do corpo.
static func blood_death(pos: Vector3, dir: Vector3) -> void:
	blood_hit(pos + Vector3(0, 1.0, 0), dir, true)
	dir.y = 0.0
	dir = dir.normalized()
	decal(pos + dir * 0.9, "pool", BLOOD * Color(0.8, 0.8, 0.8, 1.0), 2.6, 4.0)


static func muzzle_tex() -> Texture2D:
	return tex("star")


## Faisca e poeira de bala na parede.
static func wall_impact(pos: Vector3, dir: Vector3) -> void:
	var back := -dir.normalized()
	spray(pos, back + Vector3(0, 0.4, 0), Color(1.0, 0.8, 0.45), 6, 6.0, 45.0, 0.045, 0.25, 9.0)
	puff(pos, Color(0.5, 0.48, 0.45, 0.45), 0.12, 0.55, 0.45, false, 0.25)


## Cartucho ejetado para a direita da arma.
static func shell(pos: Vector3, right: Vector3, red := false) -> void:
	if _shell_mesh == null:
		_shell_mesh = BoxMesh.new()
		_shell_mesh.size = Vector3(0.35, 1.0, 0.35)
	spray(pos, right + Vector3(0, 0.9, 0), Color(0.8, 0.2, 0.15) if red else Color(0.85, 0.66, 0.28), 1, 3.2, 18.0, 0.07, 0.55, 14.0, _shell_mesh)


## Explosao "de verdade": bola de fogo suave, destrocos, fumaca que sobe e marca de queimado.
static func blast(pos: Vector3, radius: float) -> void:
	if not _ok():
		return
	var c := pos + Vector3(0, 0.8, 0)
	puff(c, Color(1.0, 0.95, 0.8), radius * 0.3, radius * 1.3, 0.22, true)
	puff(c, Color(1.0, 0.55, 0.15), radius * 0.4, radius * 2.4, 0.45, true, 1.0)
	puff(c, Color(0.9, 0.3, 0.05, 0.8), radius * 0.4, radius * 1.8, 0.7, true, 1.6)
	for i in 7:
		var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * radius * 0.35
		var g := randf_range(0.12, 0.22)
		puff(pos + off + Vector3(0, 0.6, 0), Color(g, g, g, 0.85), radius * 0.35, radius * randf_range(0.9, 1.3),
			randf_range(2.2, 3.6), false, randf_range(2.5, 4.5))
	spray(c, Vector3.UP, Color(1.0, 0.7, 0.25), 30, radius * 3.0, 75.0, 0.07, 0.7, 10.0)
	spray(c, Vector3.UP, Color(0.18, 0.16, 0.14), 18, radius * 2.2, 70.0, 0.13, 1.0, 14.0)
	decal(pos, "scorch", Color(0.05, 0.04, 0.035, 0.92), radius * 1.4, 0.0, false)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 9.0
	light.omni_range = radius * 3.5
	root.add_child(light)
	light.global_position = pos + Vector3(0, 2.0, 0)
	var tl := light.create_tween()
	tl.tween_property(light, "light_energy", 0.0, 0.7).set_ease(Tween.EASE_IN)
	tl.tween_callback(light.queue_free)
