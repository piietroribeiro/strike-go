extends SceneTree
func _init():
	for k in ["pistol","heavy_pistol","smg","smg45","sniper","he","flash","smoke","molotov"]:
		var ps: PackedScene = load("res://assets/weapons/%s.fbx" % k)
		var n: Node3D = ps.instantiate()
		var names := []
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			names.append(mi.name)
		root.add_child(n)
		print(k, " ", WeaponModels.bounds(n).size, " ", names)
	quit()
