extends SceneTree
## godot --headless --path . -s tests/test_proximity.gd
## Nobody bumps into anyone (S5-G1): the warning rule, and simulated walks with Proximity fed at the
## real snapshot rate (20 a second) and frame rate (90): head-on, walking into someone standing still,
## side by side, standing near, standing too near. Exits 1 if anything fails.

var fails := 0
var _rig: Node3D
var _pulses := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

## A stand-in for the rig: a head we move by hand, and a haptic counter.
func _make_rig() -> Node3D:
	var gd := GDScript.new()
	gd.source_code = """extends Node3D
var head := Vector3(0, 1.6, 0)
var pulses := 0
func head_pos() -> Vector3: return head
func haptic(_i: int, _s := 0.5, _t := 0.05) -> void: pulses += 1
"""
	gd.reload()
	var r: Node3D = gd.new()
	root.add_child(r)
	return r

## Walk me and one classmate for `secs`, with constant velocities, from the given floor points.
## Returns [warned at any time, closest distance when first warned (or -1), pulses].
func _walk(me0: Vector3, me_v: Vector3, them0: Vector3, them_v: Vector3, secs: float) -> Array:
	var rig := _make_rig()
	var px := Proximity.new()
	px.rig = rig
	root.add_child(px)
	var t := 0.0
	var snap_t := 0.0
	var first_d := -1.0
	var any := false
	var step := 1.0 / 90.0
	while t < secs:
		var me := me0 + me_v * t
		var them := them0 + them_v * t
		rig.head = me + Vector3(0, 1.6, 0)
		if t >= snap_t:
			px.update_others([{"seat": 2, "head": them + Vector3(0, 1.5, 0)}])
			snap_t += 0.05
		px._process(step)
		if px.warned > 0 and not any:
			any = true
			first_d = Vector2(me.x - them.x, me.z - them.z).length()
		t += step
	var pulses: int = rig.pulses
	px.queue_free()
	rig.queue_free()
	return [any, first_d, pulses]

func _run() -> void:
	# the rule
	check(Proximity.should_warn(0.4, 0.0, false), "too near warns even standing still")
	check(not Proximity.should_warn(0.6, 0.0, false), "near but not closing: no warning (no nagging in a crowd)")
	check(Proximity.should_warn(0.6, 0.5, false), "near and closing warns")
	check(Proximity.should_warn(0.8, 0.0, true), "an existing warning holds until 0.9 m (no flicker)")
	check(Proximity.should_warn(1.5, 2.0, false, 0.1, 0.7), "a fast approach about to meet warns early")
	check(not Proximity.should_warn(1.5, 1.0, false, 1.0, 0.7), "a path that misses by 1 m doesn't")
	check(not Proximity.should_warn(0.95, 0.0, true), "and clears beyond 0.9 m")

	# head-on at a walk, 1.2 m/s each, from 4 m apart
	var r := _walk(Vector3(0, 0, 0), Vector3(0, 0, -1.2), Vector3(0, 0, -4), Vector3(0, 0, 1.2), 1.5)
	check(r[0] and r[1] >= 1.5, "head-on at a brisk walk: warned at least half a second out (at %.2f m, closing 2.4 m/s)" % r[1])
	check(r[2] >= 2 and r[2] <= 4, "head-on: one soft pulse in each hand, not a buzz (%d pulses)" % r[2])
	# walking into someone who stands still
	r = _walk(Vector3(0, 0, 0), Vector3(0, 0, -1.0), Vector3(0, 0, -3), Vector3.ZERO, 2.6)
	check(r[0] and r[1] >= 0.9, "walking into someone standing: warned with time to stop (at %.2f m)" % r[1])
	# side by side, 0.8 m apart, same direction
	r = _walk(Vector3(0, 0, 0), Vector3(0, 0, -1.0), Vector3(0.8, 0, 0), Vector3(0, 0, -1.0), 3.0)
	check(not r[0], "walking side by side 0.8 m apart: no warning")
	# passing 1 m apart in opposite directions
	r = _walk(Vector3(0, 0, 0), Vector3(0, 0, -1.0), Vector3(1.0, 0, -4), Vector3(0, 0, 1.0), 4.0)
	check(not r[0], "passing 1 m apart: no warning")
	# crossing paths at right angles, missing by 1.5 m
	r = _walk(Vector3(0, 0, 0), Vector3(0, 0, -1.0), Vector3(-3, 0, -1.5), Vector3(1.0, 0, 0), 4.0)
	check(not r[0], "crossing paths with a 1.5 m gap: no warning")
	# crossing paths that would collide
	r = _walk(Vector3(0, 0, 0), Vector3(0, 0, -1.0), Vector3(-3, 0, -3), Vector3(1.0, 0, 0), 3.2)
	check(r[0] and r[1] >= 0.8, "crossing paths that would meet: warned at %.2f m" % r[1])
	# standing 0.6 m apart, talking
	r = _walk(Vector3.ZERO, Vector3.ZERO, Vector3(0.6, 0, 0), Vector3.ZERO, 2.0)
	check(not r[0], "standing 0.6 m apart: no warning")
	# standing 0.4 m apart
	r = _walk(Vector3.ZERO, Vector3.ZERO, Vector3(0.4, 0, 0), Vector3.ZERO, 1.0)
	check(r[0], "standing 0.4 m apart: warned")

	print("proximity: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
