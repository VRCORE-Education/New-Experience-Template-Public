class_name CoreDesktop
extends Node
## Desktop test mode: play a VR game on the laptop with no headset.
##
## The game keeps its normal VR rig (XROrigin3D + XRCamera3D + XRController3D). This node
## registers fake "head", "left_hand" and "right_hand" trackers with the XRServer and moves
## them from keyboard, mouse or gamepad, so XRCamera3D and XRController3D follow them exactly
## as they would follow a Pico. Buttons and triggers arrive through the same tracker inputs
## (trigger, grip, ax_button, by_button, menu_button, primary...), so grabbing, the B+Y
## alignment and wrist panels work without any desktop-only code in the game.
##
## The view is third person, like Pilgrim: a camera follows behind your body and swings round
## to follow when you walk. V switches to first person (the headset's own view).
##
## Movement is "physical walking": the head moves through tracking space, like a student
## walking in the gym. Teleports and alignment that move the XROrigin3D still work.
##
## Keyboard and mouse                         Gamepad (Xbox layout)
##   WASD         walk (Shift: hurry)            left stick    walk (L3: hurry)
##   mouse        look / orbit the camera        right stick   look / orbit
##   wheel        camera distance                D-pad up/down camera distance
##   left click   right trigger                  RT / LT       right / left trigger
##   right click  right grip                     RB / LB       right / left grip
##   E / Q        left trigger / left grip       A / X         A (right) / X (left)
##   R / X        A (right) / X (left)           B / Y         B (right) / Y (left)
##   B / Y        B (right) / Y (left)           Start         menu
##   F            swing the right hand           R3            first / third person
##   C            crouch (child height)
##   arrow keys   turn and look (no mouse needed)
##   M menu, V first/third person, F1 performance panel, Esc free the mouse
## Hold B and Y together (keys or gamepad) for the B+Y alignment.

signal view_changed(third_person: bool)

## Standing eye height in metres. --core-height=1.35 to test as a younger student.
var eye_height := 1.6
## Walking speed (a student walking in the gym) and hurried speed.
var walk_speed := 1.3
var hurry_speed := 2.6
## Keep the head inside this rectangle of tracking space (centre x, z and size), like a
## headset's boundary. Zero size = no limit. --core-bounds=3.66x3.66 for a 12 ft garage room.
var bounds := Rect2()
var third_person := true
## Draw the SDK's stand-in body for you in third person. A game that draws the local player
## itself (with its real character) sets this false and puts that body on LOCAL_BODY_LAYER, so
## the third-person camera sees it but the headset view (and the fps prediction) doesn't.
var show_body := true:
	set(v):
		show_body = v
		if body:
			body.visible = v and third_person
## How far the hands reach in front of the head when you press a trigger or grip.
var reach := 0.5
## --core-autowalk: walk a slow circle on its own (for unattended load tests and screenshots).
var autowalk := false
var _auto_t := 0.0

# Pilgrim's follow camera (src/camera.js), scaled down for people-sized spaces.
const CAM_DIST := 2.6
const CAM_HEIGHT := 1.0           # above the eyes, at full distance
const TURN_SPEED := 2.2           # rad/s for keys/sticks
const AUTO_TURN := 1.2            # rad/s at full walking speed, walking across the view
const HANDS_OFF := 0.8            # s after you last turned the camera before it follows by itself
const EASE_IN := 1.2
const LEAD := 0.18                # look this many seconds ahead of the walk
const EASE_OUT := 2.0             # backing out once a wall stops blocking

var origin: XROrigin3D            # the game's rig, found automatically
var xr_camera: XRCamera3D
var camera: Camera3D              # the third-person camera
var body: CoreAvatar

var head_tracker: XRPositionalTracker
var hand_trackers: Array[XRControllerTracker] = []

# Tracking-space state.
var _pos := Vector3.ZERO          # feet, on the floor
var _look_yaw := 0.0              # where the head points (Godot yaw, radians)
var _look_pitch := 0.0
var _crouch := false
var _cam_yaw := 0.0               # camera's orbit angle round the player
var _cam_pitch := 0.25
var _cam_dist := CAM_DIST
var _reach_dist := CAM_DIST
var _since_turn := 10.0
var _vel := Vector3.ZERO
var _swing := 0.0
var _hand_pos := [Vector3.ZERO, Vector3.ZERO]
var _hand_vel := [Vector3.ZERO, Vector3.ZERO]
var _reaching := [false, false]
var _inputs := [{}, {}]           # what we last told each hand tracker
var _mouse_trigger := false
var _mouse_grip := false
var _look_target := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _ready_done := false

const LOCAL_BODY_LAYER := 1 << 19   # layer 20: drawn by the laptop's camera only, never the headset view


func _ready() -> void:
	process_priority = -100   # move the trackers before the game reads them
	var args := Core._args()
	if args.has("core-height"):
		eye_height = float(args["core-height"])
	if args.has("core-bounds"):
		var wh := str(args["core-bounds"]).split("x")
		if wh.size() == 2:
			var w := float(wh[0]); var d := float(wh[1])
			bounds = Rect2(-w / 2.0, -d / 2.0, w, d)
	if args.has("core-first-person"):
		third_person = false
	autowalk = args.has("core-autowalk")
	_make_trackers()


func _make_trackers() -> void:
	head_tracker = XRPositionalTracker.new()
	head_tracker.type = XRServer.TRACKER_HEAD
	head_tracker.name = &"head"
	XRServer.add_tracker(head_tracker)
	for side in ["left_hand", "right_hand"]:
		var t := XRControllerTracker.new()
		t.type = XRServer.TRACKER_CONTROLLER
		t.name = StringName(side)
		t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == "left_hand" else XRPositionalTracker.TRACKER_HAND_RIGHT
		t.profile = "/interaction_profiles/bytedance/pico4_controller"
		XRServer.add_tracker(t)
		hand_trackers.append(t)


func _exit_tree() -> void:
	if head_tracker:
		XRServer.remove_tracker(head_tracker)
	for t in hand_trackers:
		XRServer.remove_tracker(t)


## Places the student at a spot in tracking space (metres), facing yaw (radians).
func place(pos: Vector3, yaw := 0.0) -> void:
	_pos = Vector3(pos.x, 0, pos.z)
	_look_yaw = yaw
	_cam_yaw = yaw


## The head in world space (what the headset would see from).
func head_global() -> Transform3D:
	return (origin.global_transform if is_instance_valid(origin) else Transform3D.IDENTITY) * _head_local()


func _head_local() -> Transform3D:
	var h := eye_height * (0.72 if _crouch else 1.0)
	return Transform3D(Basis.from_euler(Vector3(_look_pitch, _look_yaw, 0)), _pos + Vector3(0, h, 0))


func _find_rig() -> bool:
	if is_instance_valid(origin) and is_instance_valid(xr_camera):
		return true
	var cams := get_tree().root.find_children("*", "XRCamera3D", true, false)
	if cams.is_empty():
		return false
	xr_camera = cams[0]
	var p := xr_camera.get_parent()
	while p and not (p is XROrigin3D):
		p = p.get_parent()
	if p == null:
		return false
	origin = p
	_setup_view()
	return true


func _setup_view() -> void:
	camera = Camera3D.new()
	camera.name = "CoreDesktopCamera"
	camera.fov = 70
	camera.near = 0.05
	camera.far = xr_camera.far
	camera.cull_mask = xr_camera.cull_mask | LOCAL_BODY_LAYER
	origin.add_child(camera)
	body = CoreAvatar.new().setup(Color(0.85, 0.55, 0.25), LOCAL_BODY_LAYER)
	body.smooth = 40.0
	origin.get_parent().add_child(body)
	# The headset view must not see your own body (it doesn't in VR either).
	xr_camera.cull_mask &= ~LOCAL_BODY_LAYER
	_cam_yaw = _look_yaw
	_cam_look = head_global().origin
	_set_view(third_person)
	_ready_done = true
	# Mouse look straight away (Esc frees the mouse, a click takes it back).
	if DisplayServer.get_name() != "headless" and DisplayServer.window_is_focused():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _set_view(tp: bool) -> void:
	third_person = tp
	if camera:
		if tp:
			camera.make_current()
		else:
			xr_camera.make_current()
	if body:
		body.visible = tp and show_body
	view_changed.emit(tp)


# ---------------------------------------------------------------- input

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		match e.button_index:
			MOUSE_BUTTON_LEFT: _mouse_trigger = e.pressed
			MOUSE_BUTTON_RIGHT: _mouse_grip = e.pressed
			MOUSE_BUTTON_WHEEL_UP: _cam_dist = clampf(_cam_dist - 0.25, 0.8, 7.0)
			MOUSE_BUTTON_WHEEL_DOWN: _cam_dist = clampf(_cam_dist + 0.25, 0.8, 7.0)
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_turn(-e.relative.x * 0.003, -e.relative.y * 0.003)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_V: _set_view(not third_person)
			KEY_C: _crouch = not _crouch
			KEY_F: _swing = 0.3
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_RIGHT_STICK: _set_view(not third_person)
			JOY_BUTTON_DPAD_UP: _cam_dist = clampf(_cam_dist - 0.4, 0.8, 7.0)
			JOY_BUTTON_DPAD_DOWN: _cam_dist = clampf(_cam_dist + 0.4, 0.8, 7.0)


func _turn(dyaw: float, dpitch: float) -> void:
	_since_turn = 0.0
	if third_person:
		_cam_yaw += dyaw
		_cam_pitch = clampf(_cam_pitch - dpitch, -0.5, 1.2)
	else:
		_look_yaw += dyaw
		_look_pitch = clampf(_look_pitch + dpitch, -1.4, 1.4)


static func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


static func _joy_axis(a: JoyAxis) -> float:
	var v := 0.0
	for d in Input.get_connected_joypads():
		var x := Input.get_joy_axis(d, a)
		if absf(x) > absf(v):
			v = x
	return v if absf(v) > 0.15 else 0.0


static func _joy(b: JoyButton) -> bool:
	for d in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(d, b):
			return true
	return false


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if not _find_rig():
		return
	delta = minf(delta, 0.1)
	_since_turn += delta

	# Turn and look: right stick, or the arrow keys.
	var kx := (1.0 if _key(KEY_RIGHT) else 0.0) - (1.0 if _key(KEY_LEFT) else 0.0)
	var ky := (1.0 if _key(KEY_DOWN) else 0.0) - (1.0 if _key(KEY_UP) else 0.0)
	if kx != 0.0 or ky != 0.0:
		_turn(-kx * TURN_SPEED * delta, -ky * TURN_SPEED * 0.5 * delta)
	var sx := _joy_axis(JOY_AXIS_RIGHT_X)
	var sy := _joy_axis(JOY_AXIS_RIGHT_Y)
	if sx != 0.0 or sy != 0.0:
		_turn(-sx * TURN_SPEED * delta, -sy * TURN_SPEED * 0.6 * delta)

	# Walk, relative to the view.
	var mv := Vector2(_joy_axis(JOY_AXIS_LEFT_X), _joy_axis(JOY_AXIS_LEFT_Y))
	if _key(KEY_W): mv.y -= 1
	if _key(KEY_S): mv.y += 1
	if _key(KEY_A): mv.x -= 1
	if _key(KEY_D): mv.x += 1
	if autowalk:
		_auto_t += delta
		var ang := _auto_t * 0.25
		var goal := Vector3(sin(ang) * 2.5, 0, cos(ang) * 2.5 - 1.0)
		var to := Basis(Vector3.UP, -_cam_yaw) * (goal - _pos)
		mv = Vector2(to.x, to.z).limit_length(0.8)
	if mv.length() > 1.0:
		mv = mv.normalized()
	var hurry := _key(KEY_SHIFT) or _joy(JOY_BUTTON_LEFT_STICK)
	var view_yaw := _cam_yaw if third_person else _look_yaw
	var want := Basis(Vector3.UP, view_yaw) * Vector3(mv.x, 0, mv.y) * (hurry_speed if hurry else walk_speed)
	_vel = _vel.lerp(want, 1.0 - exp(-10.0 * delta))
	_pos += _vel * delta
	if bounds.size != Vector2.ZERO:
		_pos.x = clampf(_pos.x, bounds.position.x, bounds.end.x)
		_pos.z = clampf(_pos.z, bounds.position.y, bounds.end.y)

	if third_person:
		_third_person(delta)

	_update_trackers(delta)
	if body:
		var h := head_global()
		body.set_pose(h.origin, _look_yaw + origin.global_rotation.y, _look_pitch,
			_hand_world(0), _hand_world(1))


func _third_person(delta: float) -> void:
	# Pilgrim's auto-follow: walking across the view swings the camera round behind you,
	# strongest when walking square to it, fading out when walking toward the camera.
	var speed := Vector2(_vel.x, _vel.z).length()
	if speed > 0.05:
		var off := wrapf(atan2(-_vel.x, -_vel.z) - _cam_yaw, -PI, PI)
		var e := clampf((_since_turn - HANDS_OFF) / EASE_IN, 0.0, 1.0)
		var facing := clampf(cos(off) * 2.0 + 1.0, 0.0, 1.0)
		var weight := e * e * (3.0 - 2.0 * e) * minf(1.0, speed / walk_speed) * facing
		_cam_yaw += sin(off) * AUTO_TURN * weight * delta
		# The head turns to face where you walk, like a person does.
		_look_yaw += wrapf(atan2(-_vel.x, -_vel.z) - _look_yaw, -PI, PI) * minf(1.0, 6.0 * delta)
	# The head looks where the camera looks (so gaze, dwell and the headset view follow the mouse).
	if speed <= 0.05 or _since_turn < HANDS_OFF:
		_look_yaw += wrapf(_cam_yaw - _look_yaw, -PI, PI) * minf(1.0, 8.0 * delta)
	_look_pitch = lerpf(_look_pitch, clampf(-_cam_pitch * 0.9 + 0.15, -1.0, 0.6), minf(1.0, 8.0 * delta))

	var og := origin.global_transform
	var head := og * (_head_local().origin)
	var yaw := _cam_yaw + origin.global_rotation.y
	var back := Vector3(sin(yaw), 0, cos(yaw))
	var dir := (back * cos(_cam_pitch) + Vector3.UP * sin(_cam_pitch)).normalized()
	# Pull in at once to whatever's in the way; back out gently once it's clear.
	var free := _sight(head, dir, _cam_dist)
	_reach_dist = free if free < _reach_dist else _reach_dist + (free - _reach_dist) * (1.0 - exp(-EASE_OUT * delta))
	var goal := head + dir * _reach_dist + Vector3(0, CAM_HEIGHT * 0.25, 0)
	var k := 1.0 - exp(-10.0 * delta)
	camera.global_position = camera.global_position.lerp(goal, k)
	var look_goal := head + og.basis * _vel * LEAD - Vector3(0, 0.15, 0)
	_cam_look = _cam_look.lerp(look_goal, k)
	if camera.global_position.distance_to(_cam_look) > 0.01:
		camera.look_at(_cam_look, Vector3.UP)


func _sight(from: Vector3, dir: Vector3, dist: float) -> float:
	var space := origin.get_world_3d().direct_space_state
	if space == null:
		return dist
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * (dist + 0.3))
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return dist
	return maxf(0.4, from.distance_to(hit.position) - 0.3)


func _hand_world(i: int) -> Vector3:
	return origin.global_transform * _hand_pos[i]


func _update_trackers(delta: float) -> void:
	var head := _head_local()
	head_tracker.set_pose(&"default", head, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)

	var trig := [
		maxf(_joy_axis(JOY_AXIS_TRIGGER_LEFT), 1.0 if _key(KEY_E) else 0.0),
		maxf(_joy_axis(JOY_AXIS_TRIGGER_RIGHT), 1.0 if _mouse_trigger else 0.0)]
	var grip := [
		1.0 if (_key(KEY_Q) or _joy(JOY_BUTTON_LEFT_SHOULDER)) else 0.0,
		1.0 if (_mouse_grip or _joy(JOY_BUTTON_RIGHT_SHOULDER)) else 0.0]
	var ax := [_key(KEY_X) or _joy(JOY_BUTTON_X), _key(KEY_R) or _joy(JOY_BUTTON_A)]
	var by := [_key(KEY_Y) or _joy(JOY_BUTTON_Y), _key(KEY_B) or _joy(JOY_BUTTON_B)]
	var menu := _key(KEY_M) or _joy(JOY_BUTTON_START)
	var stick := Vector2.ZERO   # thumbsticks aren't used for moving: walking is physical

	_swing = maxf(0.0, _swing - delta)
	var aim := Basis.from_euler(Vector3(_look_pitch, _look_yaw, 0))
	if third_person and camera:
		# Aim where the third-person camera points, from the head.
		var f := origin.global_transform.basis.inverse() * -camera.global_transform.basis.z
		aim = Basis.looking_at(f.normalized(), Vector3.UP)
	var body_yaw := Basis(Vector3.UP, _look_yaw)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var active: bool = trig[i] > 0.1 or grip[i] > 0.1 or (i == 1 and _swing > 0.0)
		# A hand eases out to reach in front of the head while you use it, and back to rest after.
		var target: Vector3
		if active:
			target = head.origin + aim * Vector3(side * 0.12, -0.12, -reach)
			if i == 1 and _swing > 0.0:   # a strike: down and forward, fast
				target += aim * Vector3(0, -0.25 + _swing, -0.25)
		else:
			target = head.origin + body_yaw * Vector3(side * 0.22, -0.75, -0.1)
		var prev: Vector3 = _hand_pos[i]
		_hand_pos[i] = prev.lerp(target, 1.0 - exp(-(30.0 if _swing > 0.0 else 12.0) * delta))
		_hand_vel[i] = (_hand_pos[i] - prev) / maxf(delta, 0.0001)
		var rot := aim if active else body_yaw * Basis(Vector3.RIGHT, -0.6)
		var pose := Transform3D(rot, _hand_pos[i])
		for pname in [&"default", &"grip", &"aim", &"palm"]:
			hand_trackers[i].set_pose(pname, pose, _hand_vel[i], Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		_set_input(i, "trigger", trig[i])
		_set_input(i, "trigger_click", trig[i] > 0.6)
		_set_input(i, "trigger_touch", trig[i] > 0.05)
		_set_input(i, "grip", grip[i])
		_set_input(i, "grip_click", grip[i] > 0.6)
		_set_input(i, "ax_button", ax[i])
		_set_input(i, "by_button", by[i])
		_set_input(i, "menu_button", menu and i == 0)
		_set_input(i, "primary", stick if i == 1 else Vector2.ZERO)


func _set_input(i: int, n: String, v) -> void:
	if _inputs[i].get(n) == v:
		return
	_inputs[i][n] = v
	hand_trackers[i].set_input(StringName(n), v)


## Hand velocity in tracking space, for games that read it from the tracker pose.
func hand_velocity(i: int) -> Vector3:
	return _hand_vel[i]
