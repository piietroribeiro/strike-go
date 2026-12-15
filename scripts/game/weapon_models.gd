class_name WeaponModels
## Modelos 3D das armas (pack "Free CC0 Guns & Explosives" de 3DModelsCC0).
## Todos tem o cano para -Z e escala real; aqui sao ampliados para ler bem na camera de cima.

const SCALE := 1.45
## fracao do comprimento (a partir do cano) onde fica a empunhadura; e onde fica a mao de apoio
const GRIP := {"pistol": [0.82, 0.82], "heavy_pistol": [0.8, 0.8], "smg45": [0.6, 0.25], "smg": [0.55, 0.22],
	"shotgun": [0.62, 0.3], "rifle": [0.6, 0.25], "dmr": [0.62, 0.3], "sniper": [0.62, 0.3]}
## Armas que reaproveitam o modelo de outra, com outra cor e proporcao: [modelo, cor, escala].
const VARIANTS := {"dmr": ["sniper", Color(0.62, 0.66, 0.58), Vector3(1.0, 1.0, 0.8)]}

static var _cache := {}


static func key_for(weapon_id: String, team: int) -> String:
	if weapon_id == "rifle":
		return "rifle_t" if team == Game.TEAM_ATK else "rifle_ct"
	return weapon_id


static func make(key: String) -> Node3D:
	if VARIANTS.has(key):
		var v: Array = VARIANTS[key]
		var vr := make(str(v[0]))
		var tint := StandardMaterial3D.new()
		tint.albedo_texture = CharModel.texture("res://assets/weapons/%s.png" % v[0])
		tint.albedo_color = v[1]
		tint.roughness = 0.6
		tint.metallic = 0.3
		_apply_mat(vr, tint)
		for ch in vr.get_children():
			(ch as Node3D).scale *= v[2]
		return vr
	var path := "res://assets/weapons/%s.fbx" % key
	if not _cache.has(key):
		var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = CharModel.texture("res://assets/weapons/%s.png" % key)
		mat.roughness = 0.55
		mat.metallic = 0.35
		if key == "c4":
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.15, 0.1)
			mat.emission_energy_multiplier = 0.25
		_cache[key] = [ps, mat]
	var entry: Array = _cache[key]
	var root := Node3D.new()
	if entry[0] == null:
		return root
	var inst: Node3D = (entry[0] as PackedScene).instantiate()
	root.add_child(inst)
	_apply_mat(inst, entry[1])
	if key == "molotov":
		_molotov_mats(inst)
	if key == "pistol":
		# o pente vem "solto" atras da coronha no FBX: encaixa dentro do cabo
		var mag := inst.get_node_or_null("Magazine") as Node3D
		if mag:
			mag.position.z = 0.024
	return root


## O molotov tem tres partes (garrafa, pano e liquido): cada uma com seu material.
static func _molotov_mats(inst: Node) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_texture = CharModel.texture("res://assets/weapons/molotov.png")
	glass.albedo_color = Color(0.55, 0.85, 0.6)
	glass.roughness = 0.15
	glass.metallic = 0.2
	var cloth := StandardMaterial3D.new()
	cloth.albedo_texture = CharModel.texture("res://assets/weapons/molotov_fabric.png")
	cloth.roughness = 0.9
	var liquid := StandardMaterial3D.new()
	liquid.albedo_color = Color(0.85, 0.5, 0.12)
	liquid.roughness = 0.3
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name).to_lower()
		if "fabric" in nm or "cloth" in nm or "rag" in nm:
			(mi as MeshInstance3D).material_override = cloth
		elif "liquid" in nm:
			(mi as MeshInstance3D).material_override = liquid
		else:
			(mi as MeshInstance3D).material_override = glass


static func _apply_mat(n: Node, mat: Material) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_apply_mat(c, mat)


static func bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in _meshes(n):
		var xf := _rel_xform(mi, n)
		var box := xf * mi.get_aabb()
		if first:
			out = box
			first = false
		else:
			out = out.merge(box)
	return out


static func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out


static func _rel_xform(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## Posiciona o modelo para a empunhadura ficar na origem. Retorna (z do cano, z da mao de apoio).
static func place(root: Node3D, weapon_id: String) -> Vector2:
	var b := bounds(root)
	if b.size == Vector3.ZERO:
		return Vector2(-0.6, -0.25)
	var g: Array = GRIP.get(weapon_id, [0.6, 0.3])
	var front := b.position.z
	var length := b.size.z
	var grip_z := front + length * float(g[0])
	var support_z := front + length * float(g[1])
	var center_x := b.position.x + b.size.x * 0.5
	var top_y := b.position.y + b.size.y * 0.75
	root.scale = Vector3.ONE * SCALE
	root.position = -Vector3(center_x, top_y, grip_z) * SCALE
	return Vector2((front - grip_z) * SCALE, (support_z - grip_z) * SCALE)
