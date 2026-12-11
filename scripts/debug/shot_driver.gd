class_name ShotDriver
extends Node
## Test harness (only active with user args). Drives input from a timeline and saves screenshots.
## godot --path . -- --shot <out_prefix> [--preset N] [--plan name]

var out := "/tmp/shot"
var plan := "menu"
var frames := 0
var t := 0.0
var steps: Array = []
var step_i := 0
var max_sec := 3000.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--shot": out = a[i + 1]
		if a[i] == "--plan": plan = a[i + 1]
		if a[i] == "--maxsec": max_sec = float(a[i + 1])
		if a[i] == "--preset": Settings.apply_preset(int(a[i + 1]))
	steps = PLANS.get(plan, PLANS.menu)

# Each step: [frames_to_wait, action, arg]
const PLANS := {
	"menu": [[30, "shot", "menu"], [0, "quit", ""]],
	"foot": [[1, "play", ""], [40, "shot", "foot_start"], [0, "hold", "move_forward"], [60, "shot", "foot_walk"],
		[0, "hold", "sprint"], [60, "shot", "foot_run"], [0, "release", "sprint"], [0, "release", "move_forward"],
		[0, "key", "camera_toggle"], [20, "shot", "foot_fp"], [0, "key", "camera_toggle"],
		[0, "weapon", ""], [0, "hold", "aim"], [25, "shot", "foot_aim"], [0, "release", "aim"], [0, "selftest", ""], [5, "shot", "selftest"], [0, "quit", ""]],
	"drive": [[1, "play", ""], [20, "enter_car", ""], [20, "shot", "car_start"], [0, "hold", "move_forward"], [90, "shot", "car_drive"],
		[0, "hold", "move_left"], [30, "shot", "car_turn"], [0, "release", "move_left"], [0, "key", "camera_toggle"], [20, "shot", "car_fp"],
		[0, "key", "camera_toggle"], [0, "release", "move_forward"], [0, "hold", "move_back"], [40, "shot", "car_brake"], [0, "quit", ""]],
	"night": [[1, "play", ""], [0, "time", "21.5"], [40, "shot", "night_foot"], [0, "enter_car", ""], [0, "headlights", ""], [40, "shot", "night_car"], [0, "quit", ""]],
	"aerial": [[1, "play", ""], [0, "aerial", ""], [30, "shot", "aerial"], [0, "quit", ""]],
	"char": [[1, "play", ""], [20, "cam", "front"], [3, "shot", "c0_fists_front"], [0, "weapon", ""], [10, "cam", "front"], [3, "shot", "c1_idle_front"], [0, "cam", "side"], [3, "shot", "c2_idle_side"],
		[0, "weapon", ""], [0, "hold", "aim"], [15, "cam", "front"], [3, "shot", "c3_aim_front"], [0, "cam", "side"], [3, "shot", "c4_aim_side"],
		[0, "cam", "hand"], [3, "shot", "c5_aim_hand"], [0, "release", "aim"], [0, "cam", "off"],
		[0, "hold", "move_forward"], [20, "cam", "side"], [3, "shot", "c6_jog_side"], [0, "quit", ""]],
	"car": [[1, "play", ""], [10, "enter_car", ""], [20, "shot", "k1_3p"], [0, "key", "camera_toggle"], [15, "shot", "k2_fp"],
		[0, "cam", "front"], [3, "shot", "k3_front"], [0, "cam", "side"], [3, "shot", "k4_side"], [0, "cam", "hand"], [3, "shot", "k5_quarter"], [0, "quit", ""]],
	"overview": [[1, "play", ""], [10, "cam", "aerial"], [5, "shot", "o1_aerial"], [0, "teleport", "mission"], [10, "cam", "aerial"], [5, "shot", "o2_aerial_park"],
		[0, "time", "21.0"], [10, "cam", "street"], [10, "shot", "o3_night_street"], [0, "cam", "aerial"], [5, "shot", "o4_night_aerial"],
		[0, "time", "18.6"], [0, "cam", "street"], [10, "shot", "o5_dusk"], [0, "quit", ""]],
	"probe": [[1, "play", ""], [10, "cam", "aerial"], [5, "shot", "p1"], [0, "meshinfo", ""], [0, "simplify_ground", "noarm"], [5, "shot", "p2"],
		[0, "simplify_ground", "nonormal"], [5, "shot", "p3"], [0, "simplify_ground", "red"], [5, "shot", "p4"], [0, "simplify_ground", "unshaded"], [5, "shot", "p5"], [0, "quit", ""]],
	"showcase": [[1, "play", ""], [40, "shot", "s1_street"], [0, "cam", "street"], [10, "shot", "s2_street_cam"], [0, "cam", "aerial"], [10, "shot", "s3_aerial"],
		[0, "cam", "off"], [0, "enter_car", ""], [0, "hold", "move_forward"], [60, "shot", "s4_drive"], [0, "release", "move_forward"],
		[0, "time", "19.2"], [30, "shot", "s5_dusk"], [0, "time", "22.0"], [30, "shot", "s6_night"], [0, "quit", ""]],
	"soak": [[1, "play", ""], [60, "weapon", ""], [0, "wanted", "3"], [0, "hold", "move_forward"], [1500, "release", "move_forward"],
		[0, "enter_car", ""], [0, "hold", "move_forward"], [1500, "selftest", ""], [0, "quit", ""]],
	"enter": [[1, "play", ""], [20, "to_car_door", ""], [5, "tap", "interact"], [10, "check", "entered_by_key"], [20, "tap", "interact"], [10, "check", "exited_by_key"],
		[0, "teleport_parked", ""], [20, "tap", "interact"], [10, "check", "entered_by_key"], [20, "tap", "interact"], [10, "check", "exited_by_key"], [0, "quit", ""]],
	"bigmap": [[1, "play", ""], [20, "tap", "map"], [40, "shot", "m1_open"], [0, "tap", "map"], [30, "shot", "m2_closed"], [0, "quit", ""]],
	"aimprobe": [[1, "play", ""], [10, "weapon", ""], [0, "hold", "aim"], [10, "probe_aim", ""], [10, "probe_aim", ""], [20, "probe_aim", ""], [0, "quit", ""]],
	"creator": [[5, "open_creator", ""], [20, "shot", "n1_creator"], [0, "creator_body", "3"], [0, "creator_color", "top:8a1f1f"],
		[0, "creator_color", "bottom:1f3f8a"], [0, "creator_color", "hair:b08a4f"], [20, "shot", "n2_custom"], [0, "creator_done", "story"],
		[40, "shot", "n3_story_start"], [0, "check", "story_active"], [0, "quit", ""]],
	"settings": [[5, "open_settings", ""], [0, "settings_tab", "2"], [10, "shot", "t1_gameplay"], [0, "settings_tab", "3"], [10, "shot", "t2_controls"], [0, "quit", ""]],
	"sig": [[1, "play", ""], [30, "cam", "junction"], [10, "shot", "g1_junction"], [0, "time", "21.5"], [20, "shot", "g2_junction_night"], [0, "selftest", ""], [5, "quit", ""]],
	"census": [[1, "play", ""], [30, "census", ""], [0, "quit", ""]],
	"map": [[1, "play", ""], [20, "cam", "map"], [10, "shot", "city_map"], [0, "time", "13.0"], [0, "quit", ""]],
	"fplus": [[1, "play", ""], [30, "cam", "junction"], [10, "shot", "f0_junction"], [0, "cam", "off"], [10, "shot", "f1"], [0, "cam", "aerial"], [10, "shot", "f2"], [0, "quit", ""]],
	# Gameplay logic, meant for --headless: missions, shops, property, save.
	"logic": [[1, "play", ""], [20, "check", "missions_idle"], [0, "goto_mission", ""], [10, "check", "mission_active"],
		[0, "enter_car", ""], [10, "check", "mission_step1"], [0, "car_to_objective", ""], [15, "check", "mission_passed"],
		[0, "goto_place", "gun"], [10, "tap", "interact"], [10, "check", "bought_ammo"],
		[0, "money", "50000"], [0, "goto_place", "home"], [10, "tap", "interact"], [10, "check", "owns_home"],
		[0, "check", "save_file"], [0, "wanted", "2"], [0, "goto_place", "spray"], [10, "tap", "interact"], [10, "check", "spray_cleared"], [0, "check", "still_in_car"],
		[0, "exit_car", ""], [30, "wanted", "1"], [0, "spawn_cop", ""], [3000, "check", "busted"],
		[0, "quit", ""]],
	# Everything in one run: the software renderer spends minutes compiling pipelines per launch.
	"all": [[1, "play", ""], [30, "shot", "a01_start"], [0, "hold", "move_forward"], [40, "shot", "a02_walk"],
		[0, "hold", "sprint"], [40, "shot", "a03_run"], [0, "release", "sprint"], [0, "release", "move_forward"],
		[0, "key", "camera_toggle"], [15, "shot", "a04_fp"], [0, "key", "camera_toggle"],
		[0, "weapon", ""], [0, "hold", "aim"], [20, "shot", "a05_aim"], [0, "release", "aim"],
		[0, "teleport", "mission"], [20, "shot", "a06_mission_marker"],
		[0, "enter_car", ""], [20, "shot", "a07_car_start"], [0, "hold", "move_forward"], [70, "shot", "a08_car_drive"],
		[0, "key", "camera_toggle"], [15, "shot", "a09_car_fp"], [0, "key", "camera_toggle"], [0, "release", "move_forward"],
		[0, "aerial", ""], [20, "shot", "a10_aerial"],
		[0, "time", "21.5"], [30, "shot", "a11_night"], [0, "selftest", ""], [5, "shot", "a12_selftest"], [0, "quit", ""]],
}

var _releases: Array = []   # [frame, action]

func _tap(action: String) -> void:
	## Press now (flushed at the start of the next frame, so every node sees just_pressed), release 3 frames later.
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	_releases.append([Engine.get_process_frames() + 3, action])

func _process(delta: float) -> void:
	for r in _releases.duplicate():
		if Engine.get_process_frames() >= r[0]:
			var ev := InputEventAction.new()
			ev.action = r[1]
			ev.pressed = false
			Input.parse_input_event(ev)
			_releases.erase(r)
	frames += 1
	t += delta
	if Engine.get_process_frames() % 10 == 0:
		printerr("frame ", Engine.get_process_frames(), " t=", snappedf(t, 0.1), " dt=", snappedf(delta, 0.01), " wall=", Time.get_ticks_msec() / 1000, " proc_ms=", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1), " phys_ms=", snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1))
	if Time.get_ticks_msec() * 0.001 > max_sec:
		# Quit cleanly so the shader/pipeline cache is written; the next run starts warm.
		printerr("SHOT watchdog quit at step ", step_i)
		if DisplayServer.get_name() != "headless":
			get_viewport().get_texture().get_image().save_png(out + "_watchdog.png")
		get_tree().quit()
		return
	if step_i >= steps.size():
		return
	var s: Array = steps[step_i]
	if frames < s[0]:
		return
	frames = 0
	step_i += 1
	var main := get_parent()
	match s[1]:
		"play":
			main.menus.main_panel.visible = false
			main._play()
		"shot":
			var p := "%s_%s.png" % [out, s[2]]
			if DisplayServer.get_name() != "headless":
				get_viewport().get_texture().get_image().save_png(p)
			printerr("SHOT ", p, " fps=", Engine.get_frames_per_second(), " t=", snappedf(t, 0.1))
		"hold":
			Input.action_press(s[2])
		"release":
			Input.action_release(s[2])
		"key":
			_tap(s[2])
		"weapon":
			var pl: Player = main.world.player
			pl.weapon_idx = 1
			pl._emit_weapon()
		"selftest":
			main.world.hud.show_selftest(SelfTest.run(main.world))
		"enter_car":
			var pl: Player = main.world.player
			var best: Car = null
			for c in get_tree().get_nodes_in_group("cars"):
				if best == null or (c as Car).global_position.distance_to(pl.global_position) < best.global_position.distance_to(pl.global_position):
					best = c
			pl.enter_vehicle(best)
		"to_car_door":
			var pl: Player = main.world.player
			var best: Car = null
			for c in get_tree().get_nodes_in_group("cars"):
				if best == null or (c as Car).global_position.distance_to(pl.global_position) < best.global_position.distance_to(pl.global_position):
					best = c
			pl.global_position = best.driver_door_position() + Vector3(0.6, 0.3, 0)
		"teleport_parked":
			# A parked car: these are created before the player, so they process first in a frame.
			var pl: Player = main.world.player
			var car: Car = null
			for c in get_tree().get_nodes_in_group("cars"):
				if (c as Car).get_index() < pl.get_index() and (c as Car).driver_ai == null:
					car = c; break
			pl.global_position = car.driver_door_position() + Vector3(0, 0.3, 0)
		"probe_aim":
			var pl: Player = main.world.player
			var sk: Skeleton3D = pl.visual.aim_mod.get_skeleton()
			var g := sk.global_transform
			var sh := g * sk.get_bone_global_pose(sk.find_bone("RightArm")).origin
			var el := g * sk.get_bone_global_pose(sk.find_bone("RightForeArm")).origin
			var hd := g * sk.get_bone_global_pose(sk.find_bone("RightHand")).origin
			var lsh := g * sk.get_bone_global_pose(sk.find_bone("LeftArm")).origin
			var fwd := -pl.global_transform.basis.z
			for k in pl.visual.find_children("*", "Skeleton3D", true, false):
				printerr("SKEL ", k.get_path(), " mods=", k.get_children().filter(func(x): return x is SkeletonModifier3D).map(func(x): return x.get_class() + ":" + x.name))
			for k in pl.visual.find_children("*", "MeshInstance3D", true, false):
				printerr("MESH ", k.name, " skel=", k.skeleton)
			for k in pl.visual.find_children("*", "AnimationPlayer", true, false) + pl.visual.find_children("*", "AnimationTree", true, false):
				printerr("ANIM ", k.get_path(), " cb=", k.callback_mode_process)
			for bn in ["RightArm", "RightForeArm", "LeftArm"]:
				var i := sk.find_bone(bn)
				var child := sk.find_bone({"RightArm": "RightForeArm", "RightForeArm": "RightHand", "LeftArm": "LeftForeArm"}[bn])
				var gp := sk.get_bone_global_pose(i)
				var axis := (sk.get_bone_global_pose(child).origin - gp.origin).normalized()
				printerr("AXIS ", bn, " y.dot=", gp.basis.y.normalized().dot(axis), " x.dot=", gp.basis.x.normalized().dot(axis), " z.dot=", gp.basis.z.normalized().dot(axis))
			printerr("AIM w=", pl.visual.aim_mod.weight, " aim_dir=", pl.visual.aim_mod.aim_dir, " body_fwd=", fwd,
				" sh->hand=", (hd - sh).normalized(), " len=", (hd - sh).length(), " sh->el=", (el - sh).normalized(), " R_shoulder_minus_L=", (sh - lsh))
		"open_settings":
			main.menus.main_panel.visible = false
			main.menus._open_settings(false)
		"settings_tab":
			var tc: TabContainer = main.menus.settings_panel.find_children("*", "TabContainer", true, false)[0]
			tc.current_tab = int(s[2])
		"open_creator":
			main.menus.main_panel.visible = false
			Game.new_game()
			main.menus._open_creator()
		"creator_body":
			main.menus.creator._set_body(int(s[2]))
		"creator_color":
			var kv: PackedStringArray = String(s[2]).split(":")
			main.menus.creator._set_color(kv[0], kv[1])
		"creator_done":
			main.menus.creator.done.emit(s[2] == "story")
		"headlights":
			main.world.player.in_vehicle.set_headlights(true)
		"time":
			main.world.day_night.hour = float(s[2])
			Settings.values.time_scale = 0.0
		"teleport":
			var w = main.world
			var pl: Player = w.player
			var tp: Vector3 = w.missions.current_start() + Vector3(4, 0.2, 4)
			pl.global_position = tp
			pl.reset_physics_interpolation()
			w.cam_rig.yaw = atan2(tp.x - w.missions.current_start().x, tp.z - w.missions.current_start().z)
		"exit_car":
			if main.world.player.in_vehicle:
				main.world.player.exit_vehicle()
		"spawn_cop":
			var pl: Player = main.world.player
			var cop := Pedestrian.new()
			main.world.npcs.add_child(cop)
			cop.global_position = pl.global_position + Vector3(1.5, 0.2, 0)
			cop.setup([cop.global_position], 0, true)
			cop.reset_physics_interpolation()
			Game.busted.connect(func():
				printerr("LOGIC PASS busted")
				get_tree().quit())
		"cam":
			# Inspection camera around the player (front / side / back / hand); "off" returns to the rig.
			var pl: Player = main.world.player
			if s[2] == "off":
				main.world.cam_rig.cam.current = true
				return
			var c: Camera3D = get_node_or_null("InspectCam")
			if c == null:
				c = Camera3D.new(); c.name = "InspectCam"; c.fov = 40.0; add_child(c)
			if s[2] == "map":
				c.projection = Camera3D.PROJECTION_ORTHOGONAL
				c.size = 840.0
				c.near = 1.0; c.far = 2000.0
				c.global_position = Vector3(0, 900, 0)
				c.rotation = Vector3(-PI * 0.5, 0, 0)
				c.current = true
				return
			if s[2] == "junction":
				# Nearest signalled junction to the player, viewed from a corner at eye height.
				var best := Vector3.ZERO; var bd := INF
				for sg in main.world.city.signals:
					var d: float = (sg.pos as Vector3).distance_to(pl.global_position)
					if d < bd: bd = d; best = sg.pos
				c.global_position = best + Vector3(16, 3.0, 16)
				c.look_at(best + Vector3(0, 3.5, 0), Vector3.UP)
				c.current = true
				return
			var body: Node3D = pl.in_vehicle if pl.in_vehicle else pl
			var fwd := -body.global_transform.basis.z * (-1.0 if pl.in_vehicle else 1.0)
			var right := body.global_transform.basis.x
			var chest := body.global_position + Vector3(0, 1.3 if pl.in_vehicle == null else 0.9, 0)
			if pl.in_vehicle:
				fwd *= 2.2; right *= 2.2
			var off: Vector3 = {"front": fwd * 2.6, "side": right * 2.6, "back": -fwd * 2.6, "hand": fwd * 0.9 + right * 0.9,
				"aerial": Vector3(0, 70, 0) - fwd * 25.0 * (1.0 if pl.in_vehicle == null else 0.45), "street": -fwd * 9.0 + Vector3(0, 1.5, 0) + right * 3.0}[s[2]]
			c.global_position = chest + off + Vector3(0, 0.15, 0)
			c.look_at(chest, Vector3.UP)
			c.current = true
		"census":
			var counts := {}
			var stack: Array[Node] = [main.world]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				stack.append_array(n.get_children())
				if n is GeometryInstance3D and (n as Node3D).is_visible_in_tree():
					var key := n.get_class() + ":" + String(n.get_parent().name).left(12).rstrip("0123456789_")
					counts[key] = counts.get(key, 0) + 1
			var keys := counts.keys()
			keys.sort_custom(func(a, b): return counts[a] > counts[b])
			for k in keys.slice(0, 25):
				printerr("CENSUS ", k, " ", counts[k])
		"meshinfo":
			var blk: Node = main.world.city.find_child("Block_2_2", true, false)
			for ch in blk.get_children():
				if ch is MeshInstance3D:
					var mi := ch as MeshInstance3D
					printerr("MI ", mi.material_override.resource_name if mi.material_override else "-", " vis=", mi.is_visible_in_tree(), " layers=", mi.layers,
						" vr=", mi.visibility_range_begin, "-", mi.visibility_range_end, " pos=", mi.global_position, " aabb=", mi.get_aabb(), " same_grass=", mi.material_override == main.world.city.mats.grass)
		"simplify_ground":
			var g: StandardMaterial3D = main.world.city.mats.grass
			printerr("GRASS tex=", g.albedo_texture, " col=", g.albedo_color, " metal=", g.metallic, " rough=", g.roughness, " ao=", g.ao_enabled)
			for k in ["grass", "walk"]:
				var m: StandardMaterial3D = main.world.city.mats[k]
				if s[2] == "noarm":
					m.ao_enabled = false; m.metallic = 0.0; m.metallic_texture = null; m.roughness_texture = null; m.roughness = 0.9
				elif s[2] == "nonormal":
					m.normal_enabled = false
				elif s[2] == "notri":
					m.uv1_triplanar = false
				elif s[2] == "red":
					m.albedo_texture = null; m.albedo_color = Color(1, 0, 0)
				elif s[2] == "unshaded":
					m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"tap":
			_tap(s[2])
		"check":
			_check(s[2])
		"money":
			Game.money = int(s[2])
		"wanted":
			Game.set_wanted(int(s[2]))
		"goto_mission":
			var pl: Player = main.world.player
			pl.global_position = main.world.missions.current_start() + Vector3(0, 0.3, 0)
			pl.reset_physics_interpolation()
		"car_to_objective":
			var car: Car = main.world.player.in_vehicle
			var mm: MissionManager = main.world.missions
			var st: Dictionary = mm.missions[mm.index].steps[mm.step_i]
			car.global_position = st.pos + Vector3(0, 0.8, 0)
			car.linear_velocity = Vector3.ZERO
			car.reset_physics_interpolation()
		"goto_place":
			var pl: Player = main.world.player
			for pc in main.world.places.places:
				if pc.kind == s[2]:
					if s[2] == "spray":
						if pl.in_vehicle == null:
							_nearest_car_enter()
						pl.in_vehicle.global_position = pc.pos + Vector3(0, 0.8, 0)
						pl.in_vehicle.reset_physics_interpolation()
					else:
						if pl.in_vehicle:
							pl.exit_vehicle()
						pl.global_position = pc.pos + Vector3(0, 0.3, 0)
						pl.reset_physics_interpolation()
					break
		"aerial":
			var rig: CameraRig = main.world.cam_rig
			rig.pitch = -0.6
			rig.arm.spring_length = 60.0
		"quit":
			get_tree().quit()

func _nearest_car_enter() -> void:
	var main := get_parent()
	var pl: Player = main.world.player
	var best: Car = null
	for c in get_tree().get_nodes_in_group("cars"):
		if best == null or (c as Car).global_position.distance_to(pl.global_position) < best.global_position.distance_to(pl.global_position):
			best = c
	pl.enter_vehicle(best)

var _ammo0 := 0

func _check(what: String) -> void:
	var main := get_parent()
	var w = main.world
	var pl: Player = w.player
	var mm: MissionManager = w.missions
	var ok := false
	var info := ""
	match what:
		"exited_by_key":
			ok = pl.in_vehicle == null and pl.visible; info = "in_vehicle %s" % [pl.in_vehicle]
		"story_active":
			ok = mm.active and Game.appearance.model == "ped_04" and not Game.free_roam; info = "active %s model %s" % [mm.active, Game.appearance.model]
		"still_in_car":
			ok = pl.in_vehicle != null; info = "in_vehicle %s" % [pl.in_vehicle]
		"entered_by_key":
			ok = pl.in_vehicle != null; info = "in_vehicle %s" % [pl.in_vehicle]
		"missions_idle":
			ok = not mm.active and mm.index == 0; info = "index %d active %s" % [mm.index, mm.active]
			_ammo0 = int(pl.ammo.pistol)
		"mission_active":
			ok = mm.active and mm.step_i == 0; info = "active %s step %d" % [mm.active, mm.step_i]
		"mission_step1":
			ok = mm.active and mm.step_i == 1; info = "step %d in_car %s" % [mm.step_i, pl.in_vehicle != null]
		"mission_passed":
			ok = not mm.active and mm.index == 1 and Game.money >= 4000; info = "index %d money %d" % [mm.index, Game.money]
		"bought_ammo":
			ok = int(pl.ammo.pistol) == _ammo0 + 60 and pl.armor == 100.0; info = "ammo %d armor %d money %d" % [pl.ammo.pistol, pl.armor, Game.money]
		"owns_home":
			ok = Game.owned.size() == 1 and Game.income_per_day > 0; info = "owned %s income %d" % [Game.owned, Game.income_per_day]
		"save_file":
			ok = Game.has_save(); info = ProjectSettings.globalize_path(Game.SAVE_PATH)
		"busted":
			ok = w._busting; info = "bust_t %.1f wanted %d" % [w._bust_t, Game.wanted]
		"spray_cleared":
			ok = Game.wanted == 0; info = "wanted %d in_car %s" % [Game.wanted, pl.in_vehicle != null]
	printerr("LOGIC %s %s  %s" % ["PASS" if ok else "FAIL", what, info])
