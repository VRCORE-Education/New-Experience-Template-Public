extends SceneTree
## godot --headless --path . -s tests/test_warmup.gd
## The graphics warm-up (ShaderWarmup) and the frame rate test's pieces: the warm-up puts up one copy per distinct
## mesh layout and material (hidden things too, one copy for two nodes that share both, a MultiMesh as a MultiMesh,
## a faded copy for the FADED group, a material that sits on no node yet), lets them all go a few frames later,
## warms only what is new when called again, and puts nothing up when nothing is new. PerfMarks writes one scene
## line per change of scene, and tools/headset/perf_summary.py splits samples by scene and judges them against the
## 90 fps rule (exit code 0 when all pass, 1 when one fails).
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _mesh(parent: Node, mat: Material, size := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3.ONE * size
	mi.mesh = b
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var world := Node3D.new()
	world.name = "TestWorld"
	root.add_child(world)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color.RED
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color.BLUE
	var a := _mesh(world, red)
	var shared_mesh := a.mesh
	var twin := MeshInstance3D.new()   # the same mesh and material: no second copy
	twin.mesh = shared_mesh
	twin.material_override = red
	world.add_child(twin)
	var hidden := _mesh(world, blue)
	hidden.visible = false              # hidden things are warmed too (a scene that isn't shown yet)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = shared_mesh
	mm.instance_count = 2
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = red         # the same material, but instanced: another shader
	world.add_child(mmi)
	var fading := Node3D.new()
	world.add_child(fading)
	_mesh(fading, blue)                 # blue again, but in the faded group: one see-through copy more
	var warm_script: GDScript = load("res://scripts/foundation/shader_warmup.gd")
	fading.add_to_group(warm_script.get("FADED"))
	var holder: Node = load("res://tests/warm_holder.gd").new()   # a node with warm_materials() and nothing drawn
	world.add_child(holder)

	var w: Node3D = warm_script.new()
	root.add_child(w)
	await _frames(int(warm_script.get("AFTER_FRAMES")) + 1)
	# red box, blue box, red MultiMesh, faded blue box, the holder's material = 5 (the twin and the plain fading
	# box share their keys)
	check(int(w.get("copies")) == 5, "one copy per distinct mesh layout and material (%d, want 5)" % int(w.get("copies")))
	check(w.get_child_count() == 5, "the copies are up")
	var kinds := {}
	for c in w.get_children():
		kinds[c.get_class()] = true
	check(kinds.has("MultiMeshInstance3D") and kinds.has("MeshInstance3D"), "a MultiMesh is warmed as a MultiMesh")
	var faded_copies := 0
	for c in w.get_children():
		if (c as GeometryInstance3D).transparency > 0.0:
			faded_copies += 1
	check(faded_copies == 1, "the FADED group gets a see-through copy")
	check(is_equal_approx((w.get_child(0) as Node3D).scale.x, 0.001), "each copy is a millimetre across")
	await _frames(int(warm_script.get("KEEP_FRAMES")) + 2)
	check(w.get_child_count() == 0, "the copies are let go a few frames later")

	var green := StandardMaterial3D.new()
	green.albedo_color = Color.GREEN
	_mesh(world, green, 2.0)            # something new: a mesh with a new material
	warm_script.call("again")
	await _frames(int(warm_script.get("AFTER_FRAMES")) + 1)
	check(int(w.get("copies")) == 1, "again() warms only what is new (%d, want 1)" % int(w.get("copies")))
	await _frames(int(warm_script.get("KEEP_FRAMES")) + 2)
	warm_script.call("again")
	await _frames(int(warm_script.get("AFTER_FRAMES")) + 1)
	check(int(w.get("copies")) == 0 and w.get_child_count() == 0, "nothing new: nothing put up")
	check(int(w.get("total")) == 6, "six warmed since the start")

	# PerfMarks: one line per change of scene
	var path := OS.get_user_data_dir().path_join("test_warmup_scenes.jsonl")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var marks: Node = load("res://scripts/foundation/perf_marks.gd").new()
	marks.set("force", true)
	marks.set("path", path)
	root.add_child(marks)
	for sc in ["lobby", "lobby", "play", "play", "wrap"]:
		marks.call("_on_state", {"scene": sc})
	marks.queue_free()
	await process_frame
	var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
	check(lines.size() == 3, "a scene line per change of scene (%d, want 3)" % lines.size())
	var first: Variant = JSON.parse_string(lines[0])
	check(first is Dictionary and str(first.get("kind")) == "scene" and str(first.get("scene")) == "lobby" and first.has("t"),
		"a scene line has its kind, scene and time")

	# perf_summary.py: samples split by scene and judged
	var t0 := 1000.0
	var good := PackedStringArray()
	good.append(JSON.stringify({"kind": "scene", "t": t0, "device": "Test", "headset": "h1", "scene": "lobby"}))
	good.append(JSON.stringify({"kind": "scene", "t": t0 + 30, "device": "Test", "headset": "h1", "scene": "play"}))
	for i in 60:
		var slow := i >= 40   # play's last 20 s fall to 70 fps
		good.append(JSON.stringify({"kind": "perf", "t": t0 + i, "device": "Test", "headset": "h1", "refresh": 90,
			"fps": 70.0 if slow else 89.5, "late_pct": 0.0, "turn_late_frames": 0, "prims": 50000, "draws": 60, "process_ms": 2.0}))
	var sp := OS.get_user_data_dir().path_join("test_warmup_perf.jsonl")
	var f := FileAccess.open(sp, FileAccess.WRITE)
	f.store_string("\n".join(good) + "\n")
	f.close()
	var out := []
	var code := OS.execute("python3", [ProjectSettings.globalize_path("res://tools/headset/perf_summary.py"), sp], out, true)
	var text := "\n".join(out)
	check(code == 1, "perf_summary.py fails a run where a scene fell under 85 fps (exit %d)" % code)
	check(text.contains("lobby") and text.contains("play") and text.contains("PASS") and text.contains("FAIL"),
		"perf_summary.py gives each scene its own line: lobby passes, play fails")
	# only the good part: every scene passes
	var g2 := PackedStringArray()
	for l in good:
		var d: Dictionary = JSON.parse_string(l)
		if float(d.get("fps", 90.0)) > 80.0:
			g2.append(l)
	f = FileAccess.open(sp, FileAccess.WRITE)
	f.store_string("\n".join(g2) + "\n")
	f.close()
	out = []
	code = OS.execute("python3", [ProjectSettings.globalize_path("res://tools/headset/perf_summary.py"), sp], out, true)
	check(code == 0 and "\n".join(out).contains("Every scene held the frame rate."), "perf_summary.py passes a run that held 90 fps (exit %d)" % code)

	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
