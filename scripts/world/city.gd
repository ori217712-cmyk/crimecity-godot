class_name City
extends Node3D
## Procedural city district: roads with markings, kerbed sidewalks, buildings with interior-mapped
## windows, a park, residential streets with trees, an industrial yard, street furniture and lights.
## Deterministic from SEED. Exposes the road graph for AI traffic and pedestrians.

const SEED := 4242
const GN := 9                  # grid lines per axis -> 8 x 8 blocks
const BLOCK := 96.0            # centreline spacing (m)
const ROAD_W := 14.0           # 2 lanes per direction
const LANE_W := 3.5
const WALK_W := 4.5            # sidewalk width
const KERB := 0.15
const HALF := (GN - 1) * BLOCK * 0.5

enum D { DOWNTOWN, MIDTOWN, RESIDENTIAL, PARK, INDUSTRIAL }

var rng := RandomNumberGenerator.new()
var mats := {}
var facade_mats: Array[ShaderMaterial] = []
var static_body: StaticBody3D
## Test captures on a software renderer: shorter view ranges (set with the --lowcost user arg).
static var LOWCOST := OS.get_cmdline_user_args().has("--lowcost")
var lamp_lights: Array[OmniLight3D] = []
var lamp_mat: StandardMaterial3D
var signals: Array = []        # [{pos, lamps:{ns:[r,y,g], ew:[r,y,g]}}]
var nodes: Array[Vector3] = [] # junction centres, index = i * GN + j
var spawn_points: Array[Transform3D] = []
var ped_paths: Array = []      # closed loops of Vector3 around blocks (sidewalk centreline)
var parked: Array[Transform3D] = []

var _surf := {}                # material key -> SurfaceTool for current chunk
var _prop_xforms := {}         # prop name -> Array[Transform3D] for current chunk

func _ready() -> void:
	rng.seed = SEED
	var t0 := Time.get_ticks_msec()
	_make_materials()
	printerr("city: materials ", Time.get_ticks_msec() - t0)
	static_body = StaticBody3D.new()
	static_body.name = "CityCollision"
	add_child(static_body)
	_ground()
	for i in GN:
		for j in GN:
			nodes.append(Vector3(line_pos(i), 0, line_pos(j)))
	_build_roads()
	printerr("city: roads ", Time.get_ticks_msec() - t0)
	for bi in GN - 1:
		for bj in GN - 1:
			_build_block(bi, bj)
		printerr("city: block row ", bi, " ", Time.get_ticks_msec() - t0)
	_outskirts()
	printerr("city: done ", Time.get_ticks_msec() - t0)

static func line_pos(i: int) -> float:
	return i * BLOCK - HALF

func district(bi: int, bj: int) -> int:
	if (bi == 1 or bi == 2) and (bj == 1 or bj == 2):
		return D.PARK
	if bi >= 3 and bi <= 4 and bj >= 3 and bj <= 4:
		return D.DOWNTOWN
	if bi >= 6 and bj <= 2:
		return D.INDUSTRIAL
	if bj >= 6 or bi == 0:
		return D.RESIDENTIAL
	return D.MIDTOWN

# ---------------------------------------------------------------- materials
func _tex(name: String, file: String) -> Texture2D:
	return load("res://assets/textures/%s/%s.jpg" % [name, file])

func _pbr(name: String, scale: float, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(name, "albedo")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = _tex(name, "normal")
	var arm := _tex(name, "arm")
	if arm:
		m.ao_enabled = true
		m.ao_texture = arm
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness_texture = arm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic_texture = arm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.metallic = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _make_materials() -> void:
	var road := ShaderMaterial.new()
	road.shader = load("res://shaders/road.gdshader")
	road.set_shader_parameter("asphalt_albedo", _tex("asphalt_02", "albedo"))
	road.set_shader_parameter("asphalt_normal", _tex("asphalt_02", "normal"))
	road.set_shader_parameter("asphalt_arm", _tex("asphalt_02", "arm"))
	road.set_shader_parameter("half_width", ROAD_W * 0.5)
	road.set_shader_parameter("lane_w", LANE_W)
	mats.road = road
	var junction: ShaderMaterial = road.duplicate()
	junction.set_shader_parameter("markings", 0.0)
	mats.junction = junction
	var cross: ShaderMaterial = road.duplicate()
	cross.set_shader_parameter("markings", 0.0)
	cross.set_shader_parameter("crosswalk", 1.0)
	mats.crosswalk = cross
	mats.walk = _pbr("concrete_pavement", 0.45)
	mats.kerb = _pbr("concrete", 0.5, Color(0.85, 0.85, 0.83))
	mats.grass = _pbr("leafy_grass", 0.15, Color(0.58, 0.7, 0.45))
	mats.path = _pbr("herringbone_pavement", 0.3)
	mats.roof = _pbr("brushed_concrete", 0.12, Color(0.6, 0.6, 0.6))
	mats.metal = _pbr("box_profile_metal_sheet", 0.3, Color(0.7, 0.72, 0.75))
	mats.rust = _pbr("rusty_metal_sheet", 0.3)
	mats.yard = _pbr("sparse_grass", 0.15)
	mats.field = _pbr("sparse_grass", 0.06, Color(0.5, 0.58, 0.4))
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.9, 0.9, 0.88)
	white.roughness = 0.6
	mats.paint = white
	var pole := StandardMaterial3D.new()
	pole.albedo_color = Color(0.16, 0.17, 0.18)
	pole.metallic = 0.7
	pole.roughness = 0.4
	mats.pole = pole
	lamp_mat = StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1, 0.95, 0.85)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.85, 0.6)
	lamp_mat.emission_energy_multiplier = 0.0
	mats.lamp = lamp_mat
	# Facade variants: wall texture, tint, window layout.
	var variants := [
		["concrete_tile_facade", Color(1, 1, 1), Vector2(2.2, 2.3), 3.0, Color(0.20, 0.26, 0.32)],
		["rectangular_facade_tiles", Color(0.95, 0.95, 0.95), Vector2(2.5, 2.6), 2.8, Color(0.16, 0.22, 0.28)],
		["brick_wall_001", Color(1, 1, 1), Vector2(1.5, 2.0), 3.0, Color(0.18, 0.2, 0.22)],
		["grey_plaster_02", Color(0.95, 0.9, 0.82), Vector2(1.5, 1.9), 3.2, Color(0.18, 0.2, 0.22)],
		["painted_plaster_wall", Color(0.85, 0.78, 0.68), Vector2(1.5, 1.8), 3.2, Color(0.18, 0.2, 0.22)],
		["brick_wall_001", Color(0.8, 0.7, 0.65), Vector2(1.7, 2.1), 3.0, Color(0.18, 0.2, 0.22)],
		["concrete_tile_facade", Color(0.75, 0.78, 0.82), Vector2(2.7, 2.8), 3.0, Color(0.14, 0.22, 0.30)],
		["grey_plaster_02", Color(0.75, 0.82, 0.86), Vector2(1.7, 2.0), 3.2, Color(0.18, 0.2, 0.22)],
	]
	var shader: Shader = load("res://shaders/facade.gdshader")
	for k in variants.size():
		var v = variants[k]
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("wall_albedo", _tex(v[0], "albedo"))
		m.set_shader_parameter("wall_normal", _tex(v[0], "normal"))
		m.set_shader_parameter("wall_arm", _tex(v[0], "arm"))
		m.set_shader_parameter("wall_tint", v[1])
		m.set_shader_parameter("win_size", v[2])
		m.set_shader_parameter("bay_w", v[3])
		m.set_shader_parameter("glass_tint", v[4])
		m.set_shader_parameter("seed", float(k) * 3.7)
		m.set_shader_parameter("tex_scale", 0.25 if v[0].begins_with("brick") else 0.33)
		facade_mats.append(m)
		mats["facade%d" % k] = m
	for k in 2:  # houses: no shop floor, smaller windows
		var m: ShaderMaterial = facade_mats[3 + k].duplicate()
		m.set_shader_parameter("shop_floor", 0.0)
		m.set_shader_parameter("floor_h", 3.0)
		m.set_shader_parameter("win_size", Vector2(1.2, 1.5))
		mats["house%d" % k] = m
	var shed: ShaderMaterial = facade_mats[0].duplicate()
	mats.warehouse = shed

# ---------------------------------------------------------------- mesh helpers
func _st(key: String) -> SurfaceTool:
	if not _surf.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surf[key] = st
	return _surf[key]

## Quad with explicit UVs. Points counter-clockwise when seen from the front.
func _quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var st := _st(key)
	var n := (b - a).cross(d - a).normalized()
	if n.y < -0.5:
		# Ground pieces always face up: reverse a downward-ordered quad.
		var t := b; b = d; d = t
		var tu := ub; ub = ud; ud = tu
		n = -n
	if ua == Vector2.ZERO and ub == Vector2.ZERO and uc == Vector2.ZERO:
		# No UVs given: planar world UVs, so tangent generation has a valid basis (zero UVs give NaN tangents).
		ua = Vector2(a.x, a.z); ub = Vector2(b.x, b.z); uc = Vector2(c.x, c.z); ud = Vector2(d.x, d.z)
	# a,b,c,d run counter-clockwise seen from the front (along n). Godot's front faces are clockwise,
	# so emit a,c,b and a,d,c.
	for p in [[a, ua], [c, uc], [b, ub], [a, ua], [d, ud], [c, uc]]:
		st.set_normal(n)
		st.set_uv(p[1])
		st.add_vertex(p[0])

## Axis-aligned box faces (no bottom). Wall UVs in metres along the wall / up.
func _box(key: String, lo: Vector3, hi: Vector3, top_key := "", walls := true) -> void:
	var x0 := lo.x; var x1 := hi.x; var z0 := lo.z; var z1 := hi.z; var y0 := lo.y; var y1 := hi.y
	var h := y1 - y0
	if walls:
		var wx := x1 - x0; var wz := z1 - z0
		# front (+z), back (-z), right (+x), left (-x); v from 0 at the base
		_quad(key, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector2(0, 0), Vector2(wx, 0), Vector2(wx, h), Vector2(0, h))
		_quad(key, Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector2(0, 0), Vector2(wx, 0), Vector2(wx, h), Vector2(0, h))
		_quad(key, Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector2(0, 0), Vector2(wz, 0), Vector2(wz, h), Vector2(0, h))
		_quad(key, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector2(0, 0), Vector2(wz, 0), Vector2(wz, h), Vector2(0, h))
	var tk := top_key if top_key != "" else key
	_quad(tk, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), Vector2(x0, z0))

func _collider_box(lo: Vector3, hi: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = hi - lo
	cs.shape = bs
	cs.position = (lo + hi) * 0.5
	static_body.add_child(cs)

## Walkable kerb ramp hidden under the visual kerb edge, so feet and tyres never snag (hard rule 6).
func _kerb_ramp(a: Vector3, b: Vector3, outward: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shp := ConvexPolygonShape3D.new()
	var o := outward * 0.35
	shp.points = PackedVector3Array([a, b, a + o, b + o, a + Vector3(0, KERB, 0), b + Vector3(0, KERB, 0)])
	cs.shape = shp
	static_body.add_child(cs)

func _flush_chunk(name: String, vis_end := 0.0) -> void:
	var holder := Node3D.new()
	holder.name = name
	add_child(holder)
	for key in _surf.keys():
		var st: SurfaceTool = _surf[key]
		st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mats[key]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if key in ["road", "junction", "crosswalk", "grass", "yard", "path", "field", "walk"] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if vis_end > 0.0:
			mi.visibility_range_end = vis_end
		holder.add_child(mi)
	_surf.clear()
	for pname in _prop_xforms.keys():
		var xfs: Array = _prop_xforms[pname]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = PropLib.mesh(pname)
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = pname
		var is_tree: bool = pname.contains("tree")
		mmi.visibility_range_end = (520.0 if is_tree else 220.0) * (0.3 if LOWCOST else 1.0)
		if is_tree:
			mmi.lod_bias = 0.6
		mmi.visibility_range_end_margin = 30.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		holder.add_child(mmi)
	_prop_xforms.clear()

func _prop(name: String, pos: Vector3, yaw := 0.0, s := 1.0) -> void:
	if not _prop_xforms.has(name):
		_prop_xforms[name] = []
	_prop_xforms[name].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos))

# ---------------------------------------------------------------- world parts
func _ground() -> void:
	# One solid slab under everything; road surface at y = 0.
	_collider_box(Vector3(-HALF - 600, -2, -HALF - 600), Vector3(HALF + 600, 0, HALF + 600))

func _build_roads() -> void:
	var hw := ROAD_W * 0.5
	for i in GN:
		for j in GN:
			var c := Vector3(line_pos(i), 0, line_pos(j))
			_quad("junction", c + Vector3(-hw, 0, hw), c + Vector3(hw, 0, hw), c + Vector3(hw, 0, -hw), c + Vector3(-hw, 0, -hw),
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			_signal(i, j, c)
			# Segment to +x neighbour and to +z neighbour, with crosswalks at both ends.
			if i + 1 < GN:
				_road_segment(c, Vector3(line_pos(i + 1), 0, line_pos(j)))
			if j + 1 < GN:
				_road_segment(c, Vector3(line_pos(i), 0, line_pos(j + 1)))
	_flush_chunk("Roads")

func _road_segment(a: Vector3, b: Vector3) -> void:
	var hw := ROAD_W * 0.5
	var dir := (b - a).normalized()
	var side := Vector3(-dir.z, 0, dir.x)   # left of travel
	var p0 := a + dir * hw
	var p1 := b - dir * hw
	var cw := 4.0
	var s0 := p0 + dir * cw
	var s1 := p1 - dir * cw
	var L := s0.distance_to(s1)
	# main stretch: UV.x across (+left), UV.y along
	_quad("road", s0 - side * hw, s1 - side * hw, s1 + side * hw, s0 + side * hw,
		Vector2(-hw, 0), Vector2(-hw, L), Vector2(hw, L), Vector2(hw, 0))
	for e in [[p0, s0], [s1, p1]]:
		var q0: Vector3 = e[0]; var q1: Vector3 = e[1]
		# crosswalk: stripes run across the road (UV.x across), UV.y centred on the strip
		_quad("crosswalk", q0 - side * hw, q1 - side * hw, q1 + side * hw, q0 + side * hw,
			Vector2(-hw, -2), Vector2(-hw, 2), Vector2(hw, 2), Vector2(hw, -2))
	# AI spawn points: right-hand lanes, both directions
	if rng.randf() < 0.6:
		var mid := (a + b) * 0.5
		spawn_points.append(Transform3D(Basis.looking_at(dir, Vector3.UP), mid - side * LANE_W * 1.5 + Vector3(0, 0.5, 0)))
		spawn_points.append(Transform3D(Basis.looking_at(-dir, Vector3.UP), mid + side * LANE_W * 1.5 + Vector3(0, 0.5, 0)))

static var _sig_cache: Array = []

## Shared signal geometry: [pole+arm+housing mesh, three-lamp mesh, lamp materials by state]. Two draws per signal head.
func _signal_meshes() -> Array:
	if not _sig_cache.is_empty():
		return _sig_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cyl := CylinderMesh.new(); cyl.top_radius = 0.09; cyl.bottom_radius = 0.11; cyl.height = 5.2
	st.append_from(cyl, 0, Transform3D(Basis(), Vector3(0, 2.6, 0)))
	var bx := BoxMesh.new(); bx.size = Vector3(0.12, 0.12, 4.2)
	st.append_from(bx, 0, Transform3D(Basis(), Vector3(0, 5.0, 2.0)))
	var hb := BoxMesh.new(); hb.size = Vector3(0.38, 1.05, 0.3)
	st.append_from(hb, 0, Transform3D(Basis(), Vector3(0, 4.4, 3.6)))
	var body := st.commit()
	var lt := SurfaceTool.new()
	lt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sm := SphereMesh.new(); sm.radius = 0.11; sm.height = 0.22; sm.radial_segments = 12; sm.rings = 6
	var arr := sm.get_mesh_arrays()
	for k in 3:
		var off := Vector3(0, 4.75 - k * 0.33, 3.6 - 0.16)
		var col := Color(k * 0.5, 0, 0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for n in idx:
			lt.set_color(col)
			lt.set_normal(norms[n])
			lt.add_vertex(verts[n] + off)
	var lamps := lt.commit()
	var by_state: Array[ShaderMaterial] = []
	for k in 3:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/signal_lamp.gdshader")
		mat.set_shader_parameter("state", k)
		by_state.append(mat)
	_sig_cache = [body, lamps, by_state]
	return _sig_cache

func signal_lamp_mat(state: int) -> ShaderMaterial:
	return _signal_meshes()[2][state]

func _signal(i: int, j: int, c: Vector3) -> void:
	# Traffic lights at every junction except the map edge corners.
	var edge := (i == 0 or i == GN - 1) and (j == 0 or j == GN - 1)
	if edge:
		return
	var hw := ROAD_W * 0.5
	var entry := {"pos": c, "ns": [], "ew": []}
	# Four corner poles; each faces approaching traffic on its axis.
	var corners := [[Vector3(hw + 1.0, 0, hw + 1.0), "ns", PI], [Vector3(-hw - 1.0, 0, -hw - 1.0), "ns", 0.0],
		[Vector3(hw + 1.0, 0, -hw - 1.0), "ew", -PI * 0.5], [Vector3(-hw - 1.0, 0, hw + 1.0), "ew", PI * 0.5]]
	for cdef in corners:
		var base: Vector3 = c + cdef[0] + Vector3(0, KERB, 0)
		var axis: String = cdef[1]
		var holder := Node3D.new()
		holder.position = base
		holder.rotation.y = cdef[2]
		add_child(holder)
		var body := MeshInstance3D.new()
		body.mesh = _signal_meshes()[0]
		body.material_override = mats.pole
		body.visibility_range_end = 320.0 * (0.4 if LOWCOST else 1.0)
		holder.add_child(body)
		var lamps := MeshInstance3D.new()
		lamps.mesh = _signal_meshes()[1]
		lamps.material_override = _signal_meshes()[2][2]
		lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamps.visibility_range_end = 320.0 * (0.4 if LOWCOST else 1.0)
		holder.add_child(lamps)
		entry[axis].append(lamps)
		var cs := CollisionShape3D.new()
		var csh := CylinderShape3D.new(); csh.radius = 0.12; csh.height = 5.2
		cs.shape = csh; cs.position = base + Vector3(0, 2.6, 0)
		static_body.add_child(cs)
	signals.append(entry)

func _build_block(bi: int, bj: int) -> void:
	var x0 := line_pos(bi) + ROAD_W * 0.5
	var x1 := line_pos(bi + 1) - ROAD_W * 0.5
	var z0 := line_pos(bj) + ROAD_W * 0.5
	var z1 := line_pos(bj + 1) - ROAD_W * 0.5
	var d := district(bi, bj)
	# Sidewalk slab with kerb faces
	# Sidewalk ring; the interior is paved only where nothing else covers it (no coplanar overlap).
	var w := WALK_W
	var yk := KERB
	for r in [[x0, x1, z0, z0 + w], [x0, x1, z1 - w, z1], [x0, x0 + w, z0 + w, z1 - w], [x1 - w, x1, z0 + w, z1 - w]]:
		_quad("walk", Vector3(r[0], yk, r[3]), Vector3(r[1], yk, r[3]), Vector3(r[1], yk, r[2]), Vector3(r[0], yk, r[2]), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	if d == D.DOWNTOWN or d == D.MIDTOWN:
		_quad("walk", Vector3(x0 + w, yk, z1 - w), Vector3(x1 - w, yk, z1 - w), Vector3(x1 - w, yk, z0 + w), Vector3(x0 + w, yk, z0 + w), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	for e in [[Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(0, 0, 1)], [Vector3(x1, 0, z0), Vector3(x0, 0, z0), Vector3(0, 0, -1)],
			[Vector3(x1, 0, z1), Vector3(x1, 0, z0), Vector3(1, 0, 0)], [Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3(-1, 0, 0)]]:
		var a: Vector3 = e[0]; var b: Vector3 = e[1]
		_quad("kerb", a, b, b + Vector3(0, KERB, 0), a + Vector3(0, KERB, 0), Vector2(0, 0), Vector2(a.distance_to(b), 0), Vector2(a.distance_to(b), KERB), Vector2(0, KERB))
		_kerb_ramp(a, b, e[2])
	_collider_box(Vector3(x0, -0.5, z0), Vector3(x1, KERB, z1))
	# Pedestrian loop along the sidewalk centreline
	var m := WALK_W * 0.5
	ped_paths.append([Vector3(x0 + m, KERB, z0 + m), Vector3(x1 - m, KERB, z0 + m), Vector3(x1 - m, KERB, z1 - m), Vector3(x0 + m, KERB, z1 - m)])
	var ix0 := x0 + WALK_W; var ix1 := x1 - WALK_W; var iz0 := z0 + WALK_W; var iz1 := z1 - WALK_W
	_street_furniture(x0, x1, z0, z1, d)
	match d:
		D.PARK: _park(ix0, ix1, iz0, iz1)
		D.DOWNTOWN: _lots(ix0, ix1, iz0, iz1, 2, 2, 45.0, 140.0, [0, 1, 6], true)
		D.MIDTOWN: _lots(ix0, ix1, iz0, iz1, 3, 3, 12.0, 30.0, [2, 3, 4, 5, 7], false)
		D.RESIDENTIAL: _houses(ix0, ix1, iz0, iz1)
		D.INDUSTRIAL: _industrial(ix0, ix1, iz0, iz1)
	_flush_chunk("Block_%d_%d" % [bi, bj])

func _street_furniture(x0: float, x1: float, z0: float, z1: float, d: int) -> void:
	var inset := 0.7
	var edges := [[Vector3(x0, KERB, z0 + inset), Vector3(x1, KERB, z0 + inset), 0.0],
		[Vector3(x0, KERB, z1 - inset), Vector3(x1, KERB, z1 - inset), PI],
		[Vector3(x0 + inset, KERB, z0), Vector3(x0 + inset, KERB, z1), PI * 0.5],
		[Vector3(x1 - inset, KERB, z0), Vector3(x1 - inset, KERB, z1), -PI * 0.5]]
	for e in edges:
		var a: Vector3 = e[0]; var b: Vector3 = e[1]; var yaw: float = e[2]
		var L := a.distance_to(b)
		var dir := (b - a) / L
		var n := int(L / 30.0)
		for k in n:
			var p := a + dir * (15.0 + k * 30.0)
			_street_lamp(p, yaw)
		if d == D.RESIDENTIAL or d == D.MIDTOWN or d == D.PARK:
			var tn := int(L / 16.0)
			for k in tn:
				var p := a + dir * (8.0 + k * 16.0)
				if fmod(8.0 + k * 16.0, 30.0) < 4.0 or fmod(8.0 + k * 16.0, 30.0) > 26.0:
					continue
				var tname: String = ["island_tree_01", "island_tree_02", "tree_small_02"][rng.randi() % 3]
				_prop(tname, p + (Vector3(0, 0, 1).rotated(Vector3.UP, yaw)) * 0.8, rng.randf() * TAU, rng.randf_range(0.85, 1.15))
				_tree_collider(p + (Vector3(0, 0, 1).rotated(Vector3.UP, yaw)) * 0.8)
		# occasional furniture
		for k in int(L / 22.0):
			var p := a + dir * rng.randf_range(4.0, L - 4.0) + Vector3(0, 0, 1).rotated(Vector3.UP, yaw) * 0.3
			var r := rng.randf()
			if r < 0.25:
				_prop("fire_hydrant", p, yaw)
			elif r < 0.5:
				_prop("metal_trash_can", p + Vector3(0, 0, 1).rotated(Vector3.UP, yaw) * 2.6, yaw)
			elif r < 0.65 and d != D.INDUSTRIAL:
				_prop("painted_wooden_bench", p + Vector3(0, 0, 1).rotated(Vector3.UP, yaw) * 2.8, yaw + PI)
			elif r < 0.75:
				_prop("utility_box_01", p + Vector3(0, 0, 1).rotated(Vector3.UP, yaw) * 3.3, yaw)
		# parked cars along the kerb (road side), not near junctions
		if d == D.RESIDENTIAL or d == D.MIDTOWN:
			for k in int(L / 24.0):
				if rng.randf() < 0.45:
					var p := a + dir * (12.0 + k * 24.0) - Vector3(0, 0, 1).rotated(Vector3.UP, yaw) * 2.2
					p.y = 0.6
					parked.append(Transform3D(Basis(Vector3.UP, yaw + PI * 0.5 + (PI if rng.randf() < 0.5 else 0.0)), p))

func _street_lamp(p: Vector3, yaw: float) -> void:
	# street_lamp_01 is a single post with an arm; its head points along its local -Y in Blender (+Z here).
	_prop("street_lamp_01", p, yaw + PI)
	var head := p + Vector3(0, 6.0, 0) + Vector3(0, 0, -1).rotated(Vector3.UP, yaw) * 0.0
	var l := OmniLight3D.new()
	l.position = head + Vector3(0, 0, -1).rotated(Vector3.UP, yaw) * -1.2
	l.omni_range = 16.0
	l.light_energy = 0.0
	l.light_color = Color(1.0, 0.82, 0.58)
	l.distance_fade_enabled = true
	l.distance_fade_begin = 140.0
	l.distance_fade_length = 40.0
	l.shadow_enabled = false
	l.visible = false
	add_child(l)
	lamp_lights.append(l)
	var cs := CollisionShape3D.new()
	var csh := CylinderShape3D.new(); csh.radius = 0.14; csh.height = 6.0
	cs.shape = csh; cs.position = p + Vector3(0, 3.0, 0)
	static_body.add_child(cs)

func _tree_collider(p: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var csh := CylinderShape3D.new(); csh.radius = 0.3; csh.height = 4.0
	cs.shape = csh; cs.position = p + Vector3(0, 2.0, 0)
	static_body.add_child(cs)

func _building(lo: Vector3, hi: Vector3, fkey: String) -> void:
	_box(fkey, lo, hi, "roof")
	_collider_box(lo, hi)
	# parapet
	var t := 0.35
	var y := hi.y
	for r in [[Vector3(lo.x, y, lo.z), Vector3(hi.x, y + 1.0, lo.z + t)], [Vector3(lo.x, y, hi.z - t), Vector3(hi.x, y + 1.0, hi.z)],
			[Vector3(lo.x, y, lo.z), Vector3(lo.x + t, y + 1.0, hi.z)], [Vector3(hi.x - t, y, lo.z), Vector3(hi.x, y + 1.0, hi.z)]]:
		_box("roof", r[0], r[1])
	# rooftop clutter
	var n := rng.randi_range(1, 4)
	for k in n:
		var p := Vector3(rng.randf_range(lo.x + 2, hi.x - 2), y, rng.randf_range(lo.z + 2, hi.z - 2))
		_prop("utility_box_01" if k % 2 == 0 else "Barrel_01", p, rng.randi_range(0, 3) * PI * 0.5, 2.2)

func _lots(x0: float, x1: float, z0: float, z1: float, nx: int, nz: int, hmin: float, hmax: float, variants: Array, towers: bool) -> void:
	var wx := (x1 - x0) / nx
	var wz := (z1 - z0) / nz
	for a in nx:
		for b in nz:
			# Inner lots only touch the block edge if they are on the perimeter; fill the middle too.
			var lx0 := x0 + a * wx + 0.5; var lx1 := x0 + (a + 1) * wx - 0.5
			var lz0 := z0 + b * wz + 0.5; var lz1 := z0 + (b + 1) * wz - 0.5
			var h := rng.randf_range(hmin, hmax)
			var fh: float = 3.4
			h = maxf(fh * 3.0, round(h / fh) * fh) + 0.05
			var v: int = variants[rng.randi() % variants.size()]
			if towers and rng.randf() < 0.5:
				# podium + tower set back
				_building(Vector3(lx0, KERB, lz0), Vector3(lx1, KERB + fh * 3.0, lz1), "facade%d" % v)
				var s := 4.0
				_building(Vector3(lx0 + s, KERB + fh * 3.0, lz0 + s), Vector3(lx1 - s, KERB + h, lz1 - s), "facade%d" % variants[(variants.find(v) + 1) % variants.size()])
			else:
				_building(Vector3(lx0, KERB, lz0), Vector3(lx1, KERB + h, lz1), "facade%d" % v)
			if not towers and rng.randf() < 0.35:
				# fire escape on the street-facing side
				_prop("modular_fire_escape", Vector3((lx0 + lx1) * 0.5, KERB + 3.4, lz0 - 0.7), PI, 1.0)

func _houses(x0: float, x1: float, z0: float, z1: float) -> void:
	# Yard ground + detached houses with front gardens and trees.
	_quad("yard", Vector3(x0, KERB + 0.01, z1), Vector3(x1, KERB + 0.01, z1), Vector3(x1, KERB + 0.01, z0), Vector3(x0, KERB + 0.01, z0),
		Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var n := 4
	var w := (x1 - x0) / n
	for row in 2:
		for k in n:
			var cx := x0 + w * (k + 0.5)
			var cz := z0 + 12.0 if row == 0 else z1 - 12.0
			var hw := w * 0.32; var hd := 7.0
			var floors := rng.randi_range(2, 3)
			var lo := Vector3(cx - hw, KERB, cz - hd)
			var hi := Vector3(cx + hw, KERB + floors * 3.0 + 0.3, cz + hd)
			_box("house%d" % (rng.randi() % 2), lo, hi, "roof")
			_collider_box(lo, hi)
			# pitched roof
			var ry := hi.y
			var ridge := ry + 3.0
			_quad("roof", Vector3(lo.x - 0.4, ry, hi.z + 0.4), Vector3(hi.x + 0.4, ry, hi.z + 0.4), Vector3(hi.x + 0.4, ridge, cz), Vector3(lo.x - 0.4, ridge, cz),
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			_quad("roof", Vector3(hi.x + 0.4, ry, lo.z - 0.4), Vector3(lo.x - 0.4, ry, lo.z - 0.4), Vector3(lo.x - 0.4, ridge, cz), Vector3(hi.x + 0.4, ridge, cz),
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			for gx in [lo.x, hi.x]:
				var st := _st("house0")
				var n2 := Vector3(signf(gx - cx), 0, 0)
				var tri := [Vector3(gx, ry, lo.z), Vector3(gx, ry, hi.z), Vector3(gx, ridge, cz)]
				if n2.x < 0.0:
					tri.reverse()   # keep clockwise winding seen from outside
				for p in tri:
					st.set_normal(n2)
					st.set_uv(Vector2(p.z, p.y - KERB))
					st.add_vertex(p)
			# garden trees
			var tz := cz + (-hd - 4.5 if row == 0 else hd + 4.5)
			if rng.randf() < 0.7:
				var tp := Vector3(cx + rng.randf_range(-hw, hw), KERB, tz)
				_prop("tree_small_02" if rng.randf() < 0.5 else "island_tree_02", tp, rng.randf() * TAU, rng.randf_range(0.8, 1.2))
				_tree_collider(tp)
			if rng.randf() < 0.5:
				_prop("planter_box_01", Vector3(cx + hw * 0.6, KERB, tz), 0.0)

func _park(x0: float, x1: float, z0: float, z1: float) -> void:
	var y := KERB + 0.02
	_quad("grass", Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var cx := (x0 + x1) * 0.5; var cz := (z0 + z1) * 0.5
	var pw := 1.6
	_quad("path", Vector3(x0, y + 0.06, cz + pw), Vector3(x1, y + 0.06, cz + pw), Vector3(x1, y + 0.06, cz - pw), Vector3(x0, y + 0.06, cz - pw), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	_quad("path", Vector3(cx - pw, y + 0.075, z1), Vector3(cx + pw, y + 0.075, z1), Vector3(cx + pw, y + 0.075, z0), Vector3(cx - pw, y + 0.075, z0), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	# big shade trees, scattered avoiding paths
	for k in 9:
		var p := Vector3(rng.randf_range(x0 + 6, x1 - 6), KERB, rng.randf_range(z0 + 6, z1 - 6))
		if absf(p.x - cx) < 6 or absf(p.z - cz) < 6:
			continue
		var big := rng.randf() < 0.35
		_prop("jacaranda_tree" if big else ["island_tree_01", "island_tree_02"][rng.randi() % 2], p, rng.randf() * TAU, rng.randf_range(0.7, 1.0) if big else rng.randf_range(1.0, 1.4))
		_tree_collider(p)
	for k in 60:
		var p := Vector3(rng.randf_range(x0 + 1, x1 - 1), KERB, rng.randf_range(z0 + 1, z1 - 1))
		if absf(p.x - cx) < 2.5 or absf(p.z - cz) < 2.5:
			continue
		_prop("grass_medium_01" if rng.randf() < 0.8 else "fern_02", p, rng.randf() * TAU, rng.randf_range(0.8, 1.6))
	for k in 6:
		var along := rng.randf_range(x0 + 5, x1 - 5)
		_prop("painted_wooden_bench", Vector3(along, KERB, cz + pw + 1.2), PI)
		_prop("metal_trash_can", Vector3(along + 2.0, KERB, cz - pw - 1.0), 0.0)
	if rng.randf() < 0.6:
		_prop("boulder_01", Vector3(rng.randf_range(x0 + 4, cx - 6), KERB, rng.randf_range(z0 + 4, cz - 6)), rng.randf() * TAU, 0.8)

func _industrial(x0: float, x1: float, z0: float, z1: float) -> void:
	# Two big sheds and a yard with crates, barrels and a fence.
	_quad("path", Vector3(x0, KERB + 0.01, z1), Vector3(x1, KERB + 0.01, z1), Vector3(x1, KERB + 0.01, z0), Vector3(x0, KERB + 0.01, z0), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var mid := (z0 + z1) * 0.5
	for r in [[z0 + 2, mid - 6], [mid + 6, z1 - 2]]:
		var lo := Vector3(x0 + 3, KERB, r[0]); var hi := Vector3(x1 - 3, KERB + rng.randf_range(9, 13), r[1])
		_box("metal" if rng.randf() < 0.6 else "rust", lo, hi, "roof")
		_collider_box(lo, hi)
		for k in 3:
			_prop("rollershutter_door", Vector3(lo.x + 10 + k * 18, KERB, hi.z + 0.02 if r[0] < mid else lo.z - 0.02), 0.0 if r[0] < mid else PI, 2.0)
	for k in 14:
		var p := Vector3(rng.randf_range(x0 + 4, x1 - 4), KERB, mid + rng.randf_range(-4, 4))
		var r2 := rng.randf()
		_prop("Barrel_01" if r2 < 0.4 else ("wooden_crate_01" if r2 < 0.75 else "cardboard_box_01"), p, rng.randf() * TAU)

func _outskirts() -> void:
	# Grass belt and a tree line around the district so the edge never shows bare void.
	var e := HALF + ROAD_W * 0.5
	var far := HALF + 450.0
	for r in [[Vector3(-far, 0.02, -far), Vector3(far, 0.02, -e)], [Vector3(-far, 0.02, e), Vector3(far, 0.02, far)],
			[Vector3(-far, 0.02, -e), Vector3(-e, 0.02, e)], [Vector3(e, 0.02, -e), Vector3(far, 0.02, e)]]:
		var lo: Vector3 = r[0]; var hi: Vector3 = r[1]
		_quad("field", Vector3(lo.x, 0.02, hi.z), Vector3(hi.x, 0.02, hi.z), Vector3(hi.x, 0.02, lo.z), Vector3(lo.x, 0.02, lo.z), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	for k in 240:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(e + 8.0, e + 160.0)
		var p := Vector3(cos(ang), 0, sin(ang)) * dist
		p.x = clampf(p.x, -far + 5, far - 5); p.z = clampf(p.z, -far + 5, far - 5)
		if absf(p.x) < e + 6.0 and absf(p.z) < e + 6.0:
			continue
		_prop(["island_tree_01", "island_tree_02", "tree_small_02", "jacaranda_tree"][rng.randi() % 4], p, rng.randf() * TAU, rng.randf_range(0.9, 1.6) if k % 4 != 3 else rng.randf_range(0.5, 0.8))
	_flush_chunk("Outskirts")
	# Invisible walls at the map edge keep cars and the player inside.
	for r in [[Vector3(-far, 0, -far - 2), Vector3(far, 30, -far)], [Vector3(-far, 0, far), Vector3(far, 30, far + 2)],
			[Vector3(-far - 2, 0, -far), Vector3(-far, 30, far)], [Vector3(far, 0, -far), Vector3(far + 2, 30, far)]]:
		_collider_box(r[0], r[1])

func set_night(f: float) -> void:
	lamp_mat.emission_energy_multiplier = 6.0 * f
	var on := f > 0.25
	for l in lamp_lights:
		l.visible = on
		l.light_energy = 2.2 * f
