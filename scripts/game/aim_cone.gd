class_name AimCone
extends MeshInstance3D
## Desenha no chao o cone de visao (claro) e a zona de tiro automatico (vermelha),
## recortados pelas paredes. Usado so para o personagem seguido pela camera.

const SEGMENTS := 40
const RED_SEGMENTS := 10

var _im: ImmediateMesh
var hot := 0.0  # 0..1, acende quando ha alvo na zona vermelha


func _ready() -> void:
	_im = ImmediateMesh.new()
	mesh = _im
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material_override = mat
	extra_cull_margin = 64.0


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, dist: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * dist, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return dist
	return from.distance_to(hit["position"])


func clear() -> void:
	_im.clear_surfaces()


func update_cone(c: Character, delta: float) -> void:
	_im.clear_surfaces()
	if c == null or not c.alive:
		return
	hot = move_toward(hot, 1.0 if c.is_firing else 0.0, delta * 8.0)
	var w := c.weapon()
	var space := c.get_world_3d().direct_space_state
	var rng: float = w["range"]
	var vis_half := deg_to_rad(float(w["vision_angle"])) * 0.5
	var fire_half := deg_to_rad(float(w["fire_angle"])) * 0.5
	var base := c.aim_dir.angle()
	var eye := c.global_position + Vector3(0, 1.0, 0)
	var o := Vector3(c.global_position.x, 0.05, c.global_position.z)

	# cone de visao: malha em faixas (raio x anel) para o degrade valer em toda a lateral,
	# sem borda dura; tambem some suavemente na ponta
	var vis_col := Color(0.75, 0.88, 1.0, 0.17)
	const RINGS := 5
	var pts: Array = []
	var cols: Array = []
	for i in SEGMENTS + 1:
		var u := float(i) / SEGMENTS
		var a := base - vis_half + 2.0 * vis_half * u
		var d := Vector3(cos(a), 0, sin(a))
		var dist := _ray(space, eye, d, rng * 1.1)
		var side := pow(sin(u * PI), 1.6)
		var row_p: Array = []
		var row_c: Array = []
		for r in RINGS + 1:
			var f := float(r) / RINGS
			var reach := dist * f
			var k := reach / (rng * 1.1)
			row_p.append(o + d * reach)
			row_c.append(Color(vis_col, vis_col.a * side * (1.0 - k) * (1.0 - k * 0.3)))
		pts.append(row_p)
		cols.append(row_c)
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		for r in RINGS:
			var q := [[i, r], [i + 1, r], [i + 1, r + 1], [i, r], [i + 1, r + 1], [i, r + 1]]
			for v in q:
				_im.surface_set_color(cols[v[0]][v[1]])
				_im.surface_add_vertex(pts[v[0]][v[1]])
	_im.surface_end()

	var prev := Vector3.ZERO
	# zona vermelha (tiro automatico)
	# correndo o tiro espalha: a zona fica ambar e mais apagada
	var k := c.inaccuracy()
	var base_col := Color(1.0, 0.22, 0.28).lerp(Color(1.0, 0.68, 0.2), k)
	var red := Color(base_col, 0.32 + 0.25 * hot - 0.1 * k)
	var red_far := Color(base_col, 0.12 + 0.15 * hot - 0.05 * k)
	var o2 := o + Vector3(0, 0.01, 0)
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RED_SEGMENTS + 1:
		var a := base - fire_half + 2.0 * fire_half * float(i) / RED_SEGMENTS
		var d := Vector3(cos(a), 0, sin(a))
		var dist := _ray(space, eye, d, rng)
		var p := o2 + d * dist
		if i > 0:
			_im.surface_set_color(red)
			_im.surface_add_vertex(o2)
			_im.surface_set_color(red_far)
			_im.surface_add_vertex(prev)
			_im.surface_set_color(red_far)
			_im.surface_add_vertex(p)
		prev = p
	_im.surface_end()
