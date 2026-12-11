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
var free_roam := false             # true: no story missions offered (chosen at New Game, toggled in pause)
var story_autostart := false       # set by "Story" at New Game: mission 1 starts right away
## Player look, chosen in the character creator. Colours are hex strings; "" keeps the model's own.
var appearance := {"model": "player", "top": "", "bottom": "", "shoes": "", "hair": ""}
const SAVE_PATH := "user://save.json"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()

## Default bindings. Settings.keybinds overrides any action (rebinding in Settings > Controls).
const DEFAULT_KEYS := {
	"move_forward": ["k%d" % KEY_W, "k%d" % KEY_UP], "move_back": ["k%d" % KEY_S, "k%d" % KEY_DOWN],
	"move_left": ["k%d" % KEY_A, "k%d" % KEY_LEFT], "move_right": ["k%d" % KEY_D, "k%d" % KEY_RIGHT],
	"sprint": ["k%d" % KEY_SHIFT], "jump": ["k%d" % KEY_SPACE], "crouch": ["k%d" % KEY_C],
	"attack": ["m%d" % MOUSE_BUTTON_LEFT], "aim": ["m%d" % MOUSE_BUTTON_RIGHT],
	"weapon_next": ["k%d" % KEY_Q], "reload": ["k%d" % KEY_R],
	"interact": ["k%d" % KEY_F, "k%d" % KEY_E], "handbrake": ["k%d" % KEY_SPACE],
	"horn": ["k%d" % KEY_H], "headlights": ["k%d" % KEY_L],
	"camera_toggle": ["k%d" % KEY_V], "map": ["k%d" % KEY_TAB, "k%d" % KEY_M],
	"pause": ["k%d" % KEY_ESCAPE, "k%d" % KEY_P], "self_test": ["k%d" % KEY_0],
}
## Shown in Settings > Controls, in this order.
const ACTION_NAMES := [["move_forward", "Move forward / accelerate"], ["move_back", "Move back / brake"],
	["move_left", "Move left / steer left"], ["move_right", "Move right / steer right"], ["sprint", "Sprint"],
	["jump", "Jump"], ["crouch", "Walk slowly"], ["attack", "Attack / shoot"], ["aim", "Aim"],
	["weapon_next", "Next weapon"], ["reload", "Reload"], ["interact", "Enter / exit vehicle, use"],
	["handbrake", "Handbrake"], ["horn", "Horn"], ["headlights", "Headlights"],
	["camera_toggle", "First / third person"], ["map", "Map"], ["pause", "Pause"]]

func _setup_input() -> void:
	apply_bindings()

func apply_bindings() -> void:
	for action in DEFAULT_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var list: Array = Settings.keybinds.get(action, DEFAULT_KEYS[action])
		if list.is_empty():
			list = DEFAULT_KEYS[action]
		for code in list:
			var ev := event_from_code(String(code))
			if ev:
				InputMap.action_add_event(action, ev)

static func event_from_code(code: String) -> InputEvent:
	if code.begins_with("k"):
		var ev := InputEventKey.new()
		ev.physical_keycode = int(code.substr(1)) as Key
		return ev
	if code.begins_with("m"):
		var mb := InputEventMouseButton.new()
		mb.button_index = int(code.substr(1)) as MouseButton
		return mb
	return null

static func code_from_event(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return "k%d" % (k.physical_keycode if k.physical_keycode != 0 else k.keycode)
	if ev is InputEventMouseButton:
		return "m%d" % (ev as InputEventMouseButton).button_index
	return ""

static func code_label(code: String) -> String:
	if code.begins_with("k"):
		return OS.get_keycode_string(int(code.substr(1)) as Key)
	if code.begins_with("m"):
		return {1: "Left mouse", 2: "Right mouse", 3: "Middle mouse", 4: "Wheel up", 5: "Wheel down", 8: "Mouse 4", 9: "Mouse 5"}.get(int(code.substr(1)), "Mouse %s" % code.substr(1))
	return "?"

func binding_text(action: String) -> String:
	var list: Array = Settings.keybinds.get(action, DEFAULT_KEYS[action])
	if list.is_empty():
		list = DEFAULT_KEYS[action]
	return " / ".join(list.map(func(c): return code_label(String(c))))

func rebind(action: String, code: String) -> void:
	Settings.keybinds[action] = [code]
	Settings.save_settings()
	apply_bindings()

func reset_bindings() -> void:
	Settings.keybinds.clear()
	Settings.save_settings()
	apply_bindings()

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
	free_roam = false
	story_autostart = false
	money_changed.emit(money)

func owns(id: String) -> bool:
	return id in owned

func save_game() -> void:
	if world and world.get("missions"):
		mission_index = world.missions.index
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"money": money, "owned": owned, "income": income_per_day, "mission": mission_index,
			"free_roam": free_roam, "appearance": appearance}))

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
	free_roam = bool(d.get("free_roam", false))
	story_autostart = false
	var app = d.get("appearance", {})
	if typeof(app) == TYPE_DICTIONARY:
		for k in appearance.keys():
			appearance[k] = String(app.get(k, appearance[k]))
	money_changed.emit(money)
	return true

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

## True while a shop / home / respray prompt is on screen: F belongs to that, not to cars.
func place_prompt_active() -> bool:
	return world != null and world.get("places") != null and world.places.prompt != ""

func message(text: String) -> void:
	notify.emit(text)
