extends SceneTree
## godot --headless --path . -s tests/test_reset.gd
## A new start is really new, whatever went on before it. One class is left in every kind of mess and a second one is not touched. Then both start again, and from there on nothing in
## their shared rules may differ, down to the last variable of every system, until both have run on for a while.
## A game writes its own messes in _messes(). A variable that is meant to live on goes in SKIP with the reason.
##
## The usual finding: a variable somebody added to a system and forgot in its reset().

## "system.variable" -> why it may differ after a new start.
const SKIP := {}
const AFTER := 20.0       # seconds of class time both run on

var fails := 0
var a: Node        # the mess
var b: Node        # the clean one

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

## What a student's headset sends. Numbers come back from the log as floats, so they do here.
func ev(seat: int, kind: String, data := {}) -> void:
	var sent: Dictionary = JSON.parse_string(JSON.stringify(data))
	sent["seat"] = seat
	a._on_client_event(seat, kind, sent)

func net() -> Node:
	return root.get_node("Net")

func run(sims: Array, secs: float) -> void:
	for i in roundi(secs * 10.0):
		for s in sims:
			s.core_step(0.1)

## name -> what goes on in `a` before the new start. The scene is the second one of game.json ("play" here).
func _messes() -> Dictionary:
	var basket: Vector2 = load("res://scripts/game/starter_example.gd").basket()
	return {
		"blocks carried, brought and lying about": func():
			ev(1, "grab", {"id": "block_0_0", "hand": 0})
			ev(2, "grab", {"id": "block_1_0", "hand": 1})
			ev(3, "grab", {"id": "block_2_0", "hand": 1})
			run([a], 1.0)
			ev(1, "drop", {"id": "block_0_0", "p": [basket.x, 0.0, basket.y, 0.0]})
			ev(2, "drop", {"id": "block_1_0", "p": [2.0, 0.0, 1.0, 0.5]})
			run([a], 1.0),
		"a block in the air": func():
			ev(1, "grab", {"id": "block_0_1", "hand": 1})
			run([a], 0.5)
			ev(1, "drop", {"id": "block_0_1", "f": [0.0, 1.2, 0.0, 0.0], "v": [1.0, 3.0, -2.0]})
			run([a], 0.2),
		"somebody who left with a block, and paused": func():
			ev(4, "grab", {"id": "block_1_1", "hand": 0})
			run([a], 0.5)
			var them: Dictionary = net().players[4]     # the last one, because the class's report keeps the order they came in
			net().players.erase(4)
			run([a], 1.0)
			net().players[4] = them      # and came back
			run([a], 0.1)
			a.core_control({"kind": "activity", "id": "pause"})
			run([a], 2.0)
			a.core_control({"kind": "activity", "id": ""}),
		"every button of the Play tab": func():
			for x: String in a.action_ids():
				a.core_control({"kind": "action", "id": x})
				run([a], 0.3),
	}

## Everything a system remembers.
func all_of(x: Node) -> Dictionary:
	var out := {}
	for p in x.get_script().get_script_property_list():
		var v: Variant = x.get(p.name)
		if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and str(p.name) != "sim" and not v is Object and not v is Callable:
			out[p.name] = var_to_str(v)
	return out

func same(when: String) -> void:
	var bad := []
	for x: Node in a._systems:
		var y: Node = b.system(x.name)
		var ours := all_of(x)
		var clean := all_of(y)
		for k in ours:
			if ours[k] != clean[k] and not SKIP.has("%s.%s" % [x.name, k]):
				bad.append("%s.%s is %s, not %s" % [x.name, k, ours[k].left(200), clean[k].left(200)])
	check(bad.is_empty() and a.digest() == b.digest(), "%s %s" % [when, "" if bad.is_empty() else bad])

func _run() -> void:
	load("res://scripts/game/starter_example.gd").for_tests()   # the example, whatever the game is
	net().core = true          # as under Core Launcher: nothing steps by itself
	net().my_seat = 1
	var how := {"starts a new round": func(s: Node): s.start_over(), "is started again by the facilitator": func(s: Node):
		s.restart()
		s.set_scene(_scene())}
	var changed := 0
	for what: String in _messes():
		for start: String in how:
			for s in [a, b]:
				if s:
					s.queue_free()
			net().players = {}
			for seat in [1, 2, 3, 4]:
				net().players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
					"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
			a = load("res://scripts/foundation/sim.gd").new()
			b = load("res://scripts/foundation/sim.gd").new()
			for s in [a, b]:
				root.add_child(s)
				s.install_systems()
			await process_frame
			for s in [a, b]:
				s.set_scene(_scene())
			run([a, b], 0.5)
			_messes()[what].call()
			if a.digest() != b.digest():
				changed += 1
			for s in [a, b]:
				how[start].call(s)
			same("%s, and then the class %s" % [what, start])
			run([a, b], AFTER)
			same("and it goes on the same")
	check(changed == _messes().size() * how.size(), "every mess really changed something (%d)" % changed)
	load("res://scripts/game/game.gd").shutdown()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _scene() -> String:
	var ids: Array = load("res://scripts/foundation/sim.gd").scene_ids()
	return str(ids[mini(1, ids.size() - 1)])
