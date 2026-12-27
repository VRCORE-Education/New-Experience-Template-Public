extends SceneTree
## godot --headless --path . -s tests/test_headsets.gd
## Every headset New Experience ships for has what it needs to start and to read its controllers:
##   - an Android export preset with exactly one OpenXR loader (Pico or Khronos; Khronos with the HTC vendor
##     for the Vive Focus 3 and Focus Vision, which adds HTC's "VR app" launcher category);
##   - that loader's library in the repo (the Khronos one is otherwise gitignored with the loaders we don't ship);
##   - a controller profile in the action map that binds every action the game reads, on both hands.
## The HTC profile binds the grip to squeeze/click, never squeeze/value: version 1 of HTC's controller profile has no
## squeeze/value, and a runtime that refuses one path refuses the whole profile (no buttons at all).

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

## Preset name -> the loader it needs.
const PRESETS := {
	"Pico 4 Ultra": "pico", "Pico for Core Launcher": "pico",
	"HTC Vive Focus": "khronos", "HTC for Core Launcher": "khronos",
}
const LOADERS := ["pico", "meta", "khronos", "magicleap", "androidxr"]
## Interaction profile -> the actions the game reads from it (trigger, grip, the hand pose, the pointer pose,
## the buttons the player and the debug view listen to, buzzes).
const PROFILES := {
	"/interaction_profiles/bytedance/pico4_controller": ["trigger", "trigger_click", "grip", "grip_click", "grip_pose", "aim_pose", "ax_button", "by_button", "haptic"],
	"/interaction_profiles/oculus/touch_controller": ["trigger", "trigger_click", "grip", "grip_click", "grip_pose", "aim_pose", "ax_button", "by_button", "haptic"],
	"/interaction_profiles/htc/vive_focus3_controller": ["trigger", "trigger_click", "grip", "grip_click", "grip_pose", "aim_pose", "ax_button", "by_button", "haptic", "thumbrest_touch", "primary"],
}

func _run() -> void:
	var cfg := ConfigFile.new()
	check(cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads")
	var found := {}
	for sec in cfg.get_sections():
		if not sec.begins_with("preset.") or sec.ends_with(".options"):
			continue
		var pname := str(cfg.get_value(sec, "name", ""))
		if not PRESETS.has(pname):
			continue
		found[pname] = true
		var opt := sec + ".options"
		var on: Array = []
		for l in LOADERS:
			if bool(cfg.get_value(opt, "xr_features/enable_%s_plugin" % l, false)):
				on.append(l)
		check(on == [PRESETS[pname]], "%s: only the %s loader (has %s)" % [pname, PRESETS[pname], on])
		check(int(cfg.get_value(opt, "xr_features/xr_mode", 0)) == 1, "%s: OpenXR mode" % pname)
		check(bool(cfg.get_value(opt, "architectures/arm64-v8a", false)), "%s: arm64" % pname)
		if PRESETS[pname] == "khronos":
			check(int(cfg.get_value(opt, "khronos_xr_features/vendors", 0)) == 1, "%s: Khronos vendor is HTC" % pname)
			for f in ["hand_tracking", "tracker", "eye_tracking", "lip_expression"]:
				check(int(cfg.get_value(opt, "khronos_xr_features/htc/" + f, 0)) == 0,
					"%s: HTC %s off (on, the headset would demand it to install)" % [pname, f])
	for pname in PRESETS:
		check(found.has(pname), "preset '%s' exists" % pname)
	for l in ["pico", "khronos"]:
		for kind in ["debug", "release"]:
			var p := "res://addons/godotopenxrvendors/.bin/android/%s/godotopenxr-%s-%s.aar" % [kind, l, kind]
			check(FileAccess.file_exists(p), "%s loader library (%s)" % [l, kind])

	var map := load("res://openxr_action_map.tres") as OpenXRActionMap
	check(map != null, "the action map loads")
	if map == null:
		quit(1)
		return
	for path in PROFILES:
		var prof: OpenXRInteractionProfile = map.find_interaction_profile(path)
		check(prof != null, "action map has " + path)
		if prof == null:
			continue
		var bound := {}
		for i in prof.get_binding_count():
			var b := prof.get_binding(i)
			var a := b.action
			if a == null:
				continue
			bound["%s %s" % [a.resource_name, b.binding_path.split("/")[3]]] = true
			if path.contains("htc"):
				check(not b.binding_path.ends_with("squeeze/value"), "HTC: %s is not squeeze/value" % b.binding_path)
		for act in PROFILES[path]:
			for hand in ["left", "right"]:
				check(bound.has("%s %s" % [act, hand]), "%s: %s on the %s hand" % [path.get_file(), act, hand])
	print("headsets: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
