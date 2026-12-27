extends SceneTree
## godot --headless --path . -s tests/test_align.gd  : checks the alignment maths.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var r = load("res://scripts/foundation/rig.gd").new()   # by path: the rig reads Core, which isn't up while this script compiles
	root.add_child(r)
	r.origin = Node3D.new(); r.add_child(r.origin)
	r.head = Node3D.new(); r.origin.add_child(r.head)
	# a 12 x 18 m boundary drawn round the head, which stands in its middle facing the front wall
	r.head.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(30)), Vector3(1.0, 1.6, 2.0))
	var area := PackedVector3Array()
	for c2 in [Vector2(-6, -9), Vector2(6, -9), Vector2(6, 9), Vector2(-6, 9)]:
		area.append(Transform3D(Basis(Vector3.UP, deg_to_rad(30)), Vector3(1.0, 0, 2.0)) * Vector3(c2.x, 0, c2.y))
	r.align_boundary(area)
	r.place_room_at(Vector2(5, 3), 0.0)
	var h: Transform3D = r.head.global_transform
	var f: Vector3 = -h.basis.z
	var ok: bool = h.origin.distance_to(Vector3(5, 1.6, 3)) < 0.001 and f.distance_to(Vector3(0, 0, -1)) < 0.001
	print("head ", h.origin, " forward ", f, " -> ", "PASS" if ok else "FAIL")
	# walking 1 m physically "forward" from the middle moves 1 m north in the game
	r.head.transform = r.head.transform.translated_local(Vector3(0, 0, -1))
	ok = ok and r.head.global_position.distance_to(Vector3(5, 1.6, 2)) < 0.001
	print("after step ", r.head.global_position, " -> ", "PASS" if ok else "FAIL")
	# no button lines a student up on their own
	var none: bool = not r.has_method("align_here") and not r.has_method("align_process") and not r.has_method("align_button")
	print("no way to line up alone -> ", "PASS" if none else "FAIL")
	ok = ok and none
	ok = _boundary_tests() and ok
	quit(0 if ok else 1)

## S5-T1: two headsets in one physical room, each with its own tracking space (turned and moved),
## each fitting the same 12 x 18 m rectangle. A physical spot must land on the same room point.
func _boundary_tests() -> bool:
	var rig_script = load("res://scripts/foundation/rig.gd")
	var room_yaw := deg_to_rad(20.0)   # the gym's long side, physically
	var room_c := Vector3(3.0, 0, -1.5)
	var phys := PackedVector3Array()
	for c2 in [Vector2(-6, -9), Vector2(6, -9), Vector2(6, 9), Vector2(-6, 9)]:
		phys.append(Transform3D(Basis(Vector3.UP, room_yaw), room_c) * Vector3(c2.x, 0, c2.y))
	var spot := Transform3D(Basis(Vector3.UP, room_yaw), room_c) * Vector3(2.0, 0, -5.0)   # 5 m "north" of centre, 2 m east
	var ok := true
	var results := {}
	# each headset: tracking -> physical. Both face roughly the same end of the gym when set up.
	for k in [["A, set up facing north", Transform3D(Basis(Vector3.UP, room_yaw), room_c)],
			["B, turned 30 deg and 2 m off", Transform3D(Basis(Vector3.UP, room_yaw + deg_to_rad(30)), room_c + Vector3(2, 0, 1))],
			["C, turned 80 deg", Transform3D(Basis(Vector3.UP, room_yaw - deg_to_rad(80)), room_c + Vector3(-1, 0, 0.5))]]:
		var t: Transform3D = k[1]
		var local_area := PackedVector3Array()
		for p in phys:
			local_area.append(t.affine_inverse() * p)
		var frame: Transform3D = rig_script.boundary_frame(local_area)
		var room_pt: Vector3 = frame.affine_inverse() * (t.affine_inverse() * spot)
		results[k[0]] = room_pt
		print("boundary: headset %s: the spot at (%.2f, %.2f) in the room" % [k[0], room_pt.x, room_pt.z])
	var a: Vector3 = results.values()[0]
	for v in results.values():
		ok = ok and v.distance_to(a) < 0.01
	ok = ok and a.distance_to(Vector3(2.0, 0, -5.0)) < 0.01 or a.distance_to(Vector3(-2.0, 0, 5.0)) < 0.01
	print("boundary: same spot on every headset -> ", "PASS" if ok else "FAIL")
	# known limit: a headset set up facing the other end of the room (more than 90 degrees round)
	# takes the other end as north; recentring facing the front and restarting the game fixes it
	var t2 := Transform3D(Basis(Vector3.UP, room_yaw + PI), room_c)
	var la := PackedVector3Array()
	for p in phys:
		la.append(t2.affine_inverse() * p)
	var f2: Transform3D = rig_script.boundary_frame(la)
	var flipped: Vector3 = f2.affine_inverse() * (t2.affine_inverse() * spot)
	print("boundary: set up facing the far end: (%.2f, %.2f), the known 180-degree limit" % [flipped.x, flipped.z])
	ok = _square_tests(rig_script) and ok
	ok = _nearly_square_tests(rig_script) and ok
	ok = _recentre_tests(rig_script) and ok
	ok = _watch_tests() and ok
	return ok

## A 6 x 6 m boundary is never exactly square: walked by hand, each headset gets its own few centimetres. Two headsets facing the
## same wall must still agree which way is north.
func _nearly_square_tests(rig_script) -> bool:
	var ok := true
	for wh in [Vector2(6.0, 5.7), Vector2(5.7, 6.0), Vector2(6.0, 5.5), Vector2(5.5, 6.0)]:
		var h: Vector2 = wh * 0.5
		var f: Transform3D = rig_script.boundary_frame(PackedVector3Array([Vector3(-h.x, 0, -h.y), Vector3(h.x, 0, -h.y), Vector3(h.x, 0, h.y), Vector3(-h.x, 0, h.y)]))
		ok = ok and (-f.basis.z).distance_to(Vector3(0, 0, -1)) < 0.01
	print("boundary: nearly square rooms face the wall the headset faced -> ", "PASS" if ok else "FAIL")
	return ok

## S5-M1: holding the Meta button to recentre moves the tracking space; the floor must stay put.
func _recentre_tests(rig_script) -> bool:
	var xr_script = load("res://scripts/foundation/xr_rig.gd")
	var r = _rig(rig_script)
	r.place_room_at(Vector2(4, -2))
	r.head.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(40)), Vector3(0.5, 1.6, 0.3))
	r.align_boundary(PackedVector3Array([Vector3(-6, 0, -9), Vector3(6, 0, -9), Vector3(6, 0, 9), Vector3(-6, 0, 9)]))
	var before: Vector3 = r.head.global_position
	var fwd_before: Vector3 = -r.head.global_transform.basis.z
	# the runtime recentres: the same physical head is now at a new tracking pose
	var jump := Transform3D(Basis(Vector3.UP, deg_to_rad(-75)), Vector3(-0.8, 0, 1.1))
	var old_head: Transform3D = r.head.transform
	r.head.transform = jump * old_head
	var d: Transform3D = xr_script.recentre_delta(old_head, r.head.transform)
	r.recentred(d)
	var after: Vector3 = r.head.global_position
	var fwd_after: Vector3 = -r.head.global_transform.basis.z
	var ok: bool = after.distance_to(before) < 0.01 and fwd_after.distance_to(fwd_before) < 0.01
	print("recentre: the floor stays put through a 75-degree recentre -> ", "PASS" if ok else "FAIL")
	# and a boundary measured again afterwards keeps the same ends, though the tracking space turned
	var la := PackedVector3Array([Vector3(-6, 0, -9), Vector3(6, 0, -9), Vector3(6, 0, 9), Vector3(-6, 0, 9)])
	var r2 = _rig(rig_script)
	r2.align_boundary(la)
	var a0: Transform3D = r2._align
	var turn := Transform3D(Basis(Vector3.UP, PI * 0.9), Vector3(0.3, 0, 0.2))   # recentred 162 degrees round
	r2.recentred(turn)
	var la2 := PackedVector3Array()
	for p in la:
		la2.append(turn * p)
	r2.align_boundary(la2)
	var p0 := Vector3(2, 0, -4)
	var same: bool = (a0 * p0).distance_to(r2._align * (turn * p0)) < 0.02
	print("recentre: the boundary measured again keeps its ends -> ", "PASS" if same else "FAIL")
	r.queue_free()
	r2.queue_free()
	return ok and same

func _rig(rig_script) -> Node:
	var r = rig_script.new()
	root.add_child(r)
	r.origin = Node3D.new(); r.add_child(r.origin)
	r.head = Node3D.new(); r.origin.add_child(r.head)
	return r

## S5-M1: the laptop spots the headset whose floor is turned: it keeps standing inside classmates.
func _watch_tests() -> bool:
	var w = load("res://scripts/foundation/align_watch.gd").new()
	var t := 0.0
	var named := []
	# 5 students; seat 3's floor is turned, so it passes through seats 1 and 4 and lingers in each
	for step in 200:   # 10 s at 20 a second
		t += 0.05
		var p3 := Vector3(1.0, 1.6, 1.0) if t < 4.0 else Vector3(-2.0, 1.6, 3.0)
		var snap := [{"seat": 1, "head": Vector3(1.1, 1.6, 1.1)}, {"seat": 2, "head": Vector3(5, 1.6, 0)},
			{"seat": 3, "head": p3}, {"seat": 4, "head": Vector3(-2.1, 1.55, 3.05)},
			{"seat": 5, "head": Vector3(0, 1.6, -4)}, {"seat": 101, "head": p3, "bot": true}]
		named.append_array(w.update(snap, 0.05, t))
	var ok: bool = named == [3]
	print("watch: the turned headset (seat 3) is named, nobody else -> ", "PASS" if ok else "FAIL %s" % [named])
	# a quick hug (1 s) names nobody
	var w2 = load("res://scripts/foundation/align_watch.gd").new()
	var n2 := []
	for step in 20:
		n2.append_array(w2.update([{"seat": 1, "head": Vector3.ZERO}, {"seat": 2, "head": Vector3(0.1, 0, 0)}, {"seat": 3, "head": Vector3(4, 0, 0)}], 0.05, step * 0.05))
	var ok2 := n2.is_empty()
	print("watch: a one-second hug names nobody -> ", "PASS" if ok2 else "FAIL")
	# two students at home: both named, either could be the turned one
	var w3 = load("res://scripts/foundation/align_watch.gd").new()
	var n3 := []
	for step in 60:
		n3.append_array(w3.update([{"seat": 1, "head": Vector3.ZERO}, {"seat": 2, "head": Vector3(0.1, 0, 0.1)}], 0.05, step * 0.05))
	n3.sort()
	var ok3: bool = n3 == [1, 2]
	print("watch: two students at home, both named -> ", "PASS" if ok3 else "FAIL %s" % [n3])
	return ok and ok2 and ok3

## Stream 6's request (3 Nov): a square home room (10 x 10 ft) has no long side, so each headset takes
## the wall nearest its own tracking forward (where it was last recentred). Two headsets agree when
## their forwards are within 45 degrees of the same wall, and are a quarter turn apart otherwise.
## The fix is a checklist step: everyone stands in the middle facing the same wall and holds the Meta
## button to recentre before starting (docs/gym-test.md, the living-room test in the log).
func _square_tests(rig_script) -> bool:
	var room_c := Vector3(0.5, 0, -0.3)
	var room_yaw := deg_to_rad(10.0)
	var phys := PackedVector3Array()
	for c2 in [Vector2(-1.52, -1.52), Vector2(1.52, -1.52), Vector2(1.52, 1.52), Vector2(-1.52, 1.52)]:
		phys.append(Transform3D(Basis(Vector3.UP, room_yaw), room_c) * Vector3(c2.x, 0, c2.y))
	var spot := Transform3D(Basis(Vector3.UP, room_yaw), room_c) * Vector3(0.8, 0, -1.0)
	var pts := []
	for turn in [0.0, 30.0, -40.0, 70.0]:
		var t := Transform3D(Basis(Vector3.UP, room_yaw + deg_to_rad(turn)), room_c + Vector3(0.3, 0, -0.2))
		var la := PackedVector3Array()
		for p in phys:
			la.append(t.affine_inverse() * p)
		var f: Transform3D = rig_script.boundary_frame(la)
		pts.append(f.affine_inverse() * (t.affine_inverse() * spot))
		print("square room: recentred %+.0f degrees off the front wall: the spot at (%.2f, %.2f)" % [turn, pts[-1].x, pts[-1].z])
	var same := true
	for i in 3:
		same = same and (pts[i] as Vector3).distance_to(pts[0]) < 0.01
	var quarter: bool = (pts[3] as Vector3).distance_to(pts[0]) > 0.5
	print("square room: within 45 degrees of the same wall agree -> ", "PASS" if same else "FAIL")
	print("square room: 70 degrees round takes the next wall (the documented limit: recentre facing the same wall) -> ", "PASS" if quarter else "FAIL")
	return same and quarter
