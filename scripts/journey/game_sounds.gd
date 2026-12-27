class_name GameSounds
extends RefCounted
## Plays a game's own sound files (assets/sfx/<name>.ogg) by name, on the bus and with the reach assets/sfx/sounds.json
## gives them: {"sounds": {"catch": {"bus": "Sfx", "reach": "NEARBY"}}}. A sound with no entry plays on Sfx to NEARBY;
## one with no file is silent, so a game can name its sounds before they are made. Each headset's own: never part of
## the shared rules.
##
##   GameSounds.play(self, "catch", hand_pos)     a one-off where it happens
##   GameSounds.loop(self, "amb_pond")            a place's steady sound, kept playing (returns the player)
##
## The Journey kit plays these when their files exist: catch, pull_apart, float_home, click_in, not_quite, bounce,
## door_open, achievement.

const LIST := "res://assets/sfx/sounds.json"
const REACHES := {"PERSONAL": SoundReach.PERSONAL, "NEARBY": SoundReach.NEARBY, "AREA": SoundReach.AREA, "CLASS": SoundReach.CLASS}

static var _list := {}
static var _read := false

static func info(sound: String) -> Dictionary:
	if not _read:
		_read = true
		if FileAccess.file_exists(LIST):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST))
			if parsed is Dictionary:
				_list = (parsed as Dictionary).get("sounds", {})
	return _list.get(sound, {})

static func exists(sound: String) -> bool:
	return ResourceLoader.exists("res://assets/sfx/%s.ogg" % sound)

static func reach_of(sound: String, otherwise := "NEARBY") -> int:
	return int(REACHES.get(str(info(sound).get("reach", otherwise)), SoundReach.NEARBY))

static func bus_of(sound: String, otherwise := "Sfx") -> StringName:
	return StringName(str(info(sound).get("bus", otherwise)))

static func play(parent: Node, sound: String, at: Vector3, db := -6.0) -> void:
	if exists(sound):
		SoundReach.play(parent, Tones.stream(sound), at, reach_of(sound), db, bus_of(sound))

## A steady sound that keeps playing: flat for a CLASS reach (a place's sound everywhere in it, the default), placed
## otherwise.
static func loop(parent: Node, sound: String, at := Vector3.ZERO, db := -10.0) -> Node:
	if not exists(sound) or parent == null or DisplayServer.get_name() == "headless":
		return null
	var s := Tones.stream(sound)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	if reach_of(sound, "CLASS") == SoundReach.CLASS:
		var p := AudioStreamPlayer.new()
		p.name = "Loop_" + sound
		p.stream = s
		p.bus = bus_of(sound, "Ambience")
		p.volume_db = db
		parent.add_child(p)
		p.play()
		return p
	var p3 := AudioStreamPlayer3D.new()
	p3.name = "Loop_" + sound
	p3.stream = s
	p3.bus = bus_of(sound, "Ambience")
	p3.volume_db = db
	p3.unit_size = 1.5
	parent.add_child(p3)
	p3.global_position = at
	SoundReach.hold(p3, reach_of(sound))   # fades with the student's distance, paused out of reach
	p3.play()
	return p3
