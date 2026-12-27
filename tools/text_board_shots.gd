extends SceneTree
## xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/text_board_shots.gd -- <out.png>
## One picture of every kind of TextBoard text (the kinds in docs/text-guidelines.md) in a plain sunny setting, with the
## headsets' renderer, to check the look and the sizes after changing text_board.gd or config/text_style.cfg.

func _initialize() -> void:
	TextBoard.reveal_by_distance = false   # every board whole, whatever the distance
	_run.call_deferred()

func _run() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(a: String): return not a.begins_with("--"))
	var out: String = args[0] if not args.is_empty() else "user://text_board.png"
	root.size = Vector2i(1600, 900)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.7, 0.86)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	root.add_child(env)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.33, 0.22)
	ground.material_override = gm
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 75
	root.add_child(cam)
	cam.position = Vector3(0, 1.4, 4.2)
	cam.current = true
	cam.look_at(Vector3(0, 1.3, 0))
	var put := func(n: Node3D, at: Vector3) -> void:
		root.add_child(n)
		n.position = at
	put.call(TextBoard.board("The plan", "Carry each block to its basket.", "Station 1", 3.0), Vector3(-2.3, 1.7, 0))
	put.call(TextBoard.scoreboard("Blocks brought", [["Red", "12"], ["Blue", "8"], ["Green", "20"]], "Baskets full: 2", "The class so far", 4.5), Vector3(2.4, 1.85, -0.5))
	put.call(TextBoard.speech("The Leader", "Let's get to it. The blocks are on the table.", 4.0), Vector3(-0.1, 2.25, -0.6))
	put.call(TextBoard.how_to("Bring a block here", "The class has brought 3", 3.0), Vector3(-2.4, 0.75, 0.3))
	put.call(TextBoard.place_sign("Workshop", 6.0), Vector3(0.2, 4.7, -3.0))
	put.call(TextBoard.signpost("Station 2", 3.5), Vector3(1.2, 0.95, 0.4))
	put.call(TextBoard.counter("Blocks: 3", 3.0), Vector3(2.5, 0.65, 0.4))
	put.call(TextBoard.tag("Sam R.", 4.0), Vector3(-0.2, 1.05, 0.6))
	put.call(TextBoard.floor_paint("FRONT", "This way", 3.0, true), Vector3(-0.3, 0.01, 1.6))
	put.call(TextBoard.caption("The Scientist", "Think of a plan like a recipe: one step at a time.", 3.0), Vector3(-1.6, 0.25, 1.2))
	var p := TextBoard.prompt("Line up with your class", "Find your floor spot, then stand still.", 4.0)
	put.call(p, Vector3(1.2, 0.3, 0.8))
	await process_frame
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out)
	quit()
