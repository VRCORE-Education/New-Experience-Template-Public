class_name MoverPath
extends RefCounted
## The path of an animal or anything else that moves round its part of the gym (a plan's MOVERS), worked out from class
## time alone, so it is at the same spot on every headset at the same moment (paths stay fixed and timed by
## the shared clock). Natural, not ovals: each animal's own corners, with pauses, curved for the gliders and straight
## darts for the dragonfly, small hops for the frog and a flutter for the butterfly.
##
##   var p := MoverPath.make({"path": [[4, 7, 1.1, 0.0], [6, 7, 1.2, 2.0], [5, 9, 1.0, 0.0]], "speed": 0.6})
##   var xf := p.pose_at(class_t)          # where it is and which way it faces (gym frame)
##   var s := p.distance_at(class_t)       # how far along its loop it is (the snake's body follows this)

var points: Array[Vector3] = []   # gym frame, closed loop
var pauses: Array[float] = []     # seconds stopped at each point
var speed := 0.5
var smooth := true
var hop := 0.0                    # metres between hops (0: no hops)
var flutter := 0.0                # metres of up-and-down flutter
var _seg_len: Array[float] = []   # length of the leg from point i to i + 1
var _start: Array[float] = []     # class time (within one loop) the animal leaves point i ... and arrives at i + 1
var _cum: Array[float] = []       # distance along the loop at point i
var _faces := PackedFloat64Array()  # which way it faces every _face_dt seconds of the loop
var _face_dt := 0.1
var total_t := 1.0
var total_len := 1.0

static func make(a: Dictionary) -> MoverPath:
	var p := MoverPath.new()
	for c in a.path:
		p.points.append(ScenePlan.fp(float(c[0]), float(c[1]), float(c[2])))
		p.pauses.append(float(c[3]))
	p.speed = float(a.get("speed", 0.5))
	p.smooth = bool(a.get("smooth", true))
	p.hop = float(a.get("hop", 0.0))
	p.flutter = float(a.get("flutter", 0.0))
	p._measure()
	return p

func _measure() -> void:
	var n := points.size()
	var t := 0.0
	var d := 0.0
	for i in n:
		var l := _leg_length(i)
		_seg_len.append(l)
		_cum.append(d)
		t += pauses[i]
		_start.append(t)
		t += l / speed
		d += l
	total_t = maxf(t, 0.1)
	total_len = maxf(d, 0.01)
	_measure_faces()

## Which way the animal faces, worked out once for the whole loop: the way it goes, evened out over a moment, so it
## turns round at a corner or a path's end instead of spinning in one frame. The sloth and the
## howler, who hardly move, take longer.
const TURN_S := 0.8
const TURN_SLOW_S := 4.0
const FACE_STEPS := 8      # how many steps of the table one turn takes

func _measure_faces() -> void:
	_face_dt = (TURN_S if speed >= 0.03 else TURN_SLOW_S) / FACE_STEPS
	var n := maxi(int(ceil(total_t / _face_dt)), FACE_STEPS + 1)
	_face_dt = total_t / n
	var raw := PackedFloat64Array()
	var last := 0.0
	for k in n:
		var w := _where(k * _face_dt)
		var h := _heading(int(w.x), w.y)
		last = h if k == 0 else last + angle_difference(last, h)
		raw.append(last)
	# the whole loop may end some full turns from where it began
	var turns := last + angle_difference(last, raw[0]) - raw[0]
	for k in n + 1:
		var sum := 0.0
		for j in range(-FACE_STEPS / 2, FACE_STEPS / 2 + 1):
			var q := k + j
			sum += raw[posmod(q, n)] + turns * floorf(float(q) / n)
		_faces.append(sum / (FACE_STEPS + 1))

func _face(t: float) -> float:
	var x := fposmod(t, total_t) / _face_dt
	var k := mini(int(x), _faces.size() - 2)
	return lerpf(_faces[k], _faces[k + 1], clampf(x - k, 0.0, 1.0))

## Which way leg i heads at u along it (a turn about up; 0 is the gym's south).
func _heading(i: int, u: float) -> float:
	var ahead := _on_leg(i, minf(u + 0.02, 1.0)) - _on_leg(i, maxf(u - 0.02, 0.0))
	if Vector2(ahead.x, ahead.z).length() < 0.001:
		ahead = points[(i + 1) % points.size()] - points[i]
	return atan2(ahead.x, ahead.z)

## The length of one hop on leg i: whole hops only, so an animal is on the ground at both ends of a leg.
func _hop_len(i: int) -> float:
	return _seg_len[i] / maxf(roundf(_seg_len[i] / hop), 1.0)

## A leg's length, measured along its curve.
func _leg_length(i: int) -> float:
	var l := 0.0
	var prev := _on_leg(i, 0.0)
	for k in range(1, 17):
		var q := _on_leg(i, float(k) / 16.0)
		l += prev.distance_to(q)
		prev = q
	return l

## A point on leg i (from point i to i + 1), u from 0 to 1.
func _on_leg(i: int, u: float) -> Vector3:
	var n := points.size()
	var p1 := points[i]
	var p2 := points[(i + 1) % n]
	if not smooth:
		return p1.lerp(p2, u)
	var p0 := points[(i - 1 + n) % n]
	var p3 := points[(i + 2) % n]
	return p1.cubic_interpolate(p2, p0, p3, u)

## Which leg and how far along it (0 to 1) at class time t; u is 0 while the animal pauses at the leg's start.
func _where(t: float) -> Vector2:
	var tt := fposmod(t, total_t)
	var n := points.size()
	for i in n:
		var leave := _start[i]
		var arrive := leave + _seg_len[i] / speed
		if tt < leave:
			return Vector2(i, 0.0)
		if tt <= arrive:
			var u := (tt - leave) / maxf(arrive - leave, 0.0001)
			return Vector2(i, smoothstep(0.0, 1.0, u) if not smooth else u)
	return Vector2(0, 0.0)

## Where the animal is at class time t, facing the way it goes (its model's head is +z).
func pose_at(t: float) -> Transform3D:
	var w := _where(t)
	var i := int(w.x)
	var u := w.y
	var p := _on_leg(i, u)
	if hop > 0.0 and u > 0.0 and u < 1.0:
		var along := u * _seg_len[i] / _hop_len(i)
		p.y += 0.06 * sin(PI * fposmod(along, 1.0))
	if flutter > 0.0 and u > 0.0:
		# only in the air, fading out at take-off and landing, so a resting animal sits still on its perch
		p.y += flutter * sin(t * 7.0) * minf(1.0, 4.0 * minf(u, 1.0 - u))
	return Transform3D(Basis(Vector3.UP, _face(t)), p)

## Whether the animal is between corners (not resting) at class time t.
func moving(t: float) -> bool:
	return _where(t).y > 0.0

## How far through its current hop (0 to 1) at class time t, or -1 between hops or for an animal that doesn't hop.
## pose_at lifts the animal in the same arc, so a hop clip played by this lands when the path does.
func hop_phase(t: float) -> float:
	if hop <= 0.0:
		return -1.0
	var w := _where(t)
	if w.y <= 0.0 or w.y >= 1.0:
		return -1.0
	return fposmod(w.y * _seg_len[int(w.x)] / _hop_len(int(w.x)), 1.0)

## How far along its loop it is at class time t, in metres.
func distance_at(t: float) -> float:
	var w := _where(t)
	return _cum[int(w.x)] + w.y * _seg_len[int(w.x)]

## The point and heading at distance s along the loop (wrapping), for a snake's body following its head.
func at_distance(s: float) -> Transform3D:
	var ss := fposmod(s, total_len)
	var n := points.size()
	var i := n - 1
	for k in n:
		if ss < _cum[k] + _seg_len[k]:
			i = k
			break
	var u := clampf((ss - _cum[i]) / maxf(_seg_len[i], 0.0001), 0.0, 1.0)
	var p := _on_leg(i, u)
	var ahead := _on_leg(i, minf(u + 0.03, 1.0)) - _on_leg(i, maxf(u - 0.03, 0.0))
	return Transform3D(Basis(Vector3.UP, atan2(ahead.x, ahead.z)), p)

## Points along the whole loop every `step` metres (tests: nothing passes through scenery).
func samples(step := 0.05) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var s := 0.0
	while s < total_len:
		out.append(at_distance(s).origin)
		s += step
	return out
