class_name PartMotion
extends RefCounted
## Plays an animal's animation from a file of its own, <model>.anim.json beside the take-apart GLB: for every frame, each
## part's place and turn (docs/journey.md). Nothing is skinned: the parts stay separate nodes, so pulling apart works as before.
##
##   var mo := PartMotion.make(model_path, ta)     # null if the animal has no animation file
##   mo.update(delta, class_t, moving, path_speed, scale, hop_phase, held)   # every frame while it is together
##   mo.release()                                     # back to the built pose (before pulling apart)
##
## Which clip plays: walking along its path, the clip "use.move" at the pace that keeps its feet from sliding (the
## path's speed / the clip's ground speed); resting, the "use.rest" clips in turn; held in a hand, "use.held". A clip
## driven by "hop" plays once for each hop of the path. Changes of clip blend over BLEND_S. Each headset's own: the
## shared rules never read it, and the class clock keeps every copy in step.

const BLEND_S := 0.3
const REST_TURN_S := 7.0        # each rest clip plays this long before the next one
const MIN_RATE := 0.25
const MAX_RATE := 3.0

static var _cache := {}         # anim file path -> parsed clips (shared by every copy of that animal)

var nodes: Array[Node3D] = []
var rest_pos: Array[Vector3] = []
var rest_rot: Array[Quaternion] = []
var clips := {}                 # name -> {length, fps, moving, ground_speed, drive, n, frames: PackedFloat32Array}
var use := {}
var current := ""
var active := false
var _blend_from: Array = []     # [positions, rotations] when the clip changed
var _blend_t := 1.0
var _last_pos: Array[Vector3] = []
var _last_rot: Array[Quaternion] = []

static func file_for(model_path: String) -> String:
	return model_path.get_basename() + ".anim.json"

static func make(model_path: String, ta: TakeApart) -> PartMotion:
	if ta == null or ta.model == null:
		return null
	var data := _load(file_for(model_path))
	if data.is_empty():
		return null
	var mo := PartMotion.new()
	for n in data.nodes:
		var nd := ta.model.find_child(str(n), true, false) as Node3D
		mo.nodes.append(nd)
		mo.rest_pos.append(nd.position if nd else Vector3.ZERO)
		mo.rest_rot.append(nd.quaternion if nd else Quaternion.IDENTITY)
	mo.clips = data.clips
	mo.use = data.use
	return mo

static func _load(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]
	var out := {}
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			var clips := {}
			for name in parsed.clips:
				var c: Dictionary = parsed.clips[name]
				var flat := PackedFloat32Array()
				for row in c.frames:
					flat.append_array(PackedFloat32Array(row))
				clips[name] = {"length": float(c.length), "fps": float(c.fps), "moving": bool(c.moving),
					"ground_speed": float(c.ground_speed), "drive": str(c.get("drive", "time")),
					"n": (c.frames as Array).size(), "frames": flat}
			out = {"nodes": parsed.nodes, "clips": clips, "use": parsed.get("use", {})}
	_cache[path] = out
	return out

## The clip for this moment, or "" for none (the anaconda's "wave": its path bends it instead).
func pick(t: float, moving: bool, held: bool) -> String:
	if held:
		return str(use.get("held", ""))
	if moving:
		var m := str(use.get("move", ""))
		var alt := str(use.get("move_alt", ""))
		# a bird of prey or a bat glides now and then between flaps
		if alt != "" and clips.has(alt) and posmod(int(floorf(t / 2.5)), 3) == 2:
			return alt
		return m if clips.has(m) else ""
	var rest: Array = use.get("rest", [])
	if rest.is_empty():
		return ""
	return str(rest[posmod(int(floorf(t / REST_TURN_S)), rest.size())])

## Whether the clip now playing shows the bird's spread wings (in flight), not its folded ones.
func wings_open() -> bool:
	return active and (use.get("wings_open", []) as Array).has(current)

## One frame. t: class time (seconds); speed: the path's speed (gym metres a second); scale: the model's size in the
## gym; hop: 0 to 1 through the current hop of the path, or -1. Returns false when no clip plays (the caller moves it).
func update(delta: float, t: float, moving: bool, speed: float, scale: float, hop: float, held: bool) -> bool:
	var name := pick(t, moving, held)
	if name == "" or not clips.has(name):
		if active:
			release()
		return false
	var c: Dictionary = clips[name]
	if name != current:
		if active and not _last_pos.is_empty():
			_blend_from = [_last_pos.duplicate(), _last_rot.duplicate()]
			_blend_t = 0.0
		current = name
	active = true
	var length: float = c.length
	var ct := 0.0
	if str(c.drive) == "hop" and hop >= 0.0:
		ct = hop * length
	else:
		var rate := 1.0
		var gs: float = c.ground_speed
		if bool(c.moving) and gs > 0.0 and scale > 0.0:
			rate = clampf(speed / (gs * scale), MIN_RATE, MAX_RATE)
		ct = fposmod(t * rate, length)
	_apply(c, ct, delta)
	return true

func _apply(c: Dictionary, ct: float, delta: float) -> void:
	var n: int = c.n
	var f := ct * float(c.fps)
	var i0 := int(floorf(f)) % n
	var i1 := (i0 + 1) % n
	var u := f - floorf(f)
	var fr: PackedFloat32Array = c.frames
	var stride := nodes.size() * 7
	if _last_pos.size() != nodes.size():
		_last_pos.resize(nodes.size())
		_last_rot.resize(nodes.size())
	if _blend_t < 1.0:
		_blend_t = minf(_blend_t + delta / BLEND_S, 1.0)
	var b := smoothstep(0.0, 1.0, _blend_t)
	for k in nodes.size():
		var nd := nodes[k]
		if nd == null:
			continue
		var a := i0 * stride + k * 7
		var z := i1 * stride + k * 7
		var p := Vector3(fr[a], fr[a + 1], fr[a + 2]).lerp(Vector3(fr[z], fr[z + 1], fr[z + 2]), u)
		var q := Quaternion(fr[a + 3], fr[a + 4], fr[a + 5], fr[a + 6]).slerp(Quaternion(fr[z + 3], fr[z + 4], fr[z + 5], fr[z + 6]), u)
		if b < 1.0 and not _blend_from.is_empty():
			p = (_blend_from[0][k] as Vector3).lerp(p, b)
			q = (_blend_from[1][k] as Quaternion).slerp(q, b)
		nd.position = p
		nd.quaternion = q.normalized()
		_last_pos[k] = p
		_last_rot[k] = q

## Every part back to the model as built (the take-apart then moves the parts from there).
func release() -> void:
	for k in nodes.size():
		if nodes[k]:
			nodes[k].position = rest_pos[k]
			nodes[k].quaternion = rest_rot[k]
	active = false
	current = ""
	_last_pos.clear()
	_last_rot.clear()
	_blend_from = []
	_blend_t = 1.0

## The parts' places and turns at one moment of one clip, without touching the nodes (checks and tools).
func sample(name: String, ct: float) -> Array:
	var c: Dictionary = clips[name]
	var fr: PackedFloat32Array = c.frames
	var i := int(floorf(ct * float(c.fps))) % int(c.n)
	var stride := nodes.size() * 7
	var out: Array = []
	for k in nodes.size():
		var a := i * stride + k * 7
		out.append(Transform3D(Basis(Quaternion(fr[a + 3], fr[a + 4], fr[a + 5], fr[a + 6]).normalized()), Vector3(fr[a], fr[a + 1], fr[a + 2])))
	return out
