extends SceneTree
## godot --headless --path . -s tests/test_build_info.gd
## The build number and the headset log:
##   - BuildInfo shows game.json's version, the presets' version code as the build number and the checkout's
##     commit; the plate on the gym floor shows the same text, fixed in the world;
##   - tools/stamp-build.sh writes a stamp with the same version and build, and BuildInfo reads it back;
##   - SessionLog's file starts with the build line, writes the scene, a long frame as a [hitch], tagged lines and
##     script errors, drops untagged chatter, and never writes this headset's own name.
## Scripts are loaded by path: they read autoloads, which aren't up while this compiles. Exits 1 on a failure.

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
	var ver := str(g.get("version"))
	var bi: GDScript = load("res://scripts/foundation/build_info.gd")
	var code: int = bi.presets_code()
	check(code >= 1, "the presets carry a version code: %d" % code)
	check(bi.version() == ver, "BuildInfo shows game.json's version (%s vs %s)" % [bi.version(), ver])
	check(bi.build() == code, "BuildInfo's build number is the presets' version code (%d vs %d)" % [bi.build(), code])
	check(str(bi.text()).begins_with("v%s build %d" % [ver, code]), "its text starts with v%s build %d: %s" % [ver, code, bi.text()])
	var head := str(bi.info().commit)
	check(head.length() == 7 or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://.git")),
		"a checkout shows its short commit: '%s'" % head)
	var plate: Label3D = bi.plate()
	check(plate.text == bi.text() and plate.billboard == BaseMaterial3D.BILLBOARD_DISABLED and not plate.shaded,
		"the floor plate shows it, unshaded and fixed in the world")
	plate.free()

	var had_stamp := FileAccess.file_exists(bi.STAMP)
	var out := []
	var rc := OS.execute("bash", [ProjectSettings.globalize_path("res://tools/stamp-build.sh")], out, true)
	var st: Dictionary = bi.from_stamp(bi.STAMP)
	check(rc == 0 and str(st.version) == ver and int(st.build) == code and st.from == "stamp",
		"an export's stamp carries the same version and build (%s)" % [st])
	if not had_stamp:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(bi.STAMP))

	var sl: Node = root.get_node("SessionLog")
	check(sl.path != "", "a headset log is open: " + str(sl.path))
	var net: Node = root.get_node("Net")
	var was_name := str(net.my_name)
	net.my_name = "Zebedee"
	await frames(5)
	await create_timer(1.2).timeout   # the log looks the name up once a second
	sl.forced_scene = "play"
	await frames(3)
	OS.delay_msec(120)   # one frame of 120 ms
	await frames(3)
	print("[net] Zebedee joined as seat 3")
	print("[align] test line: kept")
	print("[chatter] test line: dropped")
	push_error("headset log test error")
	await frames(2)
	net.my_name = was_name
	sl._close()
	var text := FileAccess.get_file_as_string(sl.path)
	var lines := text.split("\n")
	var title := str(g.get("title"))
	check(lines[0].contains("[build] %s v%s build %d" % [title, ver, code]), "the log's first line is the build: " + lines[0])
	check(text.contains("[scene] play"), "the scene is written")
	check(text.contains("[hitch] ") and text.contains(" ms play"), "the long frame is a [hitch] line with its scene")
	check(text.contains("[align] test line: kept") and not text.contains("[chatter]"), "tagged lines kept, chatter dropped")
	check(text.contains("headset log test error"), "a script error is kept")
	check(text.contains("[net] <name> joined as seat 3") and not text.contains("Zebedee"), "this headset's own name is never written")
	check(text.contains("[session] closed"), "the closing line is written")
	print("build info test: %d failures" % fails)
	quit(1 if fails else 0)
