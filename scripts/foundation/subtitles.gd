class_name Subtitles
extends Node3D
## The subtitles of every spoken line (Voice.subtitle): a caption board low in front of the student, in this
## experience's text style (TextBoard.caption, docs/text-guidelines.md): the speaker's name in the eyebrow and the
## line below it.
##
## Comfort (nothing head-locked but the wrist and fades): the box hangs in the room where the line
## appeared. It turns to follow only after a big look away (DEAD_DEG) and moves only once the student has walked
## ANCHOR_SLACK from it, so it never slides with the head. It is always whole and always in view: narrow enough
## to fit inside the look-away, it follows a look up or down too, and with a wall, a shelf or the floor in the way it comes nearer and
## smaller by as much, so it looks the same size and never sits inside anything (`room`). A long line shows in parts, a sentence or two at a time,
## and every part stays up at least as long as a grade 3 reader needs (READ_WPM).

const DIST := 1.1
const DROP := -0.44            # below eye level (about 22 degrees)
const DEAD_DEG := 25.0         # look this far away and the box follows...
const FOLLOW := 3.0            # ...at this rate
const ANCHOR_SLACK := 0.45     # metres of walking before the box moves to catch up
const ANCHOR_JUMP := 2.5       # a head that moves this far in a frame was moved by the game: the box jumps too
const DEAD_UP := 28.0          # looking this far above the box raises it, and this far ...
const DEAD_DOWN := 26.0        # ... below it lowers it
const HIGHEST := 10.0          # degrees over eye level it goes at most, and ...
const LOWEST := -50.0          # ... the least
const NEAREST := 0.22          # it comes no nearer to the eyes than this much of the way (0.24 m), and only for a nose against a wall
const BACK_OUT := 3.0          # how fast it goes back out once there is room
const LINE_CHARS := 32         # letters on a line: three lines at most (docs/text-guidelines.md)
const PART_CHARS := 96         # a longer line shows in parts of about this many letters
const READ_WPM := 100.0        # a grade 3 child reads about 110 words a minute
const READ_FIND := 0.4         # seconds to find the box and the first word

## Gameplay's hook: how much of the way to the box is free, Callable(eye: Vector3, left: Vector3, right: Vector3) -> float: 1 when nothing
## stands between the eyes and the box's two ends, 0.5 when something does half way. Unset, only the floor counts. Cleared when the game
## closes (main.gd). WallLines.use sets it for a game with walls.
static var room := Callable()
static var inst: Subtitles     # this headset's own, or null on a screen without them
## How far from eye level the box hangs. A game that puts something to read right where the box goes raises it meanwhile.
var drop := DROP
var head: Node3D
var voice: Voice
## The line shown now ("" none), for tests.
var shown := ""
var who_shown := ""

var _board: TextBoard
var _alpha := 0.0
var _left := 0.0               # seconds the line stays up
var _parts: Array = []
var _part_at: Array = []
var _t := 0.0
var _yaw := 0.0
var _apos := Vector3.ZERO
var _up := 0.0                 # degrees over eye level
var _near := 1.0               # how much of the way out it hangs
var _placed := false
var _last_hp := Vector3.ZERO

func _ready() -> void:
	top_level = true
	inst = self
	_board = TextBoard.caption("", "", DIST, LINE_CHARS)
	add_child(_board)
	visible = false
	if voice:
		voice.subtitle.connect(show_line)

## How long a part of a line needs to stay up to be read.
static func read_secs(text: String) -> float:
	return text.split(" ", false).size() * 60.0 / READ_WPM + READ_FIND

## A line cut into parts of at most about max_chars: whole sentences, joined while they fit. Pure, for tests.
static func split_parts(text: String, max_chars := PART_CHARS) -> Array:
	if text.length() <= max_chars:
		return [text]
	var sentences := []
	var cur := ""
	for i in text.length():
		cur += text[i]
		if text[i] in ".!?" and (i + 1 >= text.length() or text[i + 1] == " "):
			sentences.append(cur.strip_edges())
			cur = ""
	if cur.strip_edges() != "":
		sentences.append(cur.strip_edges())
	var out := []
	for sn: String in sentences:
		if not out.is_empty() and (out[-1] as String).length() + 1 + sn.length() <= max_chars:
			out[-1] = out[-1] + " " + sn
		else:
			out.append(sn)
	return out

## Shows a line (Voice.subtitle): `who` on the tab ("" for none), the words, for `seconds`. Empty text hides the box.
func show_line(who: String, text: String, seconds: float) -> void:
	if text == "":
		_left = 0.0
		return
	_parts = split_parts(text)
	_part_at = [0.0]
	var letters := 0
	for p: String in _parts:
		letters += p.length()
	var cum := 0
	for k in range(1, _parts.size()):
		cum += (_parts[k - 1] as String).length()
		_part_at.append(seconds * float(cum) / maxf(1.0, letters))
	_t = 0.0
	_left = maxf(seconds + TextStyle.SPEECH_HOLD, float(_part_at[-1]) + read_secs(_parts[-1]))
	who_shown = who
	_board.set_eyebrow(who)
	_set_text(_parts[0])

func _set_text(t: String) -> void:
	shown = t
	_board.set_body(t)

func _process(delta: float) -> void:
	if _left > 0.0:
		_t += delta
		_left -= delta
		var i := 0
		while i + 1 < _part_at.size() and _t >= float(_part_at[i + 1]):
			i += 1
		if not _parts.is_empty() and shown != _parts[i]:
			_set_text(_parts[i])
		if _left <= 0.0:
			shown = ""
			who_shown = ""
	var on := _left > 0.0
	_alpha = move_toward(_alpha, 1.0 if on else 0.0, delta / (TextStyle.FADE_IN if on else TextStyle.FADE_OUT))
	visible = _alpha > 0.001
	if head == null or not head.is_inside_tree() or not visible:
		_placed = false
		return
	var eye := head.global_position
	var gaze := UiStyle.yaw_of(head.global_basis)
	if not _placed or eye.distance_to(_last_hp) > ANCHOR_JUMP:
		_yaw = gaze
		_apos = eye
		_up = _level()
		_near = 1.0
		_placed = true
	_last_hp = eye
	# where it is from the eyes now: the turn, and what they have walked since
	var at := _apos - eye + Basis(Vector3.UP, _yaw) * Vector3(0, 0, -DIST)
	var aside := angle_difference(atan2(-at.x, -at.z), gaze)
	if absf(aside) > deg_to_rad(DEAD_DEG):
		_yaw += aside * (1.0 - exp(-delta * FOLLOW))
	var off := eye - _apos
	if off.length() > ANCHOR_SLACK:
		_apos = _apos.lerp(eye - off.normalized() * ANCHOR_SLACK, 1.0 - exp(-delta * 4.0))
	_up = lerpf(_up, _level(), 1.0 - exp(-delta * FOLLOW * 2.0))
	var way := Vector3(_apos.x - eye.x, 0, _apos.z - eye.z) + Basis(Vector3.UP, _yaw) * Vector3(0, 0, -DIST)
	way.y = DIST * tan(deg_to_rad(_up))
	var b := Basis(Vector3.UP, atan2(-way.x, -way.z))
	var half := _board.board_size() * 0.5
	var free := (eye.y - 0.03) / maxf(0.01, half.y - way.y)     # the floor, for somebody crouching
	if room.is_valid():
		free = minf(free, float(room.call(eye, eye + way - b.x * half.x, eye + way + b.x * half.x)))
	free = clampf(free, NEAREST, 1.0)
	_near = minf(free, lerpf(_near, free, 1.0 - exp(-delta * BACK_OUT)))     # in at once, and out again slowly
	# upright where it usually hangs, and turned to the eyes as it goes up or down from there
	b = b * Basis(Vector3.RIGHT, deg_to_rad(_up) - atan2(drop, DIST))
	global_transform = Transform3D(b.scaled(Vector3.ONE * _near), eye + way * _near)
	_board.fade(_alpha)

## How high it should hang now, in degrees over eye level: where it usually does, unless that is out of sight.
func _level() -> float:
	var look := rad_to_deg(asin(clampf(-head.global_basis.z.normalized().y, -1.0, 1.0)))
	var usual := rad_to_deg(atan2(drop, DIST))
	return clampf(clampf(usual, look - DEAD_UP, look + DEAD_DOWN), LOWEST, HIGHEST)
