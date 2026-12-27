extends Node
## Each headset's own diary of a session (autoload SessionLog, first in the list), so a headset test leaves
## evidence without anyone remembering to pull logcat in time.
##
## The file: user://session/session_<UTC date and time>.log, one per launch, the newest KEEP_FILES kept, at most
## MAX_BYTES each. Its first line is the build ("[build] New Experience v0.1.0 build 1 6e75add ...", BuildInfo).
## After it, only the lines worth reading after a test:
##   - every script error and warning (a repeat is written 5 times, then every 100th);
##   - every printed line whose tag is in KEEP ([main], [net], [align], [room], [core quality], ...), so a game
##     adds its own tag to KEEP (or prints with one already there) to get its lines in;
##   - the lines this node writes itself:
##       [scene] <id>                    when the class moves to another scene
##       [session] headset off / on      the headset taken off and put back on (or the app sent to the back)
##       [fps] <scene> ...               every SAMPLE_S: the average frame rate and the longest frame
##       [hitch] <ms> <scene> ...        a frame over HITCH_MS outside a fade, with what was running (doing())
##       [session] closed ...            the last line, when the game closes normally
## Everything still goes to the console and logcat as before. tools/pull-logs.sh copies the files from every
## headset plugged in or on Wi-Fi adb (docs/headset-log.md).
##
## No student's name is ever written (CLAUDE.md): the game never prints one, and as a second guard any line that
## holds this headset's own first name has it replaced with "<name>" before it is written.
##
## Cheap enough to stay on in every build: one clock read and a few comparisons a frame. The scene and fade are
## found by node name and duck typing, not class names: this autoload compiles before boot.gd opens the content
## pack, so naming Player or Sim here would load art too early.
##
## Flags (after --): --no-session-log (no file), --session-log=<path> (write this file instead).
## Code that does something slow on purpose can say what with SessionLog.doing("building the market"), and ""
## after, so a hitch while it runs is named.

const DIR := "user://session"
const KEEP_FILES := 12
const MAX_BYTES := 8 * 1024 * 1024
const HITCH_MS := 50.0          # a frame this long (on a 90 Hz headset: four or more missed frames) is written
const SAMPLE_S := 30.0
const MAX_HITCH_LINES := 10     # per SAMPLE_S; the rest are counted in the next [fps] line
const KEEP := ["[build]", "[session]", "[scene]", "[fps]", "[hitch]", "[main]", "[boot]", "[net]", "[align]",
	"[room]", "[core quality]", "[core]", "[analytics]", "[report]", "[warmup]", "[perf]", "[quality]", "[voice]",
	"[music]", "[game]"]
const DROP := ["[core perf raw]"]

var path := ""
var scene := ""                 # the scene this machine is in ("" while loading)
var place := ""                 # where this student is, when a game lets each walk on alone ("" = the class's scene)
var hitches := 0                # this session
var forced_scene := ""          # tests only: the scene, when there is no Player or Sim to read it from

var _file: FileAccess
var _bytes := 0
var _mutex := Mutex.new()
var _logger: _Tap
var _err_seen := {}
var _last_us := 0
var _skip := 2                  # frames not timed: the first ones, and after a pause
var _off := false
var _doing := ""
var _source: WeakRef            # the Player (a headset) or the Sim (the laptop): whatever has .scene
var _look_t := 0.0
var _sample_t := 0.0
var _flush_t := 0.0
var _win := {}
var _names: PackedStringArray = []   # this headset's own name(s), scrubbed from every line

## Say what is running now (a build, a load), so a hitch while it runs is named. "" clears it.
func doing(what: String) -> void:
	_doing = what

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var off := args.has("--no-session-log")
	for a in OS.get_cmdline_args():
		if a.ends_with("bot.tscn"):   # simulated students: no diary of their own
			off = true
	for a in args:
		if a.begins_with("--session-log="):
			path = a.trim_prefix("--session-log=")
			off = false
	if not off:
		_open()
	_logger = _Tap.new(self)
	OS.add_logger(_logger)
	_win = _new_window()

func _open() -> void:
	if path == "":
		DirAccess.make_dir_recursive_absolute(DIR)
		var old: Array = []
		for f in DirAccess.get_files_at(DIR):
			if f.begins_with("session_") and f.ends_with(".log"):
				old.append(f)
		old.sort()
		while old.size() >= KEEP_FILES:
			DirAccess.remove_absolute(DIR + "/" + str(old.pop_front()))
		var t := Time.get_datetime_string_from_system(true).replace(":", "-").replace("T", "_")
		path = "%s/session_%s.log" % [DIR, t]
	else:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return
	var b := BuildInfo.info()
	_write("[build] %s %s (%s), Godot %s, %s %s, %s" % [_title(), BuildInfo.text(),
		("built " + str(b.built)) if str(b.built) != "" else "from " + str(b.from), Engine.get_version_info().string,
		OS.get_name(), OS.get_model_name(), Time.get_datetime_string_from_system(true, true) + " UTC"])
	_write("[session] args %s" % " ".join(OS.get_cmdline_user_args()))

static func _title() -> String:
	var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json")) if FileAccess.file_exists("res://game.json") else null
	return str(g.get("title", "Game")) if g is Dictionary else str(ProjectSettings.get_setting("application/config/name", "Game"))

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000   # first in every frame: the gap since its last call is the whole frame
	print("[build] %s" % BuildInfo.text() + ("" if _file == null else ", headset log " + ProjectSettings.globalize_path(path)))

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if not _off:
				_off = true
				print("[session] headset off (or the app sent to the back)")
			_skip = 2   # the next gap is not a hitch
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			if _off:
				_off = false
				print("[session] headset on")
			_skip = 2
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_PREDELETE:
			_close()

func _exit_tree() -> void:
	_close()

func _close() -> void:
	_mutex.lock()
	if _file != null:
		_file.store_line("%s [session] closed, %d hitches" % [Time.get_time_string_from_system(true), hitches])
		_file.flush()
		_file = null
	_mutex.unlock()
	if _logger != null:
		OS.remove_logger(_logger)
		_logger = null

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0 if _last_us > 0 else 0.0
	_last_us = now
	_look_t -= ms / 1000.0
	if _look_t <= 0.0:
		_look_t = 1.0
		_find_source()
		_find_names()
	var sc := _current_scene()
	if sc != scene:
		scene = sc
		if sc != "":
			print("[scene] " + sc)
	if _skip > 0:
		_skip -= 1
		return
	_win.frames += 1
	_win.ms += ms
	_win.worst = maxf(_win.worst, ms)
	if ms > HITCH_MS and not _fading():
		hitches += 1
		_win.hitches += 1
		if _win.hitches <= MAX_HITCH_LINES:
			print("[hitch] %d ms %s%s" % [roundi(ms), _scene_name(), (", doing " + _doing) if _doing != "" else ""])
	_sample_t += ms / 1000.0
	if _sample_t >= SAMPLE_S:
		_sample_t = 0.0
		_sample()
	_flush_t += ms / 1000.0
	if _flush_t >= 1.0:
		_flush_t = 0.0
		_mutex.lock()
		if _file != null:
			_file.flush()
		_mutex.unlock()

func _scene_name() -> String:
	return scene if scene != "" else "loading"

func _sample() -> void:
	if _win.frames == 0:
		return
	var avg: float = _win.ms / _win.frames
	var line := "[fps] %s: %.0f fps, longest frame %d ms" % [_scene_name(), 1000.0 / maxf(avg, 0.001), roundi(_win.worst)]
	if _win.hitches > 0:
		line += ", %d hitches" % _win.hitches + (" (%d not listed)" % (_win.hitches - MAX_HITCH_LINES) if _win.hitches > MAX_HITCH_LINES else "")
	print(line)
	_win = _new_window()

func _new_window() -> Dictionary:
	return {"frames": 0, "ms": 0.0, "worst": 0.0, "hitches": 0}

## The scene comes from the Player on a headset, else the Sim on the laptop. Found by name, not class (see top).
func _find_source() -> void:
	if _source != null and _source.get_ref() != null:
		return
	var main := get_tree().root.get_node_or_null("Main")
	if main == null:
		return
	for n in ["Player", "Sim"]:
		var node := main.get_node_or_null(n)
		if node != null and node.get("scene") != null:
			_source = weakref(node)
			return

func _current_scene() -> String:
	if forced_scene != "":
		return forced_scene
	if place != "":
		return place
	if _source != null:
		var n: Object = _source.get_ref()
		if n != null:
			return str(n.get("scene"))
	return ""

## The view is covered or fading (a scene change): a long frame there is hidden, and where loads belong.
func _fading() -> bool:
	if _source == null:
		return false
	var p: Object = _source.get_ref()
	if p == null:
		return false
	var rig: Variant = p.get("rig")
	if not (rig is Object):
		return false
	var fm: Variant = (rig as Object).get("_fade_mesh")
	return fm is Node3D and (fm as Node3D).visible

## This headset's own first name, as Core Launcher or the laptop gave it, to keep out of the file.
func _find_names() -> void:
	var found: PackedStringArray = []
	for pair in [["Core", "first_name"], ["Net", "my_name"]]:
		var n := get_tree().root.get_node_or_null(str(pair[0]))
		if n != null:
			var v: Variant = n.get(str(pair[1]))
			if v is String and (v as String).strip_edges().length() >= 2:
				found.append((v as String).strip_edges())
	_mutex.lock()
	_names = found
	_mutex.unlock()

## From the logger, on any thread.
func _tap(line: String, error: bool) -> void:
	if _file == null:
		return
	var keep := error
	if not keep:
		for k in KEEP:
			if line.begins_with(k):
				keep = true
				break
		for k in DROP:
			if line.begins_with(k):
				keep = false
	if keep:
		_write(line)

func _tap_error(kind: String, where: String, what: String) -> void:
	if _file == null:
		return
	var key := where + what
	_mutex.lock()
	var n: int = int(_err_seen.get(key, 0)) + 1
	_err_seen[key] = n
	_mutex.unlock()
	if n <= 5 or n % 100 == 0:
		_write("[%s] %s (%s)%s" % [kind, what, where, "" if n <= 5 else " x%d so far" % n])
		_mutex.lock()
		if _file != null:
			_file.flush()   # an error may be the last thing before a crash
		_mutex.unlock()

func _write(line: String) -> void:
	_mutex.lock()
	for nm in _names:
		line = line.replace(nm, "<name>")
	if _file != null and _bytes < MAX_BYTES:
		var s := "%s %s" % [Time.get_time_string_from_system(true), line]
		_file.store_line(s)
		_bytes += s.length() + 1
		if _bytes >= MAX_BYTES:
			_file.store_line("[session] log full at %d MB: nothing more is written" % (MAX_BYTES / 1048576))
	_mutex.unlock()

## Everything printed and every error, handed to the session log. Called from any thread.
class _Tap extends Logger:
	var sink: Object

	func _init(owner: Object) -> void:
		sink = owner

	func _log_message(message: String, error: bool) -> void:
		var m := message.strip_edges(false, true)
		if m != "":
			sink._tap(m, error)

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var kind := "warning" if error_type == Logger.ERROR_TYPE_WARNING else ("shader error" if error_type == Logger.ERROR_TYPE_SHADER else ("script error" if error_type == Logger.ERROR_TYPE_SCRIPT else "error"))
		sink._tap_error(kind, "%s:%d %s" % [file, line, function], rationale if rationale != "" else code)
