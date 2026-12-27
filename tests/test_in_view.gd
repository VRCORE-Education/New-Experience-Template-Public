extends SceneTree
## godot --headless --path . -s tests/test_in_view.gd
## Captions stay whole, in view and out of the walls, wherever a student stands and looks, checked in a small
## house of its own; a character's arms and head follow the player (AvatarReach); looks go back one at a time (LookPieces); and a
## laptop program only watches where a game says so (Config).
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

const SEEN := Vector2(46.0, 42.0)     # degrees to the side and up or down that every headset shows (Pico 4 Ultra: about 52)
const LONG := "If you're driving and the road disappears, slow down, turn your low beams on, and find a safe place to pull off."
## Two rooms, 3 x 3 m and 2 x 3 m, with a wall between them that a doorway breaks, and a shelf in the first.
const HOUSE := [[Vector2(0, 0), Vector2(5, 0)], [Vector2(5, 0), Vector2(5, 3)], [Vector2(5, 3), Vector2(0, 3)], [Vector2(0, 3), Vector2(0, 0)],
	[Vector2(3, 0), Vector2(3, 1)], [Vector2(3, 2), Vector2(3, 3)]]
const SHELF := Rect2(1.0, 0.0, 0.8, 0.35)

var fails := 0
var subs: Node3D
var head: Node3D

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _captions()
	_reach()
	_looks()
	_watch_only()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _captions() -> void:
	var walls: GDScript = load("res://scripts/world/wall_lines.gd")
	var subs_s: GDScript = load("res://scripts/foundation/subtitles.gd")
	subs = subs_s.new()
	head = Node3D.new()
	root.add_child(head)
	subs.head = head
	root.add_child(subs)
	await process_frame
	subs.set_process(false)
	walls.use(HOUSE, [SHELF])
	check(subs_s.room.is_valid(), "a game with walls says so once, and the captions know")
	var spots := 0
	var inside := []
	var unseen := []
	var least := 9.0
	for room: Rect2 in [Rect2(0, 0, 3, 3), Rect2(3, 0, 2, 3)]:
		var r := room.grow(-0.32)     # a head can't get nearer to a wall than this with the body it is on
		for ix in 5:
			for iy in 5:
				var q := r.position + r.size * Vector2(ix, iy) / 4.0
				if SHELF.grow(0.1).has_point(q):
					continue
				for turn in 12:
					for tilt: float in [0.0, 0.6, -0.8]:
						spots += 1
						head.global_transform = Transform3D(Basis(Vector3.UP, turn * TAU / 12.0) * Basis(Vector3.RIGHT, tilt), Vector3(q.x, [1.6, 1.1, 0.7][turn % 3], q.y))
						_say()
						var size: Vector2 = subs._board.board_size()
						var bad := false
						var ends := []
						for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
							var p: Vector3 = subs.global_transform * Vector3(c.x * size.x * 0.5, c.y * size.y * 0.5, 0)
							ends.append(Vector2(p.x, p.z))
							bad = bad or p.y < 0.0
							var v: Vector3 = head.global_transform.affine_inverse() * p
							if v.z > 0.0 or rad_to_deg(absf(atan2(v.x, -v.z))) > SEEN.x or rad_to_deg(absf(atan2(v.y, -v.z))) > SEEN.y:
								unseen.append([q, turn, tilt])
						for e: Array in [[q, ends[0]], [q, ends[1]], [ends[0], ends[1]], [ends[2], ends[3]]]:
							bad = bad or walls.crossed(e[0], e[1])
						if bad:
							inside.append([q, turn, tilt])
						least = minf(least, subs.global_position.distance_to(head.global_position))
	check(inside.is_empty(), "from %d places and ways to look, no caption is in a wall or the floor%s" % [spots, "" if inside.is_empty() else " but %d: %s" % [inside.size(), inside.slice(0, 3)]])
	check(unseen.is_empty(), "and all of it can be seen%s" % ["" if unseen.is_empty() else " but %d: %s" % [unseen.size(), unseen.slice(0, 3)]])
	check(least > 0.23, "never nearer to the eyes than %.2f m" % least)
	# turning and walking: never through a wall on the way, and it settles in sight
	head.global_transform = Transform3D(Basis(), Vector3(1.5, 1.6, 1.6))
	_say()
	var through := 0
	for i in 400:
		var k := i / 200.0
		head.global_transform = Transform3D(Basis(Vector3.UP, sin(k * 3.0) * 2.0), Vector3(1.5 + sin(k * 2.0) * 0.5, 1.6, 1.6 + cos(k * 1.7) * 0.6))
		subs._process(0.014)
		subs._left = 5.0
		var half: float = subs._board.board_size().x * 0.5
		var a: Vector3 = subs.global_transform * Vector3(-half, 0, 0)
		var b: Vector3 = subs.global_transform * Vector3(half, 0, 0)
		if walls.crossed(Vector2(a.x, a.z), Vector2(b.x, b.z)):
			through += 1
	check(through == 0, "walking and turning, it never passes through a wall (%d frames of 400)" % through)
	for i in 200:
		subs._process(0.014)
		subs._left = 5.0
	var side: Vector3 = head.global_transform.affine_inverse() * subs.global_position
	check(rad_to_deg(absf(atan2(side.x, -side.z))) < 26.0, "and it comes back in front of them (%.0f)" % rad_to_deg(absf(atan2(side.x, -side.z))))
	var ahead: float = walls.free_ahead(Vector3(1.5, 1.6, 2.4), Vector3(0, 0, 1), 1.0, 0.2)
	check(ahead < 0.6 and ahead > 0.3, "a board in front of a wall stops short of it (%.2f m of 0.60)" % ahead)
	# in the open it hangs where it always did, at its full size
	walls.clear()
	check(not subs_s.room.is_valid(), "and a game in the open gym says nothing")
	head.global_transform = Transform3D(Basis(), Vector3(0, 1.6, 0))
	_say()
	check(subs.global_position.distance_to(Vector3(0, 1.6 + subs.DROP, -subs.DIST)) < 0.01 and is_equal_approx(subs.global_basis.x.length(), 1.0), "where it hangs where it always did")

## A new long line, up and settled.
func _say() -> void:
	subs.set("_placed", false)
	subs.show_line("the Builder", LONG, 5.0)
	subs.set("_alpha", 1.0)
	subs._process(0.014)
	subs._left = 5.0

func _reach() -> void:
	var sk := Skeleton3D.new()
	root.add_child(sk)
	var at := {"Neck": Vector3(0, 1.4, 0), "Head": Vector3(0, 1.5, 0), "Shoulder_L": Vector3(0.18, 1.35, 0), "Elbow_L": Vector3(0.18, 1.08, 0), "Hand_L": Vector3(0.18, 0.83, 0),
		"Shoulder_R": Vector3(-0.18, 1.35, 0), "Elbow_R": Vector3(-0.18, 1.08, 0), "Hand_R": Vector3(-0.18, 0.83, 0)}
	var under := {"Head": "Neck", "Elbow_L": "Shoulder_L", "Hand_L": "Elbow_L", "Elbow_R": "Shoulder_R", "Hand_R": "Elbow_R"}
	for b: String in at:
		var i := sk.add_bone(b)
		if under.has(b):
			sk.set_bone_parent(i, sk.find_bone(under[b]))
			sk.set_bone_rest(i, Transform3D(Basis(), at[b] - at[under[b]]))
		else:
			sk.set_bone_rest(i, Transform3D(Basis(), at[b]))
	sk.reset_bone_poses()
	var reach: Node = load("res://scripts/foundation/avatar_reach.gd").new()
	sk.add_child(reach)
	# the body stands at (2, 0, 1), facing -z as a player at rest does: the model itself faces +z
	var body := Transform3D(Basis(Vector3.UP, PI), Vector3(2, 0, 1))
	var lh := Vector3(1.8, 1.3, 0.65)
	reach.follow(body, Quaternion(Vector3.UP, 0.8), lh, Vector3.ZERO)
	reach._process_modification_with_delta(0.0)
	var hand := body * sk.get_bone_global_pose(sk.find_bone("Hand_L")).origin
	var elbow := body * sk.get_bone_global_pose(sk.find_bone("Elbow_L")).origin
	check(absf(hand.distance_to(lh) - reach.PALM) < 0.01, "the wrist comes a palm short of the player's hand (%.3f m)" % hand.distance_to(lh))
	check(absf(elbow.distance_to(hand) - 0.25) < 0.001 and elbow.y < 1.35, "with arms as long as they were and the elbow down")
	check(sk.get_bone_global_pose(sk.find_bone("Hand_R")).origin.distance_to(at.Hand_R) < 0.001, "a hand that isn't tracked keeps the body's own arm")
	var nose: Vector3 = body.basis * sk.get_bone_global_pose(sk.find_bone("Head")).basis.z
	var to := Basis(Vector3.UP, 0.8) * Vector3.FORWARD
	check(rad_to_deg(nose.angle_to(to)) < 15.0, "and the head looks where the player looks (%.0f degrees off)" % rad_to_deg(nose.angle_to(to)))
	sk.free()

func _looks() -> void:
	var looks: GDScript = load("res://scripts/foundation/look_pieces.gd")
	var reveal: GDScript = load("res://scripts/foundation/board_reveal.gd")
	check(looks.WORDS.size() == reveal.NAMES.size(), "every way a board can form has a word in config/look.cfg")
	check(looks.mistakes().is_empty(), "config/look.cfg holds only looks the game has %s" % [looks.mistakes()])
	looks.add("chairs", ["office", "rocking"])
	check(looks.of("chairs") == "office" and looks.usual("chairs"), "a new piece has its usual look")
	looks.try({"chairs": "rocking", "words": "signal"})
	var r: Node = reveal.new()
	check(looks.of("chairs") == "rocking" and not looks.usual("chairs") and r.style == reveal.FORM_SIGNAL, "and another by itself, the words on boards too")
	r.free()
	looks.clear()

func _watch_only() -> void:
	var config: GDScript = load("res://scripts/foundation/config.gd")
	check(config.role_for("server", false, true, false) == "server", "a released laptop program can run a class")
	check(config.role_for("local", true, true, false) == "spectator", "unless the game says it only watches")
	check(config.role_for("player", true, true, true) == "player" and config.role_for("server", true, false, false) == "server", "which never touches a headset or a test")
	check(root.get_node("Config").only_watch == false, "and it is off in the template")
