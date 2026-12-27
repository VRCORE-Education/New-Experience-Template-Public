extends SceneTree
## godot --headless --path . -s tests/test_throw.gd
## Throwing (GrabSystem.fly, GrabHands): 40 headsets fed the same log of throws agree on every landing spot, every
## break and the whole state; a throw is softly capped in speed, stops at the gym's walls, drops beside a table it
## flies into, can be caught, and is made to fall short of a classmate's head. The starter example's block thrown
## into the basket counts when it lands there, not when it leaves the hand (the game's rule hears every landing).
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

const HEADSETS := 40

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

## An event as it comes back from the group log: JSON text, so every number is a float.
func _logged(d: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(d))

func _run() -> void:
	load("res://scripts/game/starter_example.gd").for_tests()   # the example, whatever the game is
	var net: Node = root.get_node("Net")
	net.core = true
	net.my_seat = 1
	net.players = {}
	for seat in range(1, HEADSETS + 1):
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	var sim_script: GDScript = load("res://scripts/foundation/sim.gd")
	var grab_script: GDScript = load("res://scripts/foundation/grab_system.gd")
	var hands_script: GDScript = load("res://scripts/foundation/grab_hands.gd")
	var game: GDScript = load("res://scripts/game/game.gd")
	var GS: GDScript = grab_script

	# ---------------------------------------------------------------- the flight itself, on its own
	var floor_only := Callable()
	var fl: Dictionary = GS.fly(Vector3(0, 1.2, 0), Vector3(0, 2, 3), "stay", floor_only)
	var t_up := 2.0 / 9.8
	check(absf(GS.at(fl, t_up).y - (1.2 + 2.0 * t_up - 0.5 * 9.8 * t_up * t_up)) < 1e-6, "a flight follows the arc of a thrown thing")
	check(absf((fl.land as Vector3).y) < 1e-9 and (fl.land as Vector3).z > 2.0 and (fl.land as Vector3).z < 2.4,
		"and lands on the floor about 2 m away (%s after %.2f s)" % [fl.land, fl.dur])
	var hard: Vector3 = GS.soft_speed(Vector3(0, 0, 20))
	check(GS.soft_speed(Vector3(2, 0, 0)) == Vector3(2, 0, 0), "a gentle toss flies as thrown")
	check(hard.length() <= GS.MAX_SPEED + 1e-6 and hard.length() > GS.SOFT_CAP, "a very hard throw is capped at %.1f m/s (%.2f)" % [GS.MAX_SPEED, hard.length()])
	var wall: Dictionary = GS.fly(Vector3(0, 1.2, 7.5), Vector3(0, 1, 4.5), "stay", floor_only)
	check(absf((wall.land as Vector3).z) <= 9.0 - GS.EDGE + 1e-6, "a throw at the gym's end wall stops there and drops (%s)" % [wall.land])
	var bounce: Dictionary = GS.fly(Vector3(0, 1.2, 0), Vector3(0, 0, 2), "bounce", floor_only)
	var plain: Dictionary = GS.fly(Vector3(0, 1.2, 0), Vector3(0, 0, 2), "stay", floor_only)
	check((bounce.segs as Array).size() > 1 and (bounce.land as Vector3).z > (plain.land as Vector3).z + 0.2,
		"a bouncing thing hops on past where a plain one rests (%.2f m against %.2f m)" % [(bounce.land as Vector3).z, (plain.land as Vector3).z])
	var table := func(p: Vector2, from_y: float) -> float:
		return 0.75 if absf(p.x) < 0.5 and absf(p.y - 2.0) < 0.5 and from_y >= 0.7 else -1.0
	var onto: Dictionary = GS.fly(Vector3(0, 1.2, 0), Vector3(0, 1, 4), "stay", table)
	check(absf((onto.land as Vector3).y - 0.75) < 1e-6, "a throw that comes down over a table lands on it (%s)" % [onto.land])
	var side: Dictionary = GS.fly(Vector3(0, 0.4, 0.5), Vector3(0, 0, 3), "stay", table)
	check(absf((side.land as Vector3).y) < 1e-6 and (side.land as Vector3).z < 1.5 + 1e-6,
		"one thrown low into the table's side drops beside it, not through it (%s)" % [side.land])
	# a classmate's head 1.5 m in front at 1.5 m up, right in the way of a flat throw
	var heads := [[Vector3(0, 1.5, 1.5), 0.0]]
	check(hands_script.hits_head(GS.fly(Vector3(0, 1.4, 0), Vector3(0, 0.5, 4), "stay", floor_only), heads),
		"a flat throw at a classmate's face is seen coming")
	check(not hands_script.hits_head(GS.fly(Vector3(0, 1.4, 0), Vector3(0, 0.5, 4) * 0.49, "stay", floor_only), heads),
		"and a slower one falls short of them")
	check(not hands_script.hits_head(GS.fly(Vector3(0, 1.0, 0), Vector3(0, 0, 4), "stay", floor_only), [[Vector3(3, 1.5, 0), 0.0]]),
		"a throw past a classmate to one side is fine")

	# ---------------------------------------------------------------- 40 headsets, one log
	var sims: Array = []
	for k in HEADSETS:
		var s: Node = sim_script.new()
		root.add_child(s)
		s.install_systems()   # as main.gd does: the foundation's systems, the game's, the report
		sims.append(s)
	load("res://scripts/game/starter_baskets.gd").install_hooks()   # the starter's words, set here so this test still runs in a game that drops them
	GS.set_landing("test_ball_", "bounce")
	GS.set_landing("test_plate_", "break", 3.0, 2.0)
	GS.set_landing("test_egg_", "splat", 2.0, 3.0, true)
	var lob := "block_0_1"   # the starter example's block, lobbed into its basket
	var landings := {}   # id -> where it came down, on the first headset
	sims[0].system("grab").landed.connect(func(_seat: int, id: String, p: Array, _speed: float, _how: String) -> void:
		landings[id] = p)
	var events: Array = []   # [step, seat, kind, data]
	# every student throws something, from all over the gym, in every direction, some very hard
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for seat in range(1, HEADSETS + 1):
		var kind: String = ["ball", "plate", "egg", "block"][seat % 4]
		var id := "test_%s_%d" % [kind, seat]
		var at := 5 + seat % 10
		var f := [snappedf(r.randf_range(-5.5, 5.5), 0.001), snappedf(r.randf_range(0.6, 1.5), 0.001), snappedf(r.randf_range(-8.5, 8.5), 0.001), snappedf(r.randf_range(-3, 3), 0.001)]
		var v := [snappedf(r.randf_range(-5, 5), 0.001), snappedf(r.randf_range(-1, 4), 0.001), snappedf(r.randf_range(-5, 5), 0.001)]
		events.append([at, seat, "grab", {"id": id, "hand": seat % 2}])
		events.append([at + 2, seat, "drop", {"id": id, "f": f, "v": v}])
	# seat 1 lobs a block into the basket from 1.5 m away; seat 2 tosses one gently straight up and seat 3 catches it
	var basket: Vector2 = load("res://scripts/game/starter_example.gd").basket()
	var lob_v := Vector3(0, 2.0, 0)
	var lob_from := Vector3(basket.x, 1.1, basket.y + 1.5)
	# a flat-out speed toward the basket that comes down on it: it flies 1.5 m while up at 2 m/s and back down past 1.1 m
	var lob_t := (2.0 + sqrt(4.0 + 2.0 * 9.8 * 1.1)) / 9.8
	lob_v.z = -1.5 / lob_t
	events.append([30, 1, "grab", {"id": lob, "hand": 1}])
	events.append([32, 1, "drop", {"id": lob, "f": [lob_from.x, lob_from.y, lob_from.z, 0.0], "v": [lob_v.x, lob_v.y, snappedf(lob_v.z, 0.001)]}])
	events.append([30, 2, "grab", {"id": "test_block_catch", "hand": 0}])
	events.append([32, 2, "drop", {"id": "test_block_catch", "f": [2.0, 1.2, 2.0, 0.0], "v": [0.0, 3.0, 0.0]}])
	events.append([35, 3, "grab", {"id": "test_block_catch", "hand": 1}])   # caught by seat 3, mid-air
	# junk: a thrown thing nobody holds, and a huge speed
	events.append([40, 4, "drop", {"id": "test_block_none", "f": [0, 1, 0, 0], "v": [0, 0, 3]}])
	events.append([41, 5, "grab", {"id": "test_block_fast", "hand": 0}])
	events.append([42, 5, "drop", {"id": "test_block_fast", "f": [0, 1, 0, 0], "v": [0, 0, 900]}])
	var brought_before := -1
	var mid_flight := {}   # the lobbed block's state part-way through its flight
	for i in 120:
		for s in sims:
			for e: Array in events:
				if int(e[0]) != i:
					continue
				if str(e[2]) == "control":
					s.core_control(e[3])
				else:
					s._on_client_event(int(e[1]), str(e[2]), _logged((e[3] as Dictionary).merged({"seat": e[1]})))
			s.core_step(0.1)
		if i == 32:
			brought_before = int(sims[0].system("starter").brought)
			mid_flight = sims[0].system("grab").flying.duplicate(true)
	var ga: Node = sims[0].system("grab")
	var digests := {}
	var states := {}
	for s in sims:
		digests[s.digest()] = true
		states[JSON.stringify(s.system("grab").state())] = true
	check(digests.size() == 1, "all %d headsets agree on the whole class's state after %d throws (%d digest)" % [HEADSETS, HEADSETS + 3, digests.size()])
	check(states.size() == 1, "and on where every thrown thing landed, and what broke (%d version)" % states.size())
	var landed := 0
	for seat in range(1, HEADSETS + 1):
		var id := "test_%s_%d" % [["ball", "plate", "egg", "block"][seat % 4], seat]
		var p: Array = landings.get(id, [])
		if p.size() == 4 and absf(float(p[0])) <= 6.0 and absf(float(p[2])) <= 9.0:
			landed += 1
	check(landed == HEADSETS, "every throw came down inside the gym (%d of %d)" % [landed, HEADSETS])
	check(ga.flying.is_empty(), "nothing is still in the air")
	check(mid_flight.has(lob), "a lobbed block is in the air for a moment before it lands")
	var brought := int(sims[0].system("starter").brought)
	check(brought_before == 0 and brought == 1,
		"and counts in the basket when it lands there, not when it leaves the hand (%d then %d)" % [brought_before, brought])
	check(ga.held.get("test_block_catch", []) == [3, 1], "a thing tossed up can be caught out of the air (%s)" % [ga.held.get("test_block_catch")])
	check(not ga.placed.has("test_block_none"), "a throw of something nobody held is ignored")
	var fast: Array = ga.placed.get("test_block_fast", [])
	check(fast.size() == 4 and absf(float(fast[2])) < 3.5, "a throw sent at 900 m/s still lands within a few metres (%s)" % [fast])
	var broke := 0
	for s in sims:
		broke += s.system("grab").breaks
	check(broke % HEADSETS == 0 and broke > 0, "every headset broke the same plates and eggs (%d each)" % (broke / HEADSETS))
	check(ga.gone.is_empty(), "and each was whole at home again a few seconds later")
	game.shutdown()
	for s in sims:
		s.queue_free()
	net.core = false
	net.players = {}
	print("throw: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
