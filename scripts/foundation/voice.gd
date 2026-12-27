class_name Voice
extends Node
## Spoken lines, with their subtitles: one voice at a time, on the Voice bus (so the Play tab's voice volume
## reaches it and the music ducks under it, default_bus_layout.tres).
##
##   Voice.say({"id": "welcome", "who": "leader", "text": "Welcome, explorers."}, guide_pos)
##   Voice.say_once(line)        once per student (a teaching line)
##   Voice.stop()                cut whatever is playing or waiting (a new scene)
##
## A line is its recording, res://assets/voice/<id>.ogg, played in 3D from where the speaker stands (or in the ear
## when there is no place). With no recording yet, the subtitle alone shows for as long as the words take to say,
## so a game can be written and played before any line is recorded. Subtitles always show (Subtitles listens to
## `subtitle`). A recording made with other words than the line's now (assets/voice/manifest.json) isn't played
## either, so nobody hears old words under a new subtitle. Recordings are made by tools/make_voices.py, only for lines
## the game's owner approved (tools/voice_lines.py, docs/voice-approval.md), and only with their OK (it is paid).
##
## Lines queue and never cut each other off: a "first" line goes ahead of the waiting ones, and a "drop_after" line
## is let go if it hasn't started that many seconds after it was asked for. Local presentation only: nothing here
## goes into the shared rules, and while a restarted headset reads the log back (Net.replaying) nothing is said.

## The subtitle for a line: who says it (their shown name), the words, and how long it lasts (seconds).
signal subtitle(who: String, text: String, seconds: float)
## A line started: its id, the speaker's key ("leader", or "" for none) and where they stand (null in the ear).
signal line_started(id: String, who: String, pos: Variant)
signal line_finished(id: String)

const DIR := "res://assets/voice/"
## What each recording says (tools/make_voices.py). A recording whose words differ from its line's isn't played.
const MANIFEST := "res://assets/voice/manifest.json"
const BUS := &"Voice"
const GAP := 0.35              # seconds between two lines
const TAIL := 0.4              # a recording's line lasts this much longer than the sound, for the subtitle
## A speaker farther than this is heard from that far along the line to them, so a guide across the gym is still a
## clear voice from the right direction instead of a faint one from nowhere.
const HEARD_MAX_M := 5.0
## The shown names of the guide trio (Guides), and any other speaker a game adds.
static var names := {"leader": "The Leader", "scientist": "The Scientist", "builder": "The Builder"}

static var _manifest := {}     # line id -> {"text", ...}, read once
## The Play tab's Narration (Sim.narration): off, lines show their subtitles for as long as the words take to say, and
## nothing is heard. Follows the class's state (main.gd follow_class).
static var narration := true
## The Play tab's Language (Sim.language): "" is the game's own words and recordings. Another language id plays
## res://assets/voice/<language>/<id>.ogg and shows the words in assets/voice/text_<language>.json ({line id: words}),
## each falling back to the game's own when that line has none yet. (docs/voices-music-sound.md, "A second language")
static var language := ""
static var _texts := {}        # language -> {line id: words}, read once each

## The one Voice of this headset (main.gd makes it), for scripts that only need to say something.
static var inst: Voice

var heard := {}                # line id -> true, once started
var said: Array = []           # every line id started, in order (tests and the log)
var _queue: Array = []         # [line, pos, asked at]
var _now := {}                 # the line playing now
var _left := 0.0               # seconds left of it
var _gap := 0.0
var _held := false
var _clock := 0.0
var _player: AudioStreamPlayer3D
var _flat: AudioStreamPlayer
var _streams := {}             # path -> AudioStream, read ahead or played before
var _fetching := {}            # path -> true: asked of ResourceLoader's threads
var _exists := {}              # path -> whether there is a recording (the files don't change while the game runs)

func _ready() -> void:
	GameAudio.ensure_buses()
	_player = AudioStreamPlayer3D.new()
	_player.unit_size = 9.0
	_player.bus = BUS
	SoundReach.hold(_player, SoundReach.CLASS)   # a spoken line reaches the whole class
	add_child(_player)
	_flat = AudioStreamPlayer.new()
	_flat.bus = BUS
	add_child(_flat)

## Says a line: {"id", "who", "text"}, and optionally "first": true (ahead of the waiting lines), "drop_after": s, and
## "caption": false when the game shows the words itself (line_started tells it when, line_secs how long).
## pos: where the speaker stands (a Vector3, or a Node3D followed while it plays), or null for the ear.
static func say(line: Dictionary, pos: Variant = null) -> void:
	if inst:
		inst.queue(line, pos)

## Says a line once per student. Returns whether it was queued.
static func say_once(line: Dictionary, pos: Variant = null) -> bool:
	if inst == null or inst.heard.has(str(line.get("id", ""))) or inst._waiting(str(line.get("id", ""))):
		return false
	inst.queue(line, pos)
	return true

## Cuts off whatever is playing or waiting.
static func stop() -> void:
	if inst:
		inst.clear()

## Whether a line is playing now.
static func busy() -> bool:
	return inst != null and not inst._now.is_empty()

func queue(line: Dictionary, pos: Variant = null) -> void:
	if Net.replaying:
		return
	var item := [line, pos, _clock]
	if bool(line.get("first", false)):
		var i := 0
		while i < _queue.size() and bool((_queue[i][0] as Dictionary).get("first", false)):
			i += 1
		_queue.insert(i, item)
	else:
		_queue.append(item)
	_prefetch(_path(line))

func clear() -> void:
	_queue.clear()
	_flat.stop()
	_player.stop()
	if not _now.is_empty():
		var id := str(_now.get("id", ""))
		_now = {}
		line_finished.emit(id)
	_left = 0.0
	subtitle.emit("", "", 0.0)

## Pauses and carries on (the class is paused), so a line picks up where it stopped.
func hold(on: bool) -> void:
	_held = on
	_flat.stream_paused = on
	_player.stream_paused = on

## How long a line lasts: its recording and a short tail, or the time its words take to say (about 150 a minute).
func line_secs(line: Dictionary) -> float:
	var s := _stream(_path(line))
	if s:
		return s.get_length() + TAIL
	return maxf(2.2, words_of(line).split(" ", false).size() * 0.36 + 0.6)

## A line's words in the class's language (assets/voice/text_<language>.json), or its own when there are none.
static func words_of(line: Dictionary) -> String:
	var own := str(line.get("text", ""))
	if language == "":
		return own
	if not _texts.has(language):
		var path := DIR + "text_" + language + ".json"
		var t: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_texts[language] = t if t is Dictionary else {}
	return str((_texts[language] as Dictionary).get(str(line.get("id", "")), own))

func _waiting(id: String) -> bool:
	for item in _queue:
		if str((item[0] as Dictionary).get("id", "")) == id:
			return true
	return false

func _process(delta: float) -> void:
	if _held:
		return
	_clock += delta
	_collect()
	if not _now.is_empty():
		_left -= delta
		var pos: Variant = _now.get("_pos")
		if pos is Node3D and is_instance_valid(pos) and _player.playing:
			_player.global_position = _heard_at((pos as Node3D).global_position + Vector3(0, 1.6, 0))
		if _left > 0.0:
			return
		var id := str(_now.get("id", ""))
		_now = {}
		_gap = GAP
		line_finished.emit(id)
	if _gap > 0.0:
		_gap -= delta
		return
	while not _queue.is_empty():
		var item: Array = _queue.pop_front()
		var line: Dictionary = item[0]
		if line.has("drop_after") and _clock - float(item[2]) > float(line.drop_after):
			continue
		_start(line, item[1])
		return

func _start(line: Dictionary, pos: Variant) -> void:
	var id := str(line.get("id", ""))
	var who := str(line.get("who", ""))
	var secs := line_secs(line)
	var s := _stream(_path(line))
	var at: Variant = pos
	if pos is Node3D:
		at = (pos as Node3D).global_position + Vector3(0, 1.6, 0) if is_instance_valid(pos) else null
	if s and DisplayServer.get_name() != "headless":
		if at is Vector3:
			_player.stream = s
			_player.global_position = _heard_at(at)
			_player.play()
		else:
			_flat.stream = s
			_flat.play()
	_now = line.duplicate()
	_now["_pos"] = pos
	_left = secs
	heard[id] = true
	said.append(id)
	# "caption": false is a line the game writes out itself, over its speaker (a character whose
	# speech board stands above them: a caption in front of the student would sit inside the character they touch)
	if bool(line.get("caption", true)):
		subtitle.emit(str(names.get(who, who.capitalize())), words_of(line), secs)
	line_started.emit(id, who, at)

func _heard_at(pos: Vector3) -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return pos
	var d := pos - cam.global_position
	return pos if d.length() <= HEARD_MAX_M else cam.global_position + d.normalized() * HEARD_MAX_M

func _path(line: Dictionary) -> String:
	var id := str(line.get("id", ""))
	if not narration:
		return ""            # narration off: subtitles only
	if language != "":
		var own := DIR + language + "/" + id + ".ogg"
		if _has(own):
			return own
	if _recorded_words(id) not in ["", str(line.get("text", "")).strip_edges()]:
		return ""            # recorded with other words: the subtitle alone until it is recorded again
	return DIR + id + ".ogg"

## The words a line was recorded with (tools/make_voices.py writes them in assets/voice/manifest.json), or "" if the
## manifest doesn't list it (a hand-made recording is played as it is).
static func _recorded_words(id: String) -> String:
	if _manifest.is_empty():
		_manifest = {"": {}}
		if FileAccess.file_exists(MANIFEST):
			var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
			if m is Dictionary:
				_manifest.merge(m as Dictionary)
	var e: Variant = _manifest.get(id, {})
	return str((e as Dictionary).get("text", "")) if e is Dictionary else ""

func _has(path: String) -> bool:
	if not _exists.has(path):
		_exists[path] = ResourceLoader.exists(path)
	return _exists[path]

## Reads a recording ahead on ResourceLoader's threads, so starting it is only a look-up (a load from storage in the
## middle of play is a hitch on a headset).
func _prefetch(path: String) -> void:
	if _has(path) and not _streams.has(path) and not _fetching.has(path):
		if ResourceLoader.load_threaded_request(path, "AudioStream") == OK:
			_fetching[path] = true

func _stream(path: String) -> AudioStream:
	if not _has(path):
		return null
	if _streams.has(path):
		return _streams[path]
	if _fetching.has(path):
		_fetching.erase(path)
		var r := ResourceLoader.load_threaded_get(path) as AudioStream
		if r:
			_streams[path] = r
			return r
	var l := load(path) as AudioStream
	if l:
		_streams[path] = l
	return l

## One finished read a frame.
func _collect() -> void:
	for path in _fetching:
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_fetching.erase(path)
			var a := ResourceLoader.load_threaded_get(path) as AudioStream
			if a:
				_streams[path] = a
			return
		if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_fetching.erase(path)
			return

func _exit_tree() -> void:
	if inst == self:
		inst = null
