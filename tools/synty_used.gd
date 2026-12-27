extends SceneTree
## godot --headless --path . -s tools/synty_used.gd [-- --add | --check]
##
## The Synty pack lives whole in assets/Synty/ on the machines that have it, and Git keeps only the pieces the game
## uses. This finds those pieces: everything under res://assets/Synty/ that the game's own files reach,
## following dependencies all the way down (a prefab's mesh, its materials, their textures and shaders), plus any
## Synty path a script names in a string. An imported file brings its .import, a shader its .uid.
##
##   (no flag)  lists them, and which aren't in Git yet
##   --add      git add -f the ones that aren't (assets/Synty/ is gitignored, so only these get in); then commit
##   --check    fails if the game uses a Synty file Git doesn't have, which would leave a teammate without the full
##              pack with a broken level (tools/check.sh runs this)
##
## Run it with the full pack present when adding. --check also works without it: it reads Git's list.

const SYNTY := "res://assets/Synty/"
# data/assets holds the catalogs tools/synty_catalog.gd writes: they list every piece of a pack, which isn't using it
const SKIP := ["res://assets/Synty", "res://.godot", "res://build", "res://android", "res://addons", "res://data/assets"]
const RESOURCE_EXT := ["tscn", "tres", "res", "scn", "material", "mesh", "gdshader"]
const SCRIPT_EXT := ["gd", "gdshader", "gdshaderinc", "json", "cfg"]

var used := {}       # res:// path -> true (Synty files the game needs, with their .import / .uid)
var _seen := {}      # dependency walk

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var roots: Array[String] = []
	_walk("res://", roots)
	# a whole file path with an extension and no spaces (a script that names a Synty path with a space in it isn't
	# seen here: load it through a scene or resource instead, which the dependency walk follows)
	var path_rx := RegEx.create_from_string("res://assets/Synty/[A-Za-z0-9_./()-]+\\.[A-Za-z0-9]+")
	for f in roots:
		var ext := f.get_extension().to_lower()
		if ext in RESOURCE_EXT:
			_follow(f)
		if ext in SCRIPT_EXT or ext in ["tscn", "tres"]:
			for m in path_rx.search_all(FileAccess.get_file_as_string(f)):
				_add(m.get_string())
				_follow(m.get_string())
	_built()
	var tracked: Variant = _tracked()
	var missing: Array[String] = []
	var list := used.keys()
	list.sort()
	for p in list:
		var rel := str(p).trim_prefix("res://")
		if tracked != null and not (tracked as Dictionary).has(rel):
			missing.append(rel)
	if "--check" in args:
		if tracked == null:
			print("synty used: SKIPPED (git not available)")
			quit(0)
			return
		for m in missing:
			printerr("not in Git: " + m)
		print("synty used: %d files, %s" % [list.size(), "all in Git: PASS" if missing.is_empty() else "%d not in Git: FAIL (run tools/synty_used.gd -- --add)" % missing.size()])
		quit(0 if missing.is_empty() else 1)
		return
	for p in list:
		print(("  " if not str(p).trim_prefix("res://") in missing else "+ ") + str(p).trim_prefix("res://"))
	print("[synty] %d files used by the game, %d not in Git yet%s" % [list.size(), missing.size(), " (marked +)" if missing.size() > 0 else ""])
	if "--add" in args and missing.size() > 0:
		var absent := missing.filter(func(m): return not FileAccess.file_exists("res://" + m))
		if absent.size() > 0:
			printerr("[synty] %d of them aren't on this machine (the full pack isn't here?): %s" % [absent.size(), absent.slice(0, 5)])
			quit(1)
			return
		var out := []
		var root := ProjectSettings.globalize_path("res://")
		for i in range(0, missing.size(), 100):   # a command line has a length limit
			var code := OS.execute("git", ["-C", root, "add", "-f", "--"] + missing.slice(i, i + 100), out, true)
			if code != 0:
				printerr("[synty] git add failed: ", out)
				quit(1)
				return
		print("[synty] staged %d files: commit them with the level that uses them" % missing.size())
	quit(0)

## The pieces the trade rooms' worlds load by a path they put together at runtime (SYNTY + "Props/...", a far copy's
## name + ".glb"), which the string search can't see: build the gym and the game's scenery as the game does and
## follow every path it asked for (Game.loaded).
func _built() -> void:
	var main := Node3D.new()
	root.add_child(main)
	var gym: Node3D = load("res://scripts/world/gym_world.gd").new()
	main.add_child(gym)
	gym.call("build")
	# the game's scenery, as main.gd builds it; a game that loads pack pieces by a made-up name keeps every path it
	# asked for in Game.loaded (a Dictionary of res:// paths), and those are followed too
	var game: GDScript = load("res://scripts/game/game.gd")
	game.call("install_world", main, gym)
	var loaded: Variant = game.get("loaded")
	if loaded is Dictionary:
		for p in (loaded as Dictionary):
			_follow(str(p))
	game.call("shutdown")
	main.free()

func _walk(dir: String, out: Array[String]) -> void:
	for s in SKIP:
		if dir.trim_suffix("/") == s:
			return
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.include_hidden = false
	for sub in d.get_directories():
		_walk(dir.path_join(sub), out)
	for f in d.get_files():
		out.append(dir.path_join(f))

## A dependency string is "uid://...::Type::res://path" (Type may be empty): the path is after the last "::". The
## uid comes first when it is known, because the written path can be spelled differently: the pack's FBX files name
## their texture "textures/..." where the folder is "Textures", which Windows finds anyway and Git doesn't (15 Nov).
static func _dep_path(dep: String) -> String:
	if dep.begins_with("uid://"):
		var uid := ResourceUID.text_to_id(dep.get_slice("::", 0))
		if ResourceUID.has_id(uid):
			return ResourceUID.get_id_path(uid)
	var p := dep.get_slice("::", dep.get_slice_count("::") - 1)
	if p.begins_with("uid://"):
		var id := ResourceUID.text_to_id(p)
		p = ResourceUID.get_id_path(id) if ResourceUID.has_id(id) else ""
	return p

func _follow(path: String) -> void:
	if _seen.has(path):
		return
	_seen[path] = true
	if path.begins_with(SYNTY):
		_add(path)
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".import"):
		return
	for dep in ResourceLoader.get_dependencies(path):
		var p := _dep_path(str(dep))
		if p != "":
			_follow(p)

func _add(path: String) -> void:
	if not path.begins_with(SYNTY):
		return
	used[path] = true
	for extra in [".import", ".uid"]:
		if FileAccess.file_exists(path + extra):
			used[path + extra] = true

## Git's list of tracked Synty files (paths from the project root), or null without git.
func _tracked() -> Variant:
	var out := []
	var code := OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "ls-files", "--", "assets/Synty"], out, true)
	if code != 0:
		return null
	var t := {}
	for line in str(out[0] if out.size() > 0 else "").split("\n", false):
		t[line.strip_edges()] = true
	return t
