class_name CoreWatermark
extends Label3D
## "Test Session Running", see-through, in the middle of what the player sees, while a test
## session runs (the Test session box on the Play tab). A test session
## never bills, and the words say so to anyone in the headset, in every game, with nothing for
## the game to do: Core puts one on the current camera and moves it if the game changes camera.
##
## It's drawn over everything, so nothing in the scene can hide it, and it's faint enough to
## play through. It has no collision, so it never stops a pointer.

const TEXT := "Test Session Running"
## How far in front of the eyes, in metres. Far enough to focus on comfortably.
const DISTANCE := 1.5


func _init() -> void:
	name = "CoreWatermark"
	text = TEXT
	font_size = 96
	pixel_size = 0.0015   # about 1 m wide at 1.5 m, a third of the view across
	outline_size = 12
	modulate = Color(1, 1, 1, 0.4)
	outline_modulate = Color(0, 0, 0, 0.25)
	shaded = false
	double_sided = true
	no_depth_test = true
	fixed_size = false
	billboard = BaseMaterial3D.BILLBOARD_DISABLED
	alpha_cut = Label3D.ALPHA_CUT_DISABLED
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	render_priority = 127
	outline_render_priority = 126
	position = Vector3(0, 0, -DISTANCE)
	process_mode = Node.PROCESS_MODE_ALWAYS
