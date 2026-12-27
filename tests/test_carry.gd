extends SceneTree
## godot --headless --path . -s tests/test_carry.gd
## The ways to carry a thing beyond one closed hand (docs/building-blocks.md): worn, in both hands, pointed. And a hand lets go of
## what the class's rules say it doesn't hold.
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

var fails := 0
var rig: Node3D
var player: Node
var gh: Node
var Thing: GDScript

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_rules()
	Thing = load("res://scripts/foundation/grabbable.gd")
	rig = load("res://tests/fake_rig.gd").new()
	root.add_child(rig)
	player = load("res://scripts/foundation/player.gd").new()     # never in the tree: only its seat and its rig are used
	player.rig = rig
	player.seat = 1
	gh = load("res://scripts/foundation/grab_hands.gd").new()
	gh.player = player
	root.add_child(gh)
	gh.set_process(false)
	_both_hands()
	_worn()
	_let_go()
	_aim()
	_finger()
	player.free()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _thing(id: String, size: Vector3, at: Vector3) -> Node3D:
	var t: Node3D = Thing.make(id, size)
	root.add_child(t)
	t.global_position = at
	return t

func _state(held: Dictionary) -> void:
	gh._on_state({"systems": {"grab": {"held": held, "placed": {}}}})

## Wearing, by the shared rules: the hand is free, nobody can take it, and two machines agree.
func _rules() -> void:
	load("res://scripts/game/starter_example.gd").for_tests()   # the example, whatever the game is
	var net: Node = root.get_node("Net")
	net.core = true
	net.my_seat = 1
	net.players = {}
	for seat in [1, 2]:
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	var sims := []
	for k in 2:
		var s: Node = load("res://scripts/foundation/sim.gd").new()
		root.add_child(s)
		s.install_systems()
		s.core_step(0.1)
		sims.append(s)
	for s: Node in sims:
		var g: Node = s.system("grab")
		g.on_event(1, "grab", {"id": "hat", "hand": 1.0})
		if s == sims[0]:
			check(g.holds(1, 1) == "hat" and not g.wear(2, "hat"), "somebody else can't put on what a student holds")
		var on: bool = g.wear(1, "hat")
		if s == sims[0]:
			check(on and g.holds(1, 1) == "" and g.held.has("hat"), "worn, it is still theirs and their hand is free")
		g.on_event(2, "grab", {"id": "hat", "hand": 0.0})
		if s == sims[0]:
			check(int(g.held.hat[0]) == 1, "and nobody takes it off them")
		g.on_event(1, "grab", {"id": "cup", "hand": 1.0})
		g.take_off(1, 1)
		if s == sims[0]:
			check(not g.held.has("hat") and g.holds(1, 1) == "cup", "taken off with that hand full, it goes back where it was found")
		g.wear(1, "hat")
		g.take_off(1, 0)
		if s == sims[0]:
			check(g.holds(1, 0) == "hat", "and into an empty hand")
	check(sims[0].digest() == sims[1].digest(), "two machines agree on all of it")
	for s: Node in sims:
		s.free()
	net.core = false
	net.players = {}

func _both_hands() -> void:
	var t := _thing("crate", Vector3(0.5, 0.3, 0.3), Vector3(0, 1.0, -0.3))
	t.two_hands = true
	rig.grips = [1.0, 0.0]
	gh._process(0.02)
	check(gh.held(0) == null and rig.buzzes[0] > 0, "one hand alone can't lift a heavy thing, and feels it")
	rig.grips = [0.0, 0.0]
	gh._process(0.02)
	rig.grips = [1.0, 0.0]
	gh._process(0.02)
	rig.grips = [1.0, 1.0]
	gh._process(0.02)
	check(gh.busy(0) and gh.busy(1) and player.hold_bits == 3, "both hands closed on it lift it")
	rig.hands[0].position = Vector3(-0.2, 1.3, -0.5)
	rig.hands[1].position = Vector3(0.2, 1.3, -0.5)
	gh._process(0.02)
	check(t.global_position.distance_to(Vector3(0, 1.3 - 0.15, -0.5)) < 0.001 and t.global_basis.y.is_equal_approx(Vector3.UP), "it goes between them, upright")
	rig.grips = [1.0, 0.0]
	gh._process(0.02)
	check(not gh.busy(0) and not gh.busy(1), "and opening either hand lets it down")
	rig.grips = [0.0, 0.0]
	gh._process(0.02)
	t.free()

func _worn() -> void:
	var t := _thing("mask", Vector3(0.2, 0.2, 0.1), Vector3(0.2, 1.3, -0.5))
	rig.grips = [0.0, 1.0]
	gh._process(0.02)
	check(gh.held(1) == t, "a thing in the hand")
	gh.give_up(1)
	check(gh.held(1) == null and not gh._falling.has(t), "put on: out of the hand without falling")
	_state({"mask": [1, 1, true]})
	check(t.worn and t.holder == 3, "everyone's headset knows it is worn")
	gh.take(t, 1)
	_state({"mask": [1, 1]})
	check(gh.held(1) == t and not t.worn, "and taken off into the hand again")
	gh.give_up(1)
	# somebody else wears it: it goes with their head
	_state({"mask": [2, 1, true]})
	gh._on_snapshot([{"seat": 2, "head": Vector3(3, 1.5, 0), "hq": Quaternion.IDENTITY, "lh": Vector3(2.8, 1, 0), "rh": Vector3(3.2, 1, 0)}])
	gh._follow_others(0.02)
	check(t.global_position.distance_to(Vector3(3, 1.4, 0)) < 0.01, "on a classmate it follows the head, not the hand")
	_state({})
	t.free()
	rig.grips = [0.0, 0.0]
	gh._process(0.02)

## The class's rules took it back while this headset was away for a moment.
func _let_go() -> void:
	var t := _thing("cup", Vector3(0.1, 0.1, 0.1), Vector3(0.2, 1.3, -0.5))
	rig.grips = [0.0, 1.0]
	gh._process(0.02)
	_state({})
	check(gh.held(1) == t, "a hand keeps what it has just picked up: its grab is on its way")
	gh._since[1] = Time.get_ticks_msec() - int(gh.UNCONFIRMED * 1000.0) - 100
	_state({})
	check(gh.held(1) == null, "after %.1f s without the rules saying so, it lets go" % gh.UNCONFIRMED)
	rig.grips = [0.0, 0.0]
	gh._process(0.02)
	t.free()

## The way somebody points survives the one number it travels in, and everyone else sees it.
func _aim() -> void:
	var pose: GDScript = load("res://scripts/foundation/pose_aim.gd")
	var worst := 0.0
	var most := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 2000:
		var v := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var n: int = pose.pack(v)
		most = maxi(most, n)
		worst = maxf(worst, rad_to_deg(v.angle_to(pose.unpack(n))))
	check(worst < 0.4 and most < 1 << 20, "a direction comes back to %.2f degrees, in 20 bits" % worst)
	check(pose.pack(Vector3.ZERO) == 0 and pose.unpack(0) == Vector3.ZERO, "and none stays none")
	# under Core Launcher it travels with which hands hold something, and neither spoils the other
	var net: Node = root.get_node("Net")
	net._core_peers([{"player": 2, "head": [0, 1.5, 0, 0, 0], "l": [0, 1, 0], "r": [0, 1, 0], "f": float(2 | pose.pack(Vector3.RIGHT) << 2)},
		{"player": 3, "head": [0, 1.5, 0, 0, 0], "f": 1.0}])
	var a: Dictionary = net._peer_to[2]
	check(int(a.hold) == 2 and (a.aim as Vector3).angle_to(Vector3.RIGHT) < 0.01, "it arrives through the console")
	check(int(net._peer_to[3].hold) == 1 and net._peer_to[3].aim == Vector3.ZERO, "and somebody who points at nothing points nowhere")
	net._peer_to = {}
	net._peer_from = {}
	var t := _thing("light", Vector3(0.05, 0.05, 0.2), Vector3(0.2, 1.3, -0.5))
	t.aims = true
	rig.grips = [0.0, 1.0]
	rig.hands[1].rotation_degrees.y = 90.0
	gh._process(0.02)
	check((player.aim as Vector3).angle_to(-t.global_basis.z) < 0.01, "a thing that points sends where it points")
	rig.grips = [0.0, 0.0]
	gh._process(0.02)
	check(player.aim == Vector3.ZERO, "and nothing once it is down")
	_state({"light": [2, 1]})
	var ok := true
	for aim: Vector3 in [Vector3(1, 0, 0), Vector3(0.6, -0.5, 0.4).normalized(), Vector3.UP]:
		gh._on_snapshot([{"seat": 2, "head": Vector3(3, 1.5, 0), "hq": Quaternion.IDENTITY, "lh": Vector3(2.8, 1, 0), "rh": Vector3(3.2, 1, 0), "hold": 2, "aim": aim}])
		for i in 40:
			gh._follow_others(0.05)
		ok = ok and (-t.global_basis.z).angle_to(aim) < 0.02 and t.global_position.distance_to(Vector3(3.2, 1, 0)) < 0.01 and t.aimed
	check(ok, "in a classmate's hand it turns the way they point it")
	_state({})
	t.free()

func _finger() -> void:
	var hand: GDScript = load("res://scripts/foundation/hand_model.gd")
	var r: Array = hand.index_finger(Transform3D.IDENTITY, false)
	var l: Array = hand.index_finger(Transform3D.IDENTITY, true)
	check(is_equal_approx(r[1].x, -l[1].x) and r[1].y == l[1].y and (r[0] as Vector3).distance_to(r[1]) > 0.05, "the index finger is where it is drawn, mirrored on the left")
