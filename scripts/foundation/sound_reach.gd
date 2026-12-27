class_name SoundReach
extends Node
## How far each sound carries, so a gym of 40 students doesn't fill up with everyone's noise.
##
## Every headset plays its own sounds. A sound that every headset plays once (the music, the Leader talking to the class)
## is one sound in each student's ears. A sound that happens 40 times across the room (a cup breaking, a coin
## dropping) would be 40 sounds in every student's ears, so those only reach the students standing near them.
## Pick one of four reaches for every sound:
##
##   PERSONAL  only the student doing it: a tock when you pick something up, a chime for your own progress, the
##             rattle of the corn you are shaking. Play it only on that student's headset (from their own hands or
##             their own head, never from the shared rules), and nobody else ever hears it.
##   NEARBY    1.5 m (about 5 feet) from where it happens, then nothing: breaking, splats, coins, plops, a pour.
##             Everyone close by hears it; the rest of the class never does.
##   AREA      4 m, about one station: a machine's hum, an animal's call, a station's own spoken line.
##   CLASS     everyone, wherever they stand: the music, each scene's background, the three guides
##             talking to the class, and the few cues the whole class must hear (a bell, gather time).
##
## NEARBY and AREA sounds are full loudness up to half their reach, fade smoothly to silence at the edge and stop
## there: past the edge a one-shot is never started and a loop is paused, so a sound out of reach costs the headset
## nothing to mix. Reach is measured flat across the floor (a jug breaks at your feet, 1.3 m below your ears, and is
## still "right here"), from this headset's camera.
##
##   SoundReach.play(parent, stream, at, SoundReach.NEARBY, db, bus)   a one-shot; null when it is out of reach
##   SoundReach.hold(player, SoundReach.AREA)                           keep a placed player (a loop) to its reach
##   SoundReach.heard(at, SoundReach.NEARBY)                            whether this student is in reach of `at`
##
## Tones.play_at takes the reach as its last argument, and a game's own sound helper should too. A new sound picks
## a reach; docs/voices-music-sound.md has the list.
##
## Only what this headset hears: nothing here goes near the shared rules.

enum { PERSONAL, NEARBY, AREA, CLASS }
const NAMES := ["personal", "nearby", "area", "class"]
## How far each reach carries, in metres across the floor (0: no limit).
const METRES := [0.0, 1.5, 4.0, 0.0]
## Full loudness out to this share of the reach, then a smooth fade to silence at the edge.
const FULL := 0.5
const SILENT_DB := -60.0

static var inst: SoundReach
## Overrides the camera as where this student's ears are (tests, films). INF: use the camera.
static var ears_at := Vector3.INF

var _held: Array = []   # [player, reach, loudness it was set to, paused for being out of reach]

## Whether reach carries a distance limit at all (NEARBY and AREA do).
static func limited(reach: int) -> bool:
	return metres(reach) > 0.0

static func metres(reach: int) -> float:
	return float(METRES[clampi(reach, 0, METRES.size() - 1)])

## How loud (0 to 1) a sound of this reach is at a flat distance d from where it happens.
static func gain(d: float, reach: int) -> float:
	var r := metres(reach)
	if r <= 0.0:
		return 1.0
	if d >= r:
		return 0.0
	var full := r * FULL
	if d <= full:
		return 1.0
	return 0.5 + 0.5 * cos(PI * (d - full) / (r - full))

## The flat distance across the floor between two points.
static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Where this headset's ears are: its camera. INF when there is none (then every sound is in reach).
static func ears() -> Vector3:
	if ears_at != Vector3.INF:
		return ears_at
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return Vector3.INF
	var cam := tree.root.get_camera_3d()
	return cam.global_position if cam and cam.is_inside_tree() else Vector3.INF

## Whether this student is in reach of a sound at `at`.
static func heard(at: Vector3, reach: int) -> bool:
	if not limited(reach):
		return true
	var e := ears()
	return e == Vector3.INF or flat(e, at) < metres(reach)

## A one-shot at `at` (gym frame) under parent, freed when it ends. Returns null, and makes nothing, when this
## student is out of reach or the machine has no sound.
static func play(parent: Node, s: AudioStream, at: Vector3, reach: int, db := -8.0, bus: StringName = &"Sfx", unit := 1.5) -> AudioStreamPlayer3D:
	if parent == null or s == null or not parent.is_inside_tree() or DisplayServer.get_name() == "headless":
		return null
	if not heard(at, reach):
		return null
	var p := AudioStreamPlayer3D.new()
	p.bus = bus
	p.stream = s
	p.volume_db = db
	p.unit_size = unit
	p.top_level = true
	parent.add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	hold(p, reach)
	p.play()
	return p

## Keeps a placed player to its reach for as long as it lives: NEARBY and AREA ones fade with the student's
## distance and are paused while out of reach (play() and stop() still work as usual). PERSONAL and CLASS ones are
## left as they are. Call it once, after setting the player's volume_db; returns the player.
static func hold(p: AudioStreamPlayer3D, reach: int) -> AudioStreamPlayer3D:
	if p == null:
		return null
	p.set_meta("reach", NAMES[clampi(reach, 0, NAMES.size() - 1)])
	if not limited(reach):
		return p
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED   # SoundReach sets the loudness instead
	p.max_distance = 0.0
	var me := _me()
	if me:
		me._held.append([p, reach, p.volume_db, false])
		me._fit(me._held.size() - 1, ears())
	return p

## Changes a held player's loudness (its volume_db is SoundReach's to set while held).
static func set_db(p: AudioStreamPlayer3D, db: float) -> void:
	var me := _me()
	if me:
		for h in me._held:
			if h[0] == p:
				h[2] = db
				return
	if p:
		p.volume_db = db

## Whether a held player is paused now because this student is out of its reach.
static func out_of_reach(p: AudioStreamPlayer3D) -> bool:
	var me := _me()
	if me:
		for h in me._held:
			if h[0] == p:
				return bool(h[3])
	return false

static func clear() -> void:
	if inst and is_instance_valid(inst):
		inst._held.clear()

static func _me() -> SoundReach:
	if inst and is_instance_valid(inst):
		return inst
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	inst = SoundReach.new()
	inst.name = "SoundReach"
	tree.root.add_child.call_deferred(inst)
	return inst

func _process(_delta: float) -> void:
	var e := ears()
	var i := _held.size() - 1
	while i >= 0:
		if not is_instance_valid(_held[i][0]):
			_held.remove_at(i)
		else:
			_fit(i, e)
		i -= 1

## One held player: its loudness for where the student stands, and paused while out of reach.
func _fit(i: int, e: Vector3) -> void:
	var p: AudioStreamPlayer3D = _held[i][0]
	var g := 1.0 if e == Vector3.INF or not p.is_inside_tree() else gain(flat(e, p.global_position), int(_held[i][1]))
	p.volume_db = float(_held[i][2]) + linear_to_db(g) if g > 0.001 else SILENT_DB
	var out := g <= 0.0
	if out or bool(_held[i][3]):   # set again each frame while out, so a play() meanwhile starts paused too
		p.stream_paused = out
	_held[i][3] = out
