extends Node
## Renderiza icones das armas a partir dos modelos 3D (autoload "Icons").
## Duas versoes: silhueta branca (killfeed/HUD, recebe cor via modulate) e colorida (loja).

signal icons_ready

const KEYS := ["pistol", "heavy_pistol", "smg45", "smg", "shotgun", "rifle_t", "rifle_ct", "dmr", "sniper", "c4",
	"he", "flash", "smoke", "molotov"]
const SIZE := Vector2i(420, 160)

var silhouette := {}
var colored := {}
var done := false

var _vp: SubViewport
var _cam: Camera3D
var _stage: Node3D


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 60, 0)
	sun.light_energy = 1.3
	_vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, -120, 0)
	rim.light_energy = 0.7
	rim.light_color = Color(0.7, 0.85, 1.0)
	_vp.add_child(rim)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)
	_stage = Node3D.new()
	_vp.add_child(_stage)
	_render_all.call_deferred()


func get_icon(key: String, sil := true) -> Texture2D:
	return (silhouette if sil else colored).get(key)


## Icone para a arma de um personagem (o fuzil muda com o time).
func for_weapon(weapon_id: String, team: int, sil := true) -> Texture2D:
	return get_icon(WeaponModels.key_for(weapon_id, team), sil)


func _render_all() -> void:
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color.WHITE
	for key in KEYS:
		for sil in [false, true]:
			for c in _stage.get_children():
				c.free()
			var m := WeaponModels.make(key)
			_stage.add_child(m)
			if sil:
				WeaponModels._apply_mat(m, white)
			var b := WeaponModels.bounds(m)
			if b.size == Vector3.ZERO:
				continue
			# vista lateral: camera no +X olhando para -X => o cano (-Z) aponta para a direita
			var center := b.get_center()
			var aspect := float(SIZE.x) / SIZE.y
			_cam.size = maxf(b.size.z / aspect, b.size.y) * 1.08
			_cam.position = center + Vector3(3.0, 0, 0)
			_cam.look_at(center, Vector3.UP)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img := _vp.get_texture().get_image()
			var used := img.get_used_rect()
			if used.size.x > 4 and used.size.y > 4:
				img = img.get_region(used.grow(2).intersection(Rect2i(Vector2i.ZERO, img.get_size())))
			var tex := ImageTexture.create_from_image(img)
			if sil:
				silhouette[key] = tex
			else:
				colored[key] = tex
	for c in _stage.get_children():
		c.free()
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	done = true
	icons_ready.emit()
