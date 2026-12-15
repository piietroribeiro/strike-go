class_name CharModel
extends Node3D
## Personagens: modelos prontos rigados no Blender (tools/blender/rig_custom_chars.py), policial e terrorista.
## As animacoes idle/walk/run sao misturadas pela velocidade (AnimationTree em modo manual) e, depois
## delas, um IK de dois ossos posiciona os bracos segurando a arma.
## O esqueleto segue a convencao glTF (Y para cima, frente +Z, esquerda +X); o no e girado 180 graus
## para o personagem olhar para -Z, como o resto do jogo.

const SCENES := {0: "res://assets/characters/terror.glb", 1: "res://assets/characters/police.glb"}
const GLOW := 0.85
## velocidades (m/s, ja com a escala 1.3 do personagem) em que cada ciclo nao escorrega o pe
const WALK_SPEED := 2.15
const RUN_SPEED := 3.5
const SKIN_TONES := [Color(0.88, 0.62, 0.45), Color(0.7, 0.47, 0.32), Color(0.52, 0.34, 0.23), Color(0.92, 0.7, 0.54),
	Color(0.78, 0.54, 0.37)]

static var _scenes := {}

var skel: Skeleton3D
var tree: AnimationTree
var mats: Array[StandardMaterial3D] = []
var _b := {}          # nome curto -> indice do osso
var _rest_g := {}     # indice -> Transform3D global de repouso
var _len := {}        # nome curto -> comprimento do osso
var _ok := false
var _flash := -1.0


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	return _scenes[path]


static var _textures := {}


## Carrega (e guarda em cache) uma textura; usado tambem pelas armas.
static func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) if ResourceLoader.exists(path) else null
	return _textures[path]


static func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null


func build(team: int, slot: int) -> void:
	var team_key := 0 if team == Game.TEAM_ATK else 1
	var ps := _scene(SCENES[team_key])
	if ps == null:
		return
	var inst := ps.instantiate()
	add_child(inst)
	rotation.y = PI
	skel = _find(inst, "Skeleton3D") as Skeleton3D
	if skel == null:
		return
	_setup_materials(inst, slot)
	_setup_animation(inst)
	var names := {"arm_l": "LeftArm", "fore_l": "LeftForeArm", "hand_l": "LeftHand",
		"arm_r": "RightArm", "fore_r": "RightForeArm", "hand_r": "RightHand", "chest": "Spine1"}
	for k in names:
		var i := skel.find_bone(str(names[k]))
		if i < 0:
			push_warning("CharModel: osso %s nao encontrado" % names[k])
			return
		_b[k] = i
		_rest_g[i] = skel.get_bone_global_rest(i)
	for pair in [["arm_l", "fore_l"], ["fore_l", "hand_l"], ["arm_r", "fore_r"], ["fore_r", "hand_r"]]:
		_len[pair[0]] = _origin(pair[0]).distance_to(_origin(pair[1]))
	_ok = true


func _setup_materials(inst: Node, slot: int) -> void:
	var tone: Color = SKIN_TONES[slot % SKIN_TONES.size()]
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		mi.extra_cull_margin = 1.0
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if src == null:
				continue
			var m := src.duplicate() as StandardMaterial3D
			if src.resource_name == "Skin":
				m.albedo_color = tone
			# brilho proprio para o personagem aparecer no mapa escuro (texturizado: brilha a propria textura)
			m.emission_enabled = true
			if src.albedo_texture:
				m.emission_texture = src.albedo_texture
				m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY  # o padrao (somar) deixa tudo branco
				m.emission = Color(0.75, 0.75, 0.75)  # set_flash troca so a energia; o tom fica aqui
				m.emission_energy_multiplier = GLOW
			else:
				m.emission = m.albedo_color
				m.emission_energy_multiplier = GLOW
			mi.set_surface_override_material(i, m)
			mats.append(m)


func _setup_animation(inst: Node) -> void:
	var ap := _find(inst, "AnimationPlayer") as AnimationPlayer
	if ap == null:
		return
	for n in ["idle", "walk", "run"]:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0
	bs.max_space = RUN_SPEED
	bs.sync = true  # walk e run continuam avancando juntos: a passada fica em fase na mistura
	for p in [["idle", 0.0], ["walk", WALK_SPEED], ["run", RUN_SPEED]]:
		var an := AnimationNodeAnimation.new()
		an.animation = p[0]
		bs.add_blend_point(an, p[1], -1, StringName(p[0]))
	tree = AnimationTree.new()
	tree.tree_root = bs
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.add_sibling(tree)
	tree.anim_player = tree.get_path_to(ap)
	tree.active = true
	# fase inicial diferente para os personagens nao respirarem em sincronia
	tree.advance(randf() * 2.0)


## Avanca as animacoes de acordo com a velocidade de deslocamento (m/s).
func animate(delta: float, speed: float) -> void:
	if tree == null:
		return
	tree.set("parameters/blend_position", clampf(speed, 0.0, RUN_SPEED))
	var ts := 1.0
	if speed > 0.2 and speed < WALK_SPEED:
		ts = maxf(speed / WALK_SPEED, 0.6)
	elif speed > RUN_SPEED:
		ts = speed / RUN_SPEED
	tree.advance(delta * ts)


## Quanto o peito se deslocou do repouso, no espaco visual (para a arma acompanhar o corpo).
func chest_offset() -> Vector3:
	if not _ok:
		return Vector3.ZERO
	var i: int = _b["chest"]
	var d := skel.get_bone_global_pose(i).origin - (_rest_g[i] as Transform3D).origin
	return to_skel(d)


func set_flash(energy: float) -> void:
	if is_equal_approx(energy, _flash):
		return
	_flash = energy
	for m in mats:
		m.emission_energy_multiplier = energy


func _origin(k: String) -> Vector3:
	return (_rest_g[_b[k]] as Transform3D).origin


## Converte um ponto do espaco "visual" do personagem (frente -Z) para o espaco do esqueleto (frente +Z).
static func to_skel(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, -p.z)


func _two_bone(upper: String, lower: String, end: String, target: Vector3, pole: Vector3) -> void:
	var iu: int = _b[upper]
	var il: int = _b[lower]
	# usa a pose atual do pai (a coluna esta animada), nao a de repouso
	var parent_g := skel.get_bone_global_pose(skel.get_bone_parent(iu))
	var s := parent_g * skel.get_bone_pose_position(iu)
	var l1: float = _len[upper]
	var l2: float = _len[lower]
	var d := target - s
	var dist := clampf(d.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.998)
	var dir := d.normalized()
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var p := (pole - dir * pole.dot(dir)).normalized()
	var elbow_dir := dir * cos_a + p * sqrt(1.0 - cos_a * cos_a)
	var elbow := s + elbow_dir * l1
	var lower_dir := (s + dir * dist - elbow).normalized()
	var rest_u: Transform3D = _rest_g[iu]
	var rest_l: Transform3D = _rest_g[il]
	var g_u := Basis(Quaternion((_origin(lower) - _origin(upper)).normalized(), elbow_dir)) * rest_u.basis
	var g_l := Basis(Quaternion((_origin(end) - _origin(lower)).normalized(), lower_dir)) * rest_l.basis
	skel.set_bone_pose_rotation(iu, (parent_g.basis.orthonormalized().inverse() * g_u).get_rotation_quaternion())
	skel.set_bone_pose_rotation(il, (g_u.inverse() * g_l).get_rotation_quaternion())


## grip/support: pontos no espaco visual onde ficam as maos (chamar depois de animate()).
func pose_arms(grip: Vector3, support: Vector3) -> void:
	if not _ok:
		return
	_two_bone("arm_r", "fore_r", "hand_r", to_skel(grip), Vector3(-0.8, -1.0, -0.2))
	_two_bone("arm_l", "fore_l", "hand_l", to_skel(support), Vector3(0.8, -1.0, -0.2))
