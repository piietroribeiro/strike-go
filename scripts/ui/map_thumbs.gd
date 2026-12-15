class_name MapThumbs
extends Node
## Ferramenta: monta cada mapa (MapBuilder) e salva uma imagem vista de cima, inclinada como a camera do jogo.
## Uso: Godot --path . -- --mapthumbs   -> user://mapthumbs/<id>.png
## (tools/maps/import_thumbs.py copia para assets/ui/maps/<id>.jpg, usadas na escolha de mapa)

const W := 1024
const TILT := 62.0  # graus acima do horizonte


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://mapthumbs")
	for id in MapData.IDS:
		await _render(id)
	print("[mapthumbs] fim")
	get_tree().quit()


func _render(id: String) -> void:
	var map := MapData.new(id)
	var ww := map.w * MapData.TILE
	var hh := map.h * MapData.TILE
	var th := deg_to_rad(TILT)
	var view_h := hh * sin(th) + 4.0
	var vp := SubViewport.new()
	vp.size = Vector2i(W, int(W * view_h / ww))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	MapBuilder.build(root, map)

	# marcadores grandes de A/B e dos spawns (os do jogo sao bem apagados)
	for l in root.find_children("*", "Label3D", true, false):
		var lb := l as Label3D
		lb.modulate.a = 0.85
		lb.pixel_size = 0.018
	for t in 2:
		var sum := Vector3.ZERO
		for p in map.spawns[t]:
			sum += map.tile_center(p)
		var c: Vector3 = sum / maxf(1.0, map.spawns[t].size())
		var sl := Label3D.new()
		sl.text = "TR" if t == 0 else "CT"
		sl.font_size = 256
		sl.pixel_size = 0.012
		sl.outline_size = 24
		sl.modulate = Color(1.0, 0.55, 0.25, 0.95) if t == 0 else Color(0.4, 0.65, 1.0, 0.95)
		sl.rotation_degrees = Vector3(-90, 0, 0)
		sl.position = c + Vector3(0, 0.05, 0)
		sl.shaded = false
		sl.double_sided = true
		root.add_child(sl)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = map.theme_color("background", Color(0.02, 0.025, 0.035))
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = map.theme_color("ambient", Color(0.5, 0.52, 0.6))
	env.ambient_light_energy = map.theme_f("ambient_energy", 0.46) * 1.7  # mais claro que no jogo, para ler o mapa
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = map.theme_color("moon", Color(0.7, 0.74, 0.9))
	sun.light_energy = map.theme_f("moon_energy", 0.34) * 2.2
	sun.rotation_degrees = Vector3(-55, 30, 0)
	root.add_child(sun)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = view_h
	cam.near = 1.0
	cam.far = 400.0
	var center := Vector3(ww * 0.5, 0.0, hh * 0.5)
	cam.position = center + Vector3(0, sin(th), cos(th)) * 150.0
	cam.rotation_degrees = Vector3(-TILT, 0, 0)
	root.add_child(cam)
	cam.current = true

	for i in 12:
		await get_tree().process_frame
	var img := vp.get_texture().get_image()
	img.save_png("user://mapthumbs/%s.png" % id)
	print("[mapthumbs] ", id, " ", img.get_size())
	vp.queue_free()
	await get_tree().process_frame
