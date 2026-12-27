class_name AlignPrompt
extends Node3D
## "Not aligned" you can't miss (S5-U1, UI round). Until a headset in a shared room (the gym, or a home room
## two headsets share) is lined up with the class, a big friendly board stands in the world ahead of the
## student: "Line up with your class" and what to do, which is to stay put and ask the teacher. A student
## can't line up on their own (everyone must share one floor, or they walk into each
## other). A soft chime repeats every REMIND seconds so a student who turned away hears it. When the headset
## is aligned (Core's shared map or the room boundary), the board turns green, says "Lined up!" and fades.
## How a headset aligns is S5-M1's; this only tells the student.
## Comfort: a thing in the world, not stuck to the head. It stays put while you look about and is set down
## again in front of you only after you have looked well away (DEAD_DEG), like a notice board you can walk round.
## Made by player.gd. A text board heads-up prompt (docs/text-guidelines.md, kind 1): when the
## headset lines up its accent turns soft green.

const DIST := 1.6           # metres ahead of the eyes
const DROP := -0.12         # a little below eye level
const DEAD_DEG := 40.0
const FOLLOW := 1.5
const REMIND := 20.0        # seconds between chimes while not aligned
const DELAY := 4.0          # wait this long after start before asking (boundary alignment usually lands first)

var head: Node3D
var needed := false         # player.gd: a shared room and not aligned yet
var doubt := false:         # the laptop thinks this headset's floor is turned (S5-M1's AlignWatch)
	set(v):
		if v != doubt and _board and _done_t <= 0.0:
			_board.set_title(_title_text(v))
		doubt = v

var _board: TextBoard
var _alpha := 0.0
var _yaw := 0.0
var _placed := false
var _since := 0.0           # seconds since the game started (DELAY)
var _remind := 0.0
var _done_t := -1.0         # seconds left of the "Lined up!" moment

func _ready() -> void:
	top_level = true
	_board = TextBoard.prompt(_title_text(doubt), "Stay where you are\nand ask your teacher for help", DIST)
	add_child(_board)
	visible = false

## The headset has just lined up: a green "Lined up!" for a moment, then the board fades.
func done() -> void:
	if not visible:
		return
	_done_t = 1.6
	_board.set_title("Lined up!")
	_board.set_done(true)

func _process(delta: float) -> void:
	if head == null or not is_instance_valid(head) or not head.is_inside_tree():
		return
	_since += delta
	var show := (needed and _since >= DELAY) or _done_t > 0.0
	if _done_t > 0.0:
		_done_t -= delta
		if _done_t <= 0.0:
			show = needed   # faded out unless it is needed again
	_alpha = move_toward(_alpha, 1.0 if show else 0.0, delta / (TextStyle.FADE_IN if show else TextStyle.FADE_OUT))
	visible = _alpha > 0.001
	if not visible:
		_placed = false
		if not needed:
			_reset_look()
		return
	var eye := head.global_position
	var gaze := UiStyle.yaw_of(head.global_basis)
	if not _placed:
		_yaw = gaze
		_placed = true
		_remind = 0.0
	# set down again ahead only after a big look away, and slowly
	var off := angle_difference(_yaw, gaze)
	if absf(off) > deg_to_rad(DEAD_DEG):
		_yaw = lerp_angle(_yaw, gaze, 1.0 - exp(-delta * FOLLOW))
	var b := Basis(Vector3.UP, _yaw)
	var at := eye + b * Vector3(0, DROP, -DIST)
	var to_eye := eye - at
	global_transform = Transform3D(Basis(Vector3.UP, atan2(to_eye.x, to_eye.z)), at)
	_board.fade(_alpha)
	# a soft chime now and then while it is still needed
	if needed and _done_t <= 0.0:
		_remind -= delta
		if _remind <= 0.0:
			_remind = REMIND
			Tones.play(self, "chime", -14.0)

func _title_text(d: bool) -> String:
	return "Let's check your floor" if d else "Line up with your class"

func _reset_look() -> void:
	_board.set_title(_title_text(doubt))
	_board.set_done(false)
