class_name JoinStill
extends RefCounted
## Joins a game's many small still pieces into a few meshes once its scenery is built, because a headset pays for every separate thing it
## draws. Nothing changes to look at: the same triangles, in the same places, in the same light. In one game this and a
## little tidying took a view from 296 separate drawings to 124.
##
##   JoinStill.join(room, [door, drawer], [lamp_glass])     at the end of Game.install_world
##       room: everything under it is joined. Then what moves or hides as one thing (each becomes a few meshes of its own that move with it),
##       and pieces somebody changes later, which stay as they are.
##
## THE TRAP: anything that moves, turns or hides later and isn't named here is stuck to the wall for good. Things to pick up, words and people
## are left alone by themselves.
##
## Pieces can be one mesh when they never move apart and their materials are the same but for the colour: each corner then carries its own.
## So give one texture atlas to many pieces, not one material each a picture of its own. See-through and skinned things are left alone,
## and so is a ShaderMaterial, unless its shader is named in `shaders` because it doesn't care which piece a corner belongs to.
## Pieces are joined only within CELL metres of each other, so what is behind somebody is still left out of their picture.

const CELL := 6.0

## File names of the game's own shaders whose pieces may be joined ("wall.gdshader"). It may not read the piece's own place, and it is
## joined only with pieces of the very same settings.
static var shaders: Array = []

class Pile:
	var mat: Material              # the first piece's
	var recolour := false          # each corner carries its colour
	var from: MeshInstance3D       # whose layers and shadow it takes
	var pieces := 0
	var at := PackedVector3Array()
	var n := PackedVector3Array()
	var tan := PackedFloat32Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()

static var _keys := {}             # a material -> what it has in common with others (only while joining)

## Joins everything under `top`. Returns how many pieces went in and how many meshes came out.
static func join(top: Node3D, apart: Array = [], leave: Array = [], cell := CELL) -> Array:
	var sums := [0, 0]
	for a: Node3D in apart:
		if is_instance_valid(a) and top.is_ancestor_of(a):
			var own := join(a, apart.filter(func(x): return x != a and a.is_ancestor_of(x)), leave, 0.0)
			sums = [sums[0] + own[0], sums[1] + own[1]]
	var found: Array[MeshInstance3D] = []
	_find(top, top, apart, leave, found)
	var piles := {}
	var of := {}                    # piece -> its piles
	for mi in found:
		var xf := _to(mi, top)
		var mid := xf * mi.mesh.get_aabb().get_center()
		var square := Vector2i((Vector2(mid.x, mid.z) / cell).floor()) if cell > 0.0 else Vector2i.ZERO
		of[mi] = []
		for s in mi.mesh.get_surface_count():
			var m := _material(mi, s)
			var key := [_key(m), mi.layers, mi.cast_shadow, square]
			if not piles.has(key):
				piles[key] = []
			piles[key].append([mi, s, xf, m])
			of[mi].append(key)
	# a piece goes only when every part of it does
	for mi: MeshInstance3D in of:
		if of[mi].any(func(k): return (piles[k] as Array).size() < 2):
			for k in of[mi]:
				piles[k] = (piles[k] as Array).filter(func(x): return x[0] != mi)
			of[mi] = []
	for key: Array in piles:
		if (piles[key] as Array).is_empty():
			continue
		var p := Pile.new()
		for x: Array in piles[key]:
			_add(p, x[0], x[1], x[2], x[3])
		var out := MeshInstance3D.new()
		out.name = "Joined"
		out.mesh = _mesh(p)
		out.material_override = p.mat
		if p.recolour:
			var m := p.mat.duplicate() as BaseMaterial3D
			m.albedo_color = Color.WHITE
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			out.material_override = m
		out.layers = p.from.layers
		out.cast_shadow = p.from.cast_shadow
		top.add_child(out, true)
		sums[1] += 1
	for i in range(found.size() - 1, -1, -1):     # the last ones are the deepest
		var mi := found[i]
		if (of[mi] as Array).is_empty():
			continue
		sums[0] += 1
		if mi.get_child_count() == 0 and mi != top and mi.get_script() == null:
			mi.free()
		else:
			mi.mesh = null
	_keys = {}
	return sums

static func _find(top: Node3D, n: Node, apart: Array, leave: Array, into: Array[MeshInstance3D]) -> void:
	if n in leave or n != top and (n in apart or n is Grabbable or n is TextBoard or n is Skeleton3D or n is Node3D and not (n as Node3D).visible):
		return
	var mi := n as MeshInstance3D
	if mi and mi.mesh and mi.mesh.get_surface_count() > 0 and mi.skin == null and mi.transparency == 0.0 and mi.material_overlay == null \
			and mi.visibility_range_begin == 0.0 and mi.visibility_range_end == 0.0 and not (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0) \
			and range(mi.mesh.get_surface_count()).all(func(s): return _triangles(mi.mesh, s) and _key(_material(mi, s)) != ""):
		into.append(mi)
	for c in n.get_children():
		_find(top, c, apart, leave, into)

static func _triangles(mesh: Mesh, s: int) -> bool:
	return (mesh as ArrayMesh).surface_get_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES if mesh is ArrayMesh else mesh is PrimitiveMesh and not mesh is PointMesh

static func _material(mi: MeshInstance3D, s: int) -> Material:
	return mi.material_override if mi.material_override else mi.get_active_material(s)

## Words that are the same for two materials whose pieces may be one mesh, or "" for one that has to stay.
static func _key(m: Material) -> String:
	if m == null or m.next_pass:
		return ""
	if _keys.has(m):
		return _keys[m]
	var b := m as BaseMaterial3D
	var out := ""
	if b:
		if b.transparency in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR] and b.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED \
				and not b.uv1_triplanar and not b.uv2_triplanar and not b.no_depth_test:
			out = _settings(b, [] if b.vertex_color_use_as_albedo else ["albedo_color"])
	elif m is ShaderMaterial and (m as ShaderMaterial).shader and (m as ShaderMaterial).shader.resource_path.get_file() in shaders:
		out = _settings(m, [])
	_keys[m] = out
	return out

static func _settings(m: Material, but: Array) -> String:
	var words := [m.get_class()]
	for p in m.get_property_list():
		if int(p.usage) & PROPERTY_USAGE_STORAGE and not str(p.name) in but and not str(p.name) in ["resource_name", "resource_path", "resource_scene_unique_id", "resource_local_to_scene", "script"]:
			var v: Variant = m.get(p.name)
			words.append("%s=%s" % [p.name, v.get_instance_id() if v is Object and v != null else var_to_str(v)])
	return "|".join(words)

static func _to(n: Node3D, top: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != top:
		xf = n.transform * xf
		n = n.get_parent() as Node3D
	return xf

static func _add(p: Pile, mi: MeshInstance3D, s: int, xf: Transform3D, m: Material) -> void:
	var b := m as BaseMaterial3D
	if p.mat == null:
		p.mat = m
		p.from = mi
		p.recolour = false
	var tint := Color.WHITE
	if b and not b.vertex_color_use_as_albedo:
		p.recolour = true
		tint = b.albedo_color
	p.pieces += 1
	var a := mi.mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var from := p.at.size()
	p.at.append_array(xf * v)
	var turn := xf.basis.inverse().transposed()     # right for a stretched piece too
	for x in (a[Mesh.ARRAY_NORMAL] as PackedVector3Array):
		p.n.append((turn * x).normalized())
	if a[Mesh.ARRAY_TANGENT] != null:
		var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
		var hand := signf(xf.basis.determinant())
		for i in range(0, t.size(), 4):
			var x := (xf.basis * Vector3(t[i], t[i + 1], t[i + 2])).normalized()
			p.tan.append_array([x.x, x.y, x.z, t[i + 3] * hand])
	else:
		for i in v.size():
			p.tan.append_array([1.0, 0.0, 0.0, 1.0])
	if a[Mesh.ARRAY_TEX_UV] != null:
		p.uv.append_array(a[Mesh.ARRAY_TEX_UV])
	else:
		p.uv.resize(from + v.size())
	if not p.recolour and a[Mesh.ARRAY_COLOR] != null:
		p.col.append_array(a[Mesh.ARRAY_COLOR])
	else:
		var all := PackedColorArray()
		all.resize(v.size())
		all.fill(tint)
		p.col.append_array(all)
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	if xf.basis.determinant() < 0.0:     # mirrored: the front of a triangle would be its back
		ix.reverse()
	var k := p.ix.size()
	p.ix.resize(k + ix.size())
	for i in ix.size():
		p.ix[k + i] = ix[i] + from

static func _mesh(p: Pile) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = p.at
	a[Mesh.ARRAY_NORMAL] = p.n
	var b := p.mat as BaseMaterial3D
	if b == null or b.normal_enabled:
		a[Mesh.ARRAY_TANGENT] = p.tan
	a[Mesh.ARRAY_TEX_UV] = p.uv
	a[Mesh.ARRAY_COLOR] = p.col
	a[Mesh.ARRAY_INDEX] = p.ix
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out
