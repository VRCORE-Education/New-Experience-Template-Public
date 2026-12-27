class_name CoreMic
extends Node
## How loudly the player is talking into the headset's microphone, 0..1, for moving their avatar's
## mouth on the other headsets (Core sends it with presence as "t"). Nothing is recorded, kept or
## sent but this one number: the sound goes into a muted bus, is measured and thrown away.
##
## In a gym full of students every microphone also hears the room, so the level is measured against
## a noise floor that follows the room (it drops quickly when the room goes quiet and creeps up when
## it stays loud), and only sound well above it counts. A headset's microphone sits a few centimetres
## from its wearer's mouth, so their own voice clears the floor by far more than a classmate's does.
##
## The game must have Project Settings > Audio > Driver > Enable Input on, and on Android the
## RECORD_AUDIO permission in its export preset; CoreMic asks for it at runtime. Without either, level
## stays 0. Core starts one by itself on a headset (Core.mic_enabled, Core.talk).

const BUS := "CoreMic"
## dB above the room's noise floor where talking starts to count, and the range above that to full.
const OVER_FLOOR_DB := 9.0
const RANGE_DB := 22.0
## Quieter than this (dBFS) is never talking, however quiet the room is.
const MIN_DB := -48.0

var level := 0.0           # smoothed 0..1
var enabled := true
var _floor_db := -60.0
var _capture: AudioEffectCapture
var _player: AudioStreamPlayer
var _asked := false

func _ready() -> void:
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		push_warning("CoreMic: audio/driver/enable_input is off, so mouths won't follow voices")
		enabled = false
		return
	if OS.get_name() == "Android" and not "android.permission.RECORD_AUDIO" in OS.get_granted_permissions():
		_asked = OS.request_permission("android.permission.RECORD_AUDIO")
	var idx := AudioServer.get_bus_index(BUS)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS)
		AudioServer.add_bus_effect(idx, AudioEffectCapture.new())
	AudioServer.set_bus_mute(idx, true)
	_capture = AudioServer.get_bus_effect(idx, 0) as AudioEffectCapture
	_player = AudioStreamPlayer.new()
	_player.stream = AudioStreamMicrophone.new()
	_player.bus = BUS
	add_child(_player)
	_player.play()

func _process(delta: float) -> void:
	if not enabled or _capture == null:
		level = 0.0
		return
	if not _player.playing:
		_player.play()   # restarts after the permission arrives or the headset wakes
	var n := _capture.get_frames_available()
	if n <= 0:
		level = move_toward(level, 0.0, delta * 6.0)
		return
	var buf := _capture.get_buffer(n)
	var sum := 0.0
	for f in buf:
		var v := maxf(absf(f.x), absf(f.y))
		sum += v * v
	var db := linear_to_db(sqrt(sum / buf.size()) + 1e-6)
	level = move_toward(level, measure(db, delta), delta * (12.0 if measure(db, 0.0) > level else 5.0))

## One loudness reading (dBFS) -> 0..1, updating the room's noise floor by delta seconds.
func measure(db: float, delta: float) -> float:
	if db < _floor_db:
		_floor_db = lerpf(_floor_db, db, minf(1.0, delta * 4.0))
	else:
		_floor_db += minf(db - _floor_db, delta * 1.5)
	if db < MIN_DB:
		return 0.0
	return clampf((db - _floor_db - OVER_FLOOR_DB) / RANGE_DB, 0.0, 1.0)
