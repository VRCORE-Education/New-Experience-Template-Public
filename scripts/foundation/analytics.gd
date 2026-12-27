extends Node
## Event log for VRCORE analytics (autoload "Analytics").
##
## Under Core Launcher each student's headset writes its own vrcore.headset/1 file through the Core SDK.
## The SDK's own calls (Core.activity_join, Core.answer, Core.grab...) are what Core Portal's analyzer
## reads; call those from gameplay where they fit. Anything logged here goes in as a custom event, which
## the analyzer skips but a session file keeps.
##
## On the laptop's own server (desktop tests, Quest 2), only the server writes: one JSON object per line
## in user://logs/session_<date>_<time>.jsonl, with students identified only by seat number.
##
## A name never goes in an event: a session file's header is the only place one lives.

const GAME_ID := "new_experience"

var _file: FileAccess
var path := ""
var session_id := ""
var sim_time := 0.0   # kept up to date by the Sim

func start_session() -> void:
	if _file or Net.core:
		return
	DirAccess.make_dir_recursive_absolute("user://logs")
	var d := Time.get_datetime_dict_from_system()
	session_id = "%04d%02d%02d_%02d%02d%02d" % [d.year, d.month, d.day, d.hour, d.minute, d.second]
	path = "user://logs/session_%s.jsonl" % session_id
	_file = FileAccess.open(path, FileAccess.WRITE)
	log_event("session_start", {"game": GAME_ID, "version": ProjectSettings.get_setting("application/config/version", "0.1.0")})
	print("[analytics] logging to ", ProjectSettings.globalize_path(path))

func log_event(kind: String, data := {}) -> void:
	if Net.core:
		_core_line(kind, data)
		return
	if _file == null:
		return
	var e := {"t": snappedf(Time.get_unix_time_from_system(), 0.01), "sim_t": snappedf(sim_time, 0.01), "kind": kind}
	e.merge(data)
	_file.store_line(JSON.stringify(e))
	if kind != "pose":
		_file.flush()

## A short lowercase code for Core Portal: [a-z0-9_], 60 characters at most.
static func code(s: String) -> String:
	var out := ""
	for c in s.to_lower():
		out += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" else "_"
	return out.substr(0, 60)

## Line types Core Portal's analyzer reads. Each has fields it must have, and one line without them makes it refuse the
## student's WHOLE file. They are written by the SDK's own calls (StudentAnalytics) and never from here: what a headset
## sent to the class ("grab" {id, hand}) is kept as "sent_grab" (until 23 Dec 2026 it was "grab", so every student who
## picked something up had their file refused).
const PORTAL_TYPES := ["activity_join", "activity_leave", "item_shown", "answer_change", "answer_submit", "hint", "grab",
	"place", "content_dwell", "hmd_off", "hmd_on", "teacher_action", "quality"]
static func line_type(kind: String) -> String:
	return "sent_" + code(kind) if code(kind) in PORTAL_TYPES else code(kind)

# Every headset runs every rule, so each one only writes its own student's lines and the class's results
# (no seat). A log read back after a crash has nothing new in it. The SDK samples poses itself.
func _core_line(kind: String, data: Dictionary) -> void:
	if Net.replaying or kind == "pose":
		return
	var seat := int(data.get("seat", 0))
	if seat != 0 and seat != Net.my_seat:
		return
	var d := data.duplicate()
	d.erase("seat")
	# The SDK keeps these field names for itself.
	for reserved in [["kind", "what"], ["type", "of"], ["t", "at"], ["seq", "n"]]:
		if d.has(reserved[0]):
			d[reserved[1]] = d[reserved[0]]
			d.erase(reserved[0])
	Core.event(line_type(kind), d)

func _exit_tree() -> void:
	if _file:
		log_event("session_end")
		_file.close()
