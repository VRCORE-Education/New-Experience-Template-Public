class_name RoomCheck
extends Node3D
## Warns the student, in the headset, when the play space can't be walked:
##   stationary - no room-scale boundary (Quest "Stationary" mode, or no play area on a Pico).
##                The game asks for the STAGE space; without a boundary the runtime has none, so
##                Godot falls back to a space centred on the head and walking goes nowhere useful.
##   small      - a boundary smaller than MIN_SIDE on a side.
##   floor      - the eyes sit near the floor for a while: the floor height is wrong.
## The message floats just above eye level and follows the view lazily, shows for SHOW_FOR
## seconds, and comes back every REPEAT_AFTER seconds until the problem is gone. The game keeps
## running underneath, and the laptop gets a "room_warning" event so the teacher can help.

const MIN_SIDE := 2.0        # metres; a Quest "Stationary" circle reports about 2 x 2 or less
const CHECK_EVERY := 2.0
const SHOW_FOR := 15.0
const REPEAT_AFTER := 60.0
const MAX_SHOWS := 3        # the same problem comes back at most this often (S4-PT2: it reappeared in every scene)
const BELOW_EYES := -0.22   # under the eye line, clear of the task cards and notice boards above it (S4-PT2)
var _shows := 0
const FLOOR_EYE_MAX := 0.4   # eyes this close to the "floor" for FLOOR_SECONDS = floor not set
const FLOOR_SECONDS := 8.0
const DIST := 1.2
const TIGHT_SIDE := 3.0     # under this a home room is tighter than the game's smallest layout
const LIVING_SIDE := 4.5    # from this the 15 x 15 ft layout fits

## The boundary's size (metres, x and z), once it's a usable room-scale area: Player picks the
## room's layout from it when Config.room == "auto" (S5-N1). Emitted again if the boundary changes.
signal measured(side: Vector2)
var _measured := Vector2.ZERO
var area := PackedVector3Array()   # the last usable play area, in tracking space (Rig.align_boundary)

var xr: XRInterface
var head: Node3D
var origin: Node3D
var problem := ""
var _board: TextBoard   # a heads-up prompt (docs/text-guidelines.md, kind 1): the first line is its title
var _t := CHECK_EVERY - 0.5   # first check half a second in
var _shown := 0.0
var _repeat := 0.0
var _low := 0.0
var _yaw := 0.0
var _side := Vector2.ZERO
var _logged := false

func _ready() -> void:
	_board = TextBoard.prompt("", "", DIST)
	_board.visible = false
	add_child(_board)
	if xr and xr.has_signal("play_area_changed"):
		xr.play_area_changed.connect(func(_mode): _t = CHECK_EVERY)

## The home-room layout for a boundary of this size (metres a side), "living" (15 x 15 ft) or "small"
## (10 x 10 ft); a room under TIGHT_SIDE still gets "small", and the room check says it's tight. Pure.
static func layout_for(side: Vector2) -> String:
	return "living" if minf(side.x, side.y) >= LIVING_SIDE else "small"

## What's wrong with this play space: "stationary", "small" or "" (fine). Pure, for tests.
static func describe(mode: int, area: PackedVector3Array) -> String:
	if mode != XRInterface.XR_PLAY_AREA_STAGE or area.size() < 3:
		return "stationary"
	var s := area_size(area)
	return "small" if minf(s.x, s.y) < MIN_SIDE else ""

static func area_size(area: PackedVector3Array) -> Vector2:
	if area.is_empty():
		return Vector2.ZERO
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in area:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	return hi - lo

static func message(what: String, quest: bool, side := Vector2.ZERO) -> String:
	match what:
		"stationary":
			if quest:
				return "Walking won't work yet: this headset is set to Stationary.\nPress the Meta button, open Quick Settings > Boundary, choose Roomscale and draw your play space. Then restart the game."
			return "Walking won't work yet: this headset has no play area.\nOpen Settings > Boundary, set up a play area that covers your space. Then restart the game."
		"small":
			var how := "Press the Meta button, open Quick Settings > Boundary, choose Roomscale and draw" if quest else "Open Settings > Boundary and redraw"
			return "Your boundary is only %.1f x %.1f m, too small to walk the scene.\n%s it around the whole play space. Then restart the game." % [side.x, side.y, how]
		"tight":
			return "Your play area is %.1f x %.1f m. The game fits best in at least 3 x 3 m:\nmove what you can, redraw the boundary a little bigger, then restart the game." % [side.x, side.y]
		"floor":
			return "The floor height looks wrong.\nOpen the headset's boundary settings and set the floor again (touch the floor with a controller)."
	return ""

func _process(delta: float) -> void:
	if xr == null or head == null or origin == null:
		return
	# eye height above this headset's floor (tracking space, before any game move)
	var eye := (origin.global_transform.affine_inverse() * head.global_transform).origin.y
	_low = _low + delta if eye < FLOOR_EYE_MAX else 0.0
	_t += delta
	if _t >= CHECK_EVERY:
		_t = 0.0
		_check()
	if problem != "":
		_repeat -= delta
		if _repeat <= 0.0 and _shows < MAX_SHOWS:
			_show()
	_shown -= delta
	_board.visible = _shown > 0.0 and problem != ""
	if _board.visible:
		var f := -head.global_transform.basis.z
		var want := atan2(-f.x, -f.z)
		if absf(angle_difference(_yaw, want)) > deg_to_rad(25):
			_yaw = lerp_angle(_yaw, want, minf(1.0, delta * 3.0))
		var b := Basis(Vector3.UP, _yaw)
		global_transform = Transform3D(b, head.global_position + b * Vector3(0, BELOW_EYES, -DIST))

func _check() -> void:
	var area := xr.get_play_area()
	_side = area_size(area)
	var p := describe(xr.get_play_area_mode(), area)
	if p == "" and _low >= FLOOR_SECONDS:
		p = "floor"
	if p == "" and _side.distance_to(_measured) > 0.25:
		_measured = _side
		self.area = area
		measured.emit(_side)
	var cfg := get_node_or_null("/root/Config")
	if p == "" and cfg and cfg.get("room_auto") and minf(_side.x, _side.y) < TIGHT_SIDE:
		p = "tight"
	if p == problem and _logged:
		return
	if not _logged:   # once per run: the boundary and where the head stands in it, for headset tests
		_logged = true
		var hp := (origin.global_transform.affine_inverse() * head.global_transform).origin
		print("[room] boundary %.2f x %.2f m (mode %d), head at %.2f, %.2f" % [_side.x, _side.y, xr.get_play_area_mode(), hp.x, hp.z])
	if p == problem:
		return
	problem = p
	_shows = 0
	if p == "":
		_shown = 0.0
		return
	var words := message(p, OS.get_model_name().to_lower().contains("quest"), _side)
	_board.set_title(words.get_slice("\n", 0))
	_board.set_body(words.substr(words.find("\n") + 1) if words.contains("\n") else "")
	_show()
	print("[room] %s (mode %d, %.1f x %.1f m)" % [p, xr.get_play_area_mode(), _side.x, _side.y])
	# looked up at run time so tests can load this class without the autoloads
	var net := get_node_or_null("/root/Net")
	if net:
		net.send_event("room_warning", {"problem": p, "mode": xr.get_play_area_mode(),
			"w": snappedf(_side.x, 0.1), "d": snappedf(_side.y, 0.1), "device": OS.get_model_name()})

func _show() -> void:
	_shown = SHOW_FOR
	_repeat = REPEAT_AFTER
	_shows += 1
	var f := -head.global_transform.basis.z
	_yaw = atan2(-f.x, -f.z)
