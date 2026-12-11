extends Node
## Persistent user settings. Every option here is applied by apply_*(): nothing is cosmetic.

const PATH := "user://settings.cfg"
signal changed

var values := {
	"quality": 2,           # 0 low, 1 medium, 2 high, 3 ultra
	"sdfgi": true,
	"ssao": true,
	"ssil": false,
	"ssr": true,
	"volumetric_fog": true,
	"glow": true,
	"shadow_size": 4096,
	"aa": "taa",            # off | fxaa | taa | msaa4
	"render_scale": 1.0,
	"fov": 70.0,
	"motion_blur": false,   # not implemented on purpose: off by default, never on
	"mouse_sensitivity": 0.25,
	"invert_y": false,
	"master_volume": 0.8,
	"vsync": true,
	"fullscreen": false,
	"show_fps": true,
	"time_scale": 60.0,     # game seconds per real second for the day/night cycle
	"speed_units": "kmh",   # kmh | mph
	"show_hud": true,
	"show_minimap": true,
	"cam_distance": 3.4,    # on-foot third-person camera distance (m)
	"car_cam_distance": 6.2,
	"car_cam_autocenter": true,
	"traffic_density": 1.0,
	"ped_density": 1.0,
	"show_hints": true,
}

## Player key overrides: action -> ["k<physical keycode>" | "m<mouse button>", ...]. Empty = defaults.
var keybinds := {}

func _ready() -> void:
	load_settings()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in values.keys():
			values[k] = cfg.get_value("settings", k, values[k])
		if cfg.has_section("keys"):
			for a in cfg.get_section_keys("keys"):
				keybinds[a] = cfg.get_value("keys", a, [])

func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in values.keys():
		cfg.set_value("settings", k, values[k])
	for a in keybinds.keys():
		cfg.set_value("keys", a, keybinds[a])
	cfg.save(PATH)

func get_v(key: String):
	return values[key]

func set_v(key: String, v) -> void:
	values[key] = v
	save_settings()
	changed.emit()

## Presets fill the individual toggles; the toggles remain editable afterwards.
func apply_preset(q: int) -> void:
	values.quality = q
	values.sdfgi = q >= 2
	values.ssao = q >= 1
	values.ssil = q >= 3
	values.ssr = q >= 2
	values.volumetric_fog = q >= 2
	values.glow = q >= 1
	values.shadow_size = [1024, 2048, 4096, 8192][q]
	values.render_scale = [0.7, 0.85, 1.0, 1.0][q]
	save_settings()
	changed.emit()

## Apply to an Environment + viewport. Called by the world whenever settings change.
func apply_to(env: Environment, vp: Viewport) -> void:
	env.sdfgi_enabled = values.sdfgi
	env.ssao_enabled = values.ssao
	env.ssil_enabled = values.ssil
	env.ssr_enabled = values.ssr
	env.volumetric_fog_enabled = values.volumetric_fog
	env.glow_enabled = values.glow
	RenderingServer.directional_shadow_atlas_set_size(int(values.shadow_size), true)
	vp.scaling_3d_scale = float(values.render_scale)
	vp.use_taa = values.aa == "taa"
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if values.aa == "fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.msaa_3d = Viewport.MSAA_4X if values.aa == "msaa4" else Viewport.MSAA_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)
	var want_fs: bool = values.fullscreen
	var is_fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if want_fs != is_fs:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, float(values.master_volume))))
