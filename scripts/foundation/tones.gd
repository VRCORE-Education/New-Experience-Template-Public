class_name Tones
extends RefCounted
## The few sounds the foundation itself needs (a chime for "lined up", a soft knock for a classmate too close,
## a bell for the teacher's Buzz), made in code so the repo needs no audio files and no
## licences. A game with real sound replaces these by putting files at res://assets/sfx/<name>.ogg: one there wins.
##
## Each sound is built once and kept. play() is flat (a UI sound); play_at() is placed in the world.

const NAMES := ["chime", "knock", "bell"]
const RATE := 22050
static var _cache := {}
## Games can route these cues to their effects mixer without changing their loudness.
static var bus: StringName = &"Master"

static func stream(sound: String) -> AudioStream:
	if _cache.has(sound):
		return _cache[sound]
	var path := "res://assets/sfx/%s.ogg" % sound
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else _make(sound)
	_cache[sound] = s
	return s

## A flat sound (not placed), for the student's own UI. Frees itself when done.
static func play(parent: Node, sound: String, db := -10.0) -> void:
	if parent == null or not parent.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.stream = stream(sound)
	p.volume_db = db
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

## A sound at a place in the world, heard as far as its reach (SoundReach; the proximity knock is PERSONAL).
static func play_at(parent: Node, sound: String, at: Vector3, db := -8.0, reach: int = SoundReach.NEARBY) -> void:
	SoundReach.play(parent, stream(sound), at, reach, db, bus, 2.0)

# Partials (frequency, level, decay per second) for each sound.
static func _make(sound: String) -> AudioStreamWAV:
	var parts: Array = []
	var length := 0.6
	match sound:
		"chime": parts = [[880.0, 0.5, 5.0], [1320.0, 0.3, 6.0], [1760.0, 0.15, 8.0]]; length = 0.9
		"knock": parts = [[180.0, 0.7, 28.0], [360.0, 0.25, 40.0]]; length = 0.18
		"bell": parts = [[660.0, 0.5, 2.5], [1650.0, 0.25, 3.5], [2490.0, 0.1, 5.0]]; length = 1.6
		_: parts = [[440.0, 0.4, 6.0]]
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for p in parts:
			v += float(p[1]) * exp(-float(p[2]) * t) * sin(TAU * float(p[0]) * t)
		v *= minf(1.0, t * 400.0)   # a 2.5 ms attack, so it doesn't click
		data.encode_s16(i * 2, clampi(roundi(v * 26000.0), -32767, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
