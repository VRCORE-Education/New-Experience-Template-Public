extends Node
## The first scene. The art and sound come in a content pack beside the APK, so Core Launcher can update them
## without reinstalling the game, and the pack has to be open before anything that uses them loads. On a
## laptop, or a build with everything in it, there's no pack to open.

func _ready() -> void:
	var pack := Core.pack_path("content.pck")
	if pack != "" and not ProjectSettings.load_resource_pack(pack):
		push_error("could not open the content pack at " + pack)
	# A headset test of art that isn't published yet (15 Nov 2026): a pack put in this game's own files over USB
	# (adb push, then run-as cp to files/test_content.pck) is opened over the launcher's. Debug builds only.
	if OS.is_debug_build() and FileAccess.file_exists("user://test_content.pck"):
		print("[boot] test pack over the launcher's: ", ProjectSettings.load_resource_pack("user://test_content.pck"))
	# The Core SDK looks a frame from now to see whether this is a headset, and the main scene takes longer than
	# that to load, so XR has to be on before it goes. load(), not the class's name: naming it in this file would
	# load the scripts that need the pack before the pack is open.
	load("res://scripts/foundation/xr_rig.gd").start_xr(get_viewport())
	get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
