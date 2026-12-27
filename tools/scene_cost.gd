extends SceneTree
## What the game costs, place by place (tools/headset/places.json): how much a headset has to draw, and what each script takes in a frame.
##   xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/scene_cost.gd -- --role=local --core-no-desktop [--draws]
## Without a screen (--headless) it only times the scripts, which is steadier. A computer's own times say nothing about a headset's: compare
## them with the same tool's before a change. docs/frame-rate.md says how the real headset is measured.
## --draws only counts what is drawn.

const Walk := preload("res://tools/headset/walk.gd")

var main: Node
var player: Node
var head_at := Transform3D.IDENTITY

func _initialize() -> void:
	_run.call_deferred()

func _process(_d: float) -> bool:
	if player and is_instance_valid(player):
		player.rig.origin.global_transform = Transform3D.IDENTITY
		player.rig.head.global_transform = head_at
		for i in 2:
			player.rig.hands[i].global_transform = head_at.translated_local(Vector3(-0.2 + 0.4 * i, -0.45, -0.25))
	return false

func wait(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await wait(2)
	player = main.get("player")
	var sim: Node = main.get("sim")
	if player == null or sim == null:
		print("[cost] run it with -- --role=local")
		quit(1)
		return
	if main.get("facilitator"):
		main.facilitator.visible = false
	var places: Dictionary = Walk.read_places()
	var shown := DisplayServer.get_name() != "headless"
	if shown:
		print("[cost] %-10s %-28s %7s %7s %9s" % ["scene", "place", "things", "draws", "triangles"])
	for id in load("res://scripts/foundation/sim.gd").scene_ids():
		sim.set_scene(id)
		await create_timer(0.8).timeout
		for p: Array in places.get(id, places.get("*", [])):
			head_at = Walk.look_from(p)
			await wait(8)
			if shown:
				var t := Viewport.RENDER_INFO_TYPE_VISIBLE
				print("[cost] %-10s %-28s %7d %7d %9d" % [id, p[0], root.get_render_info(t, Viewport.RENDER_INFO_OBJECTS_IN_FRAME),
					root.get_render_info(t, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), root.get_render_info(t, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])
		if not "--draws" in OS.get_cmdline_user_args():
			_scripts(id)
	quit()

## Each script's _process and _physics_process, called many times over with no time passing, and one new state from the rules.
func _scripts(id: String) -> void:
	var sums := {}
	var all := 0.0
	for node in root.find_children("*", "", true, false):
		var s: Script = node.get_script()
		if s == null or not node.can_process() or node.scene_file_path.begins_with("res://addons"):
			continue
		for f in ["_process", "_physics_process"]:
			if not node.has_method(f) or not (node.is_processing() if f == "_process" else node.is_physics_processing()):
				continue
			var best := INF
			for r in 5:
				var t := Time.get_ticks_usec()
				for k in 40:
					node.call(f, 0.0)
				best = minf(best, (Time.get_ticks_usec() - t) / 40.0)
			var called := "%s %s" % [s.resource_path.get_file(), f]
			var was: Array = sums.get(called, [0.0, 0])
			sums[called] = [was[0] + best, was[1] + 1]
			all += best
	var keys := sums.keys()
	keys.sort_custom(func(a, b): return sums[a][0] > sums[b][0])
	print("[cost] %s: scripts take %.0f microseconds a frame" % [id, all])
	for k in keys.slice(0, 8):
		print("[cost]   %6.1f  %s x%d" % [sums[k][0], k, sums[k][1]])
	var st: Dictionary = player.state
	var t := Time.get_ticks_usec()
	for k in 50:
		root.get_node("Net").state_received.emit(st)
	print("[cost]   one new state from the rules: %.0f microseconds. %d nodes, %d of them left over" % [(Time.get_ticks_usec() - t) / 50.0,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
