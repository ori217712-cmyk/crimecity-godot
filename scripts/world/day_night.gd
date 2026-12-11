class_name DayNight
extends Node
## Moves the sun, tunes sky/fog/exposure, and drives the global night_factor used by windows and lamps.

@export var hour := 13.0
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: PhysicalSkyMaterial
var city: City
var night := 0.0

func setup(p_sun: DirectionalLight3D, p_moon: DirectionalLight3D, p_env: Environment, p_city: City) -> void:
	sun = p_sun; moon = p_moon; env = p_env; city = p_city
	sky_mat = (env.sky.sky_material as PhysicalSkyMaterial)
	_apply()

func _process(delta: float) -> void:
	if Game.paused:
		return
	hour = fmod(hour + delta * float(Settings.get_v("time_scale")) / 3600.0, 24.0)
	_apply()

func _apply() -> void:
	# Sun path: rises 6:00 in the east (+x), sets 18:00 in the west, peaks ~60 degrees.
	var t := (hour - 6.0) / 12.0 * PI
	var elev := sin(t) * deg_to_rad(62.0)
	var az := deg_to_rad(-30.0)
	sun.rotation = Vector3(-maxf(elev, deg_to_rad(4.0)), PI * 0.5 - t + az * 0.3, 0)
	var day := clampf(sin(t) * 3.0 + 0.15, 0.0, 1.0)
	night = 1.0 - smoothstep(0.0, 0.6, day)
	var warm := 1.0 - clampf(sin(t) * 2.2, 0.0, 1.0)
	sun.light_color = Color(1.0, 0.96, 0.9).lerp(Color(1.0, 0.55, 0.3), warm * 0.85)
	sun.light_energy = 1.6 * day
	sun.visible = day > 0.01
	sun.shadow_enabled = day > 0.01
	moon.visible = night > 0.5
	moon.light_energy = 0.4 * night
	sky_mat.energy_multiplier = lerpf(0.06, 1.0, day)
	env.ambient_light_energy = lerpf(0.9, 1.25, day)
	env.ambient_light_sky_contribution = lerpf(0.0, 0.55, day)
	env.ambient_light_color = Color(0.2, 0.26, 0.4).lerp(Color(0.62, 0.68, 0.78), day)
	env.fog_light_color = Color(0.62, 0.7, 0.8).lerp(Color(0.06, 0.08, 0.12), night)
	env.tonemap_exposure = lerpf(1.6, 1.0, day)
	env.volumetric_fog_albedo = Color(0.85, 0.88, 0.92).lerp(Color(0.25, 0.27, 0.32), night)
	RenderingServer.global_shader_parameter_set("night_factor", night)
	if city:
		city.set_night(night)

func time_string() -> String:
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]
