class_name HallWalk
extends RefCounted
## How far along a hallway a student's size has got, so the walls grow and shrink without ever being seen to
## snap from one size to another.
##
## Why it snapped: the size came straight from the nearest point on the lane's middle line. Cutting a corner moves that
## point about a metre in one frame, so the walls jumped 9 to 25 percent; swaying the head moved it to and fro; and the
## walls only changed once 1 or 2 percent had built up, about ten small ticks a second.
##
## What the research says (the sources are in docs/journey.md):
##   - people walking across a room that grows four times bigger hardly ever notice, as long as the change is tied to
##     their own steps: so the size moves only while the student walks, never faster than their steps allow, and stops
##     when they stop;
##   - a sudden size change is seen from about 0.15 percent: so it moves a little every frame, never in ticks;
## And a choice of our own, not from a study: it starts from nothing, builds over the first few metres, holds one
## steady share a metre, and dies away before the door, so there is no moment where it visibly begins or ends.
##
## View only: each headset's own student. Nothing here is a shared rule.

const START := 0.4        # metres walked before anything changes
const DONE := 1.7         # metres before the end where the size is final, so the last scene is met at its own size
const RAMP := 0.15        # share of the walk spent building up to the steady pace, and the same dying away
const SLACK := 0.35       # metres to and fro that change nothing (a swaying head, a look round)
const CATCH := 1.0        # seconds to close the gap to where the student is
const SMOOTH := 0.25      # seconds the pace itself takes to change (a quarter of CATCH: it never overshoots)
const LEAD := 1.3         # the size may move at most this many times as fast as the student walks
const STILL := 0.15       # m/s: slower than this is standing (the size holds)
const TOP_WALK := 2.0     # m/s: faster than this is a tracking glitch, not walking
const LONGEST := 0.05     # seconds: a dropped frame never makes a bigger step than this

var at := 0.0             # metres along the lane the size has got to
var _total := 1.0
var _want := 0.0          # where it is heading (the student's own place, less the slack)
var _pace := 0.0
var _walk := 0.0
var _q := Vector2.INF
var _fresh := true

func _init(total: float) -> void:
	_total = total

## The student comes in at one end: the size starts there, with no gliding.
func enter(from_end: bool) -> float:
	at = _total if from_end else 0.0
	_want = at
	_pace = 0.0
	_walk = 0.0
	_q = Vector2.INF
	_fresh = true
	return eased(at, _total)

## Whether no step has been followed since enter().
func fresh() -> bool:
	return _fresh

## The student's head is at floor point q, s metres along the lane, delta seconds after the last call. Returns the
## metres along the lane to size the hallway for.
func follow(q: Vector2, s: float, delta: float) -> float:
	if _fresh:   # the first look, while the picture is still black: straight to where they stand
		_fresh = false
		at = s
		_want = s
		_q = q
		return eased(at, _total)
	var dt := clampf(delta, 0.0001, LONGEST)
	var speed := minf(q.distance_to(_q) / maxf(delta, 0.0001), TOP_WALK)
	_q = q
	_walk += (speed - _walk) * (1.0 - exp(-dt / SMOOTH))
	_want = clampf(_want, s - SLACK, s + SLACK)
	var most := LEAD * maxf(_walk - STILL, 0.0) / (1.0 - STILL)
	var pace := clampf((_want - at) / CATCH, -most, most)
	_pace += (pace - _pace) * (1.0 - exp(-dt / SMOOTH))
	at = clampf(at + _pace * dt, 0.0, _total)
	return eased(at, _total)

## The curve over the whole walk: s metres along a lane of total metres, eased at both ends and steady between.
static func eased(s: float, total: float) -> float:
	var x := clampf((s - START) / maxf(total - START - DONE, 0.01), 0.0, 1.0)
	var y := 0.0
	if x < RAMP:
		y = _build(x)
	elif x > 1.0 - RAMP:
		y = 1.0 - RAMP - _build(1.0 - x)
	else:
		y = x - RAMP * 0.5
	return total * y / (1.0 - RAMP)

## The way covered while the pace builds smoothly from nothing to 1 over RAMP.
static func _build(x: float) -> float:
	var t := x / RAMP
	return RAMP * (t * t * t - t * t * t * t * 0.5)

## A size u of the way (0 to 1) from a to b, by the same share every step. A thing that may only grow so far spreads
## its growing over the whole walk with this, instead of growing fast and stopping dead at its limit.
static func between(a: float, b: float, u: float) -> float:
	return a * pow(b / a, clampf(u, 0.0, 1.0))
