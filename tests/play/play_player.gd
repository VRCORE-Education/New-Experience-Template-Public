extends "res://scripts/foundation/player.gd"
## A pretend student for tests/test_playthrough.gd: the real Player's fields and signals, with a PlayRig, and none of
## a headset's own set-up (alignment, room check, wrist, the home room's pad). It hears the class's state from Net
## as a real Player does.

func _ready() -> void:
	rig = load("res://tests/play/play_rig.gd").new()
	add_child(rig)
	rig.setup(null, Color.WHITE)
	Net.state_received.connect(_on_state)

func _on_state(st: Dictionary) -> void:
	state = st
	var was := scene
	scene = str(st.get("scene", scene))
	paused = bool(st.get("paused", false))
	if scene != was:
		scene_changed.emit(was)
	state_changed.emit(st)

func _process(_delta: float) -> void:
	pass

func align_needed() -> bool:
	return false
