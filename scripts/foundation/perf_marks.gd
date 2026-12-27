class_name PerfMarks
extends Node
## Scene marks beside the headset's frame rate samples, so the frame rate test (tools/headset/fps-test.sh) can say
## how fast each scene ran. The Core SDK writes one sample a second to user://core_perf/<date>.jsonl but knows
## nothing of the game's scenes, so this writes a line to user://core_perf/<date>-scenes.jsonl each time this
## headset's scene changes: {"kind": "scene", "t", "device", "headset", "scene"}, with the same clock, device and
## headset as the SDK's samples. tools/headset/pull-perf.sh copies both files off the headset and
## tools/headset/perf_summary.py splits the samples by scene.
## Headset only (Core.perf.on_headset), or when `force` is set (tests). It only reads: nothing here feeds the Sim.

var player: Player
var force := false
var path := ""            # set by a test; otherwise user://core_perf/<date>-scenes.jsonl
var _last := ""
var _file: FileAccess

func setup(p: Player) -> PerfMarks:
	player = p
	name = "PerfMarks"
	p.state_changed.connect(_on_state)
	return self

func _on_state(st: Dictionary) -> void:
	var sc := str(st.get("scene", ""))
	if SessionLog.place != "":
		sc = SessionLog.place   # a game whose students walk on alone: where this one is, not the class
	if sc == "" or sc == _last:
		return
	if not force and (Core.perf == null or not Core.perf.on_headset):
		return
	_last = sc
	write(sc)

func write(scene: String) -> void:
	if _file == null:
		if path == "":
			DirAccess.make_dir_recursive_absolute("user://core_perf")
			path = "user://core_perf/%s-scenes.jsonl" % Time.get_date_string_from_system()
		_file = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
		if _file == null:
			return
		_file.seek_end()
	_file.store_line(JSON.stringify({"kind": "scene", "t": Time.get_unix_time_from_system(),
		"device": OS.get_model_name(), "headset": Core._device if Core._device != "" else OS.get_unique_id().left(12),
		"scene": scene}))
	_file.flush()
	print("[perf] scene %s" % scene)
