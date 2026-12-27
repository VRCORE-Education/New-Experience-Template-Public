class_name Notice
extends Node3D
## One line of news for the student, in the world a little below eye level ("Paused", "Looking for the class's
## laptop..."). Like the alignment board it is a thing in the world, not stuck to the head: it stays put while
## the student looks about and is set down in front of them again only after a big look away. Empty text hides it.
## A text board heads-up prompt (docs/text-guidelines.md, kind 1), the only kind drawn over the world.

const DIST := 1.4
const DROP := -0.25
const DEAD_DEG := 35.0
const FOLLOW := 2.0

var head: Node3D
var text := "":
	set(v):
		if v != text:
			text = v
			if _board and v != "":
				_board.set_title(v)

var _board: TextBoard
var _alpha := 0.0
var _yaw := 0.0
var _placed := false

func _ready() -> void:
	top_level = true
	_board = TextBoard.prompt(text, "", DIST)
	add_child(_board)
	visible = false

func _process(delta: float) -> void:
	if head == null or not head.is_inside_tree():
		return
	var show := text != ""
	_alpha = move_toward(_alpha, 1.0 if show else 0.0, delta / (TextStyle.FADE_IN if show else TextStyle.FADE_OUT))
	visible = _alpha > 0.001
	if not visible:
		_placed = false
		return
	var gaze := UiStyle.yaw_of(head.global_basis)
	if not _placed:
		_yaw = gaze
		_placed = true
	if absf(angle_difference(_yaw, gaze)) > deg_to_rad(DEAD_DEG):
		_yaw = lerp_angle(_yaw, gaze, 1.0 - exp(-delta * FOLLOW))
	var eye := head.global_position
	var at := eye + Basis(Vector3.UP, _yaw) * Vector3(0, DROP, -DIST)
	var to_eye := eye - at
	global_transform = Transform3D(Basis(Vector3.UP, atan2(to_eye.x, to_eye.z)), at)
	_board.fade(_alpha)
