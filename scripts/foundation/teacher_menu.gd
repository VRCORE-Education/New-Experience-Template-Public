class_name TeacherMenu
extends Node3D
## The hand menu on a teacher's headset, for a teacher who plays inside the
## lesson. The facilitator makes a headset a teacher with the Play tab's
## "Teacher headset" setting (or the Teacher button beside its seat on the laptop panel). That headset then:
##   - has this menu: X on the left controller opens and closes it, over the left hand, palm up;
##   - shows "Teacher" on its name tag to everyone (Classmates.teachers);
##   - is left out of the class report, Student Analytics, the task lists and the count of students (Sim.students()).
##
## The menu's buttons: Pause or Resume the class, a Chime, and the game's one-tap buttons for the scene the class is
## in (game.json "actions", Sim.actions_in). Never a change of scene: the console's Play tab owns which scene is sent,
## and a headset that moved the class on its own would leave the Play tab out of step.
## Pressed with the right controller's trigger while it points at a button (the OpenXR aim pose, CoreAim.of), or by
## touching a button with the right index finger. Each press goes through the log (Net.send_event("teacher", ...)), and the
## Sim does it only if that seat is a teacher (Sim._teacher_asks), so every headset does it at the same step.

const AT := Vector3(0.0, 0.10, 0.02)   # over the left hand's back, toward the eyes
const GAP := 0.012                     # metres between buttons
const READ_AT := 0.45                  # the menu is read at about a raised hand's distance
const TOUCH_M := 0.02                  # the right index finger's tip, as it is drawn, this close to a button presses it

var player: Player
var _buttons: Array = []               # [TextBoard, {"ask", "id"}]
var _open := false
var _signature := ""
var _touching := -1

func setup(p: Player) -> TeacherMenu:
	player = p
	name = "TeacherMenu"
	visible = false
	p.rig.button_pressed.connect(_on_button)
	p.state_changed.connect(func(_st: Dictionary): _refresh())
	return self

func _ready() -> void:
	if player and player.rig.hands.size() > 0:
		reparent.call_deferred(player.rig.hands[0], false)
		position = AT
		rotation_degrees = Vector3(-55, 0, 0)

## Whether this headset is a teacher now.
func is_teacher() -> bool:
	return player != null and player.seat > 0 and player.seat in (player.state.get("teachers", []) as Array).map(func(x): return int(x))

func _on_button(hand: int, button: String) -> void:
	if not is_teacher():
		return
	if hand == 0 and button == "ax_button":
		_open = not _open
		_refresh()
	elif hand == 1 and button == "trigger_click" and _open:
		var i := _aimed()
		if i >= 0:
			_press(i)

func _refresh() -> void:
	if not is_teacher():
		_open = false
	visible = _open
	var items := buttons_for(player.state if player else {}, player.scene if player else "")
	var sig := JSON.stringify(items)
	if sig == _signature:
		return
	_signature = sig
	for b in _buttons:
		(b[0] as Node).queue_free()
	_buttons.clear()
	var y := 0.0
	for it: Dictionary in items:
		var tb := TextBoard.tag(str(it.title), READ_AT).no_reveal()   # a menu button: always there
		tb.name = "Button_" + str(it.get("id", it.ask))
		add_child(tb)
		var h := tb.board_size().y
		tb.position = Vector3(0, -y - h * 0.5, 0)
		y += h + GAP
		_buttons.append([tb, it])

## The menu's buttons for a class state and scene: [{"ask", "id"?, "title"}]. (Tests read it.)
static func buttons_for(st: Dictionary, scene: String) -> Array:
	var out := [{"ask": "pause", "title": "Resume the class" if bool(st.get("paused", false)) else "Pause the class"},
		{"ask": "chime", "title": "Chime"}]
	for a in Sim.actions_in(scene):
		out.append({"ask": "action", "id": str(a.get("id", "")), "title": str(a.get("title", a.get("id", "")))})
	return out

func _press(i: int) -> void:
	var it: Dictionary = _buttons[i][1]
	var data := {"ask": str(it.ask)}
	if it.has("id"):
		data["id"] = str(it.id)
	Net.send_event("teacher", data)
	Tones.play(self, "knock", -18.0)
	var c := player.rig.hands[1] as XRController3D if player.rig.hands.size() > 1 else null
	if c:
		c.trigger_haptic_pulse("haptic", 0.0, 0.25, 0.06, 0.0)

## The button the right controller points at, or -1.
func _aimed() -> int:
	if player.rig.hands.size() < 2:
		return -1
	var c := player.rig.hands[1] as XRController3D
	if c == null:
		return -1
	var aim := CoreAim.of(c)
	var inv := global_transform.affine_inverse()
	var o := inv * aim.origin
	var d := inv.basis * -aim.basis.z
	if absf(d.z) < 0.001:
		return -1
	var t := -o.z / d.z
	if t < 0.0 or t > 2.0:
		return -1
	return _button_at(o + d * t)

## Which button covers a spot on the menu's plane (menu's own frame), or -1.
func _button_at(p: Vector3) -> int:
	for i in _buttons.size():
		var tb: TextBoard = _buttons[i][0]
		var s := tb.board_size() * 0.5
		if absf(p.x - tb.position.x) <= s.x and absf(p.y - tb.position.y) <= s.y:
			return i
	return -1

func _process(_delta: float) -> void:
	if not _open or player.rig.hands.size() < 2:
		_touching = -1
		return
	var p := to_local(HandModel.index_finger((player.rig.hands[1] as Node3D).global_transform, false)[1])
	var i := _button_at(Vector3(p.x, p.y, 0.0)) if absf(p.z) < TOUCH_M else -1
	if i >= 0 and i != _touching:
		_press(i)
	_touching = i
