extends SceneTree
## godot --headless --path . -s tests/test_room_check.gd
func _initialize() -> void:
	var ok := true
	var stage := XRInterface.XR_PLAY_AREA_STAGE
	var room := PackedVector3Array([Vector3(-1.8, 0, -1.8), Vector3(1.8, 0, -1.8), Vector3(1.8, 0, 1.8), Vector3(-1.8, 0, 1.8)])
	var tiny := PackedVector3Array([Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)])
	var cases := [
		[stage, room, ""],
		[stage, tiny, "small"],
		[stage, PackedVector3Array(), "stationary"],
		[XRInterface.XR_PLAY_AREA_ROOMSCALE, room, "stationary"],
		[XRInterface.XR_PLAY_AREA_SITTING, PackedVector3Array(), "stationary"],
	]
	for c in cases:
		var got := RoomCheck.describe(c[0], c[1])
		if got != c[2]:
			ok = false
			printerr("FAIL mode %d: got '%s' want '%s'" % [c[0], got, c[2]])
	if RoomCheck.area_size(room) != Vector2(3.6, 3.6):
		ok = false; printerr("FAIL area_size")
	# S5-N1: the layout from the boundary's size
	for c2 in [[Vector2(3.0, 3.0), "small"], [Vector2(4.6, 4.6), "living"], [Vector2(5.5, 4.4), "small"],
			[Vector2(2.6, 2.8), "small"], [Vector2(12.0, 18.0), "living"]]:
		if RoomCheck.layout_for(c2[0]) != c2[1]:
			ok = false; printerr("FAIL layout_for %s: got %s want %s" % [c2[0], RoomCheck.layout_for(c2[0]), c2[1]])
	for w in ["stationary", "small", "floor", "tight"]:
		if RoomCheck.message(w, true, Vector2(1, 1)) == "" or RoomCheck.message(w, false, Vector2(1, 1)) == "":
			ok = false; printerr("FAIL message " + w)
	print("room check: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
