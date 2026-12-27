class_name BuildInfo
extends RefCounted
## Which build this is, so a headset test never has to work it out afterwards. Shown on the facilitator panel, on a small plate on the gym
## floor by the FRONT sign (GymWorld), and as the first line of every headset's log (SessionLog).
##
##   version  game.json's "version" (tools/bump-version.sh moves it)
##   build    the APK's version code, the number Android and Core Launcher compare; it goes up by one with
##            every bump, so "build 14" names one release
##   commit   the Git commit it was made from, 7 characters, with "+" when the checkout had unsaved changes
##
## Where the numbers come from:
##   - a run from the project folder (the editor, a desktop test, the cloud): read live from game.json,
##     export_presets.cfg and .git, so a stale stamp can never show;
##   - an exported build (an APK, a Core Launcher pack), which has none of those: res://config/build.json, written
##     by tools/stamp-build.sh just before every export (install-headsets.sh, build-core.sh). It is gitignored, so
##     it only ever holds the build that was just made.
## tests/test_build_info.gd checks the shown version is game.json's.

const STAMP := "res://config/build.json"

static var _info: Dictionary = {}

## {"version": "0.1.4", "build": 5, "commit": "6e75add", "dirty": false, "built": "2026-11-24 03:30 UTC",
##  "from": "stamp" | "source" | "game.json" | "none"}
static func info() -> Dictionary:
	if _info.is_empty():
		_info = _read()
	return _info

## "v0.1.4 build 5 6e75add" ("+" after the commit: built from a checkout with unsaved changes)
static func text() -> String:
	var i := info()
	var s := "v" + str(i.version)
	if int(i.build) > 0:
		s += " build %d" % int(i.build)
	if str(i.commit) != "":
		s += " " + str(i.commit) + ("+" if bool(i.dirty) else "")
	return s

static func version() -> String:
	return str(info().version)

## The APK's version code (0 when unknown).
static func build() -> int:
	return int(info().build)

## Forget what was read (tests, after writing a stamp).
static func reset() -> void:
	_info = {}

static func _blank() -> Dictionary:
	return {"version": "?", "build": 0, "commit": "", "dirty": false, "built": "", "from": "none"}

static func _read() -> Dictionary:
	var g: Variant = null
	if FileAccess.file_exists("res://game.json"):
		g = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
	var head := _git_head()
	if g is Dictionary and head != "":   # a checkout: live numbers
		var out := _blank()
		out.version = str(g.get("version", "?"))
		out.build = presets_code()
		out.commit = head
		out.from = "source"
		return out
	var st := from_stamp(STAMP)
	if st.from == "none" and g is Dictionary:   # a download without .git, or an export made without the stamp
		st.version = str(g.get("version", "?"))
		st.build = presets_code()   # 0 in an export, which has no presets file
		st.from = "game.json"
	return st

## What a stamp file (tools/stamp-build.sh) says; version "?" when there is none.
static func from_stamp(path: String) -> Dictionary:
	var out := _blank()
	if FileAccess.file_exists(path):
		var s: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if s is Dictionary:
			for k in out:
				if s.has(k):
					out[k] = s[k]
			out.build = int(out.build)
			out.from = "stamp"
	return out

## The highest version/code in export_presets.cfg (every preset carries the same one after a bump). 0 when the
## file isn't there (an exported build).
static func presets_code() -> int:
	var best := 0
	var text := FileAccess.get_file_as_string("res://export_presets.cfg")
	for line in text.split("\n"):
		if line.begins_with("version/code="):
			best = maxi(best, int(line.trim_prefix("version/code=")))
	return best

## The checkout's commit, short, read from .git without running git (no git on a headset, and running it is
## slow). "" when this is not a checkout.
static func _git_head() -> String:
	if OS.has_feature("template"):   # an exported build: no checkout
		return ""
	var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var git := root + "/.git"
	if FileAccess.file_exists(git):   # a worktree: ".git" is a file naming the real folder
		var l := FileAccess.get_file_as_string(git).strip_edges()
		if l.begins_with("gitdir:"):
			git = l.trim_prefix("gitdir:").strip_edges()
			if git.is_relative_path():
				git = root + "/" + git
	var head := FileAccess.get_file_as_string(git + "/HEAD").strip_edges()
	if head == "":
		return ""
	if not head.begins_with("ref:"):
		return head.substr(0, 7)
	var ref := head.trim_prefix("ref:").strip_edges()
	var common := git
	if FileAccess.file_exists(git + "/commondir"):
		common = git + "/" + FileAccess.get_file_as_string(git + "/commondir").strip_edges()
	for base in [git, common]:
		var h := FileAccess.get_file_as_string(base + "/" + ref).strip_edges()
		if h != "":
			return h.substr(0, 7)
	for line in FileAccess.get_file_as_string(common + "/packed-refs").split("\n"):
		if line.ends_with(" " + ref):
			return line.substr(0, 7)
	return ""

## The small plate in the world: the build's text, about 5 cm high, slate blue so it reads on a pale floor, lying flat on the floor. One Label3D (one
## draw), unshaded, fixed in the world, never facing the head. GymWorld puts it by the FRONT sign; a game with
## its own world places it somewhere a tester can read it.
static func plate() -> Label3D:
	var l := Label3D.new()
	l.name = "BuildPlate"
	l.text = text()
	l.font_size = 56
	l.pixel_size = 0.0009
	l.outline_size = 0
	l.modulate = Color(0.24, 0.31, 0.42)
	l.shaded = false
	l.double_sided = false
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	return l
