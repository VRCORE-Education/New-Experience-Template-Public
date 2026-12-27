extends SceneTree
## godot --headless --path . -s tests/test_join_still.gd
## Joining still pieces into few meshes (JoinStill): the same triangles in the same places, and whatever moves, hides, is picked up or
## read stays a thing of its own.
## With a screen it also draws the same scene both ways and compares the pictures dot by dot.

var fails := 0
var Join: GDScript

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _box(at: Vector3, m: Material, size := Vector3(0.3, 0.3, 0.3)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.mesh.size = size
	mi.material_override = m
	mi.position = at
	return mi

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m

## The corners of every triangle under it, rounded, in an order that doesn't care which mesh they are in.
func _corners(top: Node3D) -> Array:
	var out := []
	for mi: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(s)
			for i in a[Mesh.ARRAY_INDEX]:
				out.append(str((mi.global_transform * (a[Mesh.ARRAY_VERTEX][i] as Vector3)).snappedf(0.001) + Vector3.ZERO))
	out.sort()
	return out

func _room() -> Node3D:
	var room := Node3D.new()
	root.add_child(room)
	for i in 12:
		var b := _box(Vector3(0.1 + 0.3 * i, 0.3 + 0.1 * i, -1.0), _mat(Color.from_hsv(i / 12.0, 0.6, 0.8)))
		b.rotation = Vector3(0.2 * i, 0.5 * i, 0.1)
		b.scale = Vector3(1.0, 0.5, -1.0) if i == 5 else Vector3.ONE     # one of them mirrored
		room.add_child(b)
	return room

func _run() -> void:
	Join = load("res://scripts/world/join_still.gd")
	var before: Image
	var shown := DisplayServer.get_name() != "headless"
	var room := _room()
	if shown:
		_view()
		before = await _photo()
	var was := _corners(room)
	var n: Array = Join.join(room)
	check(n == [12, 1] and room.get_child_count() == 1, "twelve pieces of twelve colours become one mesh (%s)" % [n])
	check(_corners(room) == was, "every corner of every triangle is where it was")
	if shown:
		var after := await _photo()
		var worst := 0.0
		for x in range(0, before.get_width(), 2):
			for y in range(0, before.get_height(), 2):
				var d := before.get_pixel(x, y) - after.get_pixel(x, y)
				worst = maxf(worst, maxf(absf(d.r), maxf(absf(d.g), absf(d.b))))
		check(worst < 0.03, "and it looks the same (the furthest dot is %.3f away)" % worst)
	room.free()
	# what has to stay
	room = _room()
	var door := Node3D.new()
	door.add_child(_box(Vector3(0, 1, 0), _mat(Color.RED)))
	door.add_child(_box(Vector3(0, 1.5, 0), _mat(Color.GREEN)))
	room.add_child(door)
	var lamp := _box(Vector3(1, 2, 0), _mat(Color.WHITE))
	room.add_child(lamp)
	var cup: Node3D = load("res://scripts/foundation/grabbable.gd").make("cup", Vector3(0.1, 0.1, 0.1))
	cup.add_child(_box(Vector3.ZERO, _mat(Color.BLUE)))
	room.add_child(cup)
	var hidden := _box(Vector3(0, 0, 1), _mat(Color.PINK))
	hidden.visible = false
	room.add_child(hidden)
	var glass := _box(Vector3(0, 0, 2), _mat(Color(1, 1, 1, 0.3)))
	glass.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	room.add_child(glass)
	var far := _box(Vector3(20, 0, 0), _mat(Color.RED))
	room.add_child(far)
	n = Join.join(room, [door], [lamp])
	check(n == [14, 2], "the room and the door are one mesh each (%s)" % [n])
	check(door.get_child_count() == 1 and door.get_child(0).name.begins_with("Joined"), "the door's own moves with the door")
	check([lamp, hidden, glass, far].all(func(x): return x.mesh != null) and cup.find_children("*", "MeshInstance3D", true, false).size() > 0,
		"a lamp that changes, what is hidden, see-through, far off or picked up stays as it was")
	room.free()
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _view() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(1.7, 1.0, 2.5)
	cam.make_current()
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation = Vector3(-0.8, 0.6, 0)

func _photo() -> Image:
	for i in 8:
		await process_frame
	return root.get_texture().get_image()
