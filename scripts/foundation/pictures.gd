class_name Pictures
extends RefCounted
## The Play tab's "Save pictures" button (game.json action "save_screenshots", "everyone": true): every headset saves a
## picture of what its student sees at that moment, for the teacher to keep or share. The spectator screen saves its own view too.
##
## The picture is taken by a camera of its own at the student's eyes, level (no head tilt) and wider than one eye, into
## a 1920 x 1080 picture, so it reads like a photo rather than a squint through a headset. Name tags are hidden in it
## (a picture may be shared, and students' names stay off anything shared), and so are the lining-up board and notices. It goes to
##   user://pictures/<date>_<time>_<scene>_seat<N>.png
## on the headset (no name in the file name either). `bash tools/pull-logs.sh` copies them onto the computer with the
## logs, into headset-runs/<date>/<headset>/pictures/. The Sim never hears about the picture: it is this headset's own.
##
## Under Core Launcher a headset also sends it to the laptop as a JPEG (Core.send_photo). A booked
## class's go on to Core Portal, for the teacher's results page linked from the visit's thank-you email. Nothing in the
## picture may name a student, so the name keyboard is hidden with the name tags.

const DIR := "user://pictures/"
const SIZE := Vector2i(1920, 1080)
const FOV := 80.0
const JPEG_QUALITY := 0.85
const JPEG_MAX := 1500000        # bytes: a busier picture is squeezed harder, so 40 headsets don't swamp the Wi-Fi
const KEEP := 60                 # the newest this many stay on a headset; older ones are removed when a new one is saved

## The last picture this machine saved (tests read it).
static var last_path := ""
static var leave_out := 0       # a game's hook: visual layers that no headset shows, so no saved picture may either
static var _busy := false

## Saves this machine's picture now: a headset's from its student's eyes, the spectator's from its own camera.
static func save_now(main: Node) -> void:
	if _busy or DisplayServer.get_name() == "headless" or main == null or not main.is_inside_tree():
		return
	var from := _eye_of(main)
	if from == Transform3D.IDENTITY:
		return
	_busy = true
	_take(main, from)

static func _eye_of(main: Node) -> Transform3D:
	var player: Variant = main.get("player")
	if player != null and is_instance_valid(player):
		var rig: XRRig = (player as Player).rig
		if rig and rig.head:
			return rig.head.global_transform
	var cam := main.get_viewport().get_camera_3d()
	return cam.global_transform if cam else Transform3D.IDENTITY

static func _take(main: Node, from: Transform3D) -> void:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.world_3d = main.get_viewport().world_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.own_world_3d = false
	var cam := Camera3D.new()
	cam.fov = FOV
	cam.far = 400.0
	cam.cull_mask &= ~leave_out
	# level: keep where the head looks across the floor, drop its roll and most of its tilt
	var fwd := -from.basis.z
	fwd.y = clampf(fwd.y, -0.35, 0.35)
	cam.transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), from.origin)
	vp.add_child(cam)
	main.add_child(vp)
	cam.make_current()
	var tags := _tags(main)
	for t in tags:
		t.visible = false
	await RenderingServer.frame_post_draw
	for t in tags:
		if is_instance_valid(t):
			t.visible = true
	var img := vp.get_texture().get_image()
	vp.queue_free()
	_busy = false
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	var scene := ""
	var player: Variant = main.get("player")
	if player != null and is_instance_valid(player):
		scene = (player as Player).scene
	var seat: int = Net.my_seat if Config.is_player() else 0
	if seat > 0:
		_send(img, scene)
	last_path = DIR + file_name(Time.get_datetime_dict_from_system(), scene, seat)
	if img.save_png(last_path) == OK:
		print("[pictures] saved ", last_path)
		_trim()

## Hands the picture to the laptop with the place's title. Core.send_photo says no with no Core Launcher or in a test.
static func _send(img: Image, scene: String) -> void:
	if not Core.online or Core.synthetic:
		return
	if Core.send_photo(jpeg_of(img), place_title(scene)):
		print("[pictures] sent to the laptop")

## The picture as a JPEG of at most about JPEG_MAX bytes.
static func jpeg_of(img: Image) -> PackedByteArray:
	var quality := JPEG_QUALITY
	var jpeg := img.save_jpg_to_buffer(quality)
	while jpeg.size() > JPEG_MAX and quality > 0.4:
		quality -= 0.15
		jpeg = img.save_jpg_to_buffer(quality)
	return jpeg

## What the teacher reads under the picture: where this student is, when a game lets each walk on alone, else the
## class's scene by its title in game.json.
static func place_title(scene: String) -> String:
	if SessionLog.place != "":
		return SessionLog.place
	var game: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
	if game is Dictionary:
		for s in ((game as Dictionary).get("controls", {}) as Dictionary).get("scenes", []):
			if str(s.get("id", "")) == scene:
				return str(s.get("title", scene))
	return scene

## The file name for a picture: when, which scene, which seat. Never a student's name.
static func file_name(when: Dictionary, scene: String, seat: int) -> String:
	var n := "%04d-%02d-%02d_%02d%02d%02d" % [int(when.get("year", 0)), int(when.get("month", 0)), int(when.get("day", 0)),
		int(when.get("hour", 0)), int(when.get("minute", 0)), int(when.get("second", 0))]
	if scene != "":
		n += "_" + scene.validate_filename()
	n += "_seat%d" % seat if seat > 0 else "_view"
	return n + ".png"

static func _tags(main: Node) -> Array:
	var out := []
	for kind in ["NameTags", "AvatarPanel", "AlignPrompt", "Notice"]:
		for n in main.find_children("*", kind, true, false):
			if n is Node3D and (n as Node3D).visible:
				out.append(n)
	return out

static func _trim() -> void:
	var d := DirAccess.open(DIR)
	if d == null:
		return
	var files := Array(d.get_files()).filter(func(f): return str(f).ends_with(".png"))
	files.sort()
	while files.size() > KEEP:
		d.remove(str(files.pop_front()))

## The game is closing (main.gd).
static func clear() -> void:
	_busy = false
