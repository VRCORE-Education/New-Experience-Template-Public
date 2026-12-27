extends SimSystem
## A test system for tests/test_sim.gd: counts taps per seat, keeps a running score that uses the Sim's seeded
## random numbers, and counts class time. Not gameplay: it only exists to prove the Sim agrees with itself.

var taps := {}        # seat (as a string, so JSON stays the same everywhere) -> taps
var score := 0
var time := 0.0
var joined: Array = []
var scenes: Array = []
var _rng: RandomNumberGenerator

func on_scene(id: String) -> void:
	scenes.append(id)
	_rng = sim.rng("counter")

func on_join(seat: int) -> void:
	joined.append(seat)

func on_event(seat: int, kind: String, _data: Dictionary) -> void:
	if kind == "tap":
		taps[str(seat)] = int(taps.get(str(seat), 0)) + 1
		score += _rng.randi_range(1, 100)
		mark_dirty()

func step(dt: float) -> void:
	time += dt

func state() -> Dictionary:
	return {"taps": taps, "score": score, "time": snappedf(time, 0.1)}

func reset() -> void:
	taps = {}
	score = 0
	time = 0.0
