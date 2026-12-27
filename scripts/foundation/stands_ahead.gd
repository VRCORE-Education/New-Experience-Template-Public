class_name StandsAhead
extends RefCounted
## Stands a board in the room in front of its reader: short of any wall (WallLines), and it comes along only after they walk well away
## or turn their back, so it is never stuck to the head. One for each board: follow() each frame while it is shown, and
## placed = false when it opens again. (TeacherBoard, ReadyBoard.)

var from := 0.55               # metres from the eyes
var drop := 0.1                # below them
var half := 0.3                # half its width, for the walls
var tilt := 0.0                # degrees, leaning back like a lectern
var least := 0.35              # it never comes nearer than this
var placed := false

## stay: somebody's hand is near, so it doesn't move now.
func follow(board: Node3D, head: Node3D, delta: float, stay := false) -> void:
	var eye := head.global_position
	var f := -head.global_basis.z
	f = Vector3(f.x, 0, f.z).normalized() if Vector2(f.x, f.z).length() > 0.1 else Vector3.FORWARD
	if placed:
		var there := board.global_position - eye
		var far := Vector2(there.x, there.z).length()
		if stay or (far > least * 0.7 and far < from * 2.0 and absf(Vector2(f.x, f.z).angle_to(Vector2(there.x, there.z))) < deg_to_rad(75.0)):
			return
	var d := maxf(WallLines.free_ahead(eye, f, from, half), least)
	var b := Basis.looking_at(f) * Basis(Vector3.RIGHT, deg_to_rad(-tilt))
	var to := Transform3D(b.scaled(Vector3.ONE * d / from), eye + f * d + Vector3.DOWN * drop)     # nearer is smaller, so it looks the same
	board.global_transform = to if not placed else board.global_transform.interpolate_with(to, minf(1.0, delta * 4.0))
	placed = true
