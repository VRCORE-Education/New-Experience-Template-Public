class_name PlayArea
extends RefCounted
## How much of the floor the class plays on: the Play tab's "Play area" setting (game.json setting "play_area",
## "everyone": true), so a school with a smaller gym can still run the game.
## Large is the whole 12 x 18 m gym, Medium 9 x 9 m and Small
## 6 x 6 m, each in the middle of the gym.
##
## The class's choice is Sim.play_area (the same on every headset at the same step). On each machine `current` follows
## it: the Sim sets it, and a headset on the laptop path sets it from the state it is sent. What follows it:
##   - GymWorld's floor, its glowing edge line and the FRONT sign (GymWorld.set_play_area);
##   - a throw stops at its edge (GrabSystem.fly), so things land where students can reach them;
##   - simulated students walk inside it (Bots);
##   - something let go outside it goes back where it was found (GrabHands), and so does what lies outside when it shrinks;
##   - the guides stand just past its front edge, and may stand anywhere else outside it (Guides.on_floor);
##   - the second screen's cameras and map frame it (SpectatorView.gym_size);
##   - the facilitator's map draws it.
## A game fits its own scenery and spots to it: read PlayArea.size() or PlayArea.inside(p) in Game.install_player, and
## add a Callable to PlayArea.listeners. A spot a student must reach must be inside the Small area, or move with it
## (StarterExample.LAYOUTS shows one way, FloorPlan another). The size a class starts on is Game.PLAY_AREA.

const SIZES := {"large": Vector2(12.0, 18.0), "medium": Vector2(9.0, 9.0), "small": Vector2(6.0, 6.0)}
const DEFAULT := "large"
## The most students each size suits: about 5.4 square metres each in the open gym, 6.75 on 9 x 9 m and 4.5 on 6 x 6 m.
## Tighter than about 3, and children bump into each other whatever the game warns them of.
const STUDENTS := {"large": 40, "medium": 12, "small": 8}

## The area this machine plays in now.
static var current := DEFAULT
## Callables(id: String) called on this machine when the area changes (view code: redraw a line, move a sign).
static var listeners: Array[Callable] = []

## The size a class starts on, the same on every headset: the game's own (Game.PLAY_AREA). On a laptop --play-area=small
## tries another.
static func first() -> String:
	if Game.starter_only:
		return DEFAULT
	if not OS.has_feature("android"):
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--play-area=") and SIZES.has(a.get_slice("=", 1)):
				return a.get_slice("=", 1)
	return Game.PLAY_AREA

## The area's width (x) and length (z) in metres, centred on the gym's middle.
static func size() -> Vector2:
	return size_of(current)

static func size_of(id: String) -> Vector2:
	var s: Vector2 = SIZES.get(id, SIZES[DEFAULT])
	return Vector2(minf(s.x, Config.GYM_W), minf(s.y, Config.GYM_L))

## Half the area's size, less a margin (metres in from its edge).
static func half(margin := 0.0) -> Vector2:
	return size() * 0.5 - Vector2(margin, margin)

## Whether a spot on the floor (x, z) is inside the area, at least margin in from its edge.
static func inside(p: Vector3, margin := 0.0) -> bool:
	var h := half(margin)
	return absf(p.x) <= h.x and absf(p.z) <= h.y

## Moves a spot onto the area, margin in from its edge.
static func clamp_to(p: Vector3, margin := 0.0) -> Vector3:
	var h := half(margin)
	return Vector3(clampf(p.x, -h.x, h.x), p.y, clampf(p.z, -h.y, h.y))

## Sets this machine's area (the Sim does, and Player from the state it is sent) and tells the listeners.
static func set_current(id: String) -> void:
	if not SIZES.has(id) or id == current:
		return
	current = id
	for c in listeners.duplicate():
		if c.is_valid():
			c.call(id)

## The game is closing (main.gd), or a test starts again.
static func clear() -> void:
	current = DEFAULT
	listeners.clear()
