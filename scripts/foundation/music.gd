class_name Music
extends Node
## The music player: one cue at a time on the Music bus, crossfading into the next.
##
##   Music.play("lobby")                 res://assets/music/lobby.ogg, looping, faded in over FADE seconds
##   Music.play("finale", 2.0, "outro")  a 2 s crossfade, and "outro" follows when it ends (no loop)
##   Music.stop()                        fade out
##
## The Music bus ducks under the Voice bus by itself (default_bus_layout.tres), so a guide's line is always heard
## over the score, and the Play tab's "game volume" reaches it (GameAudio). Local presentation only: drive it from
## the class's state (the scene, paused) so every headset plays the same cue, but nothing here goes into the rules.
## A cue with no file is skipped quietly (a game can name its cues before the music is made).

const DIR := "res://assets/music/"
const BUS := &"Music"
const FADE := 1.5
const QUIET_DB := -60.0

static var inst: Music

var volume_db := -4.0
var current := ""               # the cue playing now ("" none)
var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _then := ""
var _fade := 0.0                # seconds left of the crossfade
var _fade_len := FADE
var _paused := false

func _ready() -> void:
	GameAudio.ensure_buses()
	_a = AudioStreamPlayer.new()
	_a.bus = BUS
	_a.volume_db = QUIET_DB
	add_child(_a)
	_b = AudioStreamPlayer.new()
	_b.bus = BUS
	_b.volume_db = QUIET_DB
	add_child(_b)
	_a.finished.connect(_on_finished.bind(_a))
	_b.finished.connect(_on_finished.bind(_b))

## Plays a cue (crossfading over `fade` seconds); with `then`, that cue follows when this one ends instead of a loop.
static func play(cue: String, fade := FADE, then := "") -> void:
	if inst:
		inst.cue(cue, fade, then)

static func stop(fade := FADE) -> void:
	if inst:
		inst.cue("", fade)

static func path_of(cue: String) -> String:
	return DIR + cue + ".ogg"

func cue(name: String, fade := FADE, then := "") -> void:
	_then = then
	if name == current:
		return
	var stream: AudioStream = null
	if name != "" and ResourceLoader.exists(path_of(name)):
		stream = load(path_of(name)) as AudioStream
	current = name if stream else ""
	# the old cue fades out on _a; the new one comes in on _b, then they swap names
	var t := _a
	_a = _b
	_b = t
	_b.stream = stream
	if stream:
		_set_loop(stream, then == "")
		_b.volume_db = QUIET_DB
		if DisplayServer.get_name() != "headless":
			_b.play()
	_fade_len = maxf(fade, 0.35)
	_fade = _fade_len

## Pauses and carries on (the class is paused).
func hold(on: bool) -> void:
	_paused = on
	_a.stream_paused = on
	_b.stream_paused = on

static func _set_loop(s: AudioStream, on: bool) -> void:
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = on
	elif s is AudioStreamWAV:
		(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD if on else AudioStreamWAV.LOOP_DISABLED
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = on

func _on_finished(p: AudioStreamPlayer) -> void:
	if p == _b and _then != "":
		var next := _then
		_then = ""
		cue(next, 0.35)

func _process(delta: float) -> void:
	if _paused or _fade <= 0.0:
		return
	_fade = maxf(_fade - delta, 0.0)
	var k := 1.0 - _fade / _fade_len
	_b.volume_db = linear_to_db(maxf(k, 0.001)) + volume_db if _b.stream else QUIET_DB
	_a.volume_db = linear_to_db(maxf(1.0 - k, 0.001)) + volume_db
	if _fade <= 0.0:
		_a.stop()
		_a.volume_db = QUIET_DB

func _exit_tree() -> void:
	if inst == self:
		inst = null
