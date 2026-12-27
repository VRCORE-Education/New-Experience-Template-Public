class_name SpectatorReelMaker
extends Node
## Films the session's highlights reel on the spectator screen (docs/spectator.md, "The highlights reel"): after the
## class (M on the spectator's keyboard; under Core Launcher, the end of the session), it plays the session back from
## SpectatorView's record through the same views, films only the moments SpectatorReel picked from the best cameras,
## with an opening and a closing card, and makes an MP4 of it with the free ffmpeg tool, the game's music under it
## (SpectatorView.music, if it has one).
##
## It is not a screen recording: whatever was on the TV at the time doesn't matter. Each picture is taken at exactly
## FPS a second of the session's time, however fast this machine draws. First names appear in the picture only; the
## file is named by date and time, never by a name. The pictures are deleted once the MP4 is made.
##
## Where it goes: user://reels/ (on Windows %APPDATA%\Godot\app_userdata\<game title>\reels). ffmpeg is looked for as
## --ffmpeg=PATH, then C:\GameDev\tools\ffmpeg\bin\ffmpeg.exe, then on the PATH; with none, the pictures are kept and
## the screen says so.

signal finished(path: String)

const FPS := 30.0
const SIZE := Vector2i(1280, 720)
const OPEN_S := 3.0
const CLOSE_S := 4.0
const WARM_S := 0.8            # seconds played before a clip, not filmed, so the cameras have settled
const DISSOLVE := 0.4

var view: SpectatorView
var busy := false

var _items: Array = []         # what to film: {"kind": "card"|"clip", ...}
var _item := -1
var _rt := 0.0                 # the record's time being played
var _end := 0.0
var _filming_from := 0.0
var _si := 0                   # the next snapshot and state to play
var _sti := 0
var _dir := ""
var _frame := 0
var _stamp := ""
var _was_auto := true
var _events_live: SpectatorEvents

var _thread: Thread
var _dissolve_at_start := false

## Starts making the reel of the session so far. Does nothing while one is being made, or with nothing to show.
func make() -> void:
	if busy or view == null:
		return
	var rec := view.record
	var clips := SpectatorReel.plan(rec.events)
	if clips.is_empty() or rec.snaps.is_empty():
		view.hud.note("No highlights yet: let the class play for a while first")
		return
	busy = true
	_stamp = Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	_dir = OS.get_user_data_dir().path_join("reels").path_join("frames_" + _stamp)
	DirAccess.make_dir_recursive_absolute(_dir)
	_items = [{"kind": "card", "s": OPEN_S, "title": _game_title(),
		"sub": "A VR experience  ·  %s" % Time.get_date_string_from_system(), "at": float(clips[0].from)}]
	for c in clips:
		_items.append({"kind": "clip", "clip": c})
	var last: Dictionary = clips[clips.size() - 1]
	_items.append({"kind": "card", "s": CLOSE_S, "title": "Great work, everyone!", "sub": _final_words(), "at": float(last.to)})
	print("[reel] filming %d moments, %.0f s" % [clips.size(), SpectatorReel.length(clips, OPEN_S + CLOSE_S)])
	# take over the screen: the live class's feed held, the director paused, the clock the record's
	Net.hold_feed = true
	view.replay = true
	_was_auto = view.auto
	view.auto = false
	_events_live = view.events
	view.events = SpectatorEvents.new()
	view.hud.reel_mode = true
	Engine.max_fps = int(FPS)
	_frame = 0
	_item = -1
	_next_item()

func _final_words() -> String:
	var rec := view.record
	if rec.states.is_empty():
		return ""
	var st := rec.state_at(rec.states.size() - 1)
	if SpectatorView.summary_for.is_valid():
		return str(SpectatorView.summary_for.call(st))
	if SpectatorView.status_for.is_valid():
		return str(SpectatorView.status_for.call(st))
	return ""

static func _game_title() -> String:
	var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
	return str(g.get("title", "")) if g is Dictionary else ""

static func _game_id() -> String:
	var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
	return Analytics.code(str(g.get("id", "game"))) if g is Dictionary else "game"

func _next_item() -> void:
	_item += 1
	view.hud.show_card("")
	if _item >= _items.size():
		_encode()
		return
	var it: Dictionary = _items[_item]
	if str(it.kind) == "card":
		_seek(float(it.at) - WARM_S)
		view.cut_to(SpectatorView.Shot.SWEEP)
		view.hud.show_card(str(it.title), str(it.sub))
		_filming_from = _rt
		_end = _rt + float(it.s)
	else:
		var c: Dictionary = it.clip
		_seek(float(c.from) - WARM_S)
		view.cut_to(int(c.shot) as SpectatorView.Shot, int(c.seat))
		_filming_from = float(c.from)
		_end = float(c.to)
	if _frame > 0:
		_dissolve_at_start = true

## Plays the record from time t: the state as it stood then, and the snapshots from just before.
func _seek(t: float) -> void:
	var rec := view.record
	_rt = t
	view.track.clear()
	var i := SpectatorRecord.index_at(rec.states, t)
	if i >= 0:
		Net.state_received.emit(rec.state_at(i))
	_sti = i + 1
	# everyone's last half second before t, so the clip's student is there when its camera cuts to them
	_si = maxi(0, SpectatorRecord.index_at(rec.snaps, t - 0.5))
	while _si < rec.snaps.size() and float(rec.snaps[_si][0]) <= t:
		view.set_clock(float(rec.snaps[_si][0]))
		Net.snapshot_received.emit(SpectatorRecord.unpack(rec.snaps[_si][1]))
		_si += 1
	view.set_clock(_rt)

func _process(_delta: float) -> void:
	if not busy or _item < 0 or _item >= _items.size():
		return
	var rec := view.record
	_rt += 1.0 / FPS
	view.set_clock(_rt)
	while _sti < rec.states.size() and float(rec.states[_sti][0]) <= _rt:
		Net.state_received.emit(rec.state_at(_sti))
		_sti += 1
	while _si < rec.snaps.size() and float(rec.snaps[_si][0]) <= _rt:
		Net.snapshot_received.emit(SpectatorRecord.unpack(rec.snaps[_si][1]))
		_si += 1
	if _rt < _filming_from:
		return
	if _dissolve_at_start:
		_dissolve_at_start = false
		view.hud.dissolve(DISSOLVE)
	# the picture drawn last frame: the one this time of the session looks like
	var img := get_viewport().get_texture().get_image()
	if img and not img.is_empty():
		if img.get_size() != SIZE:
			img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
		img.save_jpg(_dir.path_join("%05d.jpg" % _frame), 0.9)
		_frame += 1
		if _frame % 300 == 0:
			print("[reel] %d s filmed" % int(_frame / FPS))
	if _rt >= _end:
		_next_item()

## Puts the pictures and the music together as an MP4 (on a thread, so the screen keeps going), then hands the screen
## back to the live class.
func _encode() -> void:
	_give_back()
	var ff := ffmpeg_path()
	var out := OS.get_user_data_dir().path_join("reels").path_join("%s_reel_%s.mp4" % [_game_id(), _stamp])
	if ff == "":
		view.hud.note("Reel filmed: %d pictures in %s (ffmpeg is needed to make the MP4)" % [_frame, _dir], 15.0)
		busy = false
		finished.emit("")
		return
	var music := _dir.path_join("music.mp3")
	var stream: AudioStreamMP3 = load(SpectatorView.music) as AudioStreamMP3 if SpectatorView.music != "" and ResourceLoader.exists(SpectatorView.music) else null
	if stream:
		var f := FileAccess.open(music, FileAccess.WRITE)
		f.store_buffer(stream.data)
		f.close()
	var secs := _frame / FPS
	var args := ["-y", "-loglevel", "error", "-framerate", str(FPS), "-i", _dir.path_join("%05d.jpg")]
	if stream:
		args.append_array(["-i", music, "-map", "0:v", "-map", "1:a", "-c:a", "aac", "-b:a", "128k",
			"-af", "afade=t=in:d=1,afade=t=out:st=%.2f:d=2.5" % maxf(0.0, secs - 2.5), "-shortest"])
	args.append_array(["-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "22", "-preset", "veryfast", "-movflags", "+faststart", out])
	view.hud.note("Making the highlights reel…", 120.0)
	_thread = Thread.new()
	_thread.start(func():
		var said := []
		var code := OS.execute(ff, PackedStringArray(args), said, true)
		_done.call_deferred(code, out, said))

func _done(code: int, out: String, said: Array) -> void:
	_thread.wait_to_finish()
	_thread = null
	if code == 0 and FileAccess.file_exists(out):
		_clear_frames()
		print("[reel] saved ", out)
		view.hud.note("Highlights reel saved: " + out, 15.0)
		finished.emit(out)
	else:
		print("[reel] ffmpeg failed (%d): %s" % [code, "\n".join(said)])
		view.hud.note("The reel's pictures are in %s (ffmpeg couldn't make the MP4)" % _dir, 15.0)
		finished.emit("")
	busy = false

func _give_back() -> void:
	view.hud.show_card("")
	view.hud.reel_mode = false
	view.events = _events_live
	view.replay = false
	view.auto = _was_auto
	view.set_clock(_wall_t())
	Engine.max_fps = 0
	Net.hold_feed = false
	view.track.clear()
	view.cut_to(SpectatorView.Shot.OVERHEAD)

## The live clock to go back to: the record's last time plus how long the filming took is close enough, because
## the live feed sets everything again within a second.
func _wall_t() -> float:
	var rec := view.record
	return float(rec.snaps[rec.snaps.size() - 1][0]) + 1.0 if not rec.snaps.is_empty() else 0.0

func _clear_frames() -> void:
	var d := DirAccess.open(_dir)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(_dir)

## Where ffmpeg is on this machine, or "".
static func ffmpeg_path() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ffmpeg="):
			return arg.trim_prefix("--ffmpeg=")
	var win := "C:/GameDev/tools/ffmpeg/bin/ffmpeg.exe"
	if FileAccess.file_exists(win):
		return win
	var out := []
	var probe := "where" if OS.get_name() == "Windows" else "which"
	if OS.execute(probe, PackedStringArray(["ffmpeg"]), out) == 0 and not out.is_empty():
		var first := str(out[0]).strip_edges().split("\n")[0].strip_edges()
		if first != "":
			return first
	return ""
