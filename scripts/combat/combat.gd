class_name Combat
extends RefCounted
## Hit resolution shared by player and NPC weapons: damage, headshots, impact effects.

static func apply_hit(hit: Dictionary, damage: float, attacker: Node) -> void:
	var col = hit.collider
	var pos: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var dmg := damage
	if col is Pedestrian or col is Player:
		var feet: Vector3 = (col as Node3D).global_position
		if pos.y - feet.y > 1.5:
			dmg *= 3.0  # headshot
		_blood(pos, normal)
	else:
		_spark(pos, normal)
	if col.has_method("take_damage"):
		col.take_damage(dmg, pos, attacker)
		if attacker is Player:
			if col is Pedestrian:
				Game.report_crime("shoot_cop" if (col as Pedestrian).is_cop else "shoot_ped", pos)
	# Everyone nearby hears it.
	var tree := Engine.get_main_loop() as SceneTree
	for p in tree.get_nodes_in_group("peds"):
		(p as Pedestrian).hear_gunshot(attacker.global_position if attacker else pos)

static func _burst(pos: Vector3, normal: Vector3, color: Color, amount: int, speed: float, size: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.6
	p.explosiveness = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.direction = normal
	pm.spread = 35.0
	pm.initial_velocity_min = speed * 0.5
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = size * 0.5
	pm.scale_max = size
	pm.color = color
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Car._soft_dot()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	p.draw_pass_1 = q
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	tree.create_timer(1.5).timeout.connect(p.queue_free)

static func _blood(pos: Vector3, normal: Vector3) -> void:
	_burst(pos, normal, Color(0.45, 0.02, 0.02), 24, 2.5, 1.5)

static func _spark(pos: Vector3, normal: Vector3) -> void:
	_burst(pos, normal, Color(1.0, 0.8, 0.4), 14, 5.0, 0.8)
