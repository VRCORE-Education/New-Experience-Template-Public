extends SceneTree
## godot --headless --path . -s tests/test_sim.gd
## The shared rules agree with themselves: two Sims fed the same log, step by step as Core Launcher feeds every
## headset, reach the same state and the same digest; a Sim fed one different event does not. Also checks pause,
## scenes, the space switch, joins, seeded random numbers and that state() carries each system's state.
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _run() -> void:
	load("res://scripts/game/starter_example.gd").for_tests()   # its scenes, whatever the game's are
	var net: Node = root.get_node("Net")
	net.core = true          # as under Core Launcher: nothing steps by itself, the log steps it
	net.my_seat = 1
	net.players = {}
	for seat in [1, 2, 3]:
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	var sim_script: GDScript = load("res://scripts/foundation/sim.gd")
	var counter: GDScript = load("res://tests/counter_system.gd")
	var a: Node = sim_script.new()
	var b: Node = sim_script.new()
	var c: Node = sim_script.new()
	for s in [a, b, c]:
		root.add_child(s)
		s.add_system("counter", counter.new())
	await process_frame
	check(a.scene == "lobby", "starts in the first scene from game.json (got %s)" % a.scene)
	# The same log for a and b; c gets one tap more, from seat 3 at step 25.
	for i in 60:
		var log: Array = []
		if i in [3, 4, 12, 30]:
			log.append(["event", 1 + i % 3, "tap"])
		if i == 10:
			log.append(["control", {"core": "control", "kind": "activity", "id": "pause", "players": []}])
		if i == 15:
			log.append(["control", {"core": "control", "kind": "activity", "id": "", "players": []}])
		if i == 20:
			log.append(["control", {"core": "control", "kind": "scene", "id": "play", "players": []}])
		if i == 22:
			log.append(["control", {"core": "control", "kind": "setting_space", "id": "room", "players": []}])
		for s in [a, b, c]:
			for e in log:
				if e[0] == "event":
					var d: Dictionary = e[3].duplicate() if e.size() > 3 else {}
					d["seat"] = e[1]
					s._on_client_event(e[1], e[2], d)
				else:
					s.core_control(e[1])
			if s == c and i == 25:
				s._on_client_event(3, "tap", {"seat": 3})
			s.core_step(0.1)
	check(a.digest() == b.digest(), "two Sims fed the same log agree (%s, %s)" % [a.digest(), b.digest()])
	check(a.digest() != c.digest(), "one different event changes the digest")
	var ca: Node = a.system("counter")
	check(ca.taps.get("1", 0) == 3 and ca.taps.get("2", 0) == 1 and not ca.taps.has("3"), "taps counted per seat, paused or not: %s" % ca.taps)
	check(c.system("counter").taps.get("3", 0) == 1, "the extra tap landed in the third Sim only")
	check(ca.score == b.system("counter").score and ca.score > 0, "seeded random numbers agree (score %d)" % ca.score)
	check(is_equal_approx(a.t, 5.5), "class time stops while paused: 60 steps, 5 paused, t = %.2f" % a.t)
	check(is_equal_approx(a.scene_t, 4.0), "scene time restarts at a scene change: %.2f" % a.scene_t)
	check(a.scene == "play" and ca.scenes == ["lobby", "play"], "scene control moves the class (%s)" % [ca.scenes])
	check(a.space == "room", "the Play tab's space setting reaches the Sim")
	check(not a.state().has("hops"), "no home-room hop: nothing in the rules moves a student across the gym")
	check(ca.joined == [1, 2, 3], "joins come in seat order: %s" % [ca.joined])
	var st: Dictionary = a.state()
	check(st.has("systems") and st.systems.has("counter") and st.systems.counter.taps == ca.taps, "state() carries each system's state")
	check(JSON.stringify(a.state()) == JSON.stringify(b.state()), "the two states are the same text")
	# a scene id the Play tab doesn't list is ignored
	a.core_control({"core": "control", "kind": "scene", "id": "nowhere", "players": []})
	check(a.scene == "play", "an unknown scene id is ignored")
	a.restart()
	check(a.scene == "lobby" and a.t == 0.0 and ca.score == 0, "restart starts again")
	for s in [a, b, c]:
		s.queue_free()
	net.core = false
	net.players = {}
	await process_frame
	print("sim: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
