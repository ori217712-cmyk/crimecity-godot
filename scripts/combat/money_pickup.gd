class_name MoneyPickup
extends Area3D
## Dropped cash. Walk over it to collect.

var amount := 50

static func drop(parent: Node, pos: Vector3, amt: int) -> void:
	var m := MoneyPickup.new()
	m.amount = amt
	parent.add_child(m)
	m.global_position = pos + Vector3(randf_range(-0.6, 0.6), 0.25, randf_range(-0.6, 0.6))

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new(); s.radius = 0.7
	cs.shape = s
	add_child(cs)
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = Vector3(0.16, 0.05, 0.08)
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.6, 0.3)
	m.emission_enabled = true
	m.emission = Color(0.2, 0.8, 0.3)
	m.emission_energy_multiplier = 0.6
	mi.material_override = m
	add_child(mi)
	body_entered.connect(func(b2): if b2 is Player:
		Game.add_money(amount)
		Game.message("+$%d" % amount)
		queue_free())
	get_tree().create_timer(60.0).timeout.connect(queue_free)

func _process(delta: float) -> void:
	rotate_y(delta * 2.0)
