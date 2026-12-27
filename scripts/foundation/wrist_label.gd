class_name WristLabel
extends Label3D
## A wrist readout with a look and a motion (UI round S4-U9): the words sit on a small plate strapped up the
## forearm, like a watch face. Turn the wrist to look at it and it brightens; held any other way it dims, so it never
## nags at the edge of view. When its words change it gives a small pop and its rim glints, so a new count or
## "Lined up!" is noticed without reading. Everything here is a child of the label, so a caller that frees or hides
## the label frees or hides the plate too. Made by UiStyle.wrist(). The plate is a small text board (docs/text-guidelines.md,
## kind 2): cream face, thin frame of the world's material, Ink words; the glint warms the frame to the accent.

const PAD := Vector2(0.022, 0.01)      # metres of plate around the words
const LOOK_DOT := 0.55                 # the plate faces the eyes this well or better: being looked at
const DIM := 0.55                      # transparency when not looked at
const POP := 0.25                      # seconds of the pop when the words change

var plate: MeshInstance3D
var looked := 0.0                      # 0 dim .. 1 bright, eased
var _shown := "\u0000"
var _pop := 0.0

func _ready() -> void:
	plate = TextBoard.plate(Vector2(0.1, 0.03), 0.0024)
	var mat := plate.material_override as ShaderMaterial
	mat.render_priority = -1           # under the words
	plate.position = Vector3(0, 0, -0.002)
	add_child(plate)
	_fit()

func _fit() -> void:
	_shown = text
	var empty := text.strip_edges() == ""
	plate.visible = not empty
	if empty:
		return
	var box := get_aabb()
	var sz := Vector2(box.size.x, box.size.y) + PAD * 2.0
	UiStyle.set_panel_size(plate, sz)
	plate.position = Vector3(box.position.x + box.size.x * 0.5, box.position.y + box.size.y * 0.5, -0.002)

func _process(delta: float) -> void:
	if text != _shown:
		var was_empty := _shown.strip_edges() == "" or _shown == "\u0000"
		_fit()
		if not was_empty:
			_pop = POP
	if not is_visible_in_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		var to := (cam.global_position - global_position).normalized()
		var facing := absf(global_basis.z.normalized().dot(to))
		var want := 1.0 if facing >= LOOK_DOT else 0.0
		looked = move_toward(looked, want, delta * (6.0 if want > looked else 2.5))
	var e := looked * looked * (3.0 - 2.0 * looked)
	transparency = DIM * (1.0 - e)
	plate.transparency = transparency
	var glint := 0.0
	if _pop > 0.0:
		_pop = maxf(0.0, _pop - delta)
		var u := 1.0 - _pop / POP
		glint = sin(u * PI)
		scale = Vector3.ONE * (1.0 + 0.14 * glint)
	else:
		scale = Vector3.ONE
	(plate.material_override as ShaderMaterial).set_shader_parameter("frame_col", TextStyle.FRAME.lerp(TextStyle.ACCENT, glint))
