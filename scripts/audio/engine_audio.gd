class_name EngineAudio
extends AudioStreamPlayer3D
## Procedural engine: a few detuned harmonics whose pitch follows RPM. No sample files needed.

const RATE := 11025.0
const HEAR_DIST := 45.0   # only engines near the camera are synthesized
var _gen: AudioStreamGeneratorPlayback
var _phase := [0.0, 0.0, 0.0, 0.0]
var _rpm := 0.0
var _load := 0.0
var _active := false
var _gear_ratio := [3.2, 2.1, 1.5, 1.15, 0.9]

func _ready() -> void:
	var s := AudioStreamGenerator.new()
	s.mix_rate = RATE
	s.buffer_length = 0.12
	stream = s
	unit_size = 8.0
	max_distance = 90.0
	volume_db = -6.0
	bus = "Master"
	_gen = null

## speed01 = speed / top speed. Simulated 5-speed box gives the rising/falling rev pattern.
func update(speed01: float, throttle: float, active: bool) -> void:
	_active = active
	var gear := clampi(int(speed01 * 5.0), 0, 4)
	var in_gear := speed01 * 5.0 - gear
	var target := 800.0 + (in_gear * 0.75 + 0.25) * 5200.0 * (1.0 if speed01 > 0.02 else 0.0)
	if speed01 <= 0.02:
		target = 800.0 + throttle * 2500.0
	_rpm = lerpf(_rpm, target, 0.08)
	_load = lerpf(_load, throttle, 0.1)

func _process(_d: float) -> void:
	# Synthesis is per-sample GDScript: keep it to running engines close to the camera.
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_to(global_position) < HEAR_DIST
	if not (_active and near):
		if playing:
			stop()
			_gen = null
		return
	if not playing:
		play()
		_gen = get_stream_playback()
	if _gen == null:
		return
	var frames := _gen.get_frames_available()
	var amp := 0.10 + 0.12 * _load
	var step := _rpm / 60.0 * 2.0 / RATE  # 4-stroke 4-cyl firing frequency
	var p0: float = _phase[0]; var p1: float = _phase[1]; var p2: float = _phase[2]; var p3: float = _phase[3]
	var noise := 0.05 * _load
	for i in frames:
		p0 = fmod(p0 + step, 1.0)
		p1 = fmod(p1 + step * 2.0, 1.0)
		p2 = fmod(p2 + step * 0.5, 1.0)
		p3 = fmod(p3 + step * 3.01, 1.0)
		var smp := (p0 * 2.0 - 1.0) * 0.6 + sin(p1 * TAU) * 0.3 + sin(p2 * TAU) * 0.35 + sin(p3 * TAU) * 0.12 + (randf() - 0.5) * noise
		_gen.push_frame(Vector2(smp, smp) * amp)
	_phase[0] = p0; _phase[1] = p1; _phase[2] = p2; _phase[3] = p3
