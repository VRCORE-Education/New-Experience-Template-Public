class_name ShaderWarmup
extends Node3D
## Graphics warm-up: compiles the shaders the game will draw before a student sees them, so the first sight of a
## new place, a new prop or a classmate's avatar never freezes the headset.
##
## Why: the Compatibility renderer builds a material's shader the first time something with it is drawn, and on a
## headset that build stops the picture. One game measured a scene change stall half a second with an
## empty shader cache (under 0.2 s after the warm-up), and another dropped to 18 fps for two seconds the
## moment it first drew its effects. Godot keeps what it built in user://shader_cache, so this
## matters most on the first launch after an install, which in a classroom is every new build.
##
## What it does: a few frames after the game has built its world, it puts one tiny copy (1 mm, below a pixel) of
## every distinct mesh layout and material in the game, hidden things included, just in front of the eyes, draws
## them for a few frames and lets them go. Under Core Launcher the headset is still behind its black start-up fade
## then. A copy is a real mesh, skinned if the original is, and a MultiMesh if the original is one, because each of
## those is a different shader to the graphics driver.
##
## main.gd adds it on every machine with a screen (--no-warmup leaves it out). A game:
##   - builds its scenes' scenery in Game.install_world, hidden if it likes: it is warmed at start;
##   - builds something later (a new scene's set, a prop that appears): ShaderWarmup.again() warms what is new;
##   - fades a node with GeometryInstance3D.transparency: add the node to the group ShaderWarmup.FADED, and its
##     see-through copies are warmed too (a faded opaque material is a different shader);
##   - has materials that sit on no node until they're needed: give the node a warm_materials() -> Array method
##     (and warm_mesh() -> Mesh for the mesh they go on, else a small quad), as Classmates does.
## Each time it prints "[warmup] N materials drawn once in M ms", which the headset log keeps.

const FADED := "warm_faded"
const AFTER_FRAMES := 4      # the world, the Player and the game's views build in their first frames
const KEEP_FRAMES := 3       # frames the copies stay up (the compiles happen on the first)
const MAX_COPIES := 600      # a cap, so a huge scene never puts thousands of copies up at once
const AHEAD := 0.4           # metres in front of the eyes
const SIZE := 0.001          # each copy's scale

static var inst: ShaderWarmup

var copies := 0              # copies drawn by the last warm (tests read it)
var total := 0               # distinct mesh layouts and materials warmed since the start
var warm_ms := 0.0
var _seen := {}
var _live: Array[GeometryInstance3D] = []
var _wait := AFTER_FRAMES
var _left := 0
var _started_us := 0

## Warms whatever is new since the last warm-up, a few frames from now (after a game builds something).
static func again() -> void:
	if inst and is_instance_valid(inst) and inst._left == 0:
		inst._wait = AFTER_FRAMES

## True until the copies are gone again: a screen with no fade of its own hides the picture meanwhile (RoomScreen).
static func busy() -> bool:
	return inst != null and is_instance_valid(inst) and (inst._wait > 0 or inst._left > 0)

func _enter_tree() -> void:
	inst = self

func _exit_tree() -> void:
	if inst == self:
		inst = null

func _process(_delta: float) -> void:
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			warm()
		return
	if _left > 0:
		_left -= 1
		_place()   # follow the head while it lasts
		if _left == 0:
			for c in _live:
				c.queue_free()
			_live.clear()
			warm_ms = (Time.get_ticks_usec() - _started_us) / 1000.0
			if copies > 0:
				print("[warmup] %d materials drawn once in %.0f ms (%d since the start); %d ms after launch" % [copies, warm_ms, total, Time.get_ticks_msec()])

## Puts up a copy of everything not warmed yet. Returns how many.
func warm() -> int:
	_started_us = Time.get_ticks_usec()
	copies = 0
	var root := get_tree().root
	var faded := {}
	for n in get_tree().get_nodes_in_group(FADED):
		faded[n] = true
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		if _live.size() >= MAX_COPIES:
			break
		if n == self or is_ancestor_of(n) or n is Label3D or n is Sprite3D:
			continue   # labels and sprites share a few built-in shaders that the first frames draw anyway
		var g := n as GeometryInstance3D
		_add(_copy_of(g, ""), g)
		if _is_faded(g, faded):
			var c := _copy_of(g, "fade|")
			if c:
				c.transparency = 0.5
			_add(c, g)
	for n in root.find_children("*", "Node", true, false):
		if _live.size() >= MAX_COPIES:
			break
		if n.has_method("warm_materials"):
			var mesh: Mesh = n.call("warm_mesh") if n.has_method("warm_mesh") else null
			for m in n.call("warm_materials"):
				_add(_material_copy(m as Material, mesh, n is MultiMeshInstance3D or n.has_method("warm_mesh")), null)
	copies = _live.size()
	total += copies
	_place()
	_left = KEEP_FRAMES if copies > 0 else 0
	if copies == 0:
		warm_ms = 0.0
	return copies

func _add(c: GeometryInstance3D, from: GeometryInstance3D) -> void:
	if c == null:
		return
	c.scale = Vector3.ONE * SIZE
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.extra_cull_margin = 0.0
	if from:
		c.layers = from.layers
		c.material_overlay = from.material_overlay   # the x-ray pass on classmates and grabbables
	add_child(c)
	if c.has_meta("warm_emit"):
		c.set("emitting", true)   # started once it is in the tree: emitting outside it is an error per emitter
	_live.append(c)

func _is_faded(n: Node, faded: Dictionary) -> bool:
	var p := n
	while p:
		if faded.has(p):
			return true
		p = p.get_parent()
	return false

func _copy_of(g: GeometryInstance3D, tag: String) -> GeometryInstance3D:
	if g is CPUParticles3D or g is GPUParticles3D:
		# particles: a copy of the emitter itself, sending out a single particle
		var pm: Mesh = (g as CPUParticles3D).mesh if g is CPUParticles3D else (g as GPUParticles3D).draw_pass_1
		var key := tag + "p|%s|%s|%s" % [g.get_class(), _key(pm, g.material_override, null) if pm else "-", _overlay(g)]
		if not _claim(key):
			return null
		var p := g.duplicate(0) as GeometryInstance3D
		p.set("emitting", false)
		p.set("amount", 1)
		p.set("preprocess", 0.5)
		p.transform = Transform3D.IDENTITY
		p.set_meta("warm_emit", true)
		return p
	if g is MeshInstance3D:
		var mi := g as MeshInstance3D
		if mi.mesh == null:
			return null
		# a skinned mesh (a guide, an avatar) is a skinned shader: the copy borrows the original's skin and
		# skeleton, so it draws skinned too
		var skel: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.skin != null else null
		if mi.skin != null and skel == null:
			return null
		var key := tag + ("skin|" if skel else "") + _key(mi.mesh, g.material_override, mi) + _overlay(g)
		if not _claim(key):
			return null
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		if skel:
			c.skin = mi.skin
			c.skeleton = skel.get_path()   # absolute: the copy lives under the warm-up node
		c.material_override = g.material_override
		for i in mi.get_surface_override_material_count():
			c.set_surface_override_material(i, mi.get_surface_override_material(i))
		return c
	if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh and (g as MultiMeshInstance3D).multimesh.mesh:
		var src := (g as MultiMeshInstance3D).multimesh
		var key := tag + "mm|%d|%s|%s|%s%s" % [src.transform_format, src.use_colors, src.use_custom_data, _key(src.mesh, g.material_override, null), _overlay(g)]
		if not _claim(key):
			return null
		var c := MultiMeshInstance3D.new()
		c.multimesh = _one(src.mesh, src.transform_format, src.use_colors, src.use_custom_data)
		c.material_override = g.material_override
		return c
	return null

## A material that sits on no node yet (warm_materials()): on its mesh, as a MultiMesh if it is drawn as one.
func _material_copy(m: Material, mesh: Mesh, multi: bool) -> GeometryInstance3D:
	if m == null:
		return null
	if mesh == null:
		var q := QuadMesh.new()
		q.size = Vector2(0.1, 0.1)
		mesh = q
	var fmt := (mesh as ArrayMesh).surface_get_format(0) if mesh is ArrayMesh and mesh.get_surface_count() > 0 else 0
	if not _claim("wm|%d|%d|%s" % [m.get_rid().get_id(), fmt, multi]):
		return null
	var c: GeometryInstance3D
	if multi:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _one(mesh, MultiMesh.TRANSFORM_3D, true, true)
		c = mmi
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		c = mi
	c.material_override = m
	return c

func _one(mesh: Mesh, fmt: MultiMesh.TransformFormat, colors: bool, custom: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = fmt
	mm.use_colors = colors
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = 1
	if fmt == MultiMesh.TRANSFORM_3D:
		mm.set_instance_transform(0, Transform3D.IDENTITY)
	else:
		mm.set_instance_transform_2d(0, Transform2D.IDENTITY)
	if colors:
		mm.set_instance_color(0, Color.WHITE)
	return mm

func _claim(key: String) -> bool:
	if _seen.has(key):
		return false
	_seen[key] = true
	return true

## What makes a different shader: each surface's material and vertex layout.
func _key(mesh: Mesh, override: Material, mi: MeshInstance3D) -> String:
	var parts := PackedStringArray()
	for i in mesh.get_surface_count():
		var m: Material = override
		if m == null and mi and i < mi.get_surface_override_material_count():
			m = mi.get_surface_override_material(i)
		if m == null:
			m = mesh.surface_get_material(i)
		var fmt := (mesh as ArrayMesh).surface_get_format(i) if mesh is ArrayMesh else 0
		parts.append("%d:%d" % [m.get_rid().get_id() if m else 0, fmt])
	return ",".join(parts)

func _overlay(g: GeometryInstance3D) -> String:
	return "|o%d" % g.material_overlay.get_rid().get_id() if g.material_overlay else ""

func _place() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var xf := cam.global_transform
	global_transform = Transform3D(xf.basis, xf.origin - xf.basis.z * AHEAD)
