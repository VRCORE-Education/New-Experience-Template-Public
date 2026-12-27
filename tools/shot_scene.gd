extends SceneTree
## godot --path . --rendering-driver opengl3 -s tools/shot_scene.gd -- <scene.tscn> <out.png> [x,y,z,tx,ty,tz] \
##     --core-no-desktop --core-no-perf --core-no-quality
##
## A picture of any scene (a bought pack's demo, a prefab, a level) with the renderer the headsets use (Compatibility), so an
## asset made for Forward+ can be checked before anyone builds on it. Prints triangles and draw calls. Needs a window
## (not --headless). The camera: the position given, else the scene's own current camera, else the scene's bounding
## box framed from the south-east, a little above. The --core-no-* flags keep the Core SDK's desktop tools out of it.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String): return not a.begins_with("--"))
	if args.size() < 2:
		printerr("usage: -- <scene.tscn> <out.png> [x,y,z,tx,ty,tz]")
		quit(2)
		return
	var packed: PackedScene = load(args[0])
	if packed == null:
		printerr("could not load ", args[0])
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	var has_light := not scene.find_children("*", "DirectionalLight3D", true, false).is_empty()
	var has_env := not scene.find_children("*", "WorldEnvironment", true, false).is_empty()
	if not has_light:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-50, -30, 0)
		root.add_child(sun)
	if not has_env:
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.55, 0.68, 0.82)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.7, 0.72, 0.75)
		root.add_child(env)
	var own: Array = scene.find_children("*", "Camera3D", true, false).filter(func(c): return (c as Camera3D).current)
	var cam := Camera3D.new()
	cam.far = 2000.0
	root.add_child(cam)
	if args.size() >= 3:
		var v: PackedStringArray = str(args[2]).split(",")
		cam.look_at_from_position(Vector3(float(v[0]), float(v[1]), float(v[2])), Vector3(float(v[3]), float(v[4]), float(v[5])))
	elif own.size() > 0:
		cam = own[0]
	else:
		var box := _bounds(scene)
		var c := box.get_center()
		var r := maxf(box.size.length() * 0.5, 1.0)
		cam.look_at_from_position(c + Vector3(r, r * 0.6, r), c)
	cam.make_current()
	for i in 30:
		await process_frame
	var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var err := root.get_texture().get_image().save_png(args[1])
	print("[shot] %s -> %s: %d triangles, %d draw calls%s" % [args[0], args[1], tris, draws, "" if err == OK else " (save failed)"])
	quit(0 if err == OK else 1)

static func _bounds(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for v in n.find_children("*", "VisualInstance3D", true, false):
		var vi := v as VisualInstance3D
		var b := vi.global_transform * vi.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box
