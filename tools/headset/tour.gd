extends Node
## The laptop side of the frame rate test (tools/headset/fps-test.sh): the real game as the class's laptop, taking
## the class through every scene in game.json on a timer, so a headset goes through the whole game with nobody at
## the laptop. By hand:
##   godot --path . res://tools/headset/tour.tscn -- --role=server [--tour=lobby:60,play:120] [--each=90] [--expect=1]
## --tour picks the scenes and seconds (scene ids from game.json); without it every scene gets --each seconds
## (default 90). --expect=N waits for N headsets to join first (at most 3 minutes).
## A step can also be one of the Play tab's settings or buttons: --tour=setting_floor=6x6:5,action=start_now:3,play:120
## A headset nobody wears goes round by itself with tools/headset/walk.gd (docs/frame-rate.md). It prints "[tour] <scene> for
## N s at <unix time>" at each step, "[tour] done" at the end, then quits 10 s later.

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var each := 90.0
	var expect := 0
	var steps := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--each="):
			each = float(a.trim_prefix("--each="))
		elif a.begins_with("--expect="):
			expect = int(a.trim_prefix("--expect="))
		elif a.begins_with("--tour="):
			for part in a.trim_prefix("--tour=").split(",", false):
				var kv := part.split(":")
				steps.append([kv[0], float(kv[1]) if kv.size() > 1 else -1.0])
	var ids: Array = load("res://scripts/foundation/sim.gd").scene_ids()
	if steps.is_empty():
		for id in ids:
			steps.append([str(id), each])
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var sim: Node = main.get("sim")
	if sim == null:
		push_error("tour: no Sim (run with --role=server)")
		get_tree().quit(1)
		return
	var waited := 0.0
	while _headsets() < expect and waited < 180.0:
		if int(waited) % 15 == 0:
			print("[tour] waiting for headsets: %d of %d joined" % [_headsets(), expect])
		await get_tree().create_timer(1.0).timeout
		waited += 1.0
	print("[tour] %d headsets joined" % _headsets())
	for st in steps:
		var id := str(st[0])
		var secs := float(st[1]) if float(st[1]) > 0.0 else each
		if "=" in id:     # "setting_floor=6x6", "action=start_now"
			sim.call("core_control", {"kind": id.get_slice("=", 0), "id": id.get_slice("=", 1)})
			print("[tour] %s, then %d s" % [id, int(secs)])
			await get_tree().create_timer(secs).timeout
			continue
		if not (id in ids):
			print("[tour] no scene %s in game.json, skipped" % id)
			continue
		sim.call("set_scene", id)
		# the wall-clock time too, so the summary can match the headsets' samples to the scene
		print("[tour] %s for %d s at %.1f" % [id, int(secs), Time.get_unix_time_from_system()])
		await get_tree().create_timer(secs).timeout
	print("[tour] done at %.1f" % Time.get_unix_time_from_system())
	await get_tree().create_timer(10.0).timeout
	get_tree().quit()

func _headsets() -> int:
	var n := 0
	var net: Node = get_node_or_null("/root/Net")
	if net == null:
		return 0
	for p in (net.get("players") as Dictionary).values():
		if not bool((p as Dictionary).get("bot", false)):
			n += 1
	return n
