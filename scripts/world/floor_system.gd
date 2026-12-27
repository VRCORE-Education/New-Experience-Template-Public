class_name FloorSystem
extends SimSystem
## Which size of floor the class plays on (FloorPlan), from the Play tab's setting "floor" (docs/building-blocks.md has the lines for
## game.json; it takes the place of "play_area" in a game with rooms) or a teacher's {"ask": "floor", "id": "6x6"}. The walls never
## move while a round is on: another size waits until WAITS seconds after it. Then the game starts over on the new floor.
##
##   var floor_of := sim.add_system("floor", FloorSystem.new()) as FloorSystem
##   floor_of.busy = ready_up.playing

const WAITS := 10.0            # seconds after a round before the walls move: its ending has had its moment

var busy := Callable()         # returns true while the walls may not move
var id := ""
var next := ""                 # a size that waits
var _after := 0.0

func _init() -> void:
	stays = true
	id = FloorPlan.size_on()

func _ready() -> void:
	sim.play_area = FloorPlan.area_of(id)     # no broadcast yet: the class's other systems are still being added
	PlayArea.set_current(sim.play_area)

func on_control(kind: String, to: String, _players: Array) -> void:
	if kind == "setting_floor":
		ask(to)

func on_teacher(_seat: int, data: Dictionary) -> void:
	if str(data.get("ask", "")) == "floor":
		ask(str(data.get("id", "")))

func ask(to: String) -> void:
	if not to in FloorPlan.ids():
		return
	next = "" if to == id else to
	_after = 0.0
	if next != "" and not _busy():
		_change()
	mark_dirty()

func _busy() -> bool:
	return busy.is_valid() and bool(busy.call())

func step(dt: float) -> void:
	if next == "" or _busy():
		_after = 0.0
		return
	_after += dt
	if _after >= WAITS:
		_change()

func _change() -> void:
	id = next
	next = ""
	FloorPlan.use(id)
	sim.set_play_area(FloorPlan.area_of(id))
	Analytics.log_event("facilitator", {"action": "floor", "floor": id})
	sim.start_over()

func state() -> Dictionary:
	return {"id": id, "next": next}
