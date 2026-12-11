class_name Hud
extends CanvasLayer
## In-game HUD: minimap (live top-down render), health/armor, money, wanted stars, weapon/ammo,
## clock, speedometer, crosshair, interaction prompts, notifications, self-test panel.

var world: Node3D
var player: Player
var minimap_vp: SubViewport
var map_zoomed := false
var mm_panel: PanelContainer
var mm_svc: SubViewportContainer
var map_title: Label
var _mm_saved := {}
var minimap_cam: Camera3D
var lbl_money: Label
var lbl_time: Label
var lbl_weapon: Label
var lbl_speed: Label
var lbl_prompt: Label
var lbl_objective: Label
var places: Places
var lbl_fps: Label
var stars: HBoxContainer
var hp_bar: ProgressBar
var ar_bar: ProgressBar
var crosshair: Control
var notes: VBoxContainer
var selftest: RichTextLabel
var font: Font

func _ready() -> void:
	layer = 5
	font = SystemFont.new()
	(font as SystemFont).font_names = PackedStringArray(["Inter", "Roboto", "DejaVu Sans", "Sans"])
	(font as SystemFont).font_weight = 600
	_build()
	Game.money_changed.connect(func(m): lbl_money.text = "$%s" % _fmt(m))
	Game.wanted_changed.connect(_on_wanted)
	Game.notify.connect(_note)

func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out

func _label(size: int, color := Color.WHITE, outline := 6) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", outline)
	return l

func _bar(color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 9)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b

var hud_root: Control

func _build() -> void:
	var root := Control.new()
	hud_root = root
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# Minimap bottom-left: circular-feel rounded panel with a live orthographic render.
	mm_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.6)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(4)
	sb.border_color = Color(1, 1, 1, 0.15)
	sb.set_border_width_all(2)
	mm_panel.add_theme_stylebox_override("panel", sb)
	mm_panel.position = Vector2(28, -268)
	mm_panel.anchor_top = 1.0
	mm_panel.anchor_bottom = 1.0
	mm_panel.offset_top = -300
	mm_panel.offset_left = 28
	root.add_child(mm_panel)
	var mm_box := VBoxContainer.new()
	mm_panel.add_child(mm_box)
	map_title = _label(26)
	map_title.text = "MAP   (Tab / M to close)"
	map_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_title.visible = false
	mm_box.add_child(map_title)
	var svc := SubViewportContainer.new()
	mm_svc = svc
	svc.custom_minimum_size = Vector2(300, 200)
	svc.stretch = true
	mm_box.add_child(svc)
	minimap_vp = SubViewport.new()
	minimap_vp.size = Vector2i(300, 200)
	minimap_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	minimap_vp.world_3d = null
	svc.add_child(minimap_vp)
	minimap_cam = Camera3D.new()
	minimap_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	minimap_cam.size = 170.0
	minimap_cam.far = 900.0
	minimap_cam.cull_mask = 1
	minimap_vp.add_child(minimap_cam)
	var bars := HBoxContainer.new()
	bars.add_theme_constant_override("separation", 4)
	mm_box.add_child(bars)
	hp_bar = _bar(Color(0.36, 0.72, 0.33))
	hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_bar.value = 100
	ar_bar = _bar(Color(0.32, 0.55, 0.85))
	ar_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ar_bar.value = 50
	bars.add_child(hp_bar)
	bars.add_child(ar_bar)
	# Player arrow on the minimap
	var arrow := Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(0, -9), Vector2(7, 7), Vector2(0, 3), Vector2(-7, 7)])
	arrow.color = Color(1, 1, 1)
	arrow.position = Vector2(150, 100)
	arrow.name = "Arrow"
	svc.add_child(arrow)
	# Top-right: clock, money, wanted, weapon
	var tr := VBoxContainer.new()
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.offset_left = -420
	tr.offset_right = -32
	tr.offset_top = 24
	tr.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(tr)
	lbl_time = _label(26)
	lbl_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(lbl_time)
	lbl_money = _label(40, Color(0.55, 0.85, 0.5), 8)
	lbl_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_money.text = "$%s" % _fmt(Game.money)
	tr.add_child(lbl_money)
	stars = HBoxContainer.new()
	stars.alignment = BoxContainer.ALIGNMENT_END
	stars.add_theme_constant_override("separation", 6)
	tr.add_child(stars)
	for k in Game.MAX_STARS:
		var st := _label(34, Color(1, 1, 1, 0.25), 6)
		st.text = "★"
		stars.add_child(st)
	lbl_weapon = _label(22)
	lbl_weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tr.add_child(lbl_weapon)
	# Bottom-right: speedometer
	lbl_speed = _label(46, Color.WHITE, 8)
	lbl_speed.anchor_left = 1.0; lbl_speed.anchor_right = 1.0; lbl_speed.anchor_top = 1.0; lbl_speed.anchor_bottom = 1.0
	lbl_speed.offset_left = -300; lbl_speed.offset_right = -36; lbl_speed.offset_top = -90; lbl_speed.offset_bottom = -30
	lbl_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(lbl_speed)
	# Centre: crosshair + prompt
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.draw.connect(func():
		var c := Color(1, 1, 1, 0.9)
		for v in [Vector2(0, -12), Vector2(0, 12), Vector2(-12, 0), Vector2(12, 0)]:
			crosshair.draw_line(v * 0.4, v, c, 2.0)
		crosshair.draw_circle(Vector2.ZERO, 1.6, c))
	root.add_child(crosshair)
	lbl_prompt = _label(22)
	lbl_prompt.anchor_left = 0.5; lbl_prompt.anchor_right = 0.5; lbl_prompt.anchor_top = 1.0; lbl_prompt.anchor_bottom = 1.0
	lbl_prompt.offset_left = -300; lbl_prompt.offset_right = 300; lbl_prompt.offset_top = -170
	lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(lbl_prompt)
	lbl_objective = _label(24, Color(1, 0.92, 0.6), 7)
	lbl_objective.anchor_left = 0.5; lbl_objective.anchor_right = 0.5; lbl_objective.anchor_top = 1.0; lbl_objective.anchor_bottom = 1.0
	lbl_objective.offset_left = -520; lbl_objective.offset_right = 520; lbl_objective.offset_top = -110
	lbl_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(lbl_objective)
	notes = VBoxContainer.new()
	notes.position = Vector2(32, 28)
	root.add_child(notes)
	lbl_fps = _label(14, Color(1, 1, 1, 0.7), 4)
	lbl_fps.anchor_left = 0.5; lbl_fps.anchor_right = 0.5
	lbl_fps.offset_top = 8
	root.add_child(lbl_fps)
	selftest = RichTextLabel.new()
	selftest.bbcode_enabled = true
	selftest.fit_content = true
	selftest.position = Vector2(32, 140)
	selftest.size = Vector2(760, 400)
	selftest.visible = false
	selftest.add_theme_font_size_override("normal_font_size", 16)
	var stb := StyleBoxFlat.new()
	stb.bg_color = Color(0, 0, 0, 0.72)
	stb.set_content_margin_all(12)
	stb.set_corner_radius_all(6)
	selftest.add_theme_stylebox_override("normal", stb)
	root.add_child(selftest)

func bind(p_world: Node3D, p_player: Player) -> void:
	world = p_world
	player = p_player
	minimap_vp.world_3d = world.get_world_3d()
	player.health_changed.connect(func(h, a):
		hp_bar.value = h
		ar_bar.value = a)
	player.weapon_changed.connect(func(w, am, cl): _weapon_text(w, am, cl))
	_weapon_text("fists", 0, 0)

func _weapon_text(w: String, am: int, cl: int) -> void:
	lbl_weapon.text = "Fists" if w == "fists" else "Pistol   %d / %d" % [cl, am]

func _on_wanted(n: int) -> void:
	for k in stars.get_child_count():
		var l := stars.get_child(k) as Label
		l.add_theme_color_override("font_color", Color(1, 0.85, 0.2) if k < n else Color(1, 1, 1, 0.25))

func _note(text: String) -> void:
	var l := _label(22)
	l.text = text
	notes.add_child(l)
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)

func _process(_delta: float) -> void:
	if player == null:
		return
	var follow: Node3D = player if player.in_vehicle == null else player.in_vehicle
	var p := follow.global_position
	if Input.is_action_just_pressed("map"):
		_set_map_open(not map_zoomed)
	var arrow := minimap_vp.get_parent().get_node("Arrow") as Polygon2D
	var fy := follow.rotation.y + (PI if player.in_vehicle else 0.0)
	if map_zoomed:
		# Whole city, north up, the arrow placed where the player is.
		minimap_cam.size = 820.0
		minimap_cam.global_transform = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0, 0)), Vector3(0, 300, 0))
		var k := mm_svc.custom_minimum_size.y / minimap_cam.size
		arrow.position = mm_svc.custom_minimum_size * 0.5 + Vector2(p.x, p.z) * k
		arrow.rotation = -fy
	else:
		minimap_cam.size = 170.0
		minimap_cam.global_transform = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, player.cam_rig.yaw, 0)), p + Vector3(0, 300, 0))
		arrow.rotation = -(fy - player.cam_rig.yaw)
	lbl_time.text = world.day_night.time_string()
	if player.in_vehicle:
		var mps := absf(player.in_vehicle.forward_speed())
		lbl_speed.text = ("%d mph" % int(mps * 2.237)) if Settings.get_v("speed_units") == "mph" else ("%d km/h" % int(mps * 3.6))
	else:
		lbl_speed.text = ""
	crosshair.visible = player.aiming and player.in_vehicle == null
	crosshair.queue_redraw()
	lbl_prompt.text = places.prompt if places else ""
	hud_root.visible = Settings.get_v("show_hud") or map_zoomed
	mm_panel.visible = Settings.get_v("show_minimap") or map_zoomed
	if player.in_vehicle == null and Settings.get_v("show_hints") and lbl_prompt.text == "":
		for c in get_tree().get_nodes_in_group("cars"):
			if (c as Car).driver_door_position().distance_to(player.global_position) < 3.5:
				lbl_prompt.text = "Press %s to enter vehicle" % Game.binding_text("interact").split(" / ")[0]
				break
	if Settings.get_v("show_fps"):
		lbl_fps.text = "%d FPS" % Engine.get_frames_per_second()
	else:
		lbl_fps.text = ""

## Full-screen map: the minimap panel grows to the middle of the screen.
func _set_map_open(open: bool) -> void:
	map_zoomed = open
	map_title.visible = open
	var vs := get_viewport().get_visible_rect().size
	if _mm_saved.is_empty():
		for k in ["anchor_left", "anchor_right", "anchor_top", "anchor_bottom", "offset_left", "offset_right", "offset_top", "offset_bottom"]:
			_mm_saved[k] = mm_panel.get(k)
	if open:
		var h := vs.y * 0.82
		var w := minf(vs.x * 0.85, h * 1.5)
		mm_svc.custom_minimum_size = Vector2(w, h)
		minimap_vp.size = Vector2i(int(w), int(h))
		mm_panel.anchor_left = 0.5; mm_panel.anchor_right = 0.5
		mm_panel.anchor_top = 0.5; mm_panel.anchor_bottom = 0.5
		mm_panel.offset_left = -w * 0.5 - 4; mm_panel.offset_right = w * 0.5 + 4
		mm_panel.offset_top = -h * 0.5 - 40; mm_panel.offset_bottom = h * 0.5 + 20
	else:
		mm_svc.custom_minimum_size = Vector2(300, 200)
		minimap_vp.size = Vector2i(300, 200)
		for k in _mm_saved:
			mm_panel.set(k, _mm_saved[k])
	var arrow := mm_svc.get_node("Arrow") as Polygon2D
	arrow.position = mm_svc.custom_minimum_size * 0.5
	arrow.scale = Vector2.ONE * (1.6 if open else 1.0)

func set_objective(text: String) -> void:
	if lbl_objective:
		lbl_objective.text = text
		lbl_objective.visible = text != ""

func show_selftest(lines: Array) -> void:
	var s := "[b]SELF-TEST[/b]\n"
	for r in lines:
		var tag := "[color=#888]N/A [/color]" if r[1] == null else ("[color=#5fd35f]PASS[/color]" if r[1] else "[color=#ff5c5c]FAIL[/color]")
		s += "%s  %s: %s\n" % [tag, r[0], r[2]]
	selftest.text = s
	selftest.visible = true
	get_tree().create_timer(10.0).timeout.connect(func(): selftest.visible = false)
