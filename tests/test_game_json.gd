extends SceneTree
## godot --headless --path . -s tests/test_game_json.gd
## game.json follows Core Launcher's rules (a list that breaks them stops the console's library loading):
## ids are [a-z0-9_], at most 60 characters, unique in their list and never "stop"; every setting has choices.
## Also: its package and version match the Android export presets and project.godot; the two volume settings
## list 0 to 100 with full volume first; pause is available; home-room and debug settings stay out of the
## facilitator's Play tab. Scripts are loaded by path:
## they read autoloads, which aren't up while this compiles.

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
	check(g is Dictionary, "game.json is JSON")
	if not g is Dictionary:
		quit(1)
		return
	var rule := RegEx.create_from_string("^[a-z0-9_]{1,60}$")
	check(rule.search(str(g.get("id", ""))) != null, "game id '%s'" % g.get("id"))
	var controls: Dictionary = g.get("controls", {})
	for kind in ["scenes", "activities", "audio", "settings", "actions"]:
		var seen := {}
		for c in controls.get(kind, []):
			var id := str(c.get("id", ""))
			var ok := rule.search(id) != null and id != "stop" and not seen.has(id) and str(c.get("title", "")) != ""
			seen[id] = true
			if kind == "actions":
				ok = ok and (not c.has("scenes") or c.scenes is Array)
			if kind == "settings":
				var choices: Array = c.get("choices", [])
				ok = ok and choices.size() >= 2
				for ch in choices:
					ok = ok and rule.search(str(ch.get("id", ""))) != null
			check(ok, "%s: %s" % [kind, id])
	var settings := {}
	for s in controls.get("settings", []):
		settings[str(s.id)] = s.choices.map(func(ch): return str(ch.id))
	check(not controls.has("layout"), "standard Play-tab layout (the round dashboard is for round-based games only)")
	check(not settings.has("space") and not settings.has("room"), "no play-space or home-room controls")
	check(settings.has("graphics") and settings.graphics[0] == "auto", "graphics setting, auto first (the default)")
	check(not settings.has("debug"), "debug stays developer-only")
	for id in ["voice_volume", "game_volume"]:
		var expected := ["v100"]
		for level in range(0, 100, 5):
			expected.append("v%d" % level)
		check(settings.get(id, []) == expected, "%s: independent slider, 0 through 100, full volume by default" % id)
	var audio: GDScript = load("res://scripts/foundation/game_audio.gd")
	var known: Dictionary = audio.get_script_constant_map().SETTINGS
	check(known.has("setting_voice_volume") and known.has("setting_game_volume"), "GameAudio handles both volume settings")
	# the template's own keys (Play tab ignores them): an action's "scenes" names real scenes; the role settings
	var scene_ids: Array = (controls.get("scenes", []) as Array).map(func(x): return str(x.id))
	for a in controls.get("actions", []):
		var named: Array = a.get("scenes", [])
		check(named.all(func(x): return str(x) in scene_ids), "action %s: its scenes are real scene ids" % a.id)
	check(settings.get("teacher", ["off", "on"]) == ["off", "on"], "teacher setting: off (student) first, then on")
	check(settings.get("narration", ["on", "off"]) == ["on", "off"], "narration setting: on first (the default)")
	var areas: Dictionary = (load("res://scripts/foundation/play_area.gd") as GDScript).get_script_constant_map().SIZES
	var own := str((load("res://scripts/game/game.gd") as GDScript).get_script_constant_map().PLAY_AREA)
	check(areas.has(own), "Game.PLAY_AREA is a size PlayArea knows (%s)" % own)
	check(settings.get("play_area", [own]).all(func(x): return areas.has(x)) and settings.get("play_area", [own])[0] == own,
		"play_area setting: known sizes, and first the one the game starts on (Game.PLAY_AREA, %s)" % own)
	# the settings of the building blocks (docs/building-blocks.md), in a game that has them
	check(settings.get("players", ["auto", "p1"])[0] == "auto" and settings.get("players", ["auto", "p1"]).slice(1).all(func(x): return str(x).trim_prefix("p").to_int() > 0),
		"players setting: Automatic first, then p1, p2, ...")
	check(settings.get("time_limit", ["off", "m30"])[0] == "off" and settings.get("time_limit", ["off", "m30"]).slice(1).all(func(x): return str(x).trim_prefix("m").to_int() >= 30),
		"time_limit setting: no limit first, and none under 30 minutes")
	check(settings.get("laptop", ["watch", "teacher"]) == ["watch", "teacher"], "laptop setting: it only watches unless somebody says Teacher")
	check(not (settings.has("floor") and settings.has("play_area")), "floor takes the place of play_area: one setting for the size")
	var langs: Array = settings.get("language", [])
	check(langs.size() != 1, "language setting: absent, or two languages or more")
	var acts: Array = (controls.get("activities", []) as Array).map(func(x): return str(x.id))
	check("pause" in acts, "pause is an activity (an empty activity resumes)")
	var presets := ConfigFile.new()
	check(presets.load("res://export_presets.cfg") == OK, "export_presets.cfg loads")
	var pkg_ok := true
	for sec in presets.get_sections():
		if sec.ends_with(".options") and presets.has_section_key(sec, "package/unique_name"):
			pkg_ok = pkg_ok and presets.get_value(sec, "package/unique_name") == g.get("package")
			pkg_ok = pkg_ok and presets.get_value(sec, "version/name") == g.get("version")
	check(pkg_ok, "every Android preset has package %s and version %s" % [g.get("package"), g.get("version")])
	check(ProjectSettings.get_setting("application/config/version") == g.get("version"), "project.godot's version matches")
	print("game.json: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
