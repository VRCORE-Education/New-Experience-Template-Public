extends SceneTree
## godot --headless --path . -s tests/test_sound_reach.gd
## How far sounds carry (SoundReach, docs/voices-music-sound.md): a NEARBY sound (a jug breaking) is full loudness close by,
## fades to nothing at 1.5 m and is not played past it; a held loop pauses while the student is out of reach and
## comes back when they walk up; PERSONAL and CLASS ones have no limit. And every placed sound in the game names its
## reach, so a new one can't be left heard by the whole class by accident.
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _run() -> void:
	var sr: GDScript = load("res://scripts/foundation/sound_reach.gd")
	var NEARBY := 1
	var AREA := 2
	check(sr.call("metres", NEARBY) == 1.5 and sr.call("metres", AREA) == 4.0, "nearby carries 1.5 m (about 5 feet), area 4 m")
	check(sr.call("gain", 0.3, NEARBY) == 1.0 and sr.call("gain", 0.7, NEARBY) == 1.0, "nearby: full loudness within 0.75 m")
	var mid: float = sr.call("gain", 1.1, NEARBY)
	check(mid > 0.2 and mid < 0.8, "nearby: fading at 1.1 m (%.2f)" % mid)
	check(sr.call("gain", 1.5, NEARBY) == 0.0 and sr.call("gain", 3.0, NEARBY) == 0.0, "nearby: silent from 1.5 m")
	check(sr.call("gain", 3.0, AREA) > 0.0 and sr.call("gain", 4.0, AREA) == 0.0, "area: heard at 3 m, not at 4 m")
	check(sr.call("gain", 50.0, 0) == 1.0 and sr.call("gain", 50.0, 3) == 1.0, "personal and class: no limit")
	var last := 2.0
	var smooth := true
	for i in 31:
		var g: float = sr.call("gain", i * 0.05, NEARBY)
		smooth = smooth and g <= last
		last = g
	check(smooth, "nearby: only ever gets quieter walking away")
	check(sr.call("flat", Vector3(0, 1.3, 0), Vector3(0.5, 0.0, 0)) == 0.5, "reach is measured across the floor (a break at your feet is close)")

	# one-shots and loops, with this student's ears put at a spot
	sr.set("ears_at", Vector3(0, 1.3, 0))
	check(sr.call("heard", Vector3(1.0, 0, 0), NEARBY), "a break 1 m away is heard")
	check(not sr.call("heard", Vector3(2.0, 0, 0), NEARBY), "a break 2 m away is not")
	check(sr.call("heard", Vector3(9.0, 0, 0), 3), "a class sound is heard across the gym")
	var p := AudioStreamPlayer3D.new()
	p.volume_db = -10.0
	root.add_child(p)
	p.global_position = Vector3(3.0, 0.5, 0)
	sr.call("hold", p, NEARBY)
	await process_frame
	await process_frame
	check(sr.call("out_of_reach", p), "a held loop 3 m away is paused (costs nothing to mix)")
	sr.set("ears_at", Vector3(2.8, 1.3, 0.1))
	await process_frame
	check(not sr.call("out_of_reach", p) and is_equal_approx(p.volume_db, -10.0), "and plays at its own loudness when the student walks up (%.1f dB)" % p.volume_db)
	sr.set("ears_at", Vector3(1.9, 1.3, 0))
	await process_frame
	check(not sr.call("out_of_reach", p) and p.volume_db < -12.0, "and fades as they walk off (%.1f dB at 1.1 m)" % p.volume_db)
	p.free()
	await process_frame
	sr.set("ears_at", Vector3.INF)

	# every placed sound in the game says how far it carries
	var missing: Array = []
	for f in _scripts("res://scripts"):
		var lines := FileAccess.get_file_as_string(f).split("\n")
		var src := "\n".join(lines)
		for n in lines.size():
			var l := lines[n].strip_edges()
			if l.begins_with("#") or l.begins_with("static func"):
				continue
			for call in ["Tones.play_at(", "SoundReach.play("]:
				if l.contains(call) and not l.contains("SoundReach."):
					missing.append("%s:%d" % [f.get_file(), n + 1])
		if src.contains("AudioStreamPlayer3D.new()") and not src.contains("SoundReach.hold(") and not f.ends_with("sound_reach.gd"):
			missing.append(f.get_file() + " (makes its own player without SoundReach.hold)")
	check(missing.is_empty(), "every placed sound names its reach: %s" % ", ".join(missing))
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)

func _scripts(dir: String) -> Array:
	var out: Array = []
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + "/" + d))
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	return out
