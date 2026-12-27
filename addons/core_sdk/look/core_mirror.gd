class_name CoreMirror
extends Node3D
## The look picker: a "mirror" the student stands in front of, with one row per
## choice, Randomise and Done buttons, and a countdown. When the student taps
## Done or the time runs out, the look is saved with Core.set_avatar() and
## `finished` fires.
##
## The mirror is not a second camera (that would double the GPU cost). It is the
## game's own avatar, built by `build_preview`, standing behind the glass facing
## the student and copying their head and hands as a reflection would.
##
## Use:
##   var m := CoreMirror.new()
##   m.build_preview = func(look): return my_avatar_builder.build(look)  # a Node3D
##   m.position = Vector3(0, 0, -1.2)      # 1.2 m in front of the student, facing them (+z)
##   add_child(m)
##   m.finished.connect(func(look): m.queue_free())
##
## The preview node may have `mirror_pose(head: Transform3D, left, right)` (world
## space, hands Vector3 or null) to follow the reflected student; it is called
## every frame. Without `build_preview` a simple CoreAvatar stand-in is used.
## Buttons react to an XRController3D's trigger (pointing at them) and, for
## desktop testing, to a mouse click.

const Look := preload("res://addons/core_sdk/look/core_look.gd")

signal finished(look: Dictionary)
signal changed(look: Dictionary)

## Seconds before the current look is kept automatically. 0 = no limit.
## Defaults to the facilitator's setting from the console (Core.look_seconds).
var seconds := -1.0
var build_preview: Callable
## The look being edited. Set it before add_child to start from it; otherwise
## Core.avatar (or a random look) is used.
var look: Dictionary = {}
## Which side of the glass the choices panel stands on, as the student sees it:
## 1 = left of the glass in mirror space (the student's right), -1 = the other side.
## Set before add_child when a wall or pillar is in the way.
var panel_side := 1.0
## No pointing at all: no choices panel, no buttons and no controller rays, only the glass,
## the reflection and the countdown. For a game that lets students dress with their hands
## (things to pick up and put on); it changes `look` and calls apply_look(), and calls finish().
## Set before add_child.
var hands_only := false
## Physics layer for the buttons (one bit), so pointers ignore the world.
var button_layer := 1 << 19

const ROWS := [
	["build", "Body"], ["skin", "Skin"], ["face", "Face"], ["hair", "Hair"],
	["hair_col", "Hair colour"], ["hat", "Hat"], ["cloth", "Clothes"], ["trim", "Trim"],
]
const SWATCH_ROWS := {"skin": "SKIN", "hair_col": "HAIR", "cloth": "CLOTH", "trim": "CLOTH"}
const MIRROR_W := 1.0
const MIRROR_H := 2.0
const PANEL_X := 0.95   # panel centre, beside the mirror

var _left := 0.0
var _done := false
var _preview: Node3D
var _value_labels := {}
var _swatches := {}
var _timer_label: Label3D
var _buttons: Array[Area3D] = []
var _hover: Area3D
var _rays := {}          # controller -> ray pivot (scaled to the hit distance)
var _controllers: Array[XRController3D] = []


func _ready() -> void:
	if not Look.is_valid(Look.normalise(look)):   # a game may set `look` before adding the mirror
		look = Look.normalise(Core.avatar) if Look.is_valid(Look.normalise(Core.avatar)) else Look.random()
	look = Look.normalise(look)
	if seconds < 0:
		seconds = float(Core.look_seconds)
	_left = seconds
	_build_frame()
	if hands_only:
		_timer_label = _text("", Vector3(0, MIRROR_H + 0.2, 0.03), 0.5, self)
		_timer_label.visible = seconds > 0
	else:
		_build_panel()
	_rebuild_preview()
	if hands_only:
		return
	for c in get_tree().root.find_children("*", "XRController3D", true, false):
		_add_controller(c)


func _process(delta: float) -> void:
	if _done:
		return
	if seconds > 0:
		_left -= delta
		_timer_label.text = "%d:%02d" % [int(ceil(_left)) / 60, int(ceil(_left)) % 60]
		_timer_label.modulate = Color(1, 0.55, 0.4) if _left < 15 else Color(1, 1, 1)
		if _left <= 0:
			finish()
			return
	_reflect()


func _physics_process(_delta: float) -> void:
	if _done or hands_only:
		return
	var hit: Area3D = null
	for c in _controllers:
		if not is_instance_valid(c):
			continue
		var aim := CoreAim.of(c)   # the controller's own pointing ray (Quest and Pico differ)
		var from := aim.origin
		var to := from - aim.basis.z * 3.0
		var h := _ray(from, to)
		var ray: Node3D = _rays.get(c)
		if ray:
			var d := from.distance_to(h.position) if h else 0.6
			ray.global_transform = aim
			ray.scale = Vector3(1, 1, d)
		if h and h.collider is Area3D:
			hit = h.collider
	_set_hover(hit)


func _unhandled_input(event: InputEvent) -> void:
	if _done or hands_only or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var from := cam.project_ray_origin(event.position)
	var h := _ray(from, from + cam.project_ray_normal(event.position) * 5.0)
	if h and h.collider is Area3D:
		_activate(h.collider)
		get_viewport().set_input_as_handled()


## Steps one row's choice by dir (+1 or -1), wrapping.
func step(field: String, dir: int) -> void:
	var n: int = Look.counts()[field]
	look[field] = posmod(int(look[field]) + dir, n)
	_changed()


## Shows `look` after a game changed it (hands_only): the reflection and the `changed` signal.
func apply_look() -> void:
	look = Look.normalise(look)
	_changed()


func randomise() -> void:
	look = Look.random()
	_changed()


## Keeps the current look: saves it for the trip and fires `finished`.
func finish() -> void:
	if _done:
		return
	_done = true
	Core.set_avatar(look)
	for b in _buttons:
		b.input_ray_pickable = false
		b.collision_layer = 0
	finished.emit(look)


func time_left() -> float:
	return _left


## Stops the countdown, for a student with more to do here, such as typing their name.
func hold() -> void:
	seconds = 0.0
	_timer_label.visible = false


# ---- building ----

func _changed() -> void:
	_refresh_values()
	_rebuild_preview()
	changed.emit(look)


func _rebuild_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
	if build_preview.is_valid():
		_preview = build_preview.call(look)
	else:
		var a := CoreAvatar.new()
		_preview = a
		add_child(a)
		a.setup(Look.colours(look).cloth)
		_refresh_values()
		return
	if _preview and _preview.get_parent() == null:
		add_child(_preview)
	_refresh_values()


func _reflect() -> void:
	# Mirror the student's head and hands in the glass plane (z = 0 locally).
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_instance_valid(_preview):
		return
	var flip := func(p: Vector3) -> Vector3:
		var l := to_local(p)
		l.z = -l.z
		return to_global(l)
	var head := cam.global_transform
	var lh = null
	var rh = null
	for c in _controllers:
		if is_instance_valid(c):
			if c.tracker == &"left_hand":
				rh = flip.call(c.global_position)   # a reflection swaps left and right
			elif c.tracker == &"right_hand":
				lh = flip.call(c.global_position)
	var lp := to_local(head.origin)
	lp.z = -lp.z
	var fwd := to_local(head.origin - head.basis.z) - to_local(head.origin)
	fwd.z = -fwd.z
	var mirrored := Transform3D(Basis.looking_at(global_basis * fwd, Vector3.UP), to_global(lp))
	if _preview is CoreAvatar:
		var f := -mirrored.basis.z
		(_preview as CoreAvatar).set_pose(mirrored.origin, atan2(-f.x, -f.z), asin(clamp(f.y, -1.0, 1.0)), lh, rh)
	elif _preview.has_method("mirror_pose"):
		_preview.mirror_pose(mirrored, lh, rh)


func _build_frame() -> void:
	var wood := _mat(Color(0.45, 0.3, 0.18))
	var glass := _mat(Color(0.55, 0.62, 0.68))
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.18
	for side in [-1, 1]:
		_box(Vector3(0.06, MIRROR_H + 0.1, 0.06), Vector3(side * (MIRROR_W / 2 + 0.03), MIRROR_H / 2, 0), wood)
	_box(Vector3(MIRROR_W + 0.12, 0.06, 0.06), Vector3(0, MIRROR_H + 0.05, 0), wood)
	_box(Vector3(MIRROR_W, MIRROR_H, 0.005), Vector3(0, MIRROR_H / 2, 0.02), glass)


func _build_panel() -> void:
	var panel := Node3D.new()
	panel.position = Vector3(PANEL_X * panel_side, 1.35, 0.25)
	panel.rotation.y = deg_to_rad(-20)   # turned toward the student
	add_child(panel)
	_box(Vector3(0.62, 1.12, 0.02), Vector3(0, -0.12, -0.02), _mat(Color(0.15, 0.13, 0.12)), panel)
	_text("Choose your look", Vector3(0, 0.36, 0), 0.6, panel)
	for i in ROWS.size():
		var field: String = ROWS[i][0]
		var y := 0.26 - i * 0.09
		_text(ROWS[i][1], Vector3(-0.27, y, 0), 0.38, panel, HORIZONTAL_ALIGNMENT_LEFT)
		_button("<", Vector3(0.0, y, 0), Vector2(0.06, 0.06), panel, func(): step(field, -1))
		_button(">", Vector3(0.24, y, 0), Vector2(0.06, 0.06), panel, func(): step(field, 1))
		if SWATCH_ROWS.has(field):
			var sw := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.11, 0.05)
			sw.mesh = q
			sw.material_override = _mat(Color.WHITE, true)
			sw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sw.position = Vector3(0.12, y, 0.004)
			panel.add_child(sw)
			_swatches[field] = sw
		else:
			_value_labels[field] = _text("", Vector3(0.12, y, 0.004), 0.38, panel)
	_button("Randomise", Vector3(-0.15, -0.5, 0), Vector2(0.24, 0.07), panel, randomise)
	_button("Done", Vector3(0.15, -0.5, 0), Vector2(0.2, 0.07), panel, finish)
	_timer_label = _text("", Vector3(0, -0.6, 0), 0.45, panel)
	_timer_label.visible = seconds > 0
	_refresh_values()


func _refresh_values() -> void:
	var counts := Look.counts()
	for field in _value_labels:
		var v := int(look[field])
		var t := "%d / %d" % [v + 1, counts[field]]
		if field == "hat" and v == 0:
			t = "none"
		elif field == "hat":
			t = "%d / %d" % [v, counts[field] - 1]
		_value_labels[field].text = t
	for field in _swatches:
		var pal: Array = Look.SKIN if field == "skin" else (Look.HAIR if field == "hair_col" else Look.CLOTH)
		_swatches[field].material_override.albedo_color = pal[int(look[field]) % pal.size()]


func _text(t: String, pos: Vector3, size: float, parent: Node3D, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.pixel_size = 0.0015 * size
	l.font_size = 64
	l.outline_size = 0
	l.horizontal_alignment = align
	l.position = pos + Vector3(0, 0, 0.003)
	l.double_sided = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(l)
	return l


func _button(t: String, pos: Vector3, size: Vector2, parent: Node3D, action: Callable) -> Area3D:
	var a := Area3D.new()
	a.position = pos
	a.collision_layer = button_layer
	a.collision_mask = 0
	a.monitoring = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(size.x, size.y, 0.03)
	cs.shape = bs
	a.add_child(cs)
	var face := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	face.mesh = q
	face.material_override = _mat(Color(0.32, 0.28, 0.24), true)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.name = "Face"
	a.add_child(face)
	a.set_meta("action", action)
	parent.add_child(a)
	_text(t, Vector3.ZERO, 0.4, a)
	_buttons.append(a)
	return a


func _box(size: Vector3, pos: Vector3, m: Material, parent: Node3D = self) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # at a game's sun-shadow levels each caster is drawn again per cascade
	mi.position = pos
	parent.add_child(mi)


static func _mat(c: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m


# ---- pointing ----

func _add_controller(c: XRController3D) -> void:
	_controllers.append(c)
	c.button_pressed.connect(func(name: String):
		if name == "trigger_click" and _hover and not _done:
			_activate(_hover))
	var ray := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.004, 0.004, 1.0)
	ray.mesh = bm
	var m := _mat(Color(1, 1, 1, 0.6), true)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ray.material_override = m
	ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pivot := Node3D.new()
	pivot.name = "CoreMirrorRay"
	c.add_child(pivot)
	ray.position = Vector3(0, 0, -0.5)
	pivot.add_child(ray)
	_rays[c] = pivot
	tree_exiting.connect(func():
		if is_instance_valid(pivot):
			pivot.queue_free())


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, button_layer)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	return get_world_3d().direct_space_state.intersect_ray(q)


func _set_hover(a: Area3D) -> void:
	if a == _hover:
		return
	if is_instance_valid(_hover):
		_hover.get_node("Face").material_override.albedo_color = Color(0.32, 0.28, 0.24)
	_hover = a
	if a:
		a.get_node("Face").material_override.albedo_color = Color(0.62, 0.48, 0.25)


func _activate(a: Area3D) -> void:
	var f: Callable = a.get_meta("action")
	if f.is_valid():
		f.call()
