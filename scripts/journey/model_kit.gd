class_name ModelKit
extends RefCounted
## Loads a game's models by path for the Journey kit: a GLB or a scene from the game's files, or one built in code
## ("make:<name>", from `makers`), for a first test before the real model is ready.
##
##   ModelKit.sheet = "res://assets/models/sheet.tres"        one colour sheet and one material for every model of the
##   ModelKit.sheet_dirs = ["res://assets/models/"]           game's own under these folders (the headset draws a whole
##                                                            scene of them with one texture)
##   var box := ModelKit.stand_on_base(model)                 its base at the parent's origin

static var sheet := ""
static var sheet_dirs: Array = []
static var makers := {}      # name -> Callable() -> Node3D; its parts list, if any, in the node's "parts" meta

static func clear() -> void:
	sheet = ""
	sheet_dirs = []
	makers = {}

## A model by path, or null if it isn't in the game.
static func load_any(path: String) -> Node3D:
	if path.begins_with("make:"):
		var f: Callable = makers.get(path.trim_prefix("make:"), Callable())
		return f.call() if f.is_valid() else null
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	var node := scene.instantiate() as Node3D if scene else null
	if node and sheet != "" and sheet_dirs.any(func(d: String) -> bool: return path.begins_with(d)):
		var mat: Material = load(sheet)
		for mi: MeshInstance3D in meshes(node):
			mi.material_override = mat
	return node

static func has(path: String) -> bool:
	return makers.has(path.trim_prefix("make:")) if path.begins_with("make:") else ResourceLoader.exists(path)

static func meshes(node: Node) -> Array:
	var out: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		out.append(node)
	return out

## The parts of a take-apart model: {"parts": [{"node", "label", "info", "explode": [x, y, z]}]}, from the file beside
## it (<name>.parts.json) or the "parts" meta of one built in code. Empty if it has none.
static func parts_of(path: String, node: Node = null) -> Dictionary:
	if node and node.has_meta("parts"):
		return {"parts": node.get_meta("parts")}
	var p := path.get_basename() + ".parts.json"
	if path.begins_with("make:") or not FileAccess.file_exists(p):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return parsed if parsed is Dictionary else {}

## The box round a model from its meshes (local, unscaled).
static func local_box(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in meshes(root):
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var b := xf * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

## Stands a model on its own base: its box's bottom middle at the parent's origin.
static func stand_on_base(model: Node3D) -> AABB:
	var box := local_box(model)
	model.position -= Vector3(box.get_center().x, box.position.y, box.get_center().z)
	return box
