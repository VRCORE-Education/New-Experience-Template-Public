extends SceneTree
## Close-up pictures of every textured thing in one scene, at a child's eye height, for checking textures by eye
## (made for the 24 Nov 2026 texture shrink: run it before and after a size change and compare the pictures).
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 640x480 \
##       -s tools/texture_check.gd -- --role=local --space=gym --scene=market --out=build/texcheck/market
##
## Runs the real game, waits for the scene to build, then for each different mesh that shows a texture (one picture
## per mesh, its nearest copy to the middle of the gym) films it alone, from 1.2 m up and close enough to fill the
## picture, from the side that faces the middle of the gym. Pictures go to <out>/<n>_<mesh>.png and a list
## to <out>/list.txt (picture, mesh, the textures it uses).

const EYE := 1.2      # a child's eye height, metres
const LAYER := 1 << 19

var _main: Node
var _out := "build/texcheck"
var _wait := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	change_scene_to_file("res://scenes/main.tscn")
	process_frame.connect(_tick)

func _tick() -> void:
	if _main == null:
		_main = root.get_node_or_null("Main")
		if _main == null or _main.get("sim") == null:
			_main = null
			return
	_wait += 1
	if _wait == 90:   # let the scene build and the people settle
		process_frame.disconnect(_tick)
		_run.call_deferred()

func _run() -> void:
	var fac: Node = _main.get("facilitator")
	if fac and fac.get("_panel"):
		(fac.get("_panel") as Control).visible = false
	DirAccess.make_dir_recursive_absolute(_out)
	var best := {}   # mesh key -> [MeshInstance3D, distance to the middle, textures]
	for n in _main.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		var tex := _textures(m)
		if tex.is_empty():
			continue
		var key := m.mesh.resource_path if m.mesh.resource_path != "" else "%s#%d" % [m.name, m.mesh.get_rid().get_id()]
		var d := Vector2(m.global_position.x, m.global_position.z).length()
		if not best.has(key) or d < float(best[key][1]):
			best[key] = [m, d, tex]
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.far = 500.0
	cam.cull_mask = LAYER
	root.add_child(cam)
	cam.make_current()
	var lines := PackedStringArray()
	var keys := best.keys()
	keys.sort()
	var i := 0
	for key: String in keys:
		var m: MeshInstance3D = best[key][0]
		var box := m.global_transform * m.get_aabb()
		var c := box.get_center()
		var r := maxf(box.size.length() * 0.5, 0.15)
		var dist := r / tan(deg_to_rad(cam.fov * 0.5)) * 0.8
		var dir := Vector3(-c.x, 0, -c.z)
		if dir.length() < 0.5:
			dir = Vector3(0, 0, 1)
		dir = dir.normalized()
		var at := c + dir * dist
		at.y = maxf(EYE, c.y - dist * 0.5) if dist > 2.0 else EYE
		var old := m.layers
		m.layers = LAYER
		cam.look_at_from_position(at, c)
		for f in 3:
			await process_frame
		var name := "%03d_%s" % [i, key.get_file().get_basename().replace("#", "_")]
		root.get_texture().get_image().save_png("%s/%s.png" % [_out, name])
		m.layers = old
		lines.append("%s\t%s\t%s" % [name, key, ",".join(best[key][2])])
		i += 1
	var f := FileAccess.open(_out + "/list.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	print("[texcheck] %d pictures in %s" % [i, _out])
	quit()

## The texture files a mesh shows, from its override, surface override and mesh materials.
func _textures(m: MeshInstance3D) -> PackedStringArray:
	var out := PackedStringArray()
	var mats: Array = [m.material_override]
	for s in m.mesh.get_surface_count():
		mats.append(m.get_surface_override_material(s))
		mats.append(m.mesh.surface_get_material(s))
	for mat in mats:
		if mat is BaseMaterial3D:
			for p in ["albedo_texture", "emission_texture", "normal_texture"]:
				var t: Texture2D = mat.get(p)
				if t and t.resource_path != "" and not t.resource_path.get_file() in out:
					out.append(t.resource_path.get_file())
		elif mat is ShaderMaterial:
			for u in (mat as ShaderMaterial).shader.get_shader_uniform_list() if mat.shader else []:
				var t = mat.get_shader_parameter(u["name"])
				if t is Texture2D and t.resource_path != "" and not t.resource_path.get_file() in out:
					out.append(t.resource_path.get_file())
	return out
