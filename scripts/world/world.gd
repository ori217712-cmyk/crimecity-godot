class_name World
extends Node3D
## Builds the environment, city, signals, day/night; spawns the player, traffic, peds and HUD.

var env: Environment
var world_env: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var city: City
var lights: TrafficLights
var day_night: DayNight
var npcs: NpcManager
var player: Player
var cam_rig: CameraRig
var hud: Hud
var missions: MissionManager
var places: Places
var _last_hour := -1.0
var _bust_t := 0.0
var _busting := false
var menu_cam: Camera3D
var _menu_t := 0.0
var playing := false

func _ready() -> void:
	Game.world = self
	_environment()
	city = City.new()
	city.name = "City"
	add_child(city)
	lights = TrafficLights.new()
	add_child(lights)
	lights.setup(city)
	day_night = DayNight.new()
	add_child(day_night)
	day_night.setup(sun, moon, env, city)
	_parked_cars()
	menu_cam = Camera3D.new()
	menu_cam.far = 3000.0
	add_child(menu_cam)
	menu_cam.current = true
	Settings.changed.connect(_apply_settings)
	_apply_settings()

func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psky := PhysicalSkyMaterial.new()
	psky.rayleigh_coefficient = 2.0
	psky.mie_coefficient = 0.006
	psky.turbidity = 8.0
	psky.ground_color = Color(0.25, 0.24, 0.22)
	psky.energy_multiplier = 1.0
	sky.sky_material = psky
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.4
	env.sdfgi_energy = 0.9
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 250.0
	env.fog_depth_end = 1400.0
	env.fog_density = 0.4
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.3
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.004
	env.volumetric_fog_length = 200.0
	env.volumetric_fog_anisotropy = 0.6
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 320.0
	if City.LOWCOST:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 90.0
	sun.shadow_blur = 1.2
	sun.light_angular_distance = 0.6
	sun.light_volumetric_fog_energy = 1.5
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.6, 0.7, 1.0)
	moon.rotation = Vector3(-0.9, 0.6, 0)
	moon.shadow_enabled = true
	add_child(moon)

func _apply_settings() -> void:
	Settings.apply_to(env, get_viewport())
	if hud:
		var mm_env := Environment.new()
		mm_env.background_mode = Environment.BG_COLOR
		mm_env.background_color = Color(0.1, 0.12, 0.14)
		mm_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		mm_env.ambient_light_color = Color(0.8, 0.8, 0.85)
		mm_env.ambient_light_energy = 1.2
		hud.minimap_cam.environment = mm_env

func _parked_cars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for xf in city.parked:
		var car := Car.new()
		car.setup(["sedan", "sedan", "suv"][rng.randi() % 3])
		add_child(car)
		car.global_transform = xf
		car.handbrake = true
		car.sleeping = true

func start_game() -> void:
	playing = true
	cam_rig = CameraRig.new()
	add_child(cam_rig)
	player = Player.new()
	player.name = "Player"
	player.cam_rig = cam_rig
	add_child(player)
	# Spawn on the sidewalk next to the park, facing downtown.
	var p := Vector3(City.line_pos(3) - City.ROAD_W * 0.5 - 2.0, City.KERB + 0.1, City.line_pos(2) + 30.0)
	player.global_position = p
	player.rotation.y = -PI * 0.5
	cam_rig.follow_player(player)
	cam_rig.yaw = player.rotation.y
	menu_cam.current = false
	cam_rig.cam.current = true
	# A car waiting at the kerb for the player.
	var car := Car.new()
	car.setup("sedan", Color(0.45, 0.04, 0.05))
	add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(City.line_pos(3) - City.ROAD_W * 0.5 + 2.4, 0.6, City.line_pos(2) + 40.0))
	npcs = NpcManager.new()
	add_child(npcs)
	npcs.setup(city, lights)
	hud = Hud.new()
	add_child(hud)
	hud.bind(self, player)
	missions = MissionManager.new()
	add_child(missions)
	missions.objective_changed.connect(hud.set_objective)
	missions.index = Game.mission_index
	missions.setup(city)
	missions.set_enabled(not Game.free_roam)
	if Game.story_autostart:
		Game.story_autostart = false
		missions.start_now()
	places = Places.new()
	add_child(places)
	places.setup()
	hud.places = places
	_apply_settings()
	Game.message("Welcome to Harbor City")
	Game.player_died.connect(_on_died)

func _on_died() -> void:
	Game.message("WASTED")
	await get_tree().create_timer(4.0).timeout
	Game.add_money(-mini(Game.money, 500))
	Game.set_wanted(0)
	Game.quick_restart = true
	get_tree().reload_current_scene()

func _process(delta: float) -> void:
	if not playing:
		# Slow orbit over downtown for the menu background.
		_menu_t += delta * 0.04
		var r := 230.0
		menu_cam.global_position = Vector3(cos(_menu_t) * r, 95.0, sin(_menu_t) * r)
		menu_cam.look_at(Vector3(0, 30, 0))
		return
	if Input.is_action_just_pressed("self_test"):
		hud.show_selftest(SelfTest.run(self))
	# Property income at midnight.
	var h: float = day_night.hour
	if _last_hour > 20.0 and h < 4.0 and Game.income_per_day > 0:
		Game.add_money(Game.income_per_day)
		Game.message("Property income +$%d" % Game.income_per_day)
	_last_hour = h
	_check_busted(delta)

## Busted: a cop stays next to a slow-moving player on foot for 2.5 s.
func _check_busted(delta: float) -> void:
	if _busting or Game.wanted == 0 or player == null or player.dead or player.in_vehicle:
		_bust_t = 0.0
		return
	var close := false
	if Vector3(player.velocity.x, 0, player.velocity.z).length() < 1.5:
		for p in get_tree().get_nodes_in_group("peds"):
			var ped := p as Pedestrian
			if ped.is_cop and ped.state != Pedestrian.S.DEAD and ped.global_position.distance_to(player.global_position) < 2.2:
				close = true
				break
	_bust_t = _bust_t + delta if close else maxf(0.0, _bust_t - delta)
	if _bust_t > 2.5:
		_busting = true
		var fine := mini(Game.money, 300 + Game.wanted * 200)
		Game.message("BUSTED  -$%d" % fine)
		Game.busted.emit()
		player.set_physics_process(false)
		await get_tree().create_timer(3.0).timeout
		Game.add_money(-fine)
		Game.set_wanted(0)
		Game.quick_restart = true
		get_tree().reload_current_scene()
