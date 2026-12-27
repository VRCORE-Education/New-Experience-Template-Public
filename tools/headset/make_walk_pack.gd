extends SceneTree
## Makes the test copy of a content pack that moves the headset's view by itself (tools/headset/walk.gd):
##   godot --headless --path <an empty project> -s <this file> -- <content.pck> <the APK> <this repo> <the new pack> [cost]
## The empty project is any folder with an empty project.godot, so that nothing but the pack's own files is copied.

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var apk := ZIPReader.new()
	if a.size() < 4 or apk.open(a[1]) != OK or not ProjectSettings.load_resource_pack(a[0]):
		print("[pack] could not open the pack or the APK")
		quit(1)
		return
	var out := PCKPacker.new()
	out.pck_start(a[3])
	var tmp := OS.get_user_data_dir().path_join("walk_pack")
	DirAccess.make_dir_recursive_absolute(tmp)
	var n := [0]
	var add := func(to: String, bytes: PackedByteArray) -> void:
		var f := tmp.path_join(str(n[0]))
		var w := FileAccess.open(f, FileAccess.WRITE)
		w.store_buffer(bytes)
		w.close()
		out.add_file(to, f)
		n[0] += 1
	var files := []
	_list("res://", files)
	files.erase("res://scenes/main.tscn.remap")     # in a pack that holds the whole game
	for f: String in files:
		add.call(f, FileAccess.get_file_as_bytes(f))
	var pack_files: int = n[0]
	# the game's own main scene under another name, and the walk in its place
	add.call("res://scenes/main_real.tscn.remap", apk.read_file("assets/scenes/main.tscn.remap"))
	add.call("res://scenes/main.tscn.remap", "[remap]\n\npath=\"res://tools/headset/walk.tscn\"\n".to_utf8_buffer())
	var cost := a.size() > 4 and a[4] == "cost"
	for f in ["tools/headset/walk.gd", "tools/headset/walk.tscn", "tools/headset/cost.gd", "tools/headset/places.json"]:
		var bytes := FileAccess.get_file_as_bytes(a[2].path_join(f))
		if cost and f.ends_with(".tscn"):
			bytes = bytes.get_string_from_utf8().replace("walk.gd", "cost.gd").to_utf8_buffer()
		add.call("res://" + f, bytes)
	var ok := out.flush() == OK
	for i in n[0]:
		DirAccess.remove_absolute(tmp.path_join(str(i)))
	print("[pack] %s: %d files of the pack and %d of the walk" % ["done" if ok else "FAILED", pack_files, n[0] - pack_files])
	quit(0 if ok and pack_files > 0 else 1)

func _list(dir: String, files: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.include_hidden = true
	for f in d.get_files():
		if f != "project.godot":
			files.append(dir.path_join(f))
	for s in d.get_directories():
		_list(dir.path_join(s), files)
