class_name FloorPlan
extends RefCounted
## One plan of a game's rooms, played on floors of several sizes (6 x 6 m, 9 x 9 m or the size it was drawn for).
## Every place in the game is written once, for the first floor, and passed through put() or fit(), which give the same place on the
## floor that is on: what stands beside a wall there stands as far beside that wall here, and only the middle of a room is stretched.
##
##   FloorPlan.first = "12x18"
##   FloorPlan.add("6x6", {
##       "x": [[-6, -3], [0.5, 0.25], [6, 3]],        each wall that runs along z: where it is on the first floor, and where it is on this one
##       "z": [[-9, -3], [0, 0], [9, 3]],             and each that runs along x
##       "area": "small",   the play area it is (PlayArea); left out, "6x6", "9x9" and "12x18" are known by their names
##       "moved": {Vector2(2, 1): Vector2(1.2, 2)}})  places that would land badly, given by hand (x, z)
##   table.position = FloorPlan.put(Vector3(2, 0, 1))
##
## Set it up in one function called from both install_world and install_sim. FloorSystem changes the size for the whole class and
## FloorSwap builds the rooms again. A game in the open gym with nothing to walk round needs only PlayArea.

const KEEP := 0.35             # this near a wall nothing is stretched, so what is beside it stays beside it

static var first := ""         # the floor everything is written for
static var now := ""           # the one that is on
static var _sizes := {}

static func add(id: String, plan: Dictionary) -> void:
	_sizes[id] = plan

static func clear() -> void:
	first = ""
	now = ""
	_sizes = {}

## Which play area (PlayArea) a size of floor is, so throws, guides, simulated students and the maps keep to it: a plan's own
## "area", or by its name. A real room of another shape is "large" unless its plan says so.
static func area_of(id: String) -> String:
	var a := str((_sizes.get(id, {}) as Dictionary).get("area", {"9x9": "medium", "6x6": "small"}.get(id, id)))
	return a if PlayArea.SIZES.has(a) else PlayArea.DEFAULT

static func ids() -> Array:
	return [first] + _sizes.keys()

static func use(id: String) -> void:
	if id in ids():
		now = id

static func size_on() -> String:
	return now if now != "" else first

## The same place on the floor that is on (x and z).
static func fit(p: Vector2) -> Vector2:
	var plan: Dictionary = _sizes.get(size_on(), {})
	if plan.is_empty():
		return p
	for k: Vector2 in plan.get("moved", {}):
		if k.distance_squared_to(p) < 0.000001:
			return plan.moved[k]
	return Vector2(along(p.x, plan.get("x", [])), along(p.y, plan.get("z", [])))

static func put(p: Vector3) -> Vector3:
	var q := fit(Vector2(p.x, p.z))
	return Vector3(q.x, p.y, q.y)

## A room or a box on the floor, from its corners.
static func fit_rect(r: Rect2) -> Rect2:
	var a := fit(r.position)
	return Rect2(a, fit(r.end) - a)

## v among walls [[where it is there, where it is here], ...], in order. Past the last one it keeps its distance.
static func along(v: float, walls: Array) -> float:
	if walls.is_empty():
		return v
	if v <= walls[0][0]:
		return v - walls[0][0] + walls[0][1]
	for i in walls.size() - 1:
		var a: Array = walls[i]
		var b: Array = walls[i + 1]
		if v > b[0]:
			continue
		var keep := minf(KEEP, minf(b[0] - a[0], b[1] - a[1]) * 0.5)
		if v - a[0] <= keep:
			return a[1] + v - a[0]
		if b[0] - v <= keep:
			return b[1] - (b[0] - v)
		return remap(v, a[0] + keep, b[0] - keep, a[1] + keep, b[1] - keep)
	return v - walls[-1][0] + walls[-1][1]
