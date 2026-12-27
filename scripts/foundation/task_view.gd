class_name TaskView
extends Node
## A student's own task list on their wrist (TaskList): the scene's tasks, one a line, a done one marked "Done", on the
## far half of the watch (UiStyle.wrist slot 1). A soft bell when one of theirs is ticked. Shown only in a scene with
## tasks, and never on a teacher's headset. Each headset's own view of the shared "tasks" state.

var player: Player
var _label: Label3D
var _had := []
var _scene := ""

func setup(p: Player) -> TaskView:
	player = p
	name = "TaskView"
	p.state_changed.connect(_on_state)
	return self

func _ready() -> void:
	if player.rig.hands.size() > 0:
		_label = UiStyle.wrist(player.rig.hands[0], 1)
		_label.name = "Tasks"
		_label.text = ""

## The wrist's words for a scene's tasks and the ones done: one line each. (Tests read it.)
static func text_for(scene_id: String, done: Array) -> String:
	var lines := []
	for t in TaskList.list_for(scene_id):
		var id := str(t.get("id", ""))
		lines.append(("Done: " if id in done else "") + str(t.get("text", id)))
	return "\n".join(lines)

func _on_state(st: Dictionary) -> void:
	if _label == null:
		return
	var teachers: Array = (st.get("teachers", []) as Array).map(func(x): return int(x))
	var tasks: Dictionary = (st.get("systems", {}) as Dictionary).get("tasks", {})
	if player.seat in teachers or TaskList.list_for(player.scene).is_empty():
		_label.text = ""
		_had = []
		_scene = ""
		return
	var mine: Array = (tasks.get("ticks", {}) as Dictionary).get(str(player.seat), [])
	if player.scene == _scene and mine.size() > _had.size():
		Tones.play(self, "bell", -16.0)   # one of theirs was just ticked
	_scene = player.scene
	_had = mine.duplicate()
	_label.text = text_for(player.scene, mine)
