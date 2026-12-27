class_name GrabSystem
extends SimSystem
## Who holds which shared thing (Grabbable) and where each was last put down: the shared rules for picking up,
## so a whole class of 40 sees the same seed packet in the same student's hand, and a headset that restarts finds
## every thing where the class left it. Added by the foundation (main.gd) before the game's own systems.
##
## Events (sent by GrabHands, a few bytes each, only when a hand closes or opens):
##   "grab" {id, hand}             the first student whose grab reaches the log gets it; a later grab of a held
##                                 thing is refused (that headset sees someone else has it and lets go)
##   "drop" {id, p: [x, y, z, yaw], h}   let go gently: where it came to rest, in the gym's frame (h: the height
##                                 it was let go from, for how hard it landed)
##   "drop" {id, f: [x, y, z, yaw], v: [vx, vy, vz]}   thrown: let go at f moving at v (metres a second). Every
##                                 machine works out the same flight from these two (fly, below), with the scene's
##                                 own tables (surface_at), and the thing lands when class time reaches the end of it.
##   "home" {id}                   back where it was found
## A student who leaves drops what they held where it was last put down (or at home).
##
## Throwing, made safe for children in a gym (25 Nov 2026):
##   - a soft speed cap (soft_speed, on the thrower's headset): a gentle toss flies as thrown, a hard one gains only a
##     little more, and nothing goes faster than MAX_SPEED, so a pumpkin crosses a few metres, not the gym;
##   - the thrower's headset checks the flight against every classmate's head (and the thrower's own, for a toss
##     straight up) and makes the throw fall short if it would pass through one (GrabHands);
##   - a throw that reaches the edge of the gym stops there and drops, as if it hit the wall;
##   - a flying thing can be caught: a grab takes it out of the air.
## How a thing lands is the scene's choice (set_landing): rest where it lands, bounce, or break / splat.

## id -> [seat, hand], and a third entry, true, while it is worn (wear): then that hand is free
var held := {}
## id -> [x, y, z, yaw]; a thing not here is at home
var placed := {}
## id -> [seat, t0, t_land, fx, fy, fz, yaw, vx, vy, vz, how]: thrown, in the air from class time t0 to t_land
var flying := {}
## id -> [x, y, z, yaw, break number, how, class time it is whole at home again]: broken or splatted where it landed
var gone := {}
var breaks := 0   # things broken or splatted so far (each gets its own number, so a headset draws it once)
## Hooks a game sets (Game.install_sim) to add its own rules: Callable(seat, id) -> bool may refuse a grab (a
## thing only one team may take), Callable(seat, id, p: Array) is told of each drop (a seed let go over a planting
## spot). Both run on every machine in log order, so they must be deterministic too.
var can_grab := Callable()
var on_drop := Callable()
## Callable(seat, id, p: Array, speed: float, how: String) is told of every landing (a gentle drop or the end of a
## throw), after on_drop, with how hard it hit (m/s) and what happened: "stay", "bounce", or "break" / "splat" when
## it broke. Deterministic, like on_drop.
var on_land := Callable()
## Where a thrown thing lands: Callable(p: Vector2, from_y: float) -> float, the same tables on every machine
## (Game.install_sim sets it to the scene's surface_at). Unset, the floor.
var surface_at := Callable()

const GRAVITY := 9.8
const THROW_MIN := 1.0     # m/s: a hand opening slower than this just lets go (it falls straight down)
const SOFT_CAP := 3.0      # m/s: faster than this, a throw keeps only a third of the extra
const MAX_SPEED := 4.5     # m/s: nothing flies faster (about 3 m from a child's shoulder, never across the gym)
const MAX_FLIGHT := 3.0    # seconds
const STEP := 0.01         # seconds between the points a flight is checked at
const EDGE := 0.25         # metres inside the play area's edge where a throw stops and drops
const OVER := 0.3          # a thing let go this far outside the play area goes home: there may be a real wall there
const BOUNCE_KEEP := 0.4   # share of the up-and-down speed a bounce keeps
const BOUNCE_SLIDE := 0.55 # and of the speed across
const BOUNCE_MIN := 1.2    # m/s: slower than this, it stops bouncing

## How things land, by id prefix (set_landing): prefix -> [how, min speed, seconds broken, floor only].
## Set in a scene's install_sim, which runs in the same order on every machine. Static, so headsets without the
## rules (the laptop path) draw the same flights.
static var landing := {}

signal grabbed(seat: int, id: String, hand: int)
signal dropped(seat: int, id: String, p: Array)
## Every landing: a gentle drop at once, a throw when it comes down. how as on_land.
signal landed(seat: int, id: String, p: Array, speed: float, how: String)

## What happens when a thing whose id starts with prefix lands (the longest matching prefix wins):
##   "stay"    rests where it lands (the default for everything)
##   "bounce"  hops a few times, each lower, before it rests (a ball, an apple, a pumpkin on grass)
##   "break"   and "splat": landing at min_speed m/s or harder (and, with floor_only, on the floor, not a table) it
##             lies in pieces where it landed for back seconds, then is whole at home again. GrabHands hides it
##             meanwhile and emits broke(thing, how, at, number) once on every headset, for the scene to draw the
##             pieces and play the sound. A drop from waist height lands at about 4 m/s, a table's edge about 2.
##   GrabSystem.set_landing("seed_shed_jug_", "break", 3.0, 4.0, true)
static func set_landing(prefix: String, how: String, min_speed := 3.0, back := 4.0, floor_only := false) -> void:
	if not how in ["stay", "bounce", "break", "splat"]:
		push_error("[grab] set_landing: how is stay, bounce, break or splat, not %s" % how)
		return
	landing[prefix] = [how, min_speed, back, floor_only]

## The landing rule for a thing: [how, min speed, seconds broken, floor only].
static func landing_of(id: String) -> Array:
	var best := ""
	for k: String in landing:
		if id.begins_with(k) and k.length() > best.length():
			best = k
	return landing[best] if best != "" else ["stay", 0.0, 0.0, false]

## The soft speed cap, on the thrower's headset: up to SOFT_CAP as thrown, then a third of the rest, at most MAX_SPEED.
static func soft_speed(v: Vector3) -> Vector3:
	var s := v.length()
	if s <= SOFT_CAP:
		return v
	return v * (minf(MAX_SPEED, SOFT_CAP + (s - SOFT_CAP) / 3.0) / s)

## A throw's whole flight, worked out the same way on every machine: let go at f moving at v, falling under gravity,
## stopped at the edge of the play area (PlayArea, EDGE inside it) and by the side of a table it flies into (it drops beside it), landing on what
## surface (Callable(p: Vector2, from_y) -> float, as surface_at) says is under it.
## Returns {"segs": [[start, velocity, from time]], "land": Vector3, "dur": seconds, "speed": m/s at the first hit}.
static func fly(f: Vector3, v: Vector3, how: String, surface: Callable) -> Dictionary:
	var segs: Array = [[f, v, 0.0]]
	var half := PlayArea.half(EDGE)   # the class's play area (Sim.play_area, the same on every machine)
	var t := 0.0
	var speed := -1.0
	var hops := 0
	var prev := f
	var land := Vector3(f.x, 0.0, f.z)
	while true:
		var nt := t + STEP
		var s: Array = segs[segs.size() - 1]
		var q := at_seg(s, nt)
		var qv: Vector3 = (s[1] as Vector3) + Vector3(0, -GRAVITY * (nt - float(s[2])), 0)
		var across := Vector2(qv.x, qv.z).length() > 0.0
		if across and (absf(q.x) > half.x or absf(q.z) > half.y):
			# the gym's wall: stop going across and drop from here
			var w := Vector3(clampf(q.x, -half.x, half.x), q.y, clampf(q.z, -half.y, half.y))
			segs.append([w, Vector3(0, minf(qv.y, 0.0), 0), nt])
			prev = w
			t = nt
			continue
		var top := _top(surface, q, prev.y)
		if q.y > top and nt < MAX_FLIGHT and across and _top(surface, q, 100.0) > q.y + 0.02 \
				and _top(surface, prev, 100.0) <= prev.y + 0.02:
			# flew into the side of a table or shelf: it drops beside it
			segs.append([prev, Vector3(0, minf(qv.y, 0.0), 0), t])
			continue
		if q.y <= top or nt >= MAX_FLIGHT:
			if speed < 0.0:
				speed = qv.length()
			if how == "bounce" and hops < 3 and -qv.y > BOUNCE_MIN and nt < MAX_FLIGHT:
				hops += 1
				var b := Vector3(q.x, top, q.z)
				segs.append([b, Vector3(qv.x * BOUNCE_SLIDE, -qv.y * BOUNCE_KEEP, qv.z * BOUNCE_SLIDE), nt])
				prev = b
				t = nt
				continue
			land = Vector3(q.x, maxf(top, 0.0), q.z)
			t = nt
			break
		prev = q
		t = nt
	return {"segs": segs, "land": land, "dur": t, "speed": speed}

static func _top(surface: Callable, q: Vector3, from_y: float) -> float:
	return maxf(0.0, float(surface.call(Vector2(q.x, q.z), from_y))) if surface.is_valid() else 0.0

## Where a flight (fly) is at time tau since it was let go.
static func at(flight: Dictionary, tau: float) -> Vector3:
	if tau >= float(flight.dur):
		return flight.land
	var segs: Array = flight.segs
	var s: Array = segs[0]
	for x: Array in segs:
		if float(x[2]) <= tau:
			s = x
	return at_seg(s, tau)

static func at_seg(s: Array, tau: float) -> Vector3:
	var d := tau - float(s[2])
	return (s[0] as Vector3) + (s[1] as Vector3) * d + Vector3(0, -0.5 * GRAVITY * d * d, 0)

## The flight of a flying entry (state "flying"), for drawing it on any headset.
static func flight_of(entry: Array, surface: Callable) -> Dictionary:
	return fly(Vector3(float(entry[3]), float(entry[4]), float(entry[5])),
		Vector3(float(entry[7]), float(entry[8]), float(entry[9])), str(entry[10]), surface)

func on_event(seat: int, kind: String, data: Dictionary) -> void:
	var id := str(data.get("id", ""))
	if id == "" or id.length() > 64:
		return
	match kind:
		"grab":
			var hand := clampi(int(data.get("hand", 0)), 0, 1)
			if held.has(id) or holds(seat, hand) != "" or gone.has(id):
				return
			if can_grab.is_valid() and not bool(can_grab.call(seat, id)):
				return
			held[id] = [seat, hand]
			flying.erase(id)   # caught in the air
			grabbed.emit(seat, id, hand)
			mark_dirty()
		"drop":
			if not _held_by(id, seat):
				return
			held.erase(id)
			var fv: Variant = data.get("f", [])
			var vv: Variant = data.get("v", [])
			if fv is Array and vv is Array and (fv as Array).size() == 4 and (vv as Array).size() == 3:
				_throw(seat, id, fv, vv)
				mark_dirty()
				return
			var p: Variant = data.get("p", [])
			if p is Array and (p as Array).size() == 4:
				var a: Array = p
				placed[id] = [clampf(float(a[0]), -Config.GYM_W, Config.GYM_W), clampf(float(a[1]), 0.0, 4.0),
					clampf(float(a[2]), -Config.GYM_L, Config.GYM_L), wrapf(float(a[3]), -PI, PI)]
			else:
				placed.erase(id)
			var at_p: Array = placed.get(id, [])
			var fall := maxf(0.0, float(data.get("h", 0.0)) - (float(at_p[1]) if at_p.size() == 4 else 0.0))
			_landed(seat, id, at_p, sqrt(2.0 * GRAVITY * minf(fall, 4.0)))
		"home":
			if held.has(id) and not _held_by(id, seat):
				return
			held.erase(id)
			placed.erase(id)
			flying.erase(id)
			gone.erase(id)
			mark_dirty()

func _throw(seat: int, id: String, fa: Array, va: Array) -> void:
	placed.erase(id)
	var f := Vector3(clampf(float(fa[0]), -Config.GYM_W, Config.GYM_W), clampf(float(fa[1]), 0.0, 4.0),
		clampf(float(fa[2]), -Config.GYM_L, Config.GYM_L))
	var v := Vector3(float(va[0]), float(va[1]), float(va[2])).limit_length(MAX_SPEED)
	var how := str(landing_of(id)[0])
	var fl := fly(f, v, how, surface_at)
	flying[id] = [seat, sim.t if sim else 0.0, (sim.t if sim else 0.0) + float(fl.dur), f.x, f.y, f.z,
		wrapf(float(fa[3]), -PI, PI), v.x, v.y, v.z, how, snappedf(float(fl.speed), 0.001)]
	var l: Vector3 = fl.land
	flying[id].append_array([l.x, l.y, l.z])

func step(_dt: float) -> void:
	if flying.is_empty() and gone.is_empty():
		return
	var now := sim.t if sim else 0.0
	for id: String in flying.keys():
		var e: Array = flying[id]
		if now + 1e-6 >= float(e[2]):
			flying.erase(id)
			var p := [snappedf(float(e[12]), 0.001), snappedf(float(e[13]), 0.001), snappedf(float(e[14]), 0.001),
				snappedf(float(e[6]), 0.001)]
			placed[id] = p
			_landed(int(e[0]), id, p, float(e[11]))
	for id: String in gone.keys():
		if now + 1e-6 >= float(gone[id][6]):
			gone.erase(id)
			placed.erase(id)   # whole again, where it was found
			mark_dirty()

## A thing came down at p (a drop at once, a throw at the end of its flight) at speed m/s: the scene's rules hear
## of it, and the landing rule (set_landing) may break it.
func _landed(seat: int, id: String, p: Array, speed: float) -> void:
	var rule := landing_of(id)
	var how := str(rule[0])
	if how == "break" or how == "splat":
		var hard := speed >= float(rule[1]) and p.size() == 4 and (not bool(rule[3]) or float(p[1]) < 0.1)
		if hard:
			breaks += 1
			gone[id] = [p[0], p[1], p[2], p[3], breaks, how, (sim.t if sim else 0.0) + float(rule[2])]
		else:
			how = "stay"
	if on_drop.is_valid():
		on_drop.call(seat, id, p)
	dropped.emit(seat, id, p)
	if on_land.is_valid():
		on_land.call(seat, id, p, speed, how)
	landed.emit(seat, id, p, speed, how)
	mark_dirty()

func on_leave(seat: int) -> void:
	for id in held.keys():
		if _held_by(id, seat):
			held.erase(id)
			mark_dirty()

func _held_by(id: String, seat: int) -> bool:
	return held.has(id) and int(held[id][0]) == seat

## What seat holds in hand (0 left, 1 right), or "".
func holds(seat: int, hand: int) -> String:
	for id in held:
		var h: Array = held[id]
		if int(h[0]) == seat and int(h[1]) == hand and h.size() < 3:
			return id
	return ""

## From a game's rules: seat puts a thing on (a mask, a hat). It stays theirs and nobody can take it, and their hand is
## free. false: somebody else has it.
func wear(seat: int, id: String) -> bool:
	if held.has(id) and not _held_by(id, seat) or gone.has(id):
		return false
	held[id] = [seat, int(held[id][1]) if held.has(id) else 0, true]
	placed.erase(id)
	flying.erase(id)
	mark_dirty()
	return true

## And takes off whatever they wear: into an empty hand (0 left, 1 right), or with -1 back where it was found.
func take_off(seat: int, hand := -1) -> void:
	for id: String in held.keys():
		if _held_by(id, seat) and (held[id] as Array).size() > 2:
			if hand >= 0 and holds(seat, hand) == "":
				held[id] = [seat, hand]
				mark_dirty()
			else:
				send_home(id)

## Put a thing back where it was found, from the rules (a station starting again).
func send_home(id: String) -> void:
	held.erase(id)
	placed.erase(id)
	flying.erase(id)
	gone.erase(id)
	mark_dirty()

## The play area got smaller (Sim.set_play_area): what lies where nobody can walk now goes home.
func keep_inside() -> void:
	for id: String in placed.keys() + flying.keys():
		var p: Array = placed.get(id, []) if placed.has(id) else (flying[id] as Array).slice(12, 15)
		if not PlayArea.inside(Vector3(float(p[0]), 0, float(p[2])), -OVER):
			send_home(id)

func state() -> Dictionary:
	if held.is_empty() and placed.is_empty() and flying.is_empty() and gone.is_empty():
		return {}
	var s := {"held": held, "placed": placed}
	if not flying.is_empty():
		s["flying"] = flying
	if not gone.is_empty():
		s["gone"] = gone
	return s

func reset() -> void:
	held = {}
	placed = {}
	flying = {}
	gone = {}
	breaks = 0
