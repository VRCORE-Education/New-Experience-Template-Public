extends SceneTree
## xvfb-run -a godot --path . --rendering-driver opengl3 -s tools/journey_shots.gd -- <out_dir> [--place=N]
##
## Pictures of every place of the game's Journey (or the small example's), with the renderer the headsets use: each
## scene from its way in, from the far end and from above, and each hallway at its start, middle and end. Prints each
## one's triangles and draw calls. Look at them after every change to a scene, before asking anyone to put a headset on.

func _initialize() -> void:
	(load("res://scripts/foundation/text_board.gd") as GDScript).set("reveal_by_distance", false)
	_run.call_deferred()

func _run() -> void:
	var out := "user://journey_shots"
	var only := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--place="):
			only = int(a.trim_prefix("--place="))
		elif not a.begins_with("--"):
			out = a
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 800)
	var journey: GDScript = load("res://scripts/journey/journey.gd")
	var game: GDScript = load("res://scripts/game/game.gd")
	if not game.journey():
		load("res://scripts/game/example/journey_example.gd").setup()
	var main := Node3D.new()
	root.add_child(main)
	var gym: Node3D = (load("res://scripts/world/gym_world.gd") as GDScript).new()
	main.add_child(gym)
	gym.build()
	(load("res://scripts/foundation/guides.gd") as GDScript).install(main)
	journey.install_world(main, gym)
	var cam := Camera3D.new()
	cam.fov = 80.0
	cam.far = 400.0
	main.add_child(cam)
	cam.current = true
	var jp: Node3D = (load("res://scripts/journey/journey_play.gd") as GDScript).new()
	jp.gym = gym
	jp.build_kits()
	main.add_child(jp)
	var hall: GDScript = load("res://scripts/journey/journey_hall.gd")
	for w in journey.places.size():
		if only >= 0 and only != w:
			continue
		jp.place = w
		jp._show_place()
		var views := {"in": [Vector3(0, 1.5, 8.2), Vector3(0, 1.1, -2)], "far": [Vector3(0, 1.5, -8.0), Vector3(-1, 1.0, 3)],
			"above": [Vector3(0, 15, 6), Vector3(0, 0, 0)]}
		if journey.is_hall(w):
			views = {}
			for u in [0.0, 0.45, 0.8]:
				var s: float = hall.length() * u
				views["%d" % int(u * 100)] = [_at(hall, s), _at(hall, s + 1.5), s]
		elif journey.is_scene(w):
			for i in 240:   # the soft shadows are drawn first
				if (load("res://scripts/world/ground_shade.gd") as GDScript).baked(w):
					break
				await process_frame
		for v in views:
			if views[v].size() > 2:
				jp.kit.hall().grow(views[v][2])
			cam.look_at_from_position(views[v][0], views[v][1])
			for i in 100 if v == "in" else 8:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%d_%s_%s.png" % [out, w, journey.row(w).id, v])
			print("%s, %s: %d triangles, %d draws" % [journey.title(w), v, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	main.free()
	game.shutdown()
	quit()

## The eye s metres along the hallway's middle line.
func _at(hall: GDScript, s: float) -> Vector3:
	var left := s
	var pts: Array = hall.LINE
	for i in pts.size() - 1:
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		if left <= a.distance_to(b) or i == pts.size() - 2:
			var q := a + (b - a).normalized() * left
			return Vector3(q.x - 6.0, 1.5, 9.0 - q.y)
		left -= a.distance_to(b)
	return Vector3.ZERO
