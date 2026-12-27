extends "res://tools/headset/walk.gd"
## What each part of the picture costs the headset's graphics chip, found by leaving it out, on a headset nobody wears: the walk's
## test pack with this as its script (make_walk_pack.gd, last option "cost"). The view stands still at each place of the first scene
## that has places. There SpeedTest draws the scene as it is, with one part changed, as it is again, and so on (its own words
## for the parts are at the top of scripts/foundation/speed_test.gd). The picture quality is held higher than the chip can do in
## time, so that the length of a frame is the chip's own time: a game that is still at 90 fps shows nothing.
## It prints "[perf] speed ..." lines and "[cost] done". Test only, like the walk.

const PARTS := ["", "shade_off", "blobs_off", "", "sharp_edges", "all_off", ""]     # a game's own shaders too: "flat:wall.gdshader"
const QUALITY := 9

var _from := Transform3D.IDENTITY
var _running := false

func _process(delta: float) -> void:
	if _running:
		_t = 0.0     # the walk itself waits
	super(delta)
	if scene != "" and not here().is_empty() and not _running and player:
		_running = true
		_measure()

func _view() -> Transform3D:
	return _from if _running else super()

func _measure() -> void:
	for p: Array in here():
		_from = look_from(p)
		var t: Node = load("res://scripts/foundation/speed_test.gd").new()
		t.set("player", player)
		t.set("main", get_tree().current_scene)
		t.set("any_way", true)      # the view is held for it
		t.set("quality", QUALITY)
		t.set("wait", 3.0)
		t.set("look", 1.0)
		(load("res://scripts/foundation/speed_test.gd") as Script).set("views", [[p[0], p[0], 0.0, 0.0, PARTS]])
		add_child(t)
		while not bool(t.get("done")):
			await get_tree().process_frame
		t.queue_free()
	print("[cost] done")
