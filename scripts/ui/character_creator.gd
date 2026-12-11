class_name CharacterCreator
extends Control
## New Game screen: pick a body, recolour the outfit and hair, then choose Story or Free Roam.
## The preview is a small separate 3D world (own_world_3d) with a turntable; drag to rotate.

signal back
signal done(story: bool)

const BODIES := [
	["player", "Man, young, dark skin"],
	["ped_08", "Man, young, dark skin (2)"],
	["ped_02", "Man, young, light skin, hoodie"],
	["ped_04", "Man, young, light skin"],
	["ped_10", "Man, young, afro"],
	["ped_06", "Man, middle-aged, light skin"],
	["ped_12", "Man, middle-aged, suit"],
	["ped_03", "Woman, young, light skin, tracksuit"],
	["ped_05", "Woman, young, light skin"],
	["ped_07", "Woman, young, dark skin, suit"],
	["ped_11", "Woman, young, dark skin"],
	["ped_01", "Woman, middle-aged, dark skin"],
	["ped_09", "Woman, middle-aged, dark skin (2)"],
]
const CLOTH_COLORS := ["", "f2f2f2", "1c1c1e", "8a1f1f", "1f3f8a", "2f6b35", "c9a227", "6b4a2f", "7a7f86", "d96c1f", "5a2d82"]
const HAIR_COLORS := ["", "151515", "3b2416", "6e4a2a", "b08a4f", "e0cf9a", "8c2f1c", "9aa0a6"]

var font: Font
var accent := Color(0.95, 0.72, 0.2)
var body_i := 0
var _vp: SubViewport
var _pivot: Node3D
var _visual: HumanVisual
var _body_label: Label
var _dragging := false
var _spin := 0.0
var _swatch_rows := {}

func _ready() -> void:
	# In the tree, anchors alone keep the old (zero) rect; offsets must be reset too.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.035, 0.05, 0.96)
	add_child(bg)
	# Left: preview
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.anchor_right = 0.5
	svc.anchor_bottom = 1.0
	svc.offset_left = 40; svc.offset_top = 40; svc.offset_bottom = -40
	svc.gui_input.connect(_on_preview_input)
	add_child(svc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = false
	_vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.1, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-35), deg_to_rad(30), 0)
	key.light_energy = 1.6
	key.shadow_enabled = true
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(deg_to_rad(-20), deg_to_rad(200), 0)
	rim.light_energy = 0.8
	rim.light_color = Color(0.7, 0.8, 1.0)
	_vp.add_child(rim)
	var floor_mi := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.1; disc.bottom_radius = 1.1; disc.height = 0.04
	floor_mi.mesh = disc
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.16, 0.17, 0.2)
	floor_mi.material_override = fm
	floor_mi.position.y = -0.02
	_vp.add_child(floor_mi)
	var cam := Camera3D.new()
	cam.fov = 30.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.15, 5.2), Vector3(0, 0.92, 0))
	_pivot = Node3D.new()
	_pivot.rotation.y = PI   # HumanVisual faces -Z; turn it toward the camera
	_vp.add_child(_pivot)
	# Right: options
	var panel := VBoxContainer.new()
	panel.anchor_left = 0.52
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_top = 70; panel.offset_right = -60; panel.offset_bottom = -40
	panel.add_theme_constant_override("separation", 14)
	add_child(panel)
	panel.add_child(_l("CREATE YOUR CHARACTER", 46))
	panel.add_child(_l("Drag the preview to turn around.", 18, Color(1, 1, 1, 0.6)))
	var body_row := HBoxContainer.new()
	body_row.add_theme_constant_override("separation", 12)
	panel.add_child(_l("Body", 24, accent))
	panel.add_child(body_row)
	body_row.add_child(_small_btn("<", func(): _set_body(body_i - 1)))
	_body_label = _l("", 24)
	_body_label.custom_minimum_size = Vector2(440, 0)
	_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body_row.add_child(_body_label)
	body_row.add_child(_small_btn(">", func(): _set_body(body_i + 1)))
	_swatches(panel, "top", "Top", CLOTH_COLORS)
	_swatches(panel, "bottom", "Trousers", CLOTH_COLORS)
	_swatches(panel, "shoes", "Shoes", CLOTH_COLORS)
	_swatches(panel, "hair", "Hair", HAIR_COLORS)
	var rnd := _small_btn("Randomise", _randomise)
	rnd.custom_minimum_size = Vector2(220, 46)
	panel.add_child(rnd)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(sp)
	panel.add_child(_l("How do you want to play?", 24, accent))
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 16)
	panel.add_child(modes)
	modes.add_child(_mode_btn("Story", "Start mission 1 now.\nMore missions follow.", func(): done.emit(true)))
	modes.add_child(_mode_btn("Free Roam", "No missions. Explore, drive,\nbuy homes. Turn story on in Pause.", func(): done.emit(false)))
	var bk := _small_btn("Back", func(): back.emit())
	bk.custom_minimum_size = Vector2(160, 46)
	panel.add_child(bk)

func _l(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _small_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	if font:
		b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 22)
	b.custom_minimum_size = Vector2(56, 46)
	b.pressed.connect(cb)
	return b

func _mode_btn(title: String, sub: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = title + "\n" + sub
	if font:
		b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 20)
	b.custom_minimum_size = Vector2(330, 120)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(1, 1, 1, 0.07)
	n.set_corner_radius_all(8)
	n.set_content_margin_all(14)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(accent, 0.95)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("focus", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_hover_color", Color(0.08, 0.08, 0.08))
	b.add_theme_color_override("font_focus_color", Color(0.08, 0.08, 0.08))
	b.pressed.connect(cb)
	return b

func _swatches(parent: Control, slot: String, title: String, colors: Array) -> void:
	parent.add_child(_l(title, 22, accent))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var buttons := []
	for hex in colors:
		var b := Button.new()
		b.custom_minimum_size = Vector2(44, 44)
		b.tooltip_text = "Original" if hex == "" else "#" + hex
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.25, 0.25, 0.28) if hex == "" else Color.html(hex)
		sb.set_corner_radius_all(6)
		sb.set_border_width_all(3)
		sb.border_color = Color(1, 1, 1, 0.0)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("focus", sb)
		if hex == "":
			b.text = "—"
			b.add_theme_font_size_override("font_size", 16)
		var h: String = hex
		b.pressed.connect(func(): _set_color(slot, h))
		row.add_child(b)
		buttons.append([b, hex])
	_swatch_rows[slot] = buttons

func refresh() -> void:
	var idx := 0
	for i in BODIES.size():
		if BODIES[i][0] == Game.appearance.get("model", "player"):
			idx = i
	_set_body(idx)

func _set_body(i: int) -> void:
	body_i = wrapi(i, 0, BODIES.size())
	Game.appearance.model = BODIES[body_i][0]
	_body_label.text = "%s   (%d/%d)" % [BODIES[body_i][1], body_i + 1, BODIES.size()]
	if _visual:
		_visual.queue_free()
	_visual = HumanVisual.new()
	_pivot.add_child(_visual)
	_visual.load_model("res://assets/characters/%s.glb" % BODIES[body_i][0])
	_visual.apply_appearance(Game.appearance)
	_mark_swatches()

func _set_color(slot: String, hex: String) -> void:
	Game.appearance[slot] = hex
	if _visual:
		_visual.apply_appearance(Game.appearance)
	_mark_swatches()

func _mark_swatches() -> void:
	for slot in _swatch_rows.keys():
		for pair in _swatch_rows[slot]:
			var sb := (pair[0] as Button).get_theme_stylebox("normal") as StyleBoxFlat
			sb.border_color = Color.WHITE if pair[1] == Game.appearance.get(slot, "") else Color(1, 1, 1, 0.0)

func _randomise() -> void:
	for slot in ["top", "bottom", "shoes"]:
		Game.appearance[slot] = CLOTH_COLORS[randi() % CLOTH_COLORS.size()]
	Game.appearance.hair = HAIR_COLORS[randi() % HAIR_COLORS.size()]
	_set_body(randi() % BODIES.size())

func _on_preview_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_dragging = e.pressed
	elif e is InputEventMouseMotion and _dragging:
		_pivot.rotation.y += (e as InputEventMouseMotion).relative.x * 0.01
		_spin = 2.5

func _process(delta: float) -> void:
	if not visible or _pivot == null:
		return
	_spin -= delta
	if _spin <= 0.0 and not _dragging:
		_pivot.rotation.y += delta * 0.35
