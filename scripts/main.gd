extends Node
## Entry point: world (with menu fly-over) + menus.

var world: World
var menus: Menus

func _ready() -> void:
	world = World.new()
	world.name = "World"
	add_child(world)
	menus = Menus.new()
	add_child(menus)
	menus.play_pressed.connect(_play)
	menus.quit_to_menu.connect(func(): get_tree().reload_current_scene())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if OS.get_cmdline_user_args().has("--shot"):
		add_child(ShotDriver.new())
	if Game.quick_restart or OS.get_cmdline_user_args().has("--autoplay"):
		Game.quick_restart = false
		menus.main_panel.visible = false
		_play()

func _play() -> void:
	world.start_game()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
