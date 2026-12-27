class_name GroundShade
extends RefCounted
## Each place's soft ground shadows, baked once: the headsets get no real-time shadows, so each place is drawn once from its sun into a small black and white
## picture, blurred for soft edges, and laid over the place's ground as shade.
##
## How: the place's still pieces are drawn from the sun (an orthographic camera along it) into the picture: white
## where the first thing the sunlight meets casts, black where it meets the ground. A copy of the place's flat ground
## (every triangle lying flat at ground level inside the picture) is drawn over the ground with a material that looks
## up its own point in the picture and multiplies the ground by the place's shade colour there: one texture read a
## pixel, worked out in world space, so it is stable as the head turns. One draw a place, nothing per frame on the CPU.
##
## The bake never changes a piece the student sees: it draws stand-ins that share the pieces' meshes, on a layer only
## its own camera sees. JourneyPlay bakes the place ahead while the student is still in the place before (nothing
## is built in the frame they step through a door), and a place reached another way (the
## teacher's jump) bakes on arrival and fades in. A game with one scene calls show() once its scenery is built.
##
## Left out of the picture: Grabbables (animals and pieces: they move; GroundBlobs gives them soft blobs), anything
## skinned, labels and sprites, particles, see-through materials, and anything with the "no_shade" meta. Without a
## renderer (the headless tests) nothing is baked. A hallway gets none: its walls grow and its light moves as the
## student walks, so a picture baked once would show shadows of things no longer there.

const SPAN := 64.0                # metres of ground the shade covers round the gym's middle
const SIZE := 1024                # pixels across the picture (6 cm a pixel; about 1.3 MB a place with its mipmaps)
const FAR := 200.0                # how far along the sun the camera sees, in metres
const LAYER := 1 << 19            # the visual layer the bake draws (nothing else uses it)
const LOW := 0.15                 # a triangle no higher than this (gym frame, metres) and
const DEEP := -0.6                # no lower than this,
const FLAT := 0.85                # facing up at least this much, is ground
const SOFT := 2.0                 # the blur's reach, in pixels of the picture
const FADE_IN := 1.5              # seconds the shade takes to appear when it was baked on arrival
const VERTS_A_FRAME := 60000      # vertices looked at a frame while gathering the ground

static var _cache := {}           # place -> {"copy": MeshInstance3D, "mat": ShaderMaterial}
static var _holder: Node3D
static var _shown := -1
static var _shade := Color.WHITE
static var _strength := 1.0
static var _busy := false
static var _pending: Array = []   # places being baked or waiting their turn
static var _shader: Shader

static var off := false           # true: no baked shade at all (pictures for comparing)

static func can_render() -> bool:
	return not off and DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_driver_name() != "dummy"

## Show place's shade (baking it first, then fading it in, if it is not ready yet).
static func show(place: int, world: Node3D, sun: Basis) -> void:
	_shown = place
	for k in _cache:
		var c: MeshInstance3D = _cache[k].copy
		if is_instance_valid(c):
			c.visible = k == place
	if _cache.has(place) or world == null or not can_render():
		_set_mat()
		return
	_strength = 0.0
	_set_mat()
	await prepare(place, world, sun)
	if _shown == place and _cache.has(place):
		(_cache[place].copy as Node3D).visible = true
		_fade_in(place)

## Bake place's shade now if it is not baked yet (the place ahead, while the student is still in the place before).
## One bake at a time; a second ask waits its turn.
static func prepare(place: int, world: Node3D, sun: Basis) -> void:
	if _cache.has(place) or world == null or not can_render() or not world.is_inside_tree():
		return
	var tree := world.get_tree()
	if place in _pending:
		while place in _pending and is_instance_valid(world):
			await tree.process_frame
		return
	_pending.append(place)
	while _busy:
		await tree.process_frame
	_busy = true
	if is_instance_valid(world) and not _cache.has(place):
		await _bake(place, world, sun)
	_busy = false
	_pending.erase(place)

## The light's shade colour now (SceneLight sets it with the mood: night or mist makes it faint).
static func set_tint(shade: Color) -> void:
	_shade = shade
	_set_mat()

static func baked(place: int) -> bool:
	return _cache.has(place)

static func clear() -> void:
	_cache.clear()
	_pending.clear()
	_holder = null
	_shown = -1
	_busy = false

static func _set_mat() -> void:
	if not _cache.has(_shown):
		return
	var m: ShaderMaterial = _cache[_shown].mat
	m.set_shader_parameter("shade", Color.WHITE.lerp(_shade, _strength))

static func _fade_in(place: int) -> void:
	var tree := _holder.get_tree() if _holder and _holder.is_inside_tree() else null
	if tree == null:
		_strength = 1.0
		_set_mat()
		return
	var t := 0.0
	while t < FADE_IN and _shown == place and is_instance_valid(_holder):
		await tree.process_frame
		t += tree.root.get_process_delta_time()
		_strength = smoothstep(0.0, 1.0, t / FADE_IN)
		_set_mat()
	_strength = 1.0
	_set_mat()

# ------------------------------------------------------------------ the bake
static func _bake(place: int, world: Node3D, sun: Basis) -> void:
	if world == null or not world.is_inside_tree():
		return
	var tree := world.get_tree()
	var main := world.get_parent() as Node3D
	if _holder == null or not is_instance_valid(_holder):
		_holder = Node3D.new()
		_holder.name = "GroundShade"
		main.add_child(_holder)
	for c in tree.root.find_children("*", "Camera3D", true, false):   # every other camera leaves the bake's layer alone
		(c as Camera3D).cull_mask &= ~LAYER
	var light_view := Transform3D(sun, sun.z * (FAR * 0.5)).affine_inverse()
	# 1. the casters and the ground (flat triangles at ground level inside the picture), a few pieces a frame
	var pieces: Array = []
	for g in world.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if _drawn_in(gi, world) and _casts(gi, world):
			pieces.append(gi)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var looked := 0
	for gi: GeometryInstance3D in pieces:
		if not (gi is MeshInstance3D) or not is_instance_valid(gi):
			continue
		looked += _ground_of(gi as MeshInstance3D, light_view, verts, norms)
		if looked > VERTS_A_FRAME:
			looked = 0
			await tree.process_frame
			if not is_instance_valid(world):
				return
	if verts.is_empty():
		return
	var am := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# 2. the picture: stand-ins of every caster in white, the ground copy in black, on the bake's layer only
	var bake := Node3D.new()
	bake.name = "Bake"
	_holder.add_child(bake)
	var white := _flat(Color.WHITE)
	for gi: GeometryInstance3D in pieces:
		if not is_instance_valid(gi) or not gi.is_inside_tree():
			continue
		var s: GeometryInstance3D
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
			var m := MeshInstance3D.new()
			m.mesh = gi.get_meta("shade_mesh", (gi as MeshInstance3D).mesh)   # a crown drawn with only its seen leaves
			s = m
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			var mm := MultiMeshInstance3D.new()
			mm.multimesh = (gi as MultiMeshInstance3D).multimesh
			s = mm
		else:
			continue
		s.layers = LAYER
		s.material_override = _cutout(gi, white)
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bake.add_child(s)
		s.global_transform = gi.global_transform
	var under := MeshInstance3D.new()
	under.mesh = am
	under.layers = LAYER
	under.material_override = _flat(Color.BLACK, 0.015)   # lifted a little, so it wins over the pieces' own ground
	bake.add_child(under)
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.own_world_3d = false
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = SPAN
	cam.near = 0.05
	cam.far = FAR
	cam.cull_mask = LAYER
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK        # open sky: never in shade
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.fog_enabled = false
	cam.environment = env
	vp.add_child(cam)
	_holder.add_child(vp)
	cam.global_transform = light_view.affine_inverse()
	var blur := SubViewport.new()   # the blur: a 2D pass over the picture, drawn once after it
	blur.size = vp.size
	blur.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := TextureRect.new()
	rect.texture = vp.get_texture()
	rect.size = Vector2(vp.size)
	var bm := ShaderMaterial.new()
	bm.shader = _blur_shader()
	bm.set_shader_parameter("reach", SOFT / float(SIZE))
	rect.material = bm
	blur.add_child(rect)
	_holder.add_child(blur)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	blur.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	bake.queue_free()
	var img := blur.get_texture().get_image()   # read back once and kept as a one-byte texture with mipmaps
	vp.remove_child(cam)
	cam.queue_free()
	rect.texture = null
	vp.queue_free()
	blur.queue_free()
	if img == null or img.is_empty() or not is_instance_valid(world):
		return
	img.convert(Image.FORMAT_L8)
	img.generate_mipmaps()
	if OS.has_environment("SHADE_DUMP"):   # the picture, for checking the bake (tools)
		img.save_png(OS.get_environment("SHADE_DUMP").path_join("shade_%d.png" % place))
	var mat := ShaderMaterial.new()
	mat.shader = _shade_shader()
	mat.set_shader_parameter("mask", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("light_view", Projection(light_view))
	mat.set_shader_parameter("span", SPAN)
	mat.set_shader_parameter("shade", Color.WHITE)
	mat.render_priority = -1   # before the glows painted on the ground (light pools, a fire), so they stay bright
	var copy := MeshInstance3D.new()
	copy.name = "Shade%d" % place
	copy.mesh = am
	copy.material_override = mat
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	copy.set_meta("no_shade", true)
	copy.visible = _shown == place
	_holder.add_child(copy)
	_cache[place] = {"copy": copy, "mat": mat}
	_set_mat()

## True when gi is drawn as part of its place, whether or not the place itself is showing now.
static func _drawn_in(gi: Node, world: Node) -> bool:
	var n := gi
	while n and n != world:
		if n is Node3D and not (n as Node3D).visible:
			return false
		n = n.get_parent()
	return n == world

## The flat, ground-level triangles of mi that reach into the picture, in the gym's frame. Returns vertices looked at.
static func _ground_of(mi: MeshInstance3D, light_view: Transform3D, verts: PackedVector3Array, norms: PackedVector3Array) -> int:
	var mesh := mi.mesh
	if mesh == null:
		return 0
	var box := mi.global_transform * mi.get_aabb()
	if box.position.y > LOW or box.end.y < DEEP:
		return 0
	var xf := mi.global_transform
	var lim := SPAN * 0.5
	var n := 0
	for si in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		if _see_through(mi.get_active_material(si)):
			continue
		var arr := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		n += v.size()
		var ix: Variant = arr[Mesh.ARRAY_INDEX]
		var tri: PackedInt32Array = ix if ix != null and (ix as PackedInt32Array).size() > 0 else PackedInt32Array(range(v.size()))
		for k in range(0, tri.size() - 2, 3):
			var a := xf * v[tri[k]]
			if a.y > LOW or a.y < DEEP:
				continue
			var b := xf * v[tri[k + 1]]
			var c := xf * v[tri[k + 2]]
			if b.y > LOW or c.y > LOW or b.y < DEEP or c.y < DEEP:
				continue
			var nrm := (b - a).cross(c - a)
			if nrm.length_squared() < 1e-10:
				continue
			nrm = nrm.normalized()
			if nrm.y < FLAT:
				nrm = -nrm
				if nrm.y < FLAT:
					continue
			# kept when the triangle reaches into the picture at all (a ground plane far bigger than it has its
			# corners all outside, and still covers it)
			var qa := light_view * a
			var qb := light_view * b
			var qc := light_view * c
			if maxf(qa.x, maxf(qb.x, qc.x)) < -lim or minf(qa.x, minf(qb.x, qc.x)) > lim \
					or maxf(qa.y, maxf(qb.y, qc.y)) < -lim or minf(qa.y, minf(qb.y, qc.y)) > lim:
				continue
			if (b - a).cross(c - a).y > 0.0:   # Godot draws clockwise triangles as front faces: keep the one facing up
				verts.append(a); verts.append(c); verts.append(b)
			else:
				verts.append(a); verts.append(b); verts.append(c)
			norms.append(nrm); norms.append(nrm); norms.append(nrm)
	return n

## True for a piece that should cast into the picture: still, and not an animal, a piece to pick up or a person.
static func _casts(gi: GeometryInstance3D, world: Node) -> bool:
	if gi is Label3D or gi is SpriteBase3D or gi is GPUParticles3D or gi is CPUParticles3D:
		return false
	if gi is MeshInstance3D and ((gi as MeshInstance3D).skin != null or gi.get_parent() is Skeleton3D):
		return false
	var n: Node = gi
	while n and n != world:
		if n.has_meta("no_shade") or n is Skeleton3D or n is Grabbable or n is TextBoard:
			return false
		n = n.get_parent()
	if gi is MeshInstance3D:
		var mi := gi as MeshInstance3D
		if mi.mesh == null:
			return false
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if (_see_through(m) and not _scissor(m)) or _unlit_glow(m):
				return false   # glass, water and painted glows would cast as solid sheets
	return true

static func _see_through(m: Material) -> bool:
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		return b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or b.blend_mode != BaseMaterial3D.BLEND_MODE_MIX
	return false

## A shader that paints light or mist (door glow, light beams): never a caster.
static func _unlit_glow(m: Material) -> bool:
	if m is ShaderMaterial and (m as ShaderMaterial).shader:
		var code := (m as ShaderMaterial).shader.code
		return code.contains("blend_add") or (code.contains("depth_draw_never") and code.contains("unshaded"))
	return false

static func _scissor(m: Material) -> bool:
	return m is BaseMaterial3D and (m as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR

static var _cutouts := {}
## The white material for a stand-in: a leaf card keeps its cut-out (alpha scissor), the rest is plain white.
static func _cutout(gi: GeometryInstance3D, white: Material) -> Material:
	if not (gi is MeshInstance3D) or (gi as MeshInstance3D).mesh == null:
		return white
	var m := (gi as MeshInstance3D).get_active_material(0)
	if not _scissor(m):
		return white
	var b := m as BaseMaterial3D
	var key := b.albedo_texture.get_rid() if b.albedo_texture else RID()
	if not _cutouts.has(key):
		var w := _flat(Color.WHITE)
		w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		w.alpha_scissor_threshold = b.alpha_scissor_threshold
		w.albedo_texture = b.albedo_texture
		w.uv1_scale = b.uv1_scale
		w.uv1_offset = b.uv1_offset
		_cutouts[key] = w
	return _cutouts[key]

static func _flat(c: Color, lift := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	m.disable_fog = true
	if lift > 0.0:
		m.grow = true
		m.grow_amount = lift
	return m

static func _blur_shader() -> Shader:
	var s := Shader.new()
	s.code = """shader_type canvas_item;
uniform float reach = 0.002;
void fragment() {
	float sum = 0.0;
	float wsum = 0.0;
	for (int y = -3; y <= 3; y++) {
		for (int x = -3; x <= 3; x++) {
			vec2 o = vec2(float(x), float(y)) / 3.0;
			float w = exp(-dot(o, o) * 2.0);
			sum += texture(TEXTURE, UV + o * reach).r * w;
			wsum += w;
		}
	}
	COLOR = vec4(vec3(sum / wsum), 1.0);
}
"""
	return s

static func _shade_shader() -> Shader:
	if _shader:
		return _shader
	_shader = Shader.new()
	# multiplies what is under it: 1 in the sun, `shade` where the picture says something stands between it and the
	# sun. The picture's edge, and the far end of the shade, fade out, never a line.
	_shader.code = """shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
uniform sampler2D mask : filter_linear_mipmap, repeat_disable;
uniform mat4 light_view;
uniform float span = 64.0;
uniform vec3 shade : source_color = vec3(1.0);
varying vec3 wp;
void vertex() {
	VERTEX += NORMAL * 0.004;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 lp = (light_view * vec4(wp, 1.0)).xyz;
	vec2 uv = vec2(lp.x / span + 0.5, 0.5 - lp.y / span);
	vec2 e = min(uv, 1.0 - uv);
	float fade = 1.0 - smoothstep(span * 0.32, span * 0.5, length(wp.xz));
	float edge = clamp(min(e.x, e.y) * 12.0, 0.0, 1.0) * fade;
	float s = texture(mask, clamp(uv, 0.0, 1.0)).r * edge;
	ALBEDO = mix(vec3(1.0), shade, s);
}
"""
	return _shader
