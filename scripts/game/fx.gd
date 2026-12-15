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
		_tracer_mesh.size = Vector3(0.06, 0.06, 1.0)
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
	if not _ok():
		return
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	mi.mesh = sm
	mi.material_override = unshaded(Color(1.0, 0.6, 0.2, 0.85), true)
	root.add_child(mi)
	mi.global_position = pos + Vector3(0, 0.5, 0)
	mi.scale = Vector3.ONE * 0.5
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 9.0, 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "transparency", 1.0, 0.6)
	tw.chain().tween_callback(mi.queue_free)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.65, 0.3)
	light.light_energy = 8.0
	light.omni_range = 18.0
	root.add_child(light)
	light.global_position = pos + Vector3(0, 2, 0)
	var tl := light.create_tween()
	tl.tween_property(light, "light_energy", 0.0, 0.9)
	tl.tween_callback(light.queue_free)
	burst(pos + Vector3(0, 0.5, 0), Color(1.0, 0.7, 0.2), 40, 14.0, 0.35, 0.9)
	burst(pos + Vector3(0, 0.5, 0), Color(0.3, 0.3, 0.3), 24, 6.0, 0.6, 1.4)
