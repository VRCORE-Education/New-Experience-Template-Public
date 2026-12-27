class_name SpeedTest
extends Node
## Finds out what a scene costs the headset, one part at a time (in one game it showed that leaves
## painted over each other 9 to 13 times were nearly the whole cost). Off in every
## normal build. Turned on by [performance] speed_test in config/game.cfg (or --speed-test), it waits until the student
## has been in the scene for WAIT seconds, asks them to stand still facing one view after another (it only counts
## frames while they do), and for each view draws the scene as it is, with one part changed, as it is again, and so on.
## Every part is put back afterwards, and it runs once per launch. NEVER ship a build with it on.
##
## Each turn writes one "[perf] speed" line to the headset's log and one line to user://core_perf/<date>-speed.jsonl
## (tools/headset/pull-perf.sh copies it). On a Pico gpu_ms is always 0 from inside the app: read the chip's time from
## the headset's log instead (docs/frame-rate.md).
##
## A game says what to look at (Game.install_player), and otherwise one view towards the front wall is measured:
##   SpeedTest.views = [["trees", "the trees", -40.0, 5.0, ["", "hide:Trees", "", "shade_off", "all_off", ""]]]
## Only this headset's own drawing changes: nothing here is sent to the class or touches the shared rules.

## Each view: [name, what the student looks at (the words they read), which way that is (yaw 0 = the front wall, 90 =
## the right-hand wall; pitch up), the parts changed in turn]. The parts:
##   ""              the scene as it is (put one between changes, to see the headset's own drift)
##   "all_off"       nothing but the gym drawn: what is left is the cost of everything else
##   "hide:Name"     every node of that name hidden
##   "flat:x.gdshader"   every surface drawn with that shader in one flat colour: what the shader costs
##   "off:x.gdshader"    every surface drawn with that shader hidden
##   "shade_off", "blobs_off", "sharp_edges", "small_picture" (a picture 10 percent smaller), "foveation_off"
static var views: Array = [["front", "the front of the gym", 0.0, 0.0,
	["", "shade_off", "blobs_off", "", "sharp_edges", "small_picture", "all_off", ""]]]
static var here: Callable       # -> bool: the student is in the scene to measure (not set: always)
static var scenery: Callable    # -> Array of nodes: what "the scene" is (not set: everything but the gym and the student)

const WAIT := 8.0        # in the scene this long before it starts (name typed, fades over)
const LOOK := 5.0        # to turn round to each new view
const SETTLE := 1.5      # after a change, not measured: new shaders compile, the chip's speed settles
const MEASURE := 4.0
const NEAR_YAW := 18.0   # degrees either way that still counts as facing the target
const NEAR_PITCH := 20.0
const GIVE_UP := 30.0    # seconds of waiting for the student to face it before a turn is left out

var player: Node
var main: Node
var head: Node3D
var wait := WAIT          # tests set these three shorter
var settle := SETTLE
var measure := MEASURE
var look := LOOK
var quality := 0           # the graphics level every turn is drawn at (tools/headset/cost.gd holds it high, so the chip never waits)
var results: Array = []   # what was measured, in order
var done := false

var _undo: Array = []     # Callables that put the changed part back
var _frames := 0
var _ms := 0.0
var _worst := 0.0
var _busy: Array = []     # the chip's busy time a frame, a sample a second (CorePerf)
var _draws := 0.0
var _tris := 0.0
var _last_us := 0
var _measuring := false
var _view: Array = []     # the one being measured (views)
var _facing := false      # looking at it now
var notice: Notice
var any_way := false      # tests: count every frame, whichever way the camera looks
var _file: FileAccess

static func wanted() -> bool:
	return Config.speed_test or OS.get_cmdline_user_args().has("--speed-test")

## The game is closing (Game.shutdown).
static func clear() -> void:
	here = Callable()
	scenery = Callable()

static func start(p: Node, main_node: Node) -> SpeedTest:
	var t := SpeedTest.new()
	t.name = "SpeedTest"
	t.player = p
	t.main = main_node
	main_node.add_child(t)
	return t

func _ready() -> void:
	if Core.perf:
		Core.perf.sample_recorded.connect(_on_sample)
	_run()

func _exit_tree() -> void:
	_put_back()

func _on_sample(s: Dictionary) -> void:
	# a sample covers the second before it: only those wholly inside the measured time count
	if _measuring and _facing and _ms >= 1000.0 and s.has("gpu_busy_ms"):
		_busy.append(float(s.gpu_busy_ms))

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	_facing = _faces()
	if _measuring and _facing and _last_us > 0:
		var ms := (now - _last_us) / 1000.0
		_frames += 1
		_ms += ms
		_worst = maxf(_worst, ms)
		_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_last_us = now if _facing else 0

func _here() -> bool:
	return is_inside_tree() and (not here.is_valid() or bool(here.call()))

func _secs(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _run() -> void:
	var there := 0.0
	while there < wait:
		await _secs(0.25)
		if not is_inside_tree():
			return
		there = there + 0.25 if _here() else 0.0
	head = player.rig.head if player and player.rig else get_viewport().get_camera_3d()
	notice = Notice.new()
	notice.head = head
	add_child(notice)
	if Core.graphics:
		Core.graphics.lock(quality)   # every turn at the same quality level
	print("[perf] speed test started")
	for v: Array in views:
		_view = v
		notice.text = _ask()
		await _secs(look)
		for part: String in v[4]:
			if not _here():
				break
			await _turn(v[0], part)
		if not _here():
			break
	_put_back()
	if Core.graphics:
		Core.graphics.unlock()
	if not is_inside_tree():
		return
	done = _here()
	print("[perf] speed test %s" % ("finished" if done else "stopped: the student left the scene"))
	notice.text = "Speed test finished. Thank you!" if done else ""
	await _secs(6.0)
	notice.text = ""

## One turn: change the part, let it settle, measure, put it back.
func _turn(view: String, part: String) -> void:
	change(part)
	await _secs(settle)
	_frames = 0
	_ms = 0.0
	_worst = 0.0
	_draws = 0.0
	_tris = 0.0
	_busy.clear()
	_last_us = 0
	_measuring = true
	var waited := 0.0
	while _ms < measure * 1000.0 and waited < measure + GIVE_UP and _here():
		await get_tree().process_frame
		waited += get_process_delta_time()
		notice.text = _ask()
	_measuring = false
	_put_back()
	if _ms < measure * 1000.0:
		print("[perf] speed test: %s %s left out, the student looked elsewhere" % [view, part])
		return
	var busy := 0.0
	for b: float in _busy:
		busy += b / _busy.size()
	var r := {"kind": "speed", "t": Time.get_unix_time_from_system(), "view": view, "part": part if part != "" else "as_is",
		"frame_ms": snappedf(_ms / _frames, 0.01), "gpu_ms": snappedf(busy, 0.01), "longest_ms": snappedf(_worst, 0.1),
		"draws": roundi(_draws / _frames), "tris": roundi(_tris / _frames), "pitch": 0}
	if is_instance_valid(head):
		var f := -head.global_basis.z
		r.pitch = roundi(rad_to_deg(asin(clampf(f.y, -1.0, 1.0))))
		r.x = snappedf(head.global_position.x, 0.1)
		r.z = snappedf(head.global_position.z, 0.1)
		r.yaw = roundi(rad_to_deg(atan2(f.x, -f.z)))   # 0 = facing the front wall, 90 = the right-hand wall
	results.append(r)
	print("[perf] speed %s" % JSON.stringify(r))
	_write(r)

## The words the student reads, with which way to turn while they look elsewhere.
func _ask() -> String:
	var t := "Speed test: stand still and look at %s" % _view[1]
	if _facing or not is_instance_valid(head):
		return t
	var off := _turned_off()
	if absf(off.x) > NEAR_YAW:
		return "%s. Turn %s" % [t, "left" if off.x > 0.0 else "right"]
	return "%s. Look %s" % [t, "down" if off.y > 0.0 else "up"]

## How far the head is turned past the view being measured, in degrees: x to the right, y up.
func _turned_off() -> Vector2:
	var f := -head.global_basis.z
	var yaw := rad_to_deg(atan2(f.x, -f.z))
	var pitch := rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))
	return Vector2(wrapf(yaw - float(_view[2]), -180.0, 180.0), pitch - float(_view[3]))

func _faces() -> bool:
	if any_way:
		return true
	if _view.is_empty() or not is_instance_valid(head):
		return false
	var off := _turned_off()
	return absf(off.x) <= NEAR_YAW and absf(off.y) <= NEAR_PITCH

func _write(r: Dictionary) -> void:
	if _file == null:
		DirAccess.make_dir_recursive_absolute("user://core_perf")
		var path := "user://core_perf/%s-speed.jsonl" % Time.get_date_string_from_system()
		_file = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
		if _file == null:
			return
		_file.seek_end()
	_file.store_line(JSON.stringify(r))
	_file.flush()

# ------------------------------------------------------------------ changing one part, and putting it back
func _put_back() -> void:
	_undo.reverse()
	for u: Callable in _undo:
		u.call()
	_undo.clear()

## Set a property for now.
func _set_for_now(o: Object, prop: String, v: Variant) -> void:
	var was: Variant = o.get(prop)
	_undo.append(func() -> void:
		if is_instance_valid(o):
			o.set(prop, was))
	o.set(prop, v)

## Changes one part of the scene; returns how many things it changed (tests check none is a miss).
func change(part: String) -> int:
	var before := _undo.size()
	if part.begins_with("hide:"):
		for n in _scene_nodes():
			for m: Node in [n] + n.find_children("*", "Node3D", true, false):
				if str(m.name) == part.trim_prefix("hide:"):
					_set_for_now(m, "visible", false)
	elif part.begins_with("flat:"):
		_flat(part.trim_prefix("flat:"))
	elif part.begins_with("off:"):
		for g: GeometryInstance3D in _drawn():
			if _uses(g, part.trim_prefix("off:")):
				_set_for_now(g, "visible", false)
	match part:
		"shade_off", "blobs_off":
			var n := get_tree().root.find_child("GroundShade" if part == "shade_off" else "GroundBlobs", true, false)
			if n:
				_set_for_now(n, "visible", false)
		"all_off":
			for n in _scene_nodes():
				_set_for_now(n, "visible", false)
		"sharp_edges":
			_set_for_now(get_viewport(), "msaa_3d", Viewport.MSAA_DISABLED)
		"foveation_off", "small_picture":
			var xr := XRServer.primary_interface
			if xr is OpenXRInterface and xr.is_initialized():
				if part == "foveation_off":
					_set_for_now(xr, "foveation_level", 0)
				else:
					_set_for_now(xr, "render_target_size_multiplier", 0.9)
	return _undo.size() - before

func _scene_nodes() -> Array:
	if scenery.is_valid():
		return scenery.call()
	return main.get_children().filter(func(n: Node) -> bool:
		return n is Node3D and not (n is GymWorld or n == player or n is Rig or n is Classmates))

## Everything drawn in the scene and the student's own pieces.
func _drawn() -> Array:
	var out := []
	for n: Node in _scene_nodes():
		out.append_array(n.find_children("*", "GeometryInstance3D", true, false))
		if n is GeometryInstance3D:
			out.append(n)
	return out.filter(func(g: Node) -> bool: return (g as GeometryInstance3D).visible)

func _materials_of(g: GeometryInstance3D) -> Array:
	if g.material_override:
		return [g.material_override]
	var out := []
	if g is MeshInstance3D and g.mesh:
		for i in (g as MeshInstance3D).get_surface_override_material_count():
			var m: Material = (g as MeshInstance3D).get_active_material(i)
			if m:
				out.append(m)
	return out

static func _is(m: Material, shader: String) -> bool:
	return m is ShaderMaterial and m.shader != null and m.shader.resource_path.ends_with(shader)

func _uses(g: GeometryInstance3D, shader: String) -> bool:
	return _materials_of(g).any(func(m: Material) -> bool: return _is(m, shader))

## Every surface drawn with `shader` drawn in one flat colour instead.
func _flat(shader: String) -> void:
	var plain := StandardMaterial3D.new()
	plain.albedo_color = Color(0.4, 0.38, 0.3)
	plain.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	for g: GeometryInstance3D in _drawn():
		if _uses(g, shader):
			_set_for_now(g, "material_override", plain)
