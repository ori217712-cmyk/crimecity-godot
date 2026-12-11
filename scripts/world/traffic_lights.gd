class_name TrafficLights
extends Node
## Junction signal controller. Phases alternate between the north-south and east-west axes.
## Each junction gets its own phase offset, so the city does not switch in lockstep.

const GREEN := 14.0
const YELLOW := 3.0
const ALL_RED := 1.5
const CYCLE := (GREEN + YELLOW + ALL_RED) * 2.0

var city: City
var t := 0.0
var offsets: Array[float] = []

func setup(p_city: City) -> void:
	city = p_city
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for s in city.signals:
		offsets.append(rng.randf() * CYCLE)

## 0 = green, 1 = yellow, 2 = red for traffic travelling along axis ("ns" moves along z, "ew" along x).
func state_at(idx: int, axis: String) -> int:
	var lt := fmod(t + offsets[idx], CYCLE)
	var ph := GREEN + YELLOW + ALL_RED
	var mine := lt if axis == "ns" else fmod(lt + ph, CYCLE)
	if mine < GREEN: return 0
	if mine < GREEN + YELLOW: return 1
	return 2

func signal_index_near(p: Vector3) -> int:
	for k in city.signals.size():
		var c: Vector3 = city.signals[k].pos
		if absf(c.x - p.x) < 1.0 and absf(c.z - p.z) < 1.0:
			return k
	return -1

func _process(delta: float) -> void:
	if Game.paused:
		return
	t += delta
	for k in city.signals.size():
		var s = city.signals[k]
		for axis in ["ns", "ew"]:
			var st := state_at(k, axis)
			for lamps in s[axis]:
				var mi := lamps as MeshInstance3D
				if mi.get_meta("st", -1) != st:
					mi.set_meta("st", st)
					mi.material_override = city.signal_lamp_mat(st)
