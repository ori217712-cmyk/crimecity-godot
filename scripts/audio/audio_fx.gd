class_name AudioFx
extends RefCounted
## One-shot synthesized sounds (gunshot, impact, horn) played as positional audio.

static func _play(pos: Vector3, data: PackedVector2Array, vol := 0.0, dist := 120.0) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = maxf(0.1, data.size() / 22050.0 + 0.05)
	p.stream = gen
	p.volume_db = vol
	p.max_distance = dist
	p.unit_size = 10.0
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.play()
	var pb := p.get_stream_playback() as AudioStreamGeneratorPlayback
	pb.push_buffer(data)
	tree.create_timer(data.size() / 22050.0 + 0.3).timeout.connect(p.queue_free)

static func gunshot(pos: Vector3) -> void:
	var n := int(22050 * 0.35)
	var d := PackedVector2Array()
	d.resize(n)
	var lp := 0.0
	for i in n:
		var t := i / 22050.0
		var env := exp(-t * 18.0) + 0.25 * exp(-t * 4.0)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.35)
		var s := lp * env * 0.9 + sin(t * TAU * 90.0) * exp(-t * 30.0) * 0.6
		d[i] = Vector2.ONE * clampf(s, -1, 1)
	_play(pos, d, 4.0, 250.0)

static func impact(pos: Vector3, strength: float) -> void:
	var n := int(22050 * 0.4)
	var d := PackedVector2Array()
	d.resize(n)
	var lp := 0.0
	for i in n:
		var t := i / 22050.0
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.12)
		var s := lp * exp(-t * 9.0) + sin(t * TAU * 55.0) * exp(-t * 14.0) * 0.5
		d[i] = Vector2.ONE * s * strength
	_play(pos, d, 0.0, 80.0)

static func horn(pos: Vector3) -> void:
	var n := int(22050 * 0.6)
	var d := PackedVector2Array()
	d.resize(n)
	for i in n:
		var t := i / 22050.0
		var env := clampf(t * 30.0, 0, 1) * clampf((0.6 - t) * 20.0, 0, 1)
		var s := (fmod(t * 420.0, 1.0) * 2.0 - 1.0) * 0.35 + (fmod(t * 528.0, 1.0) * 2.0 - 1.0) * 0.3
		d[i] = Vector2.ONE * s * env * 0.6
	_play(pos, d, -2.0, 120.0)
