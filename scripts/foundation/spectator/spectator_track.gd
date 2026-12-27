class_name SpectatorTrack
extends RefCounted
## Where everyone is, for the second screen's cameras (docs/spectator.md): the last two seconds of every student's
## head and hands from the snapshots (Net.snapshot_received, 20 a second on the laptop path, 10 under Core Launcher),
## read DELAY behind live so there are always two updates to draw between. A broadcast a fifth of a second late is
## never noticed; one that jumps between updates is.
##
## And the steadying of a head for a camera (LIV's smoothed first person is the model): the turn and the tilt are
## eased separately, the tilt softly limited, and the head's roll never used (the presence under Core Launcher
## carries none anyway). All pure, so tests/test_spectator.gd checks it.

const DELAY := 0.2          # seconds behind live
const KEEP := 2.0           # seconds of history
const MAX_PITCH := 45.0     # degrees the steadied view tilts up or down at most (softly)

var _hist := {}             # seat -> Array of [t, head, hq, lh, rh], oldest first
var _last := {}             # seat -> its newest entry
var _now := 0.0

## A snapshot arrived at time t (seconds, this machine's clock).
func add(players: Array, t: float) -> void:
	_now = t
	var seen := {}
	for p in players:
		var s := int(p.seat)
		seen[s] = true
		var e := [t, p.head as Vector3, p.hq as Quaternion, p.get("lh", Vector3.ZERO) as Vector3, p.get("rh", Vector3.ZERO) as Vector3]
		var h: Array = _hist.get(s, [])
		h.append(e)
		while h.size() > 2 and t - float(h[0][0]) > KEEP:
			h.pop_front()
		_hist[s] = h
		_last[s] = e
	for s in _hist.keys():
		if not seen.has(s):
			_hist.erase(s)
			_last.erase(s)

## Forgets everyone (the reel maker jumping to another time of the session).
func clear() -> void:
	_hist.clear()
	_last.clear()

## Every seat in the last snapshot, lowest first.
func seats() -> Array:
	var out := _hist.keys()
	out.sort()
	return out

func has(seat: int) -> bool:
	return _hist.has(seat)

## A seat's head and hands at time t (DELAY behind is the caller's choice): {"head", "hq", "lh", "rh"}, drawn
## between the two updates either side of t, or {} if the seat is unknown.
func sample(seat: int, t: float) -> Dictionary:
	var h: Array = _hist.get(seat, [])
	if h.is_empty():
		return {}
	if t <= float(h[0][0]):
		return _pose(h[0])
	for i in range(h.size() - 1):
		var a: Array = h[i]
		var b: Array = h[i + 1]
		if t <= float(b[0]):
			var span := float(b[0]) - float(a[0])
			var k := 1.0 if span <= 0.0 else clampf((t - float(a[0])) / span, 0.0, 1.0)
			return {"head": (a[1] as Vector3).lerp(b[1], k), "hq": (a[2] as Quaternion).slerp(b[2], k),
				"lh": (a[3] as Vector3).lerp(b[3], k), "rh": (a[4] as Vector3).lerp(b[4], k)}
	return _pose(h[h.size() - 1])

## Where a seat's head is now (the newest update), for the mini-map and the director.
func head_now(seat: int) -> Vector3:
	var e: Array = _last.get(seat, [])
	return e[1] if not e.is_empty() else Vector3.INF

static func _pose(e: Array) -> Dictionary:
	return {"head": e[1], "hq": e[2], "lh": e[3], "rh": e[4]}

## The way a head looks as (yaw, pitch) in radians: yaw about up (0 looking north, -z), pitch up positive. The roll
## is dropped.
static func look_of(hq: Quaternion) -> Vector2:
	var f := Basis(hq) * Vector3.FORWARD
	return Vector2(atan2(-f.x, -f.z), asin(clampf(f.y, -1.0, 1.0)))

## A tilt softly limited to MAX_PITCH: nearly unchanged when small, never past the limit.
static func soft_pitch(p: float) -> float:
	var m := deg_to_rad(MAX_PITCH)
	return m * tanh(p / m)

## How far to ease towards a target this frame, for a time constant tau (seconds): the same feel at any frame rate.
static func ease_k(delta: float, tau: float) -> float:
	return 1.0 if tau <= 0.0 else 1.0 - exp(-delta / tau)

## The shortest way from angle a to angle b (radians), for easing a yaw across the half turn.
static func angle_step(a: float, b: float) -> float:
	return wrapf(b - a, -PI, PI)
