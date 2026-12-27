class_name WallLines
extends RefCounted
## The walls of a game that has any, seen from above: straight lines on the floor. Said once, they keep whatever hangs in front of
## a player on that player's side of every wall: the captions (Subtitles.room) and a teacher's board (TeacherBoard).
##
##   WallLines.use([[Vector2(-2, 0), Vector2(2, 0)], ...])     in Game.install_world: each wall from one end to the other, x and z in metres
##   WallLines.use(walls, [Rect2(1.0, 3.0, 0.8, 0.4)])         and things that stand out into a room: a shelf, a counter
##
## Draw a shut door or a window as a wall. A game in the open gym says nothing, and everything hangs where it always did.

const CLEAR := 0.12            # what hangs on a wall sticks out this far

static var lines: Array = []   # [Vector2, Vector2]
static var boxes: Array = []   # Rect2

static func use(walls: Array, standing: Array = []) -> void:
	lines = walls
	boxes = standing
	Subtitles.room = Callable() if walls.is_empty() and standing.is_empty() else Callable(WallLines, "room_to")

static func clear() -> void:
	lines = []
	boxes = []
	Subtitles.room = Callable()

## How much of the way from `eye` out to a board whose two ends would be at `left` and `right` is free: 1 for all of it, 0.5
## when a wall crosses half way (Subtitles.room). Whatever the wall's height.
static func room_to(eye: Vector3, left: Vector3, right: Vector3) -> float:
	var e := Vector2(eye.x, eye.z)
	var l := Vector2(left.x, left.z) - e
	var r := Vector2(right.x, right.z) - e
	var area := l.cross(r)
	if absf(area) < 0.0001:
		return 1.0
	var out := 1.0 + CLEAR / maxf(0.1, ((l + r) * 0.5).length())
	var gap := out - 1.0
	for s: Array in lines:
		out = minf(out, _wedge(s[0] - e, s[1] - e, l, r, area))
	out = maxf(out - gap, out * 0.85)     # with their nose to a wall, just short of it
	for box: Rect2 in boxes:
		if box.has_point(e):
			continue     # they lean over it
		var a := box.position - e
		var c := box.end - e
		for k: Array in [[a, Vector2(c.x, a.y)], [Vector2(c.x, a.y), c], [c, Vector2(a.x, c.y)], [Vector2(a.x, c.y), a]]:
			out = minf(out, _wedge(k[0], k[1], l, r, area))
	return maxf(out, 0.0)

## How far a board `half` metres to each side can stand in front of `eye`, looking along `ahead`: `most`, or short of a wall.
static func free_ahead(eye: Vector3, ahead: Vector3, most: float, half := 0.3) -> float:
	var f := Vector3(ahead.x, 0, ahead.z).normalized()
	var side := Vector3(-f.z, 0, f.x) * half
	return most * room_to(eye, eye + f * most - side, eye + f * most + side)

## Whether the straight way from a to b (x and z) goes through a wall.
static func crossed(a: Vector2, b: Vector2) -> bool:
	for s: Array in lines:
		if Geometry2D.segment_intersects_segment(a, b, s[0], s[1]) != null:
			return true
	return false

## Where the wall a-b first comes into the wedge from the eye (at zero) to l and r: 0 at the eye, 1 on the line from l to r.
static func _wedge(a: Vector2, b: Vector2, l: Vector2, r: Vector2, area: float) -> float:
	# how much of l and of r each end is made of: inside the wedge both are above zero, and their sum says how far out
	var p := Vector2(a.cross(r), l.cross(a)) / area
	var q := Vector2(b.cross(r), l.cross(b)) / area
	for i in 2:
		if p[i] < 0.0 and q[i] < 0.0:
			return INF
		if p[i] < 0.0:
			p = p.lerp(q, p[i] / (p[i] - q[i]))
		elif q[i] < 0.0:
			q = q.lerp(p, q[i] / (q[i] - p[i]))
	return minf(p.x + p.y, q.x + q.y)
