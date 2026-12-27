class_name Guides
extends Node3D
## The guide trio, ready to stand in a scene, move and talk:
##   leader      frames the mission and keeps the class safe (Crosscutting Concepts)
##   scientist   gives the science (Disciplinary Core Ideas)
##   builder     gives the next step, hands on (Science and Engineering Practices)
## They have no models of their own here: each is a simple figure (StandInGuide) until a game puts one in
## assets/guides/<who>/<who>.glb (docs/adding-your-art.md). Their names are in WHO: give them your own.
##
##   Guides.say("leader", "welcome", "Welcome, explorers.")   their voice (Voice) from where they stand, the
##                                                            subtitle, and a talking clip while it plays
##   Guides.play("builder", "wave_both")                      a clip; a one-off goes back to idle after
##   Guides.stand("scientist", Vector3(-7.5, 0, 2), 90.0)     somewhere else, facing that way (degrees)
##   Guides.home()                                            all three back on their spots
##
## NPCs stay outside the play area. Their home spots are just past the front wall (-z), facing into
## the gym; stand() refuses a spot on the play floor (on_floor). Scenery only: never part of the Sim. Drive say()
## and stand() from the class's state, so every headset shows the same moment.

const DIR := "res://assets/guides/"
const CLIPS := "res://assets/guides/clips_%s.res"   # an AnimationLibrary, for a model without clips in its own file
## [shown name, colour of their name tag, home spot (x and z on the gym with the whole of it in play; a smaller
## play area brings them in, so they stand as far past its front edge)].
const WHO := {
	"leader": ["The Leader", Color(0.45, 0.62, 0.9), Vector3(0.0, 0, -10.4)],
	"scientist": ["The Scientist", Color(0.37, 0.78, 0.86), Vector3(-2.2, 0, -10.2)],
	"builder": ["The Builder", Color(0.95, 0.7, 0.35), Vector3(2.2, 0, -10.2)],
}
const LOOPS := ["idle_breathing", "idle_look_around", "talk"]
const IDLE := "idle_breathing"
const BLEND := 0.35            # seconds between two clips
const FAR_M := 9.0             # further than this, the farther mesh (if there is one)
const TAG_Y := 2.15            # the name tag over a guide's head (m)
## How far outside the play floor's edge a guide must stand (m).
const OUTSIDE_M := 0.5

static var inst: Guides

var _people := {}              # who -> {"root": Node3D, "anim": AnimationPlayer, "loop": clip, "talking": bool, "home": bool}

static func install(parent: Node) -> Guides:
	var g := Guides.new()
	g.name = "Guides"
	parent.add_child(g)
	return g

func _ready() -> void:
	inst = self
	for who in WHO:
		_build(who)
	home()
	PlayArea.listeners.append(_on_area)
	Voice.names["leader"] = WHO.leader[0]
	Voice.names["scientist"] = WHO.scientist[0]
	Voice.names["builder"] = WHO.builder[0]

func _exit_tree() -> void:
	PlayArea.listeners.erase(_on_area)
	if inst == self:
		inst = null

## The guide's node (feet at its origin, facing +z of its own frame), or null.
static func node(who: String) -> Node3D:
	return (inst._people.get(who, {}) as Dictionary).get("root") if inst else null

## Says a line in a guide's voice: its recording assets/voice/<id>.ogg if there is one, the subtitle always.
static func say(who: String, id: String, text: String, once := false) -> void:
	var line := {"id": id, "who": who, "text": text}
	if once:
		Voice.say_once(line, node(who))
	else:
		Voice.say(line, node(who))

static func play(who: String, clip: String) -> void:
	if inst and inst._people.has(who):
		inst._play(who, clip)

## Whether a spot is on the play floor (the class's play area inside its edge line, PlayArea), where a guide may not
## stand. With a Medium or Small area a guide may stand nearer the middle of the gym.
static func on_floor(p: Vector3) -> bool:
	var h := PlayArea.half(GymWorld.EDGE_INSET - OUTSIDE_M)
	return absf(p.x) < h.x and absf(p.z) < h.y

## Puts a guide somewhere outside the play floor, turned yaw_deg about up (0 faces +z, into the gym from the front).
## Returns false (and leaves them) for a spot on the play floor.
static func stand(who: String, pos: Vector3, yaw_deg := 0.0) -> bool:
	var n := node(who)
	if n == null:
		return false
	if on_floor(pos):
		push_warning("[guides] %s can't stand on the play floor at %s (NPCs stay outside the play area)" % [who, pos])
		return false
	n.position = pos
	n.rotation_degrees = Vector3(0, yaw_deg, 0)
	inst._people[who].home = false
	return true

static func home() -> void:
	for who in WHO:
		if stand(who, home_spot(who), 0.0):
			inst._people[who].home = true

static func home_spot(who: String) -> Vector3:
	return (WHO[who][2] as Vector3) + Vector3(0, 0, PlayArea.size_of("large").y * 0.5 - PlayArea.half().y)

## The play area changed: whoever stood at home goes along with its front edge, and so does anybody it now reaches.
func _on_area(_id: String) -> void:
	for who in WHO:
		if bool(_people[who].home) or on_floor(node(who).position):
			if stand(who, home_spot(who), 0.0):
				_people[who].home = true

func _build(who: String) -> void:
	var spec: Array = WHO[who]
	var root := Node3D.new()
	root.name = who.capitalize()
	add_child(root)
	var anim: AnimationPlayer
	if ResourceLoader.exists(DIR + "%s/%s.glb" % [who, who]):
		anim = _model(who, root)
	else:
		var figure := StandInGuide.make(who)
		root.add_child(figure)
		anim = figure.anim
	for n: String in LOOPS:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	anim.animation_finished.connect(func(_n: StringName) -> void: _play(who, str(_people[who].loop)))
	var tag := TextBoard.tag(str(spec[0]), 4.0)   # a name tag in the experience's text style (kind 3)
	tag.name = "NameTag"
	tag.turn_to_reader()   # upright and turned to the reader; never follows the head
	tag.position = Vector3(0, TAG_Y, 0)
	root.add_child(tag)
	_people[who] = {"root": root, "anim": anim, "loop": IDLE, "talking": false, "home": false}
	# start each guide's idle at a different point, so the three don't breathe in step
	_play(who, IDLE)
	if anim.has_animation(IDLE):
		anim.seek(anim.get_animation(IDLE).length * float(_people.size()) / 3.0, true)

## A game's own model, <who>.glb: rigged, feet at its origin, facing +z. Its clips are the ones in its own file, or in
## clips_<who>.res beside it, by the names StandInGuide.CLIPS uses; one that is missing is skipped. A lighter
## <who>_far.glb on the same bones is drawn from FAR_M away.
func _model(who: String, root: Node3D) -> AnimationPlayer:
	var body: Node3D = (load(DIR + "%s/%s.glb" % [who, who]) as PackedScene).instantiate()
	root.add_child(body)
	var far_path := DIR + "%s/%s_far.glb" % [who, who]
	var skels := body.find_children("*", "Skeleton3D", true, false)
	var has_far := ResourceLoader.exists(far_path) and not skels.is_empty()
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if has_far:
			mi.visibility_range_end = FAR_M
	if has_far:   # the farther mesh shares the nearer one's skeleton, so one set of clips poses both
		var far: Node3D = (load(far_path) as PackedScene).instantiate()
		for m: MeshInstance3D in far.find_children("*", "MeshInstance3D", true, false):
			var copy := MeshInstance3D.new()
			copy.name = "Far"
			copy.mesh = m.mesh
			copy.skin = m.skin
			copy.material_override = m.material_override
			copy.visibility_range_begin = FAR_M
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			skels[0].add_child(copy)
			copy.skeleton = NodePath("..")
		far.free()
	var own := body.find_children("*", "AnimationPlayer", true, false)
	if not own.is_empty():
		return own[0]
	var anim := AnimationPlayer.new()
	(skels[0].get_parent() if not skels.is_empty() else body).add_child(anim)
	anim.root_node = NodePath("..")   # the clips' tracks are "Skeleton3D:<bone>" from the armature
	if ResourceLoader.exists(CLIPS % who):
		anim.add_animation_library("", load(CLIPS % who) as AnimationLibrary)
	return anim

func _play(who: String, clip: String) -> void:
	var p: Dictionary = _people[who]
	var anim: AnimationPlayer = p.anim
	if not anim.has_animation(clip):
		return
	if clip in LOOPS:
		p.loop = clip
	anim.play(clip, BLEND)

func _process(_delta: float) -> void:
	# talking while their line plays, back to idle after (a clip they were asked to play is let finish)
	var v := Voice.inst
	for who in _people:
		var p: Dictionary = _people[who]
		var talking: bool = v != null and not v._now.is_empty() and str(v._now.get("who", "")) == who
		if talking != bool(p.talking):
			p.talking = talking
			var anim: AnimationPlayer = p.anim
			var busy := anim.current_animation != "" and not (anim.current_animation in LOOPS)
			if talking:
				p.loop = "talk"
				if not busy:
					_play(who, "talk")
			else:
				p.loop = IDLE
				if not busy:
					_play(who, IDLE)
