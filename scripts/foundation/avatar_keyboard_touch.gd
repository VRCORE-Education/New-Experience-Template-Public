class_name AvatarKeyboardTouch
extends RefCounted
## Per-hand direct keyboard input in the panel's local space (+Z is its visible front).
## Points may come from a rendered index tip or a controller contact marker; this helper never reads XR state.

const ENTER_DISTANCE := 0.1524 # six inches from the finite keyboard surface, including its edges
const EXIT_DISTANCE := 0.20
const RELEASE_DISTANCE := 0.025 # withdraw this far in front of the surface before another push can type
const DISTANCE_EPSILON := 0.000001 # Vector3 uses float32; include an exactly six-inch sample at its rounded value

var _keys: Dictionary = {}
var _keyboard := Rect2()
var _plane := 0.0
var _configured := false
var _hands: Dictionary = {}

## keys maps button labels to local XY Rect2s. keyboard_rect includes gaps between keys; plane_z is the front
## contact surface. Reconfiguration clears all approaches so a moved/rebuilt keyboard cannot trigger a press.
func configure(keys: Dictionary, keyboard_rect: Rect2, plane_z: float = 0.0) -> void:
	clear()
	_keys = {}
	_keyboard = keyboard_rect
	_plane = plane_z
	_configured = is_finite(plane_z) and _rect_valid(keyboard_rect)
	for key in keys:
		if keys[key] is Rect2 and _rect_valid(keys[key]):
			_keys[str(key)] = keys[key]
	_configured = _configured and not _keys.is_empty()

func reset(hand_id: Variant) -> void:
	_hands.erase(hand_id)

func clear() -> void:
	_hands.clear()

## The caller uses mode to select touch or laser and executes only a nonempty pressed label, once. An invalid
## hand clears its state; when tracking returns it must approach from at least RELEASE_DISTANCE in front again.
## A fresh sample alone never types. There are no timers or repeat events, so behaviour is independent of fps.
func update(hand_id: Variant, local_point: Vector3, valid: bool) -> Dictionary:
	if not valid or not local_point.is_finite() or not _configured:
		reset(hand_id)
		return _result(false, false)
	var state: Dictionary = _hands.get(hand_id, {"near": false, "armed": false, "held": "", "previous": local_point, "has_previous": false})
	var distance := distance_to_surface(local_point, _keyboard, _plane)
	var near: bool = distance <= (EXIT_DISTANCE if bool(state.near) else ENTER_DISTANCE) + DISTANCE_EPSILON
	var pressed := ""
	var hover := ""
	if not near:
		# Remember a valid front approach outside the near zone too: a quick push may cross the whole six-inch
		# band between samples, and should still type the key where its segment crosses the surface.
		state.armed = local_point.z >= _plane + RELEASE_DISTANCE
		state.held = ""
	else:
		if local_point.z >= _plane + RELEASE_DISTANCE:
			state.armed = true
			state.held = ""
		elif bool(state.armed) and bool(state.has_previous):
			var previous: Vector3 = state.previous
			if previous.z > _plane and local_point.z <= _plane:
				# Test the actual plane crossing, so a fast diagonal push hits the crossed key rather than a
				# different key under the end sample. A push through a gap also needs release before retrying.
				var crossing := previous.lerp(local_point, (previous.z - _plane) / (previous.z - local_point.z))
				pressed = _key_at(Vector2(crossing.x, crossing.y))
				state.held = pressed
				state.armed = false
		if str(state.held) != "":
			hover = str(state.held)
		elif local_point.z >= _plane:
			hover = _key_at(Vector2(local_point.x, local_point.y))
	state.near = near
	state.previous = local_point
	state.has_previous = true
	_hands[hand_id] = state
	var out := _result(near, true)
	out.pressed = pressed
	out.hover = hover
	out.held = str(state.held)
	return out

## Distance to a rectangle, not its infinite plane: sideways or below the keyboard stays in laser mode until
## the hand is also within six inches of the nearest edge/corner.
static func distance_to_surface(point: Vector3, rect: Rect2, plane_z: float = 0.0) -> float:
	if not point.is_finite() or not is_finite(plane_z) or not _rect_valid(rect):
		return INF
	var nearest := Vector3(clampf(point.x, rect.position.x, rect.end.x), clampf(point.y, rect.position.y, rect.end.y), plane_z)
	return point.distance_to(nearest)

static func _rect_valid(rect: Rect2) -> bool:
	return rect.position.is_finite() and rect.size.is_finite() and rect.size.x > 0.0 and rect.size.y > 0.0

static func _result(near: bool, valid: bool) -> Dictionary:
	return {"mode": "touch" if near else "laser", "near": near, "valid": valid, "pressed": "", "hover": "", "held": ""}

func _key_at(point: Vector2) -> String:
	for key in _keys:
		if (_keys[key] as Rect2).has_point(point):
			return str(key)
	return ""
