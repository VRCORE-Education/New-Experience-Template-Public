class_name XRRig
extends Rig
## The player's body: OpenXR on the Pico 4 Ultra or a Quest. Physical walking and turning only. On a laptop the
## Core SDK's desktop test mode finds this rig and drives it from keyboard, mouse or gamepad (xr is null then).

var xr: OpenXRInterface
var controllers: Array[XRController3D] = []
var _prev := [Vector3.ZERO, Vector3.ZERO]
var _vel := [Vector3.ZERO, Vector3.ZERO]
var _was := {}

static func start_xr(viewport: Viewport) -> OpenXRInterface:
	var i: OpenXRInterface = XRServer.find_interface("OpenXR")
	if i and i.is_initialized():
		viewport.use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var rates := i.get_available_display_refresh_rates()
		if rates.has(Config.refresh_rate) or rates.has(float(Config.refresh_rate)):
			i.display_refresh_rate = Config.refresh_rate
		Engine.physics_ticks_per_second = int(maxf(i.display_refresh_rate, 72.0))
		return i
	return null

func setup(interface: OpenXRInterface, col: Color) -> void:
	xr = interface
	color = col
	var o := XROrigin3D.new()
	add_child(o)
	origin = o
	var cam := XRCamera3D.new()
	cam.far = 900.0
	cam.near = 0.05
	o.add_child(cam)
	head = cam
	for side in ["left_hand", "right_hand"]:
		var c := XRController3D.new()
		c.tracker = side
		c.pose = &"grip"
		o.add_child(c)
		c.add_child(HandModel.create(c, side == "left_hand"))
		controllers.append(c)
		hands.append(c)
		c.button_pressed.connect(func(n: String): button_pressed.emit(0 if side == "left_hand" else 1, n))
	make_fade()
	if xr and xr.has_signal("pose_recentered"):
		xr.pose_recentered.connect(_on_recentre)

func is_xr() -> bool: return xr != null   # false in Core's desktop test mode
func grip(i: int) -> float: return controllers[i].get_float("grip")
func trigger(i: int) -> float: return controllers[i].get_float("trigger")
func haptic(i: int, strength := 0.5, seconds := 0.05) -> void:
	controllers[i].trigger_haptic_pulse("haptic", 0.0, strength, seconds, 0.0)
func hand_velocity(i: int) -> Vector3: return _vel[i]
func hold(i: int) -> Transform3D: return controllers[i].global_transform * HandModel.fist(i == 0)

func _physics_process(delta: float) -> void:
	for i in 2:
		var p := hands[i].global_position
		_vel[i] = _vel[i].lerp((p - _prev[i]) / maxf(delta, 0.001), 0.5)
		_prev[i] = p

# ------------------------------------------------------------------ recentring (S5-M1)
## Holding the Meta / Pico button recentres the headset: its tracking space jumps, and without this
## the shared floor would turn with it for the rest of the game. The head doesn't move in that instant,
## so its pose just before and just after says exactly how the tracking space moved.
signal recentre_kept(yaw_deg: float, shift_m: float)
var _last_head := Transform3D.IDENTITY
var _before := Transform3D.IDENTITY
var _recentre_wait := -1

## The recentre comes when the headset wakes from a pause too (system menu, taken off, proximity sensor). The head
## has then moved since the last frame we saw, so "head before" is stale and the delta is the student's own walk
## (2 to 6 m in real headset logs): it dragged the alignment away from the real room. A stale "before" is
## not used: a boundary-aligned rig re-derives its frame from the play area (the same rectangle, the nearest of its
## frames), and recentre_refit tells the player to lay out again.
signal recentre_refit
const FRESH_MS := 250
var _last_head_ms := 0

static func recentre_is_fresh(last_head_ms: int, now_ms: int) -> bool:
	return now_ms - last_head_ms <= FRESH_MS

func _on_recentre() -> void:
	if not recentre_is_fresh(_last_head_ms, Time.get_ticks_msec()):
		_recentre_wait = -1
		if align_method == "boundary" and xr and align_boundary(xr.get_play_area()):
			print("[align] recentre after a pause: re-fitted from the boundary")
			recentre_refit.emit()
		return
	_before = _last_head
	_recentre_wait = 2   # the new poses arrive within a frame or two

func _process(_delta: float) -> void:
	if _recentre_wait > 0:
		_recentre_wait -= 1
		if _recentre_wait == 0:
			_recentre_wait = -1
			var d := recentre_delta(_before, head.transform)
			var yaw := rad_to_deg(d.basis.get_euler().y)
			if absf(yaw) > 0.5 or d.origin.length() > 0.01:
				recentred(d)
				recentre_kept.emit(yaw, d.origin.length())
	_last_head = head.transform
	_last_head_ms = Time.get_ticks_msec()

## How the tracking space moved between two head poses taken an instant apart: turn about the
## vertical and a shift on the floor only (height and tilt are the head's own). Pure, for tests.
static func recentre_delta(before: Transform3D, after: Transform3D) -> Transform3D:
	return _flat(after) * _flat(before).affine_inverse()

static func _flat(t: Transform3D) -> Transform3D:
	var f := -t.basis.z
	return Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), Vector3(t.origin.x, 0, t.origin.z))
