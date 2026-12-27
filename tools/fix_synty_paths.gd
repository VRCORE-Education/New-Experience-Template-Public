extends SceneTree
## godot --headless --path . -s tools/fix_synty_paths.gd [-- --dry]
##
## Synty's Godot packs reference their files as both res://Assets/Synty/... and res://assets/Synty/... . Windows
## doesn't mind, but Android (the headset) and Linux (cloud sessions) are case-sensitive, so every reference has to
## match the folder on disk: res://assets/Synty/. After unzipping a pack into assets/Synty/, run this once, then
## import (`godot --headless --import`), then run it again for step 3, which needs the textures imported. It fixes:
##   0. the read-only flag every file comes out of Synty's zip with: Godot can't rewrite a read-only .import file,
##      says "Safe save failed ... antivirus", and keeps pointing at the wrong imported files;
##   1. text files (.tscn, .tres, .import, .gdshader): a plain replace;
##   2. uncompressed binary files: the same bytes, same length ("Assets" and "assets" are both six letters);
##   3. compressed binary resources, which hide their paths: loaded, every reference swapped for the right file, saved.
## --dry only reports. Prints what it changed; safe to run again.

const ROOT := "res://assets/Synty"
const WRONG := "res://Assets/Synty/"
const RIGHT := "res://assets/Synty/"
const TEXT := ["tscn", "tres", "import", "gdshader", "uidren", "depren"]
const RESOURCES := ["res", "material", "mesh", "scn"]

var dry := false
var counts := {"read_only": 0, "text": 0, "binary": 0, "resaved": 0, "left": 0}

func _initialize() -> void:
	dry = "--dry" in OS.get_cmdline_user_args()
	var files: Array[String] = []
	_walk(ROOT, files)
	print("[synty] %d files under %s%s" % [files.size(), ROOT, " (dry run)" if dry else ""])
	for f in files:
		if FileAccess.get_read_only_attribute(f):
			counts.read_only += 1
			if not dry:
				FileAccess.set_read_only_attribute(f, false)
	if counts.read_only > 0:
		print("[synty] %d files were read-only%s: if Godot imported them like that, delete .godot and import again" % [counts.read_only, "" if dry else " (cleared)"])
	for f in files:
		var ext := f.get_extension().to_lower()
		if ext in TEXT:
			_fix_text(f)
		else:
			_fix_bytes(f)
	for f in files:
		if f.get_extension().to_lower() in RESOURCES:
			_fix_resource(f)
	print("[synty] text files %d, binary files %d, resources re-saved %d, still wrong %d" % [counts.text, counts.binary, counts.resaved, counts.left])
	quit(0 if counts.left == 0 else 1)

func _walk(dir: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for sub in d.get_directories():
		_walk(dir.path_join(sub), out)
	for f in d.get_files():
		out.append(dir.path_join(f))

func _fix_text(path: String) -> void:
	var s := FileAccess.get_file_as_string(path)
	if not s.contains(WRONG):
		return
	counts.text += 1
	if not dry:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(s.replace(WRONG, RIGHT))

func _fix_bytes(path: String) -> void:
	var b := FileAccess.get_file_as_bytes(path)
	var wrong := WRONG.to_utf8_buffer()
	var i := _find(b, wrong, 0)
	if i < 0:
		return
	counts.binary += 1
	if dry:
		return
	var right := RIGHT.to_utf8_buffer()
	while i >= 0:
		for k in right.size():
			b[i + k] = right[k]
		i = _find(b, wrong, i + wrong.size())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(b)

static func _find(hay: PackedByteArray, needle: PackedByteArray, from: int) -> int:
	var first := needle[0]
	var i := hay.find(first, from)
	while i >= 0 and i + needle.size() <= hay.size():
		if hay.slice(i, i + needle.size()) == needle:
			return i
		i = hay.find(first, i + 1)
	return -1

# A compressed resource: ask Godot what it depends on; if any of it is spelled wrong, load it, point every reference
# at the right file and save it again (still compressed, the way it came).
func _fix_resource(path: String) -> void:
	var bad := false
	for dep in ResourceLoader.get_dependencies(path):
		if str(dep).contains(WRONG):
			bad = true
	if not bad:
		return
	if dry:
		print("[synty] would re-save ", path)
		counts.resaved += 1
		return
	var res := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	if res == null:
		push_error("[synty] could not load " + path)
		counts.left += 1
		return
	_fix_refs(res, 0)
	var err := ResourceSaver.save(res, path, ResourceSaver.FLAG_COMPRESS)
	counts.resaved += 1
	for dep in ResourceLoader.get_dependencies(path):
		if str(dep).contains(WRONG):
			push_error("[synty] still wrong after re-saving %s: %s" % [path, dep])
			counts.left += 1
	if err != OK:
		push_error("[synty] could not save %s (%s)" % [path, error_string(err)])
		counts.left += 1

func _right(r: Resource) -> Resource:
	if r != null and r.resource_path.begins_with(WRONG):
		var p := RIGHT + r.resource_path.trim_prefix(WRONG)
		return load(p) if ResourceLoader.exists(p) else r
	return r

# Every Resource-valued property, a mesh's surface materials, and embedded resources, a few levels deep.
func _fix_refs(res: Resource, depth: int) -> void:
	if res == null or depth > 4:
		return
	if res is Mesh:
		var m := res as Mesh
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i)
			var fixed := _right(mat)
			if fixed != mat:
				m.surface_set_material(i, fixed)
			elif mat and (mat.resource_path == "" or mat.resource_path.contains("::")):
				_fix_refs(mat, depth + 1)
	for p in res.get_property_list():
		if not (int(p.usage) & PROPERTY_USAGE_STORAGE):
			continue
		var v: Variant = res.get(p.name)
		if v is Resource:
			var fixed := _right(v)
			if fixed != v:
				res.set(p.name, fixed)
			elif (v as Resource).resource_path == "" or (v as Resource).resource_path.contains("::"):
				_fix_refs(v, depth + 1)
	if res is ShaderMaterial:
		var sm := res as ShaderMaterial
		for u in sm.shader.get_shader_uniform_list() if sm.shader else []:
			var tv: Variant = sm.get_shader_parameter(u.name)
			if tv is Resource:
				var fixed := _right(tv)
				if fixed != tv:
					sm.set_shader_parameter(u.name, fixed)
