class_name JourneyHall
extends JourneyWorld
## A Journey hallway: about 27 m of path 2 m wide that folds round the same gym floor the scenes stand on, from the
## door behind (north) to the next scene's way in (south), with a wider gallery in the middle. While a student walks it
## the light turns into the next scene's, and their size changes by the row's "smaller": the walls and the things
## beside the path grow (or shrink) so smoothly that nobody sees it happen (HallWalk).
##
## As it is, the walls are plain panels. A game's hallway extends this and gives its own:
##
##   func make_wall(n, u) -> Node3D        panel n, u of the way along (0 to 1); any length along x, foot at y 0
##   func dress() -> void                  the things beside the path; grows(node, most) makes one change size too
##
## Built once per headset while the game loads, shown only while this student is in it. The size is their own: a
## classmate further along sees their own walls.

## The path's sections, floor plan rects [x0, x1, y0, y1] in walking order; GALLERY is the wide one. The middle line.
const RECTS := [[5.0, 7.0, 13.7, 17.4], [5.0, 10.2, 15.4, 17.4], [8.2, 10.2, 9.0, 17.4], [7.5, 10.2, 9.0, 11.0],
	[3.5, 8.5, 6.5, 11.0], [3.5, 5.5, 2.4, 7.5], [3.5, 8.6, 2.4, 4.4], [6.6, 8.6, 0.2, 4.4], [5.0, 8.6, 0.2, 2.2]]
const GALLERY := 4
const LINE := [[6.0, 14.7], [6.0, 16.4], [9.2, 16.4], [9.2, 10.0], [8.0, 10.0], [6.0, 8.75], [4.5, 7.0], [4.5, 3.4],
	[7.6, 3.4], [7.6, 1.2], [6.0, 1.2]]
const BACK_Y := 14.2        # walking south past this out of the first section goes back
const END_X := 6.0          # walking west past this in the last section goes on
const DOOR_Y := 13.35       # where the doorway behind you stands
const EDGE_STEP := 0.25     # metres of wall edge tested at a time
const WALL_H := 1.0         # how tall the walls start,
const WALL_MIN := 0.35      # and the least and most they may end at (the real floor stays, so they stop somewhere)
const WALL_MAX := 2.6

var wall_c := Color(0.45, 0.52, 0.4)
var walls: Array = []       # [{node, sx, sy}]
var growing: Array = []     # [{node, base, most}]
var _u := -1.0

func smaller() -> float:
	return float(Journey.row(place).get("smaller", 2.0))

func build() -> void:
	ground(Vector2(60, 70), ground_c)
	for r in RECTS:
		var pm := PlaneMesh.new()
		pm.size = Vector2(float(r[1]) - float(r[0]), float(r[3]) - float(r[2]))
		var m := ScenePlan.middle(r)
		shape(pm, ScenePlan.fp(m.x, m.y, -0.004), ground_c.lightened(0.18)).name = "Path"
	_walls()
	# turn round and the door you came through stands behind you, open
	make_doorway(ScenePlan.fp(6.0, DOOR_Y), "Back to " + Journey.title(place - 1))
	make_doorway(ScenePlan.fp(5.2, 1.2), "To " + Journey.title(place + 1), PI * 0.5)
	door_at = ScenePlan.fp(5.2, 1.2, 1.1)
	glow(door_at, Vector2(1.6, 2.2), PI * 0.5)
	door_glow.visible = true
	dress()
	grow(0.0)

## A game's own things beside the path.
func dress() -> void:
	pass

## Makes a thing beside the path change size with the walk, by up to `most` times.
func grows(node: Node3D, most := 4.0) -> void:
	growing.append({"node": node, "base": node.scale.x, "most": most})

## Wall panel n, u of the way along the path: any length along its x (it is stretched to fit), its foot at y 0.
func make_wall(n: int, _u_along: float) -> Node3D:
	var holder := Node3D.new()
	add_child(holder)
	box(Vector3(0, WALL_H * 0.5, 0), Vector3(3.0, WALL_H, 0.12), wall_c.lightened(0.05 * float(n % 3)), holder)
	return holder

# ------------------------------------------------------------------ along the path
static func length() -> float:
	var d := 0.0
	for i in LINE.size() - 1:
		d += Vector2(LINE[i][0], LINE[i][1]).distance_to(Vector2(LINE[i + 1][0], LINE[i + 1][1]))
	return d

## How far along the middle line (metres) a floor point is. near: the student's last progress, so a point by two parts
## of the path (the line folds back on itself) is read as the part they are walking.
static func progress(q: Vector2, near := -1.0) -> float:
	var best := -1.0
	var best_d := INF
	var at := 0.0
	for i in LINE.size() - 1:
		var a := Vector2(LINE[i][0], LINE[i][1])
		var b := Vector2(LINE[i + 1][0], LINE[i + 1][1])
		var leg := a.distance_to(b)
		var t := clampf((q - a).dot(b - a) / maxf(leg * leg, 0.0001), 0.0, 1.0)
		var d := q.distance_to(a + (b - a) * t)
		var s := at + t * leg
		if near >= 0.0 and absf(s - near) > 3.0:
			d += 5.0   # a far part of the path only wins when the student is clearly on it
		if d < best_d:
			best_d = d
			best = s
		at += leg
	return best

static func on_path(q: Vector2, margin := 0.0) -> bool:
	return RECTS.any(func(r: Array) -> bool: return ScenePlan.in_rect(q, r, margin))

static func at_start(q: Vector2) -> bool:
	return ScenePlan.in_rect(q, RECTS[0]) and q.y < BACK_Y

static func at_far_end(q: Vector2) -> bool:
	var r: Array = RECTS[RECTS.size() - 1]
	return q.x < END_X and ScenePlan.in_rect(q, r, 0.5)

# ------------------------------------------------------------------ the walls
## Panels of up to 3 m along the edge of the whole path (every side not shared with another section), each set a little
## out of line so the sides read as grown and never as one straight wall.
func _walls() -> void:
	var total := length()
	var n := 0
	for run in _edge_runs():
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var out: Vector2 = run[2]
		var pieces := maxi(1, int(ceil(a.distance_to(b) / 3.0 - 0.15)))
		for i in pieces:
			var p0 := a.lerp(b, float(i) / pieces)
			var p1 := a.lerp(b, float(i + 1) / pieces)
			var mid := (p0 + p1) * 0.5
			var w := make_wall(n, progress(mid) / total)
			n += 1
			if w == null:
				continue
			var bx := ModelKit.local_box(w)
			var j := Vector2(sin(float(n) * 12.9898), sin(float(n) * 78.233 + 1.3))   # the same on every run
			var at := mid + out * (bx.size.z * 0.5 + 0.06 + 0.1 * absf(j.x))
			w.position = ScenePlan.fp(at.x, at.y)
			w.rotation.y = atan2(p1.y - p0.y, p1.x - p0.x) + deg_to_rad(3.0 * j.y)
			var sx := p0.distance_to(p1) / maxf(bx.size.x, 0.01) * 1.06
			walls.append({"node": w, "sx": sx, "sy": WALL_H / maxf(bx.end.y, 0.1)})

## The edge of all the sections together: [from, to, outward] runs, each along one side of one section.
func _edge_runs() -> Array:
	var runs: Array = []
	for r: Array in RECTS:
		var x0 := float(r[0])
		var x1 := float(r[1])
		var y0 := float(r[2])
		var y1 := float(r[3])
		for sd in [[Vector2(x0, y0), Vector2(x1, y0), Vector2(0, -1)], [Vector2(x0, y1), Vector2(x1, y1), Vector2(0, 1)],
				[Vector2(x0, y0), Vector2(x0, y1), Vector2(-1, 0)], [Vector2(x1, y0), Vector2(x1, y1), Vector2(1, 0)]]:
			var a: Vector2 = sd[0]
			var b: Vector2 = sd[1]
			var out: Vector2 = sd[2]
			var steps := maxi(1, int(round(a.distance_to(b) / EDGE_STEP)))
			var from := -1
			for i in steps + 1:
				var p := a.lerp(b, minf((float(i) + 0.5) / steps, 1.0))
				var open := i < steps and not on_path(p + out * 0.05) and not _is_gap(p, out)
				if open and from < 0:
					from = i
				elif not open and from >= 0:
					runs.append([a.lerp(b, float(from) / steps), a.lerp(b, float(i) / steps), out])
					from = -1
	return runs

## The two ends stay open: back out to the scene behind, and on into the next.
static func _is_gap(p: Vector2, out: Vector2) -> bool:
	return (out == Vector2(0, -1) and absf(p.y - 13.7) < 0.01 and p.x > 5.0 and p.x < 7.0) \
		or (out == Vector2(-1, 0) and absf(p.x - 5.0) < 0.01 and p.y < 2.2)

# ------------------------------------------------------------------ changing size round the student
## The student's size has got s metres along the path (HallWalk): the light and everything that grows follows. A thing
## with a limit spreads its growing over the whole walk (HallWalk.between), so nothing stops dead half way.
func grow(s: float) -> void:
	var u := clampf(s / length(), 0.0, 1.0)
	if absf(u - _u) < 0.00001:
		return
	_u = u
	if visible:
		show_light()
	var h := HallWalk.between(1.0, clampf(WALL_H * smaller(), WALL_MIN, WALL_MAX) / WALL_H, u)
	for w in walls:
		(w.node as Node3D).scale = Vector3(float(w.sx), float(w.sy) * h, 1.0)
	var k := smaller()
	for g in growing:
		if is_instance_valid(g.node):
			var most := clampf(k, 1.0 / float(g.most), float(g.most))
			(g.node as Node3D).scale = Vector3.ONE * HallWalk.between(float(g.base), float(g.base) * most, u)

func show_light() -> void:
	SceneLight.show(gym, Journey.row(place).get("light", []), maxf(_u, 0.0))
