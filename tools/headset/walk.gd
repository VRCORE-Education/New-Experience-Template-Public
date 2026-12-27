extends Node
## A frame rate test for a headset that nobody wears: the headset's own view goes through the
## places of tools/headset/places.json by itself, looking left and right as a head would. Test only: it isn't in any build.
## tools/headset/make_walk_pack.gd puts it in a test copy of the content pack, which a debug build opens instead of the
## launcher's (scripts/foundation/boot.gd). On a computer, to try it:
##   godot --path . res://tools/headset/walk.tscn -- --role=player --server=127.0.0.1
## The laptop side is tools/headset/tour.tscn as always. A round starts anew with each scene of the class, and each place is a scene of its own
## in tools/headset/perf_summary.py's table ("play at a table"). docs/frame-rate.md says how to run it.
## Nobody should wear the headset meanwhile: the picture moves without them.

const REAL := "res://scenes/main_real.tscn"     # the game's own main scene, in a test pack
const EACH := 12.0             # seconds in a place; the summary leaves out the first 5
const SWING := 55.0            # degrees to each side
const SWING_S := 4.0           # there and back: 86 degrees a second at its fastest

var player: Node
var places := {}               # scene id -> [[name, eyes, target], ...]
var scene := ""
var _marks: Node
var _t := 0.0
var _at := -1

static func read_places() -> Dictionary:
	var out: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tools/headset/places.json"))
	return out if out is Dictionary else {}

## Where the head is for one place, inside the floor the class plays on.
static func look_from(p: Array) -> Transform3D:
	var from: Vector3 = load("res://scripts/foundation/play_area.gd").clamp_to(Vector3(p[1][0], p[1][1], p[1][2]), 0.3)
	return Transform3D(Basis(), from).looking_at(Vector3(p[2][0], p[2][1], p[2][2]))

func _ready() -> void:
	process_priority = -900000     # before the game's own scripts look where the head is
	places = read_places()
	_go.call_deferred()

func _go() -> void:
	reparent(get_tree().root)
	get_tree().current_scene = null     # or the change of scene would free this
	get_tree().change_scene_to_file(REAL if ResourceLoader.exists(REAL) else "res://scenes/main.tscn")
	while player == null:
		await get_tree().process_frame
		var main := get_tree().current_scene
		player = main.get("player") if main else null
	_marks = load("res://scripts/foundation/perf_marks.gd").new()
	add_child(_marks)
	player.connect("state_changed", _on_state)
	print("[walk] the view goes round by itself")

func _on_state(st: Dictionary) -> void:
	if str(st.get("scene", "")) != scene:
		scene = str(st.get("scene", ""))
		_t = 0.0
		_at = -1

func here() -> Array:
	return places.get(scene, places.get("*", []))

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or scene == "" or here().is_empty():
		return
	_t += delta
	var i := int(_t / EACH) % here().size()
	if i != _at:
		_at = i
		_marks.call("write", "%s %s" % [scene, here()[i][0]])
	var rig: Node = player.get("rig")
	var head: Node3D = rig.get("head")
	(rig.get("origin") as Node3D).global_transform = _view() * head.transform.affine_inverse()     # wherever the headset lies
	var perf: Node = get_node("/root/Core").get("perf")
	if perf:
		perf.set("_still", 0.0)     # the Core SDK draws the scene once more every 2 s while the real head is still

func _view() -> Transform3D:
	var look := look_from(here()[int(_t / EACH) % here().size()])
	look.basis = Basis(Vector3.UP, deg_to_rad(SWING) * sin(fmod(_t, EACH) * TAU / SWING_S)) * look.basis
	return look
