class_name SpectatorMap
extends Control
## The second screen's mini-map (docs/spectator.md): the gym from above, turned as the overhead shot is (the front
## wall, north, on the left), every student a dot in their colour, and the student the camera follows ringed. Shown
## while the screen is in a student's eyes or over their shoulder.

const FLOOR := Color(0.05, 0.065, 0.09, 0.82)

var view: SpectatorView

## Where a point on the gym's floor (x, z) lands on a map of `px` pixels for a floor of `size` (x across, z along).
## Pure (tested): +z to the right, +x up.
static func to_map(x: float, z: float, size: Vector2, px: Vector2) -> Vector2:
	return Vector2((z / size.y + 0.5) * px.x, (0.5 - x / size.x) * px.y)

func _draw() -> void:
	if view == null:
		return
	var s := SpectatorView.gym_size()
	draw_rect(Rect2(Vector2.ZERO, size), FLOOR)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.EDGE, 0.7), false, 2.0)
	for seat in view.track.seats():
		var h := view.track.head_now(int(seat))
		if h == Vector3.INF:
			continue
		var at := to_map(h.x, h.z, s, size)
		draw_circle(at, 5.0, Classmates.colour_of(int(seat)).lightened(0.15))
		if int(seat) == view.follow and view.on_student():
			draw_arc(at, 10.0, 0.0, TAU, 24, UiStyle.TEXT, 2.5)
