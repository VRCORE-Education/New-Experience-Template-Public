class_name Journey
extends RefCounted
## A game of many places that each student walks through at their own pace: scenes with things to do, and hallways
## between them, all standing on the same 12 x 18 m gym floor. Each place is one row in a list. How to use it: docs/journey.md.
##
##   Journey.setup([
##       {"id": "lobby", "title": "Lobby", "kind": "lobby", "scene": "lobby"},
##       {"id": "pond", "title": "The Pond", "kind": "scene", "scene": "play", "plan": PondPlan, "light": [[0.0, "day"]]},
##       {"id": "tunnel", "title": "The Tunnel", "kind": "hall", "smaller": 5.0, "light": [[0.0, "day"], [1.0, "cave"]]},
##       {"id": "cave", "title": "The Cave", "kind": "scene", "scene": "wrap", "plan": CavePlan, "light": [[0.0, "cave"]]},
##   ], ["plants"])
##
## The list is the way through: a scene's door (once its first jobs are done) leads to the next row, and walking back
## the way you came leads to the row before. A place's number is its row, which the shared rules and the session files
## keep: add new places in order while building, and stop reordering once real classes have played.
##
## A row's keys:
##   id        a short name, also the key its marks are kept under
##   title     what people read (the headset's log, the teacher)
##   kind      "lobby" (first, once), "scene" or "hall"
##   scene     the game.json scene that jumps the whole class here (scenes and the lobby)
##   plan      a script that extends ScenePlan: everything in the place, as data
##   world     a script that extends JourneyWorld (scenes) or JourneyHall (halls). Left out: the plain one
##   kit       a script that extends SceneKit (scenes) or HallKit (halls). Left out: the plain one
##   light     SceneLight moods along the place: [[0.0, "day"]], or two and more for a hallway that changes
##   music     ["cue", seconds of quiet before it starts] (SceneMusic); left out: no music
##   ambience  a looping sound for the whole place (GameSounds)
##   smaller   halls: how many times smaller the student is at the far end (2.0; under 1 makes them bigger)

const MAX_MARKS := 128

static var places: Array = []
static var tracks: Array = []            # the switchable tracks, as game.json's "setting_<track>" settings name them
## Extra test before a student leaves the lobby on their own: called with nothing, returns true when they may go (a
## game whose lobby has a character to pick and a name to type). Not set: the class leaves when the teacher picks a scene.
static var can_start: Callable
static var worlds := {}                  # place number -> its scenery (JourneyWorld), on a machine with a screen
static var _plans := {}

static func setup(rows: Array, track_ids: Array = []) -> void:
	clear()
	places = rows
	tracks = track_ids

static func clear() -> void:
	places = []
	tracks = []
	can_start = Callable()
	worlds = {}
	_plans = {}

static func on() -> bool:
	return not places.is_empty()

static func valid(w: int) -> bool:
	return w >= 0 and w < places.size()

static func row(w: int) -> Dictionary:
	return places[w] if valid(w) else {}

static func is_scene(w: int) -> bool:
	return str(row(w).get("kind", "")) == "scene"

static func is_hall(w: int) -> bool:
	return str(row(w).get("kind", "")) == "hall"

static func title(w: int) -> String:
	return str(row(w).get("title", ""))

## The key a scene's marks are kept under, or "" for a place that keeps none (the lobby, a hallway).
static func key_of(w: int) -> String:
	return str(row(w).id) if is_scene(w) else ""

static func place_named(id: String) -> int:
	for i in places.size():
		if str(places[i].id) == id:
			return i
	return -1

## The place a game.json scene takes the class to, or -1.
static func place_of_scene(scene_id: String) -> int:
	for i in places.size():
		if str(places[i].get("scene", "")) == scene_id and scene_id != "":
			return i
	return -1

## A place's plan (ScenePlan), made once, or null.
static func plan_of(w: int) -> ScenePlan:
	if not _plans.has(w):
		var s: Variant = row(w).get("plan")
		_plans[w] = (s as GDScript).new() if s is GDScript else null
	return _plans[w]

## The next scene after place w, or -1 (its shade is made ready while the student is still here).
static func next_scene(w: int) -> int:
	for i in range(w + 1, places.size()):
		if is_scene(i):
			return i
	return -1

# ------------------------------------------------------------------ plugging it into Game
## Game.install_world: every scene's scenery, on a machine with a screen. Hallways are each headset's own (they grow
## round one student), so JourneyPlay builds those.
static func install_world(main: Node3D, gym: GymWorld) -> void:
	for w in places.size():
		if is_scene(w):
			var s: Variant = row(w).get("world")
			var node: JourneyWorld = (s as GDScript).new() if s is GDScript else JourneyWorld.new()
			node.setup(w, gym)
			node.visible = false
			main.add_child(node)
			node.build()
			worlds[w] = node

## Game.install_sim: the shared rules, and what the teacher's report and the simulated students make of them.
static func install_sim(sim: Sim) -> void:
	sim.add_system("journey", JourneySystem.new())
	Bots.pick_target = func(_id: int, b: Dictionary) -> Vector3: return JourneyBots.next_spot(b)
	Bots.walkable = func(p: Vector3) -> bool:
		var q := ScenePlan.floor_xy(p)
		var first := next_scene(-1)
		var plan := plan_of(first) if first >= 0 else null
		return plan == null or not plan.in_solid(q.x, q.y, 0.0, 0.35)
	BotStudent.act_hook = JourneyBots.act
	ClassReport.class_lines = report_lines

## Game.install_player: one student's own copy of it all.
static func install_player(player: Player, main: Node3D) -> JourneyPlay:
	return JourneyPlay.start(player, main)

## The teacher's report: how many students opened each scene's way on, and how many did everything there.
static func report_lines(s: Sim, scene_id: String) -> Array:
	var w := place_of_scene(scene_id)
	var sys := s.system("journey") as JourneySystem
	var plan := plan_of(w) if is_scene(w) else null
	if sys == null or plan == null:
		return []
	var st := sys.state()
	var opened := 0
	var all := 0
	for seat in s.students():
		var m := JourneySystem.marks_of(st, seat, key_of(w))
		if plan.core_done(m):
			opened += 1
		if plan.mark("achievement") in m:
			all += 1
	var out := []
	if opened > 0:
		out.append("%d %s finished the first jobs in %s." % [opened, "student" if opened == 1 else "students", title(w)])
	if all > 0:
		out.append("%d %s did everything there." % [all, "student" if all == 1 else "students"])
	return out
