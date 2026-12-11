class_name PropLib
extends RefCounted
## Loads prop GLBs once and flattens each into a single Mesh (all parts, transforms baked).

static var _cache := {}

static func mesh(name: String) -> Mesh:
	if _cache.has(name):
		return _cache[name]
	var scene: PackedScene = load("res://assets/props/%s.glb" % name)
	var root := scene.instantiate()
	var by_mat := {}
	_collect(root, Transform3D.IDENTITY, by_mat)
	# ImporterMesh lets Godot build automatic LODs, so distant copies draw a fraction of the triangles.
	var im := ImporterMesh.new()
	for mat in by_mat.keys():
		var st: SurfaceTool = by_mat[mat]
		st.index()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, mat)
	im.generate_lods(25.0, 60.0, [])
	var out := im.get_mesh()
	root.free()
	_cache[name] = out
	return out

static func _collect(node: Node, xf: Transform3D, by_mat: Dictionary) -> void:
	var t := xf
	if node is Node3D:
		t = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var m: Mesh = (node as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var mat := (node as MeshInstance3D).get_active_material(s)
			if mat == null:
				mat = m.surface_get_material(s)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and bm.albedo_texture:
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					bm.alpha_scissor_threshold = 0.45
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
			if not by_mat.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_mat[mat] = st
			(by_mat[mat] as SurfaceTool).append_from(m, s, t)
	for c in node.get_children():
		_collect(c, t, by_mat)

static func aabb(name: String) -> AABB:
	return mesh(name).get_aabb()
