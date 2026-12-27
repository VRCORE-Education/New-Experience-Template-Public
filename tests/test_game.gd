extends SceneTree
## godot --headless --path . -s tests/test_game.gd
## The shared rules a class runs (the foundation's GrabSystem plus everything Game.install_sim adds) agree with
## themselves: two Sims fed the same log give the same digest. Also checks the picking-up rules: the first grab in
## the log wins, a held thing can't be taken, a drop lands where it was let go, a student who leaves lets go, and
## the starter example counts a block brought to the basket. Then the class's choices from the Play tab (8 Dec 2026):
## a teacher headset, narration, play area, a scene's one-tap button, each student's task list. Copy this test's
## shape for every new SimSystem.
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _run() -> void:
	load("res://scripts/game/starter_example.gd").for_tests()   # the example, whatever the game is
	var net: Node = root.get_node("Net")
	net.core = true          # as under Core Launcher: nothing steps by itself, the log steps it
	net.my_seat = 1
	net.players = {}
	for seat in [1, 2, 3]:
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	var sim_script: GDScript = load("res://scripts/foundation/sim.gd")
	var game: GDScript = load("res://scripts/game/game.gd")
	var a: Node = sim_script.new()
	var b: Node = sim_script.new()
	for s in [a, b]:
		root.add_child(s)
		s.install_systems()   # as main.gd does: the foundation's systems, the game's, the report
	await process_frame
	var basket: Vector2 = load("res://scripts/game/starter_example.gd").basket()
	for i in 40:
		for s in [a, b]:
			if i == 2:   # two students grab the same block in one step: the first in the log gets it
				s._on_client_event(1, "grab", {"seat": 1, "id": "block_0_0", "hand": 1.0})   # numbers come back as floats from the log
				s._on_client_event(2, "grab", {"seat": 2, "id": "block_0_0", "hand": 0})
				s._on_client_event(2, "grab", {"seat": 2, "id": "block_1_2", "hand": 0})
			if i == 4:   # seat 2 can't drop what seat 1 holds; seat 1 drops it on a table
				s._on_client_event(2, "drop", {"seat": 2, "id": "block_0_0", "p": [0, 0, 0, 0]})
				s._on_client_event(1, "drop", {"seat": 1, "id": "block_0_0", "p": [3.5, 0.7, 4.0, 1.25]})
			if i == 6:   # seat 2 walks block_1_2 to the basket
				s._on_client_event(2, "drop", {"seat": 2, "id": "block_1_2", "p": [basket.x + 0.1, 0.0, basket.y, 0.0]})
			if i == 8:
				s._on_client_event(3, "grab", {"seat": 3, "id": "block_2_1", "hand": 0})
			if i == 9:   # a junk id and an over-long one are ignored
				s._on_client_event(3, "grab", {"seat": 3, "id": "", "hand": 1})
				s._on_client_event(3, "grab", {"seat": 3, "id": "x".repeat(200), "hand": 1})
			if i == 10:
				net.players.erase(3)   # seat 3 leaves holding block_2_1
			s.core_step(0.1)
	var ga: Node = a.system("grab")
	check(not ga.held.has("block_0_0") and ga.placed.get("block_0_0", []) == [3.5, 0.7, 4.0, 1.25], "first grab wins, only the holder can drop it, and it rests where it was let go (%s)" % [ga.placed])
	check(not ga.held.has("block_2_1"), "a student who leaves lets go of what they held (%s)" % [ga.held])
	check(ga.held.size() == 0, "nothing junk is held (%s)" % [ga.held])
	var st: Dictionary = a.system("starter").state()
	check(st.get("brought", 0) == 1 and not ga.placed.has("block_1_2"), "a block let go over the basket counts and goes home (%s)" % [st])
	check(a.digest() == b.digest(), "two Sims with the foundation's and the game's systems agree (%s, %s)" % [a.digest(), b.digest()])
	check(JSON.stringify(a.state()) == JSON.stringify(b.state()), "the two states are the same text")
	_class_choices(a, b, game)
	game.shutdown()
	net.core = false
	net.players = {}
	print("game: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

## The Play tab's class choices and the task list, on both Sims through the same controls (as the log would bring them).
func _class_choices(a: Node, b: Node, game: GDScript) -> void:
	var area: GDScript = load("res://scripts/foundation/play_area.gd")
	var tl: GDScript = load("res://scripts/foundation/task_list.gd")
	var menu: GDScript = load("res://scripts/foundation/teacher_menu.gd")
	var view: GDScript = load("res://scripts/foundation/task_view.gd")
	var pics: GDScript = load("res://scripts/foundation/pictures.gd")
	var both := func(c: Dictionary):
		for s in [a, b]:
			s.core_control(c)
			s.core_step(0.1)
	# tasks, in the play scene: seat 2 picks up a block and brings it (both tasks), seat 1 only picks one up
	var basket: Vector2 = load("res://scripts/game/starter_example.gd").basket()
	for s in [a, b]:
		s.set_scene("play")
		s._on_client_event(2, "grab", {"seat": 2, "id": "block_1_2", "hand": 0})
		s._on_client_event(2, "drop", {"seat": 2, "id": "block_1_2", "p": [basket.x, 0.0, basket.y, 0.0]})
		s._on_client_event(1, "grab", {"seat": 1, "id": "block_0_0", "hand": 1})
		s.core_step(0.1)
	var tasks: Node = a.system("tasks")
	check(tasks.done_by(2) == ["pick_block", "bring_block"] and tasks.all_done(2), "seat 2 ticked both of its tasks (%s)" % [tasks.ticks])
	check(tasks.done_by(1) == ["pick_block"] and not tasks.all_done(1), "seat 1 ticked only the first (%s)" % [tasks.done_by(1)])
	check(not tasks.tick(1, "pick_block") and not tasks.tick(1, "made_up"), "a task ticks once, and only one on the list")
	check(view.text_for("play", ["pick_block"]) == "Done: Pick up a block\nBring a block to the basket", "the wrist's list marks the done one")
	# a teacher: the Play tab's picker sends "on" to the headsets picked
	both.call({"kind": "setting_teacher", "id": "on", "players": [3.0]})
	check(a.is_teacher(3) and b.is_teacher(3) and not 3 in a.students(), "seat 3 is a teacher on both, and not a student")
	check(not a.system("tasks").tick(3, "pick_block"), "a teacher has no task list")
	both.call({"kind": "setting_teacher", "id": "off", "players": []})
	check(a.teachers.is_empty(), "off to nobody in particular clears every teacher")
	both.call({"kind": "setting_teacher", "id": "on", "players": [3.0]})
	# a teacher's hand menu asks through the log; a student's ask is ignored
	a._on_client_event(2, "teacher", {"seat": 2, "ask": "pause"})
	check(not a.paused, "a student can't pause the class")
	for s in [a, b]:
		s._on_client_event(3, "teacher", {"seat": 3, "ask": "pause"})
	check(a.paused and b.paused, "the teacher's menu pauses the class on both")
	for s in [a, b]:
		s._on_client_event(3, "teacher", {"seat": 3, "ask": "pause"})
	var items: Array = menu.buttons_for({"paused": false}, "play")
	check(items.map(func(x): return str(x.get("id", x.ask))) == ["pause", "chime", "save_screenshots", "send_blocks_home"],
		"the teacher's menu: pause, chime and the play scene's buttons (%s)" % [items])
	check(menu.buttons_for({"paused": true}, "lobby").size() == 3, "the lobby has no Send the blocks home")
	# a scene's button: only in its scene
	var ga: Node = a.system("grab")
	for s in [a, b]:
		s._on_client_event(1, "drop", {"seat": 1, "id": "block_0_0", "p": [1.0, 0.0, 1.0, 0.0]})
		s.core_step(0.1)
	check(ga.placed.has("block_0_0"), "a block lies on the floor")
	a.set_scene("lobby"); b.set_scene("lobby")
	both.call({"kind": "action", "id": "send_blocks_home", "players": []})
	check(ga.placed.has("block_0_0"), "Send the blocks home does nothing outside its scene")
	a.set_scene("play"); b.set_scene("play")
	var fired := []
	a.action_fired.connect(func(id: String, _p: Array): fired.append(id))
	both.call({"kind": "action", "id": "send_blocks_home", "players": []})
	check(ga.placed.is_empty() and fired == ["send_blocks_home"], "in its scene it sends every block home (%s)" % [ga.placed])
	both.call({"kind": "action", "id": "made_up", "players": []})
	check(fired.size() == 1, "a button the game doesn't have is ignored")
	# narration and the play area
	both.call({"kind": "setting_narration", "id": "off", "players": []})
	both.call({"kind": "setting_play_area", "id": "small", "players": []})
	check(not a.narration and a.play_area == "small" and area.current == "small", "narration off, small play area")
	var f: Dictionary = ga.fly(Vector3(0, 1.2, 0), Vector3(9, 2, 0), "rest", Callable())
	var land: Vector3 = f.land
	check(land.x <= 3.0 + 0.001, "a throw stops at the small area's edge (lands at x %.2f)" % land.x)
	check(area.inside(Vector3(2.5, 0, -2.5)) and not area.inside(Vector3(4, 0, 0)), "PlayArea.inside follows the size")
	# made smaller with things lying about: what is now past the edge goes home, the rest stays
	both.call({"kind": "setting_play_area", "id": "large", "players": []})
	for s in [a, b]:
		for id in {"block_0_0": 5.0, "block_0_1": 1.0}:
			s._on_client_event(1, "grab", {"seat": 1, "id": id, "hand": 1})
			s._on_client_event(1, "drop", {"seat": 1, "id": id, "p": [{"block_0_0": 5.0, "block_0_1": 1.0}[id], 0.0, 1.0, 0.0]})
	check(ga.placed.has("block_0_0") and ga.placed.has("block_0_1"), "two blocks lie on the gym floor")
	both.call({"kind": "setting_play_area", "id": "small", "players": []})
	check(not ga.placed.has("block_0_0") and ga.placed.has("block_0_1"), "a smaller area sends home what lies past its edge, and only that")
	both.call({"kind": "setting_play_area", "id": "large", "players": []})
	check(a.digest() == b.digest(), "two Sims agree after the class's choices (%s, %s)" % [a.digest(), b.digest()])
	check(str(a.state().get("players")) == "2", "the state counts students, not the teacher (%s)" % a.state().get("players"))
	check(pics.file_name({"year": 2026, "month": 12, "day": 8, "hour": 9, "minute": 5, "second": 3}, "play", 4)
		== "2026-12-08_090503_play_seat4.png", "a picture's file name: when, scene and seat, never a name")
	tl.clear_hooks()
	area.clear()
