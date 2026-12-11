extends Node
## Global game state: money, health, wanted level, input map, notifications.

signal wanted_changed(stars: int)
signal money_changed(amount: int)
signal notify(text: String)
signal player_died
signal busted

const MAX_STARS := 5
const STAR_DECAY_SECONDS := 90.0   # lose 1 star per 90 s with no new crime
const SEARCH_RADIUS := 220.0       # beyond this from last-seen point, stars drop faster

var money := 2500
var wanted := 0
var heat_timer := 0.0
var last_crime_pos := Vector3.ZERO
var player: Node3D
var world: Node3D
var paused := false
var owned: Array = []              # property ids
var income_per_day := 0
var mission_index := 0
const SAVE_PATH := "user://save.json"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()

func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "jump": [KEY_SPACE], "handbrake": [KEY_SPACE],
		"interact": [KEY_F, KEY_E], "camera_toggle": [KEY_V], "pause": [KEY_ESCAPE, KEY_P],
		"weapon_next": [KEY_Q], "reload": [KEY_R], "horn": [KEY_H], "headlights": [KEY_L],
		"map": [KEY_TAB, KEY_M], "self_test": [KEY_0], "crouch": [KEY_C],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	for pair in [["attack", MOUSE_BUTTON_LEFT], ["aim", MOUSE_BUTTON_RIGHT]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
		var mb := InputEventMouseButton.new()
		mb.button_index = pair[1]
		InputMap.action_add_event(pair[0], mb)

## Violence only. Traffic offences never call this.
func report_crime(kind: String, pos: Vector3) -> void:
	var add := {"shoot_ped": 1, "kill_ped": 1, "run_over_ped": 1, "shoot_cop": 2, "kill_cop": 2,
		"ram_cop": 2, "robbery": 2, "shots_fired": 0, "assault": 1}.get(kind, 0)
	last_crime_pos = pos
	heat_timer = 0.0
	if add > 0:
		set_wanted(mini(MAX_STARS, wanted + add))

func set_wanted(stars: int) -> void:
	if stars == wanted:
		return
	wanted = stars
	wanted_changed.emit(wanted)

func add_money(amount: int) -> void:
	money += amount
	money_changed.emit(money)

func _process(delta: float) -> void:
	if paused or wanted == 0 or player == null:
		return
	heat_timer += delta
	var far := player.global_position.distance_to(last_crime_pos) > SEARCH_RADIUS
	var decay := STAR_DECAY_SECONDS * (0.35 if far else 1.0)
	if heat_timer >= decay:
		heat_timer = 0.0
		set_wanted(wanted - 1)
		if wanted == 0:
			notify.emit("You lost the police")

var quick_restart := false

func new_game() -> void:
	money = 2500
	owned = []
	income_per_day = 0
	mission_index = 0
	wanted = 0
	money_changed.emit(money)

func owns(id: String) -> bool:
	return id in owned

func save_game() -> void:
	if world and world.get("missions"):
		mission_index = world.missions.index
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"money": money, "owned": owned, "income": income_per_day, "mission": mission_index}))

func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	money = int(d.get("money", 2500))
	owned = d.get("owned", [])
	income_per_day = int(d.get("income", 0))
	mission_index = int(d.get("mission", 0))
	money_changed.emit(money)
	return true

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func message(text: String) -> void:
	notify.emit(text)
