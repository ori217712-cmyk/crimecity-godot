class_name Menus
extends CanvasLayer
## Main menu, pause menu and settings. Every settings control writes Settings and is applied live.

signal play_pressed
signal quit_to_menu

var font: SystemFont
var main_panel: Control
var pause_panel: Control
var settings_panel: Control
var _from_pause := false
var story_btn: Button
var creator: Control
var accent := Color(0.95, 0.72, 0.2)

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Inter", "Roboto", "DejaVu Sans", "Sans"])
	main_panel = _build_main()
	pause_panel = _build_pause()
	settings_panel = _build_settings()
	add_child(main_panel)
	add_child(pause_panel)
	add_child(settings_panel)
	pause_panel.visible = false
	settings_panel.visible = false

func _l(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 30)
	b.custom_minimum_size = Vector2(380, 58)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0, 0, 0, 0)
	n.content_margin_left = 22
	var h := StyleBoxFlat.new()
	h.bg_color = Color(accent, 0.95)
	h.content_margin_left = 22
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("focus", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_hover_color", Color(0.08, 0.08, 0.08))
	b.add_theme_color_override("font_focus_color", Color(0.08, 0.08, 0.08))
	b.pressed.connect(cb)
	return b

func _shade(alpha: float) -> ColorRect:
	var c := ColorRect.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.color = Color(0.02, 0.03, 0.05, alpha)
	return c

func _build_main() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var grad := TextureRect.new()
	grad.set_anchors_preset(Control.PRESET_FULL_RECT)
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.85))
	g.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0.5)
	gt.fill_to = Vector2(0.7, 0.5)
	grad.texture = gt
	grad.stretch_mode = TextureRect.STRETCH_SCALE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(grad)
	var box := VBoxContainer.new()
	box.position = Vector2(110, 220)
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	var title := _l("HARBOR CITY", 92, Color.WHITE)
	title.add_theme_constant_override("outline_size", 0)
	box.add_child(title)
	box.add_child(_l("An open-world crime story", 26, accent))
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 60)
	box.add_child(sp)
	if Game.has_save():
		box.add_child(_btn("Continue", func():
			Game.load_game()
			main_panel.visible = false
			play_pressed.emit()))
	box.add_child(_btn("New Game", func():
		Game.new_game()
		main_panel.visible = false
		_open_creator()))
	box.add_child(_btn("Settings", func(): _open_settings(false)))
	box.add_child(_btn("Quit", func(): get_tree().quit()))
	var foot := _l("Assets: Poly Haven (CC0), MakeHuman (CC0), CMU Graphics Lab Motion Capture Database.", 15, Color(1, 1, 1, 0.55))
	foot.anchor_top = 1.0; foot.anchor_bottom = 1.0
	foot.offset_left = 110; foot.offset_top = -50
	root.add_child(foot)
	return root

func _update_story_btn() -> void:
	if story_btn:
		story_btn.text = "Story missions: " + ("Off (free roam)" if Game.free_roam else "On")

func _toggle_story() -> void:
	Game.free_roam = not Game.free_roam
	if Game.world and Game.world.get("missions"):
		Game.world.missions.set_enabled(not Game.free_roam)
	_update_story_btn()

func _open_creator() -> void:
	if creator == null:
		creator = CharacterCreator.new()
		creator.font = font
		creator.accent = accent
		add_child(creator)
		creator.back.connect(func():
			creator.visible = false
			main_panel.visible = true)
		creator.done.connect(func(story: bool):
			Game.free_roam = not story
			Game.story_autostart = story
			creator.visible = false
			play_pressed.emit())
	creator.visible = true
	creator.refresh()

func _build_pause() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_shade(0.55))
	var box := VBoxContainer.new()
	box.position = Vector2(110, 240)
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	box.add_child(_l("PAUSED", 64))
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 30)
	box.add_child(sp)
	box.add_child(_btn("Resume", func(): set_paused(false)))
	story_btn = _btn("", _toggle_story)
	_update_story_btn()
	box.add_child(story_btn)
	box.add_child(_btn("Settings", func(): _open_settings(true)))
	box.add_child(_btn("Quit to menu", func():
		set_paused(false)
		quit_to_menu.emit()))
	box.add_child(_btn("Quit game", func(): get_tree().quit()))
	var help := _l("WASD move/drive  ·  Mouse look  ·  Shift sprint  ·  Space jump/handbrake\nF enter/exit vehicle  ·  Q switch weapon  ·  RMB aim  ·  LMB attack/shoot  ·  R reload\nV first/third person  ·  Tab or M map  ·  L headlights  ·  H horn  ·  Esc pause\nAll keys can be changed in Settings > Controls.", 18, Color(1, 1, 1, 0.75))
	help.position = Vector2(110, 760)
	root.add_child(help)
	return root

func set_paused(p: bool) -> void:
	_update_story_btn()
	Game.paused = p
	get_tree().paused = p
	pause_panel.visible = p
	settings_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not main_panel.visible:
		if settings_panel.visible:
			settings_panel.visible = false
			pause_panel.visible = _from_pause
		else:
			set_paused(not Game.paused)

func _open_settings(from_pause: bool) -> void:
	_from_pause = from_pause
	pause_panel.visible = false
	main_panel.visible = not from_pause and false
	settings_panel.visible = true
	_refresh_settings()

var _rows := {}
var _bind_buttons := {}
var _capture_action := ""
var _capture_button: Button

func _start_capture(action: String, b: Button) -> void:
	_capture_action = action
	_capture_button = b
	b.text = "Press a key..."

func _input(event: InputEvent) -> void:
	if _capture_action == "":
		return
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed)
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_capture_action = ""
		_refresh_settings()
		return
	# The click that started the capture arrives as a release first; any new press binds.
	var code := Game.code_from_event(event)
	if code != "":
		Game.rebind(_capture_action, code)
	_capture_action = ""
	_refresh_settings()

func _build_settings() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_shade(0.82))
	var outer := VBoxContainer.new()
	outer.position = Vector2(110, 90)
	outer.custom_minimum_size = Vector2(900, 0)
	outer.add_theme_constant_override("separation", 10)
	root.add_child(outer)
	outer.add_child(_l("SETTINGS", 56))
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(900, 720)
	tabs.add_theme_font_override("font", font)
	tabs.add_theme_font_size_override("font_size", 22)
	outer.add_child(tabs)
	var gfx := _page(tabs, "Graphics")
	_option(gfx, "quality", "Quality preset", ["Low", "Medium", "High", "Ultra"], func(i): Settings.apply_preset(i); _refresh_settings())
	_toggle(gfx, "sdfgi", "Global illumination (SDFGI)")
	_toggle(gfx, "ssao", "Ambient occlusion (SSAO)")
	_toggle(gfx, "ssil", "Indirect light (SSIL)")
	_toggle(gfx, "ssr", "Screen-space reflections")
	_toggle(gfx, "volumetric_fog", "Volumetric fog")
	_toggle(gfx, "glow", "Bloom")
	_option(gfx, "shadow_size", "Shadow resolution", ["1024", "2048", "4096", "8192"], func(i): Settings.set_v("shadow_size", [1024, 2048, 4096, 8192][i]), [1024, 2048, 4096, 8192])
	_option(gfx, "aa", "Anti-aliasing", ["Off", "FXAA", "TAA", "MSAA 4x"], func(i): Settings.set_v("aa", ["off", "fxaa", "taa", "msaa4"][i]), ["off", "fxaa", "taa", "msaa4"])
	_slider(gfx, "render_scale", "Render scale", 0.5, 1.0, 0.05)
	var disp := _page(tabs, "Display")
	_toggle(disp, "fullscreen", "Fullscreen")
	_toggle(disp, "vsync", "V-Sync")
	_slider(disp, "fov", "Field of view", 55.0, 95.0, 1.0)
	_toggle(disp, "show_fps", "Show FPS")
	_slider(disp, "time_scale", "Day length (game min per real sec)", 0.0, 240.0, 5.0)
	var gp := _page(tabs, "Gameplay")
	_option(gp, "speed_units", "Speed units", ["km/h", "mph"], func(i): Settings.set_v("speed_units", ["kmh", "mph"][i]), ["kmh", "mph"])
	_toggle(gp, "show_hud", "Show HUD")
	_toggle(gp, "show_minimap", "Show minimap")
	_toggle(gp, "show_hints", "Show button hints")
	_slider(gp, "cam_distance", "Camera distance on foot (m)", 2.0, 6.0, 0.1)
	_slider(gp, "car_cam_distance", "Camera distance in car (m)", 4.0, 10.0, 0.1)
	_toggle(gp, "car_cam_autocenter", "Car camera re-centres behind car")
	_slider(gp, "traffic_density", "Traffic density", 0.25, 1.5, 0.05)
	_slider(gp, "ped_density", "Pedestrian density", 0.25, 1.5, 0.05)
	var ctl := _page(tabs, "Controls")
	_slider(ctl, "mouse_sensitivity", "Mouse sensitivity", 0.05, 1.0, 0.01)
	_toggle(ctl, "invert_y", "Invert mouse Y")
	ctl.add_child(_l("Key bindings: click a key, then press the new key or mouse button. Esc cancels.", 18, Color(1, 1, 1, 0.7)))
	for pair in Game.ACTION_NAMES:
		var h := _row(ctl, pair[1])
		var b := Button.new()
		b.custom_minimum_size = Vector2(300, 40)
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 20)
		var action: String = pair[0]
		b.pressed.connect(func(): _start_capture(action, b))
		h.add_child(b)
		_bind_buttons[action] = b
	var rb := Button.new()
	rb.text = "Reset all keys to default"
	rb.custom_minimum_size = Vector2(300, 44)
	rb.add_theme_font_size_override("font_size", 20)
	rb.pressed.connect(func():
		Game.reset_bindings()
		_refresh_settings())
	ctl.add_child(rb)
	var aud := _page(tabs, "Audio")
	_slider(aud, "master_volume", "Master volume", 0.0, 1.0, 0.01)
	outer.add_child(_btn("Back", func():
		settings_panel.visible = false
		if _from_pause:
			pause_panel.visible = true
		else:
			main_panel.visible = true))
	return root

func _page(tabs: TabContainer, name: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = name
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_left", 24)
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_right", 24)
	m.add_theme_constant_override("margin_bottom", 18)
	sc.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	return v

func _row(parent: Control, label: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := _l(label, 22)
	l.custom_minimum_size = Vector2(440, 0)
	h.add_child(l)
	parent.add_child(h)
	return h

func _toggle(parent: Control, key: String, label: String) -> void:
	var h := _row(parent, label)
	var c := CheckButton.new()
	c.toggled.connect(func(on): Settings.set_v(key, on))
	h.add_child(c)
	_rows[key] = c

func _option(parent: Control, key: String, label: String, items: Array, cb: Callable, values := []) -> void:
	var h := _row(parent, label)
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 20)
	o.custom_minimum_size = Vector2(240, 0)
	for it in items:
		o.add_item(it)
	o.item_selected.connect(cb)
	h.add_child(o)
	_rows[key] = [o, values]

func _slider(parent: Control, key: String, label: String, lo: float, hi: float, step: float) -> void:
	var h := _row(parent, label)
	var s := HSlider.new()
	s.min_value = lo; s.max_value = hi; s.step = step
	s.custom_minimum_size = Vector2(300, 30)
	var val := _l("", 20)
	val.custom_minimum_size = Vector2(80, 0)
	s.value_changed.connect(func(v):
		val.text = ("%.2f" % v) if step < 1.0 else str(int(v))
		Settings.set_v(key, v))
	h.add_child(s)
	h.add_child(val)
	_rows[key] = s

func _refresh_settings() -> void:
	for action in _bind_buttons.keys():
		(_bind_buttons[action] as Button).text = Game.binding_text(action)
	for key in _rows.keys():
		var w = _rows[key]
		var v = Settings.get_v(key)
		if w is CheckButton:
			(w as CheckButton).set_pressed_no_signal(v)
		elif w is HSlider:
			(w as HSlider).set_value_no_signal(v)
			((w as HSlider).get_parent().get_child(2) as Label).text = ("%.2f" % v) if (w as HSlider).step < 1.0 else str(int(v))
		elif w is Array:
			var o: OptionButton = w[0]
			var values: Array = w[1]
			o.select(values.find(v) if not values.is_empty() else int(v))
