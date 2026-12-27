extends SceneTree
## The whole game in one go, many times faster than on a headset: the real game with simulated students goes through every scene of game.json,
## and round again, seen by a player who keeps looking about. It fails on any script error, and on anything that keeps growing from round to
## round, because what is left behind after each scene slows a headset down in the end.
##   godot --headless --fixed-fps 10 --path . -s res://tools/whole_game.gd -- --role=local --core-no-desktop --bots=12
##         [--rounds=4] [--each=60]      each: seconds of class time in a scene
## A game that is played rather than waited through gives its simulated students something to do (BotStudent.act_hook, Bots.pick_target), and
## its scenes the time they need: {"play": 300} in SECONDS below. Not in tools/check.sh: run it before a build for real headsets.

const SECONDS := {}            # scene id -> seconds, where --each isn't enough
const ROOM := 30               # nodes and left-over nodes that may come and go between two rounds

class Listener:
	extends Logger
	var errors: Array = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			errors.append("%s:%d %s" % [file, line, rationale if rationale != "" else code])

var main: Node
var player: Node
var frame := 0
var ears := Listener.new()

func _initialize() -> void:
	OS.add_logger(ears)
	_run.call_deferred()

func option(id: String, own: float) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % id):
			return float(a.get_slice("=", 1))
	return own

func _process(_d: float) -> bool:
	frame += 1
	if player and is_instance_valid(player) and player.rig:      # walking a wide ring, looking about, so everything gets seen
		var ring: Vector2 = load("res://scripts/foundation/play_area.gd").half(2.0)
		var a := frame * 0.013
		var at := Transform3D(Basis(Vector3.UP, a * 2.3), Vector3(sin(a * 0.4) * ring.x, 1.5, cos(a * 0.4) * ring.y))
		player.rig.origin.global_transform = Transform3D.IDENTITY
		player.rig.head.global_transform = at
		for i in 2:
			player.rig.hands[i].global_transform = at.translated_local(Vector3(-0.2 + 0.4 * i, -0.45, -0.25))
	return false

func counts() -> Dictionary:
	return {"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "left": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0}

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 3:
		await process_frame
	player = main.get("player")
	var sim: Node = main.get("sim")
	if sim == null or player == null:
		print("[whole] run it with -- --role=local")
		quit(1)
		return
	var ids: Array = sim.scene_ids()
	var rounds := maxi(3, int(option("rounds", 4)))
	var seen := []
	for r in rounds:
		for id: String in ids:
			sim.set_scene(id)
			var from: float = sim.t
			var ms := Time.get_ticks_msec()
			var frames := 0
			var secs: float = SECONDS.get(id, option("each", 60.0))
			while sim.t - from < secs and frames < secs * 100.0:
				await process_frame
				frames += 1
			print("[whole] round %d, %-10s %4d s of class in %.1f s, %.2f ms a frame" % [r + 1, id, roundi(sim.t - from), (Time.get_ticks_msec() - ms) / 1000.0,
				(Time.get_ticks_msec() - ms) / maxf(1.0, frames)])
		var c := counts()
		seen.append(c)
		print("[whole] round %d is over: %d nodes, %d left over, %d objects, %.1f MB" % [r + 1, c.nodes, c.left, c.objects, c.mb])
	# the first round fills what is kept on purpose. From the second one on nothing may go on growing.
	var bad := []
	var first: Dictionary = seen[1]
	var last: Dictionary = seen[-1]
	for k in ["nodes", "left"]:
		if int(last[k]) - int(first[k]) > ROOM:
			bad.append("%s went from %d to %d" % [k, first[k], last[k]])
	if last.objects > first.objects * 1.1 + 200:
		bad.append("objects went from %d to %d" % [first.objects, last.objects])
	for e in ears.errors.slice(0, 10):
		bad.append("script error at " + str(e))
	for b in bad:
		print("[whole] FAIL " + b)
	print("whole_game: %s" % ("PASS" if bad.is_empty() else "FAIL"))
	OS.remove_logger(ears)
	quit(0 if bad.is_empty() else 1)
