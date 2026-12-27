class_name JourneyPlay
extends Node3D
## One student's Journey, on their own headset: where they are (the lobby, a scene or a hallway), walking from place
## to place through doors both ways, their two hands, the sparkle near things they can pick up, and their classmates'
## gold ghosts. Each place's own copies of its movers and pieces are a SceneKit; this hands the current one the
## student's hands. The order of
## Journey.places drives it.
##
## Movers are timed by the class's clock (the state's "t", which stops while the teacher pauses), so one is in the same
## place on every headset. The pieces, the sparkle, the floats and the sounds are this headset's own and never touch
## the shared rules (JourneySystem), which only hear where the student is, their marks, tries and what they hold.
##
## Ways between places (one floor for them all, docs/journey.md):
##   lobby -> first scene   the teacher's scene button, or LOBBY_WAIT seconds after Journey.can_start says yes
##   scene -> next          the plan's DOOR, once its first jobs are done
##   scene -> back          its WAY_BACK, once they have walked out of its WAY_IN_ZONE
##   hall -> next           the far end;  hall -> back   south out of its start

const GRIP_ON := 0.6
const GRIP_OFF := 0.35
const LOBBY_WAIT := 2.0     # seconds in the lobby, once a student may go, before the first scene fades in
const CLOCK_NUDGE := 0.25    # how much faster or slower than normal class_t may run to meet the class's clock
const CLOCK_JUMP := 1.0     # seconds out before it jumps there instead
const SPARKLE_R := 0.3      # a hand this close to something it can pick up makes it sparkle

static var me: JourneyPlay

var player: Player
var hands: GrabHands
var gym: GymWorld
var kits := {}              # place -> SceneKit
var kit: SceneKit           # the one for where the student is (null in the lobby)
var place := -1
var js := {}                # the class's "journey" state, last seen
var class_t := 0.0
var _clock := 0.0
var _clock_at := 0
var _paused := false
var _grip := [false, false]
var _sent_w := -1
var _sent_at := -100.0
var _lobby_t := 0.0
var _first_state := true
var _sparkle: Array = [null, null]
var _ghosts := {}           # "seat:h" -> {id, a, node}
var _hands_of := {}         # seat -> [left, right]
var _back_armed := false    # the student has walked away from the way back since arriving
var music := SceneMusic.new()   # each scene's track, after the place's own sounds have played alone a while

static func start(p: Player, main: Node3D) -> JourneyPlay:
	var jp := JourneyPlay.new()
	jp.name = "JourneyPlay"
	jp.player = p
	jp.hands = main.get("grab")
	jp.gym = main.get("world") as GymWorld
	jp.process_priority = 10   # after GrabHands has moved what the hands hold
	jp.build_kits()
	main.add_child(jp)
	me = jp
	return jp

## One kit per scene and hallway, each with its scenery: a scene's was built by Journey.install_world, a hallway's is
## this student's own. All of it is built once while the game loads, never as a student steps through a door.
func build_kits() -> void:
	for w in Journey.places.size():
		var r := Journey.row(w)
		var ks: Variant = r.get("kit")
		if Journey.is_scene(w):
			var k: SceneKit = (ks as GDScript).new() if ks is GDScript else SceneKit.new()
			add_kit(k.setup(self, Journey.worlds.get(w), w))
		elif Journey.is_hall(w):
			var hs: Variant = r.get("world")
			var hall: JourneyHall = (hs as GDScript).new() if hs is GDScript else JourneyHall.new()
			hall.setup(w, gym)
			hall.visible = false
			add_child(hall)
			hall.build()
			var k: SceneKit = (ks as GDScript).new() if ks is GDScript else HallKit.new()
			add_kit(k.setup(self, hall, w))

func add_kit(k: SceneKit) -> void:
	k.name = "Kit%d" % k.place
	k.visible = false
	kits[k.place] = k
	add_child(k)

func _ready() -> void:
	var blobs := GroundBlobs.new()   # soft shadows under animals and pieces (view only)
	blobs.top_level = true
	add_child(blobs)
	for i in 2:
		var sp := JourneyFx.hand_sparkle(0.12)
		sp.emitting = false
		sp.top_level = true
		add_child(sp)
		_sparkle[i] = sp
	if hands:
		hands.picked.connect(_on_picked)
		hands.dropped.connect(_on_dropped)
	if player:
		player.state_changed.connect(_on_state)
	Net.snapshot_received.connect(_on_snapshot)
	Classmates.ghost_for = ghost_for
	_show_place()
	SpeedTest.here = func() -> bool: return Journey.is_scene(place)
	SpeedTest.scenery = func() -> Array: return [kit, kit.world] if kit else []

func _exit_tree() -> void:
	Classmates.ghost_for = Callable()
	SpeedTest.here = Callable()
	SpeedTest.scenery = Callable()
	SessionLog.place = ""
	if Net.snapshot_received.is_connected(_on_snapshot):
		Net.snapshot_received.disconnect(_on_snapshot)
	if me == self:
		me = null

# ------------------------------------------------------------------ the class's state
func track_on(tr: String) -> bool:
	return JourneySystem.track_on(js, tr)

func tracks_on() -> Dictionary:
	var out := {}
	for tr in Journey.tracks:
		out[tr] = JourneySystem.track_on(js, tr)
	return out

func _on_state(st: Dictionary) -> void:
	_hear_clock(float(st.get("t", 0.0)), bool(st.get("paused", false)), Time.get_ticks_usec())
	var j: Variant = (st.get("systems", {}) as Dictionary).get("journey", null)
	if not j is Dictionary:
		return
	js = j
	for k: SceneKit in kits.values():
		k.on_state(js)
	var w := JourneySystem.where_of(js, Net.my_seat)
	var mine_recent := Time.get_ticks_msec() / 1000.0 - _sent_at < 3.0
	if w >= 0 and w != place and not (mine_recent and w != _sent_w):
		_go(w, false)
	for k: SceneKit in kits.values():
		k.refresh(not _first_state)
	_first_state = false
	_update_ghost_items()

# ------------------------------------------------------------------ places
func _go(w: int, send: bool, from_end := false) -> void:
	if w == place:
		return
	var was := place
	place = w
	if send:
		_sent_w = w
		_sent_at = Time.get_ticks_msec() / 1000.0
		Net.send_event("where", {"w": w})
	_lobby_t = 0.0
	_back_armed = false
	for i in 2:
		if hands and hands.held(i):
			hands.let_go(i)
	for k: SceneKit in kits.values():
		k.leave()
	if kits.get(w) is HallKit:
		(kits[w] as HallKit).enter(from_end or was == w + 1)
	if player and player.rig and not _first_state:
		# out through black and back in, never shorter than 0.35 s (CLAUDE.md, comfort)
		player.rig.fade_to(1.0, 0.35).finished.connect(func():
			_show_place()
			player.rig.fade_to(0.0, 0.5))
	else:
		_show_place()
	music.at(w)
	SessionLog.place = Journey.title(w)   # the log and the frame rate samples say where this student is
	print("[journey] now in %s" % Journey.title(w))
	if kits.has(w) and player and not Net.my_seat in Classmates.teachers:
		(kits[w] as SceneKit).arrive()

## Soft ground shadows baked from the sun (GroundShade): this scene's shown, the next scene's readied ahead, so
## walking into it never waits on a bake. Hallways have none: their walls grow and the things in them change
## size as the student walks, so a picture baked once would show shadows of things no longer there.
func _shade_ahead() -> void:
	var here := place
	if kit and kit.world and Journey.is_scene(here):
		await GroundShade.show(here, kit.world, SceneLight.sun_basis(_light(here)))
	else:
		GroundShade.show(here, null, Basis())
	var nxt: SceneKit = kits.get(Journey.next_scene(here))
	if nxt and nxt.world and place == here:
		GroundShade.prepare(nxt.place, nxt.world, SceneLight.sun_basis(_light(nxt.place)))

static func _light(w: int) -> Array:
	return Journey.row(w).get("light", [])

func _show_place() -> void:
	kit = kits.get(place)
	for k: SceneKit in kits.values():
		var on := k.place == place
		k.visible = on
		k.sounds(on)
		if k.world:
			k.world.visible = on
	if kit:
		kit.place_guides()
	elif Guides.inst:
		Guides.home()
	if not Journey.is_hall(place):   # a hallway sets its own as the student walks (JourneyHall.grow)
		SceneLight.show(gym, _light(place), 0.0, kit == null)
	elif kit is HallKit:
		(kit.world as JourneyHall).show_light()
	_shade_ahead()
	for k: SceneKit in kits.values():
		k.refresh(false)

# ------------------------------------------------------------------ the class's clock
## The class's time as a state message has it, heard at now_us (Time.get_ticks_usec).
func _hear_clock(t: float, paused: bool, now_us: int) -> void:
	_clock = t
	_clock_at = now_us
	_paused = paused

## class_t runs on by itself every frame and is only nudged towards the class's clock, so everything on a path glides. A quiet
## class says its time every 2 s (Sim.SYNC_EVERY), a little early or late: the clock used to stop 1.5 s after each
## message, so everything on a path stood still for half a second and then jumped ahead. Now the
## nudge is at most CLOCK_NUDGE of the normal pace; only a real gap (just joined, back from sleep) jumps.
func _run_clock(delta: float, now_us: int) -> void:
	var target := _clock if _paused else _clock + maxf(now_us - _clock_at, 0.0) / 1e6
	var next := class_t if _paused else class_t + delta
	var off := target - next
	class_t = target if absf(off) > CLOCK_JUMP else next + clampf(off, -CLOCK_NUDGE, CLOCK_NUDGE) * delta

# ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	_run_clock(delta, Time.get_ticks_usec())
	_follow_ghost_items()
	music.tick(delta, _paused)
	if kit:
		kit.animate(delta)
	if player == null or player.rig == null:
		return
	var head := player.rig.head_pos()
	var q := ScenePlan.floor_xy(head)
	if _travel(q, delta):
		return
	if kit == null:
		return
	_hands_frame()
	_sparkles()

## Walking from place to place. True when the student just left.
func _travel(q: Vector2, delta: float) -> bool:
	var next := place + 1 if Journey.valid(place + 1) else -1
	var before := place - 1 if Journey.is_scene(place - 1) or Journey.is_hall(place - 1) else -1
	if Journey.is_hall(place) and kit is HallKit:
		var hk := kit as HallKit
		hk.follow(q, delta)
		if before >= 0 and hk.at_start(q):
			_go(before, true)
			return true
		if next >= 0 and hk.at_end(q):
			_go(next, true)
			return true
	elif Journey.is_scene(place) and kit and kit.plan:
		# the way back is where the student came in, once they have walked away from it
		if not ScenePlan.in_rect(q, kit.plan.way_in_zone()):
			_back_armed = true
		elif _back_armed and before >= 0 and ScenePlan.in_rect(q, kit.plan.way_back()):
			_go(before, true, true)
			return true
		if next >= 0 and kit.door and ScenePlan.in_rect(q, kit.plan.door()):
			_go(next, true)
			return true
	elif place == 0 and next >= 0 and Journey.can_start.is_valid():
		if not _paused and (bool(Journey.can_start.call()) or Net.my_seat in Classmates.teachers):
			_lobby_t += delta
		if _lobby_t >= LOBBY_WAIT:
			_go(next, true)
			return true
	return false

## The free hand: starting and ending a pull, taking a body part off a pulled-apart animal, carrying it.
func _hands_frame() -> void:
	var rig := player.rig
	for i in 2:
		var g := rig.grip(i)
		var hp := rig.hand_pos(i)
		if not _grip[i] and g > GRIP_ON:
			_grip[i] = true
			kit.hand_closed(i, hp)
		elif _grip[i] and g < GRIP_OFF:
			_grip[i] = false
			kit.hand_opened(i, hp)
	kit.hands_update(rig)

func _on_picked(g: Grabbable, hand: int) -> void:
	if kit:
		kit.picked(g, hand)

func _on_dropped(g: Grabbable, hand: int) -> void:
	if kit:
		kit.dropped(g, hand)

## A hand near something it can pick up makes it sparkle. Switched-off things never sparkle.
func _sparkles() -> void:
	for i in 2:
		var sp: CPUParticles3D = _sparkle[i]
		var best: Grabbable = null
		if hands == null or hands.held(i) == null:
			best = kit.sparkle_target(player.rig.hand_pos(i), SPARKLE_R)
		sp.emitting = best != null
		if best:
			sp.global_position = best.middle()

# ------------------------------------------------------------------ classmates
## Classmates.ghost_for: a classmate in another place (the lobby, a hallway, another scene) is a golden ghost.
func ghost_for(_head: Vector3, seat: int) -> float:
	var theirs := JourneySystem.where_of(js, seat)
	if theirs < 0 or place < 0:
		return -1.0
	return -1.0 if theirs == place else 1.0

func _on_snapshot(players: Array) -> void:
	_hands_of.clear()
	for p in players:
		_hands_of[int(p.seat)] = [p.lh, p.rh]

## What classmates in this place hold: a gold ghost of their copy in their hand.
func _update_ghost_items() -> void:
	var want := {}
	var holds: Dictionary = js.get("holds", {})
	for s in holds:
		var seat := int(s)
		if seat == Net.my_seat or JourneySystem.where_of(js, seat) != place or kit == null:
			continue
		var hs: Array = holds[s]
		for h in 2:
			var o := str(hs[h * 2])
			if o != "" and kit.things.has(o):
				want["%d:%d" % [seat, h]] = [o, int(hs[h * 2 + 1])]
	for key in _ghosts.keys():
		var gh: Dictionary = _ghosts[key]
		if not want.has(key) or want[key][0] != gh.id or int(want[key][1]) != int(gh.a):
			if is_instance_valid(gh.node):
				(gh.node as Node).queue_free()
			_ghosts.erase(key)
	for key in want:
		if _ghosts.has(key) or _ghosts.size() >= 40:
			continue
		var node := kit.ghost_of(str(want[key][0]), int(want[key][1]) == 1)
		if node:
			_ghosts[key] = {"id": want[key][0], "a": want[key][1], "node": node}

func _follow_ghost_items() -> void:
	for key in _ghosts:
		var gh: Dictionary = _ghosts[key]
		var parts := str(key).split(":")
		var hs: Array = _hands_of.get(int(parts[0]), [])
		if hs.size() == 2 and is_instance_valid(gh.node):
			(gh.node as Node3D).global_position = (hs[int(parts[1])] as Vector3) - Vector3(0, 0.05, 0)
