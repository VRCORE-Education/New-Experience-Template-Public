extends SceneTree
## godot --headless --path . -s tests/test_rounds.gd
## The rounds kit (docs/building-blocks.md): the number of players and the time limit from the Play tab, getting ready together, a
## start from a clean slate, and a floor of another size that waits for the end of a round. Two machines run the same log and agree.

const PLAN := {"x": [[-6.0, -3.0], [0.0, 0.0], [6.0, 3.0]], "z": [[-9.0, -3.0], [9.0, 3.0]], "moved": {Vector2(2, 1): Vector2(1.2, 2)}}

var fails := 0
var net: Node
var sims: Array = []
var floor_s: GDScript
var heard: Array = []

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _here(seats: Array) -> void:
	net.players = {}
	for seat in seats:
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(seat, 1.4, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}

func ev(seat: int, kind: String, data := {}) -> void:
	var sent: Dictionary = JSON.parse_string(JSON.stringify(data))     # as the class's log brings it
	sent["seat"] = seat
	for s: Node in sims:
		s._on_client_event(seat, kind, sent.duplicate(true))

func control(kind: String, id: String) -> void:
	for s: Node in sims:
		s.core_control({"kind": kind, "id": id})

func run(secs: float) -> void:
	for i in roundi(secs * 10.0):
		for s: Node in sims:
			s.core_step(0.1)

func _run() -> void:
	load("res://scripts/game/starter_example.gd").for_tests()   # the example, whatever the game is
	net = root.get_node("Net")
	net.core = true
	net.my_seat = 1
	floor_s = load("res://scripts/world/floor_plan.gd")
	floor_s.first = "big"
	floor_s.add("small", PLAN)
	_here([1, 2, 3])
	for k in 2:
		var s: Node = load("res://scripts/foundation/sim.gd").new()
		root.add_child(s)
		s.set_process(false)
		s.install_systems()
		var set_: Node = s.add_system("settings", load("res://scripts/foundation/play_settings.gd").new())
		var ready_up: Node = s.add_system("ready", load("res://scripts/foundation/ready_up.gd").new())
		ready_up.settings = set_
		set_.counts = ready_up.playing
		set_.time_up.connect(func(): ready_up.finish("time"))
		var f: Node = s.add_system("floor", load("res://scripts/world/floor_system.gd").new())
		f.busy = ready_up.playing
		ready_up.started.connect(func(): heard.append("start"))
		ready_up.finished.connect(func(how: String): heard.append(how))
		sims.append(s)
	run(0.2)
	_ready_up()
	_limit()
	_fit()
	_floor()
	await _board()
	check(sims[0].digest() == sims[1].digest(), "two machines agree on all of it")
	floor_s.clear()
	net.core = false
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _ready_up() -> void:
	var r: Node = sims[0].system("ready")
	var g: Node = sims[0].system("grab")
	ev(1, "ready", {"on": true})
	ev(2, "ready", {"on": true})
	run(6.0)
	check(not r.on and r.count_s < 0.0, "two of three are ready: nothing starts")
	ev(3, "ready", {"on": true})
	run(2.0)
	check(not r.on and r.count_s > 0.0 and r.count_s < 5.0, "all three: it counts down")
	ev(3, "ready", {"on": false})
	run(4.0)
	check(not r.on and r.count_s < 0.0, "one takes it back: it stops counting")
	ev(3, "ready", {"on": true})
	run(2.0)
	_here([1, 2])
	run(0.2)
	check(not r.on and r.count_s > 4.5, "one leaves: those who are left get the whole countdown")
	ev(1, "grab", {"id": "block_0_0", "hand": 1.0})
	check(g.holds(1, 1) == "block_0_0", "somebody is trying a block in the lobby")
	run(5.2)
	check(r.on and r.rounds == 1 and heard.count("start") == 2, "then the round starts, once on each machine")
	check(g.holds(1, 1) == "" and sims[0].t < 1.0, "from a clean slate: the block is home and the class's clock is new")
	ev(1, "ready", {"on": true})
	check(r.ready_seats.is_empty(), "nobody gets ready during a round")
	for s: Node in sims:
		s.system("ready").finish("won")
	check(not r.on and r.how == "won" and r.ready_seats.is_empty(), "over: back to getting ready")
	control("setting_players", "p3")
	ev(1, "ready", {"on": true})
	ev(2, "ready", {"on": true})
	run(6.0)
	check(not r.on and r.wanted() == 3, "set for three players, two don't start it")
	control("setting_players", "auto")
	run(5.3)
	check(r.on and r.rounds == 2, "Automatic: those who are here are enough")
	control("action", "back_to_lobby")
	check(r.on, "a button the game doesn't have in game.json does nothing")
	for s: Node in sims:
		s.system("ready").on_control("action", "back_to_lobby", [])
	check(not r.on and r.how == "stopped", "and one it has ends the round")

func _limit() -> void:
	var p: Node = sims[0].system("settings")
	var r: Node = sims[0].system("ready")
	check(p.left() == INF, "no time limit until one is picked")
	control("setting_time_limit", "m10")
	check(p.limit_s == 1800.0, "and never under half an hour")
	var used: float = p.used_s
	run(3.0)
	check(is_equal_approx(p.used_s, used), "getting ready doesn't use it up")
	for s: Node in sims:
		s.system("ready").begin()
		s.system("settings").used_s = 1799.0
	check(p.limit_s == 1800.0, "a new round keeps what was picked")
	run(0.5)
	check(r.on and not p.up, "still time")
	run(1.0)
	check(p.up and not r.on and r.how == "time", "the time is up, and the game heard it")
	control("setting_time_limit", "m60")
	check(not p.up and p.left() > 1700.0, "a longer limit calls it off")
	control("setting_time_limit", "off")

func _fit() -> void:
	check(floor_s.put(Vector3(-5.9, 0.7, 0)) == Vector3(-5.9, 0.7, 0), "on the first floor every place is where it was written")
	floor_s.use("small")
	check(floor_s.fit(Vector2(-5.9, 0)).is_equal_approx(Vector2(-2.9, 0)), "beside a wall it stays as far beside it")
	check(floor_s.fit(Vector2(0.2, -8.8)).is_equal_approx(Vector2(0.2, -2.8)), "both sides of a wall in the middle too")
	check(floor_s.fit(Vector2(3, 0)).is_equal_approx(Vector2(1.5, 0)), "the middle of a room is its middle")
	check(floor_s.fit(Vector2(2, 1)) == Vector2(1.2, 2), "and a place given by hand is where the hand put it")
	var last := -INF
	var ok := true
	for i in 121:
		var x: float = floor_s.fit(Vector2(-6.0 + i * 0.1, 3.0)).x
		ok = ok and x > last and absf(x) <= 3.0001
		last = x
	check(ok, "nothing trades places and nothing leaves the smaller floor")
	floor_s.use("big")
	floor_s.use("nowhere")
	check(floor_s.size_on() == "big", "a size the game doesn't have changes nothing")

func _floor() -> void:
	var f: Node = sims[0].system("floor")
	for s: Node in sims:
		s.system("ready").begin()
	control("setting_floor", "small")
	run(15.0)
	check(f.id == "big" and f.next == "small", "the walls never move during a round")
	for s: Node in sims:
		s.system("ready").finish("won")
	run(5.0)
	check(f.id == "big", "nor in the moment after it")
	run(6.0)
	check(f.id == "small" and f.next == "" and floor_s.size_on() == "small", "then they do")
	run(0.3)
	control("setting_floor", "big")
	check(f.id == "big", "between rounds it is at once")

## The board with the button, and the rooms built again, on one headset.
func _board() -> void:
	var rig: Node3D = load("res://tests/fake_rig.gd").new()
	root.add_child(rig)
	var player: Node = load("res://scripts/foundation/player.gd").new()     # never in the tree: only its seat, state and rig are used
	player.rig = rig
	player.seat = 2
	player.state = sims[0].state()
	var b: Node3D = load("res://scripts/foundation/ready_board.gd").new().setup(player)
	root.add_child(b)
	for i in 60:
		await process_frame
		b._process(0.05)
	var eye: Vector3 = rig.head.global_position
	check(b.visible and b.global_position.distance_to(eye) < 0.7 and b.global_position.y < eye.y, "the board stands low in front of them")
	var hits := [0]
	b.button.pressed.connect(func(_h): hits[0] += 1)
	var tip: Vector3 = load("res://scripts/foundation/hand_model.gd").index_finger(Transform3D.IDENTITY, false)[1]
	var into := Basis.looking_at(-b.button.global_basis.z.normalized())
	rig.hands[1].global_transform = Transform3D(into, b.button.global_position - into * tip)
	for i in 5:
		await process_frame
	check(hits[0] == 1, "a finger on the button presses it once")
	rig.hands[1].global_transform = Transform3D(into, b.button.global_position - into * tip + b.global_basis.z.normalized() * 0.3)
	for i in 3:
		await process_frame
	check(not b.button.held_down(), "and lets go of it")
	var where := b.global_position
	rig.head.rotate_y(0.5)
	b._process(0.05)
	check(b.global_position == where, "it isn't stuck to the head")
	b._state({"systems": {"ready": {"on": true, "round": 1, "how": "", "ready": [], "wanted": 2, "count": -1.0}}})
	for i in 20:
		b._process(0.05)
	check(not b.visible, "it is gone while a round is on")
	b.free()
	# the rooms
	var main := Node.new()
	root.add_child(main)
	var made := [0]
	var swap: Node = load("res://scripts/world/floor_swap.gd").new().setup(main, func(): made[0] += 1)
	main.add_child(swap)
	swap._state({"systems": {"floor": {"id": "big", "next": ""}}})
	await process_frame
	check(made[0] == 0, "the same floor builds nothing again")
	swap._state({"systems": {"floor": {"id": "small", "next": ""}}})
	await process_frame
	await process_frame
	check(made[0] == 1 and floor_s.size_on() == "small", "another floor builds the rooms again, once")
	main.free()
	player.free()
	rig.free()
