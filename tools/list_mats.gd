extends SceneTree
## Prints each character's surface material names and the outfit slot they map to.
func _init() -> void:
	for f in DirAccess.get_files_at("res://assets/characters"):
		if not f.ends_with(".glb"):
			continue
		var sc: Node = (load("res://assets/characters/" + f) as PackedScene).instantiate()
		var out := []
		for mi in sc.find_children("*", "MeshInstance3D", true, false):
			for i in (mi as MeshInstance3D).mesh.get_surface_count():
				var m := (mi as MeshInstance3D).mesh.surface_get_material(i)
				if m:
					out.append("%s=%s" % [m.resource_name, HumanVisual.slot_of(m.resource_name)])
		print(f, ": ", ", ".join(out))
		sc.free()
	quit()
