extends SceneTree
## Direct touch is pure panel-local geometry and per-hand state. The real rendered hand's index-tip contract
## is checked separately, without treating its controller-driven animation as tracked finger articulation.

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _run() -> void:
	var script: GDScript = load("res://scripts/foundation/avatar_keyboard_touch.gd")
	var touch: RefCounted = script.new()
	var keys := {"A": Rect2(-0.10, -0.05, 0.08, 0.10), "B": Rect2(0.02, -0.05, 0.08, 0.10)}
	var bounds := Rect2(-0.10, -0.05, 0.20, 0.10)
	touch.configure(keys, bounds)
	var r: Dictionary = touch.update(0, Vector3(-0.06, 0, 0.16), true)
	check(r.mode == "laser" and r.pressed == "", "outside six inches a hand starts in laser mode without typing")
	r = touch.update(0, Vector3(-0.06, 0, 0.1524), true)
	check(r.mode == "touch" and r.hover == "A" and r.pressed == "", "six inches enters touch mode and hovering does not press")
	r = touch.update(0, Vector3(-0.06, 0, 0.19), true)
	check(r.mode == "touch", "touch mode persists inside the twenty centimetre exit boundary")
	r = touch.update(0, Vector3(-0.06, 0, 0.20), true)
	check(r.mode == "touch", "touch mode includes an exactly twenty centimetre exit-boundary sample")
	r = touch.update(0, Vector3(-0.06, 0, 0.201), true)
	check(r.mode == "laser" and r.held == "", "withdrawing beyond twenty centimetres restores laser mode")
	r = touch.update(0, Vector3(-0.06, 0, 0.18), true)
	check(r.mode == "laser", "the hysteresis band does not reenter touch mode until six inches")
	check(is_equal_approx(script.distance_to_surface(Vector3(0.19, 0.17, 0), bounds), 0.15)
		and script.distance_to_surface(Vector3(0.26, 0, 0), bounds) > script.ENTER_DISTANCE,
		"proximity measures the nearest keyboard corner and edge rather than the infinite board plane")
	r = touch.update(1, Vector3(0.26, 0, 0), true)
	check(r.mode == "laser", "a hand beside the finite keyboard stays in laser mode")

	touch.clear()
	touch.update(0, Vector3(-0.06, 0, 0.08), true)
	r = touch.update(0, Vector3(-0.06, 0, -0.005), true)
	check(r.mode == "touch" and r.pressed == "A" and r.held == "A", "one push from the front across the key plane presses the crossed key")
	var hold_quiet := true
	for i in 180:
		r = touch.update(0, Vector3(-0.06, 0, -0.005), true)
		hold_quiet = hold_quiet and r.pressed == "" and r.held == "A"
	check(hold_quiet, "holding a key for many frames never repeats it")
	r = touch.update(0, Vector3(0.06, 0, -0.005), true)
	check(r.pressed == "" and r.held == "A" and r.hover == "A", "sliding a pushed hand onto a neighbouring key does not type it")
	touch.update(0, Vector3(0.06, 0, 0.01), true)
	r = touch.update(0, Vector3(0.06, 0, -0.005), true)
	check(r.pressed == "", "small front-surface jitter does not release a held push")
	touch.update(0, Vector3(0.06, 0, 0.025), true)
	r = touch.update(0, Vector3(0.06, 0, -0.005), true)
	check(r.pressed == "B", "withdrawing twenty-five millimetres rearms the next deliberate push")

	touch.clear()
	touch.update(0, Vector3(-0.06, 0, -0.05), true)
	r = touch.update(0, Vector3(-0.06, 0, 0.005), true)
	var behind_safe: bool = r.pressed == ""
	r = touch.update(0, Vector3(-0.06, 0, -0.005), true)
	behind_safe = behind_safe and r.pressed == ""
	check(behind_safe, "approaching from behind and wobbling through the plane cannot type")
	touch.update(0, Vector3(-0.06, 0, 0.04), true)
	r = touch.update(0, Vector3(-0.06, 0, -0.005), true)
	check(r.pressed == "A", "a rejected behind-plane approach works after withdrawing to the front and pushing afresh")

	touch.clear()
	touch.update(0, Vector3(-0.06, 0, 0.08), true)
	touch.update(0, Vector3(-0.06, 0, -0.005), true)
	r = touch.update(0, Vector3(-0.06, 0, -0.005), false)
	check(not r.valid and not r.near and r.pressed == "" and r.held == "", "tracking loss clears the hand's held press and mode")
	r = touch.update(0, Vector3(-0.06, 0, -0.005), true)
	check(r.pressed == "" and r.held == "", "tracking recovery inside a key cannot resurrect its old press")
	touch.update(0, Vector3(-0.06, 0, 0.03), true)
	r = touch.update(0, Vector3(-0.06, 0, -0.005), true)
	check(r.pressed == "A", "tracking recovery requires and accepts a fresh front approach")
	r = touch.update(0, Vector3(NAN, 0, 0), true)
	check(not r.valid and not r.near and r.pressed == "", "non-finite tracking coordinates are invalid and reset the hand")

	touch.clear()
	touch.update("left", Vector3(-0.06, 0, 0.06), true)
	touch.update("right", Vector3(0.06, 0, 0.06), true)
	var left: Dictionary = touch.update("left", Vector3(-0.06, 0, -0.005), true)
	var right: Dictionary = touch.update("right", Vector3(0.06, 0, -0.005), true)
	check(left.pressed == "A" and right.pressed == "B", "both hands may independently press different keys on the same frame")
	touch.reset("left")
	right = touch.update("right", Vector3(0.06, 0, -0.005), true)
	check(right.held == "B" and right.pressed == "", "resetting one hand leaves the other hand's push held")
	left = touch.update("left", Vector3(-0.06, 0, 0.30), true)
	check(left.mode == "laser" and right.mode == "touch", "one distant hand may use a laser while the other remains in touch mode")

	touch.clear()
	touch.update(0, Vector3(0, 0, 0.05), true)
	r = touch.update(0, Vector3(0, 0, -0.005), true)
	var gap_safe: bool = r.pressed == ""
	r = touch.update(0, Vector3(0.06, 0, -0.005), true)
	check(gap_safe and r.pressed == "", "a push through a key gap does not type a neighbour while the hand remains down")
	touch.clear()
	touch.update(0, Vector3(-0.06, 0, 0.06), true)
	r = touch.update(0, Vector3(0.03, 0, -0.12), true)
	check(r.pressed == "A", "a diagonal push chooses its plane-crossing key rather than the key under its end sample")
	touch.clear()
	touch.update(0, Vector3(-0.06, 0, 0.30), true)
	r = touch.update(0, Vector3(-0.06, 0, -0.05), true)
	check(r.mode == "touch" and r.pressed == "A", "a fast front approach cannot skip the near band and miss a valid key-plane crossing")
	touch.update(0, Vector3(-0.06, 0, -0.05), false)
	touch.update(0, Vector3(-0.06, 0, 0.01), true)
	r = touch.update(0, Vector3(-0.06, 0, -0.05), true)
	check(r.pressed == "", "tracking loss during a fast push still requires a full fresh release before typing again")
	touch.configure(keys, bounds, 0.04)
	touch.update(0, Vector3(-0.06, 0, 0.08), true)
	r = touch.update(0, Vector3(-0.06, 0, 0.035), true)
	check(r.pressed == "A", "keys may declare a front contact plane in front of the board origin")
	touch.configure(keys, bounds, 0.04)
	r = touch.update(0, Vector3(-0.06, 0, 0.035), true)
	check(r.pressed == "", "reconfiguring or relocating the keyboard cancels all pending approaches")

	_test_rendered_tip_contract()
	print("avatar_touch: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

func _test_rendered_tip_contract() -> void:
	var found := true
	for side in ["L", "R"]:
		var model: Node3D = load("res://addons/godot-xr-tools/hands/model/Hand_Nails_low_%s.gltf" % side).instantiate()
		var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty():
			found = false
		else:
			var skeleton: Skeleton3D = skeletons[0]
			found = found and skeleton.find_bone("Index_Tip_" + side) >= 0
		model.free()
	check(found, "both rendered controller hands expose an animated Index_Tip bone for visible fingertip contact")
