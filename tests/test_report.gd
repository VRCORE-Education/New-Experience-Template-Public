extends SceneTree
## godot --headless --path . -s tests/test_report.gd
## The teacher's end-of-class report (ClassReport, the "report" system every game gets): it counts each student's
## minutes and what they did in each scene, two Sims fed the same log agree (one digest), the starter example's words
## and class line come through the game's hooks, a student who picks nothing up for a whole scene gets a teacher's
## note, a student's own things are counted on their own headset only, the report is final once the class reaches
## the last scene, and every line it writes fits well inside one analytics line.
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _both(sims: Array, seat: int, kind: String, data: Dictionary) -> void:
	data["seat"] = seat
	for s in sims:
		s._on_client_event(seat, kind, data.duplicate())

func _steps(sims: Array, n: int) -> void:
	for i in n:
		for s in sims:
			s.core_step(0.1)

func _run() -> void:
	load("res://scripts/game/starter_example.gd").for_tests()   # the example, whatever the game is
	var net: Node = root.get_node("Net")
	net.core = true
	net.my_seat = 1
	net.players = {}
	for seat in range(1, 5):
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	var game: GDScript = load("res://scripts/game/game.gd")
	var report: GDScript = load("res://scripts/foundation/class_report.gd")
	var sims := []
	for n in 2:
		var s: Node = load("res://scripts/foundation/sim.gd").new()
		root.add_child(s)
		s.install_systems()
		sims.append(s)
	load("res://scripts/game/starter_baskets.gd").install_hooks()   # the starter's words, set here so this test still runs in a game that drops them
	await process_frame
	var basket: Vector2 = load("res://scripts/game/starter_example.gd").basket()
	_steps(sims, 50)   # five seconds in the lobby: not in the report
	for s in sims:
		s.set_scene("play")
	_steps(sims, 10)
	# seat 1 brings three blocks, seat 2 picks one up and puts it down, seat 3 does nothing, seat 4 leaves early
	for k in 3:
		_both(sims, 1, "grab", {"id": "block_0_%d" % k, "hand": 1.0})
		_both(sims, 1, "drop", {"id": "block_0_%d" % k, "p": [basket.x, 0.0, basket.y, 0.0]})
	_both(sims, 1, "wave", {})
	_both(sims, 2, "grab", {"id": "block_1_0", "hand": 0.0})
	_both(sims, 2, "drop", {"id": "block_1_0", "p": [2.0, 0.0, 2.0, 0.0]})
	report.my_own = {"play": ["lens_0", "lens_1"]}   # seat 1's headset saw its student hold two of their own things
	_both(sims, 2, "own_held", {"id": "lens_3"})     # a laptop hears another student's
	_steps(sims, 3000)   # five minutes
	net.players.erase(4)
	_steps(sims, 1800)
	check(sims[0].digest() == sims[1].digest(), "two Sims fed the same log agree (%s)" % sims[0].digest())
	var r: Node = sims[0].system("report")
	var one: Dictionary = r.student_report(1)
	print("  seat 1: ", one.lines)
	check(str(one.lines[0]).begins_with("Free roam (8 min): mostly carried blocks to the basket"), "seat 1's line says what they did, in the game's words")
	check(str(one.lines[0]).contains("also worked with the wave"), "and what they did second, in plain words when the game gave none")
	check(str(one.lines[0]).contains("held 2 objects of their own"), "and their own things, from their own headset")
	var two: Dictionary = r.student_report(2)
	print("  seat 2: ", two.lines)
	check(str(two.lines[0]).contains("mostly carried blocks") and not str(two.lines[0]).contains("also"),
		"putting a thing down doesn't count twice (%s)" % two.lines[0])
	net.core = false   # a laptop writes everyone's: it has every student's own things from their events
	check(str(r.student_report(2).lines[0]).contains("held 1 object of their own"), "a laptop counts another student's own things")
	net.core = true
	var three: Dictionary = r.student_report(3)
	check(str(three.lines[0]).contains("watched and explored") and str(three.note).contains("Free roam"),
		"a student who picked nothing up gets a teacher's note (%s)" % three.note)
	check(str(one.note) == "", "a busy student gets no note")
	var four: Dictionary = r.student_report(4)
	check(str(four.lines[0]).contains("(5 min)"), "a student who left counts only the minutes they were there (%s)" % four.lines[0])
	var c: Dictionary = r.class_report()
	print("  class: ", c.title, " / ", c.subtitle)
	for sec in c.sections:
		print("  ", sec.heading, ": ", sec.lines, "  Ask: ", sec.ask)
	check(str(c.title) == "New Experience: class report", "the title is game.json's")
	check(c.sections.size() == 1 and str(c.sections[0].lines[0]) == "The class brought 3 blocks to the basket.",
		"the class's line comes from the starter example's hook")
	check(str(c.sections[0].ask).contains("share out the tables"), "and its question for the class talk")
	check(str(c.subtitle).contains("4 students") and str(c.subtitle).contains(" of ") and not bool(c.final),
		"every student who came is counted, and the report isn't final yet (%s)" % c.subtitle)
	check(int(c.game.get("brought", 0)) == 3, "the game's own numbers are kept")
	var j := JSON.stringify(c).length()
	var big := 0
	for seat in range(1, 41):
		big = maxi(big, JSON.stringify(r.student_report(seat)).length())
	check(j < 16000 and big < 4000, "a report line fits easily in one analytics line (class %d bytes)" % j)
	for s in sims:
		s.set_scene("wrap")
	check(bool(r.final) and bool(sims[1].system("report").final), "the report is final once the class reaches the last scene")
	check(r.class_report().sections.size() == 2, "and the wrap-up is in it")
	check(sims[0].digest() == sims[1].digest(), "and the two Sims still agree")
	game.shutdown()
	net.core = false
	net.players = {}
	print("report: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
