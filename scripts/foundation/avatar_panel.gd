class_name AvatarPanel
extends Node3D
## World-locked avatar editor. Names go only to Core.submit_name, never to a game event or log.

const LAYER := 1 << 18
const KEYS := ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
static var choices: Array = [["character", "Character"], ["skin", "Skin tone"], ["hair", "Hairstyle"], ["trim", "Outfit trim"]]
static var preview_for := Callable()
static var value_for := Callable()
## Optional game-specific cycling and counts, including fields which aren't stored in CoreLook.
static var step_for := Callable()
static var count_for := Callable()
## A game's say in the name entry: space_key false leaves the space bar off, so
## only one word (a first name) can be typed; start_empty true never fills in a name the console already knows;
## name_caption is the words over the name bar.
static var space_key := true
static var start_empty := false
static var name_caption := "ENTER YOUR NAME"
const SWATCHES := {"skin": "SKIN", "hair_col": "HAIR", "cloth": "CLOTH", "trim": "CLOTH"}
const MAX_LETTERS := 40
const SIZE := Vector2(1.44, 1.025)
const DISTANCE := 1.35
const PREVIEW_H := 1.8
const TURN := 0.0 # Portrait remains front-facing until the student turns it.
const DRAG_TURN := 7.0 # radians per metre the pointer moves across the portrait while the trigger is held
const MOVE_THRESHOLD := 1.0
const RELOCATE_TIME := 0.25 # A short input cooldown after a safe, immediate reanchor.
const KEY := Color(0.02, 0.48, 0.96)
const HOVER := Color(0.12, 0.84, 1.0)
const MUTED := Color(0.61, 0.75, 0.79)
const ARROW := preload("res://assets/interface/avatar_panel/arrow_right.png")
const BACKGROUND := preload("res://assets/interface/avatar_panel/shade.png")
const CONFIRM := preload("res://assets/interface/avatar_panel/confirm.png")
const BACKSPACE := preload("res://assets/interface/avatar_panel/backspace.png")
const BUTTON_PLATE := preload("res://assets/interface/avatar_panel/tab.png")
const KEY_PLATE := preload("res://assets/interface/avatar_panel/key.png")
const BLURRED := preload("res://assets/interface/avatar_panel/backdrop.png")
const BAR_FRAME := preload("res://assets/interface/avatar_panel/bar_frame.png")
const PORTRAIT_FRAME := preload("res://assets/interface/avatar_panel/portrait_frame.png")
const UI_PATCH := preload("res://assets/interface/avatar_panel/nine_patch.gdshader")
const STRONG_FONT := preload("res://assets/fonts/Outfit-Black.ttf")
const BACKDROP_SHADER := preload("res://assets/interface/avatar_panel/backdrop.gdshader")

var typed := ""
var look := {}
var waiting := false
var _name: Label3D
var _why: Label3D
var _done_label: Label3D
var _values := {}
var _swatches := {}
var _preview: Node3D
var _preview_holder: Node3D
var _turn := 0.0
var _portrait_area: Area3D
var _drag_c: XRController3D   # the controller turning the avatar (trigger held on the portrait), or null
var _drag_x := 0.0
var _skin: StandardMaterial3D
var _hair: MeshInstance3D
var _hat: MeshInstance3D
var _body: MeshInstance3D
var _buttons := {}
var _rays := {}
var _controller_hits := {}
var _built := false
var _desktop_paused := false
var _desktop_was_processing := false
var _old_mouse_mode := Input.MOUSE_MODE_VISIBLE
var _anchored := false
var _relocating := false
var _anchor_head := Vector3.ZERO
var _head_forward := Vector3.FORWARD
var _initial_frames := 0
var _move_time := 0.0
var _shifted := false
var _touch: RefCounted
var _touch_keys := {}
var _near_hands := {}
var _hand_poses := {}
var _hand_ready_after := {}
var _by_game := false   # opened by the game (open_for_name), not by the console's Show Avatar UI
var _eyes: Node3D       # the headset's camera, kept once found (_camera)
var _finger_tips := {}  # HandModel -> [its skeleton, the index fingertip's bone] (_finger_tip)
var _open_facing := Vector3.ZERO   # open_for_name's facing, used when the panel is first placed

func _ready() -> void:
	visible = false
	for c in get_tree().root.find_children("*", "XRController3D", true, false):
		_add_controller(c)
	Core.avatar_ui_changed.connect(_on_avatar_ui)
	Core.name_result.connect(_on_name_result)
	_on_avatar_ui.call_deferred(Core.avatar_ui)

func press(label: String) -> void:
	_build_once()
	if _can_interact() and _buttons.has(label):
		_buttons[label].get_meta("action").call()

## The game puts the panel up itself (a second after a student chooses their character, say), the same as
## the console's Show Avatar UI. It comes down once the console has taken the name. `facing` (flat, optional) is the
## way the panel should stand from the student's head when it first appears, instead of where they look (90
## degrees to the left of a character they touched, say, so it never cuts through it).
func open_for_name(facing := Vector3.ZERO) -> void:
	_by_game = true
	if not visible:
		_open_facing = _flat(facing)
		_on_avatar_ui(true)
	else:
		show_choice(facing)

## The game changed the student's choice while the panel is up (they touched another character, say): the
## panel shows the new one at once, and with `facing` moves to stand that way from their head.
func show_choice(facing := Vector3.ZERO) -> void:
	if not visible:
		return
	_refresh()
	var f := _flat(facing)
	var cam := _camera()
	if f == Vector3.ZERO or not _anchored or not _head_pose_valid(cam):
		if f != Vector3.ZERO:
			_open_facing = f   # not placed yet: it appears that way
		return
	_anchor_head = cam.global_position
	global_transform = anchor_transform(_anchor_head, f)
	_relocating = true
	_move_time = 0.0
	_controller_hits.clear()
	_set_collision()

static func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length_squared() > 0.0001 else Vector3.ZERO

func _build_once() -> void:
	if not _built:
		_built = true
		_build()

## Builds the panel, its portrait too, while it is still hidden. A game that will open it calls this at the start, so
## the student doesn't get a frozen moment when it first comes up (387 ms on a Pico 4 Ultra, 21 Dec 2026).
func build_ahead() -> void:
	if _built or not is_inside_tree():
		return
	_build_once()
	look = CoreLook.normalise({"v": CoreLook.VERSION})
	_refresh()
	_set_display(false)

func _on_avatar_ui(showing: bool) -> void:
	if showing:
		_build_once()
	visible = showing
	if showing:
		if not waiting:
			var source: Dictionary = Core.avatar if not Core.avatar.is_empty() else Net.my_look
			look = CoreLook.normalise(source if CoreLook.is_valid(source) else {"v": CoreLook.VERSION})
			typed = "" if start_empty else (Core.first_name if Core.first_name != "" else Net.my_name)
			_why.text = ""
		_pause_desktop()
		_anchored = false
		_relocating = false
		_initial_frames = 20
		_set_display(false) # No flash at an old or untracked pose.
		_refresh()
	else:
		_controller_hits.clear()
		_restore_desktop()
	_set_collision()

func _on_name_result(ok: bool, first_name: String, why: String) -> void:
	waiting = false
	if ok:
		typed = first_name
		if _by_game and not Core.avatar_ui:
			_by_game = false
			_on_avatar_ui(false)
			return
	if _why:
		_why.text = why
	_refresh()
	_set_collision()

func _key(letter: String) -> void:
	if not _can_interact():
		return
	if typed.length() < MAX_LETTERS:
		typed += letter if (_shifted or typed == "" or typed.ends_with(" ")) else letter.to_lower()
	_why.text = ""
	_refresh()

func _shift() -> void:
	if _can_interact():
		_shifted = not _shifted
		if _buttons.has("shift"):
			_set_face_colour(_buttons.shift.get_node("Face"), HOVER if _shifted else KEY)

func _space() -> void:
	if not _can_interact() or not space_key:
		return
	if typed != "" and not typed.contains(" ") and typed.length() < MAX_LETTERS:
		typed += " "
	_why.text = ""
	_refresh()

func _back() -> void:
	if not _can_interact():
		return
	typed = typed.left(-1)
	_why.text = ""
	_refresh()

func _step(field: String, dir: int) -> void:
	if not _can_interact():
		return
	if step_for.is_valid():
		look = step_for.call(field, look.duplicate(), dir)
	else:
		# The generic Character control changes the SDK build; the game's hook can combine build and outfit.
		var key := "build" if field == "character" else field
		var count := int(CoreLook.counts().get(key, 1))
		look[key] = posmod(int(look.get(key, 0)) + dir, maxi(count, 1))
	_refresh()

func _check() -> void:
	if not _can_interact():
		return
	waiting = true
	_why.text = "Sending your name..."
	_refresh()
	_set_collision()
	Core.set_avatar(look)
	if not Net.core:
		Net.send_look(look)
	Core.submit_name(typed.strip_edges())

func _refresh() -> void:
	if not _built:
		return
	_name.text = typed + "|"
	_name.modulate = UiStyle.TEXT
	_done_label.text = "SENDING" if waiting else "CONFIRM"
	if waiting:
		_why.text = "Sending your name..."
	_update_button_colours()
	var counts := CoreLook.counts()
	for field in _values:
		var key: String = "build" if field == "character" else field
		var count := int(count_for.call(field, look)) if count_for.is_valid() else int(counts.get(key, 1))
		var v := str(value_for.call(field, look)) if value_for.is_valid() else ""
		_values[field].text = v if v != "" else "%02d" % (posmod(int(look.get(key, 0)), maxi(count, 1)) + 1)
	if look.is_empty():
		return
	for field in _swatches:
		var pal: Array = palette(SWATCHES[field])
		(_swatches[field] as MeshInstance3D).material_override.albedo_color = pal[posmod(int(look.get(field, 0)), pal.size())]
	if preview_for.is_valid():
		_show_preview()
		return
	var c: Dictionary = CoreLook.colours(look)
	_skin.albedo_color = c.skin
	_hair.material_override.albedo_color = c.hair
	_hair.scale.y = 0.5 + 0.08 * int(look.get("hair", 0))
	_hat.material_override.albedo_color = c.trim
	_hat.visible = int(look.get("hat", 0)) > 0
	_body.material_override.albedo_color = c.cloth

static func palette(which: String) -> Array:
	match which:
		"SKIN": return CoreLook.SKIN
		"HAIR": return CoreLook.HAIR
	return CoreLook.CLOTH

## Last valid horizontal direction survives looking straight up or down.
static func horizontal_forward(basis: Basis, fallback: Vector3) -> Vector3:
	var forward := -basis.z
	forward.y = 0.0
	return forward.normalized() if forward.length_squared() > 0.0001 else fallback

static func anchor_transform(head: Vector3, forward: Vector3) -> Transform3D:
	var pos := head + forward * DISTANCE + Vector3.DOWN * 0.12
	# The shared gym's floor is y=0: even a crouching student can reach the bottom row.
	pos.y = maxf(pos.y, SIZE.y * 0.5 + 0.10)
	var b := Basis.looking_at(forward, Vector3.UP)
	return Transform3D(b, pos)

## The headset's camera. Looked for through the whole game once, then kept: this runs on every physics step while the
## panel is up, and looking each time took the lobby from 86 to 30 fps on a Pico 4 Ultra (21 Dec 2026).
func _camera() -> Node3D:
	if is_instance_valid(_eyes) and _eyes.is_inside_tree():
		return _eyes
	var eyes := get_tree().root.find_children("*", "XRCamera3D", true, false)
	_eyes = eyes[0] if eyes.size() > 0 else null
	return _eyes if _eyes else get_viewport().get_camera_3d()

## Where a hand's index fingertip is, or `fallback`. The hand's skeleton is kept once found, like the camera.
func _finger_tip(model: HandModel, fallback: Vector3) -> Vector3:
	var tip: Array = _finger_tips.get(model, [])
	if tip.is_empty() or not is_instance_valid(tip[0]) or not (tip[0] as Node).is_inside_tree():
		var bones: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
		if bones.is_empty():
			return fallback
		tip = [bones[0], (bones[0] as Skeleton3D).find_bone("Index_Tip_L" if model.left else "Index_Tip_R")]
		_finger_tips[model] = tip
	var skeleton: Skeleton3D = tip[0]
	var index: int = tip[1]
	return skeleton.global_transform * skeleton.get_bone_global_pose(index).origin if index >= 0 else fallback

func _head_pose_valid(cam: Node3D) -> bool:
	if cam == null or not cam.is_inside_tree() or not cam.global_position.is_finite():
		return false
	if is_instance_valid(Core.desktop) and not Core.desktop._ready_done:
		return false
	var xr := XRServer.primary_interface
	if xr and xr.is_initialized() and get_viewport().use_xr:
		var tracker := XRServer.get_tracker("head") as XRPositionalTracker
		var pose: XRPose = tracker.get_pose("default") if tracker else null
		return pose != null and pose.has_tracking_data and pose.tracking_confidence == XRPose.XR_TRACKING_CONFIDENCE_HIGH
	return true

func _update_anchor(delta: float) -> void:
	if not visible:
		return
	var cam := _camera()
	if not _head_pose_valid(cam):
		return
	_head_forward = horizontal_forward(cam.global_basis, _head_forward)
	if not _anchored:
		if _initial_frames > 0:
			_initial_frames -= 1
			return
		_anchor_head = cam.global_position
		global_transform = anchor_transform(_anchor_head, _open_facing if _open_facing != Vector3.ZERO else _head_forward)
		_open_facing = Vector3.ZERO
		_anchored = true
		_set_display(true)
		_set_collision()
		return
	if not _relocating and cam.global_position.distance_to(_anchor_head) > MOVE_THRESHOLD:
		_relocating = true
		_move_time = 0.0
		_anchor_head = cam.global_position
		# Reanchor without sweeping the panel through the student when they walk
		# towards it and turn around. Targets stay disabled during the cooldown.
		global_transform = anchor_transform(_anchor_head, _head_forward)
		_controller_hits.clear()
		_set_collision()
		return
	if _relocating:
		_move_time += delta
		if _move_time >= RELOCATE_TIME:
			_relocating = false
			_set_collision()

func _can_interact() -> bool:
	return visible and _anchored and not _relocating and not waiting

func _set_display(showing: bool) -> void:
	for child in get_children():
		if child is Node3D:
			child.visible = showing

func _set_collision() -> void:
	for b in _buttons.values():
		b.collision_layer = LAYER if _can_interact() else 0
	if _portrait_area:
		_portrait_area.collision_layer = LAYER if _can_interact() else 0
		if not _can_interact():
			_drag_c = null

func _build() -> void:
	# A compact instrument panel, following the portrait/selector/keyboard reference.
	var backdrop_mesh := QuadMesh.new()
	backdrop_mesh.size = SIZE
	var backdrop_material := ShaderMaterial.new()
	backdrop_material.shader = BACKDROP_SHADER
	backdrop_material.set_shader_parameter("vignette", BACKGROUND)
	backdrop_material.set_shader_parameter("blurred", BLURRED)
	add_child(_mesh(backdrop_mesh, Vector3(0, 0, -0.024), backdrop_material))
	_build_portrait()
	# Full-width selector bars, four at full size; a game with five fits them in the same band, each a little
	# slimmer. A game with six to eight (for example body, top, top colour, bottoms, face, skin tone, hairstyle and
	# hair colour) gets two columns of four at full height instead, so no bar gets too thin to aim at. Arrows are
	# separately aimable targets.
	if choices.size() > 5:
		_build_grid()
	var rows := mini(choices.size(), 5) if choices.size() <= 5 else 0
	var step := 0.093 if rows <= 4 else 0.279 / (rows - 1)
	var k := step / 0.093
	for i in rows:
		var field: String = choices[i][0]
		var y: float = 0.428 - i * step
		add_child(_quad(Vector2(0.795, 0.062 * k), Vector3(0.26, y, -0.001), Color(0.025, 0.12, 0.18)))
		add_child(_patch_frame(BAR_FRAME, Vector2(0.837, 0.086 * k), Vector3(0.26, y, 0.002), Color(0.08, 0.94, 1.0) if i == 0 else Color.WHITE))
		var tab := _clipped_sprite(BUTTON_PLATE, Vector2(0.298, 0.080 * k), Vector3(-0.004, y, 0.004), Color(0.02, 0.66, 1.0) if i == 0 else Color(0.07, 0.27, 0.40), Vector2(0.817, 0.070 * k), Vector2(-0.264, 0), 0.019)
		add_child(tab)
		var caption := _text(str(choices[i][1]).to_upper(), Vector3(-0.106, y, 0.006), 0.034 * minf(1.0, k + 0.1), HORIZONTAL_ALIGNMENT_LEFT)
		caption.font = STRONG_FONT
		_button(field + " <", "", Vector3(0.176, y, 0.007), Vector2(0.080, 0.078 * k), _step.bind(field, -1), ARROW, true)
		_button(field + " >", "", Vector3(0.614, y, 0.007), Vector2(0.080, 0.078 * k), _step.bind(field, 1), ARROW)
		_values[field] = _text("", Vector3(0.392, y, 0.006), 0.038 * minf(1.0, k + 0.1))
	# The confirm control belongs under the selectors, ahead of name entry.
	var done := _button("check", "", Vector3(0.258, 0.047, 0), Vector2(0.62, 0.12), _check, CONFIRM)
	_set_face_colour(done.get_node("Face"), Color(0.01, 0.68, 1.0))
	done.set_meta("colour", Color(0.01, 0.68, 1.0))
	done.add_child(_clipped_sprite(BUTTON_PLATE, Vector2(0.16, 0.105), Vector3(-0.205, 0, 0.006), Color(0.02, 0.91, 1.0), Vector2(0.594, 0.094), Vector2(-0.205, 0), 0.018))
	_done_label = _text("CONFIRM", Vector3(0.055, 0, 0), 0.051, HORIZONTAL_ALIGNMENT_CENTER, done)
	var caption := _text(name_caption, Vector3(-0.66, -0.019, 0), 0.042, HORIZONTAL_ALIGNMENT_LEFT)
	caption.font = STRONG_FONT
	add_child(_quad(Vector2(1.28, 0.070), Vector3(0, -0.10, 0), Color(0.035, 0.13, 0.20)))
	add_child(_patch_frame(BAR_FRAME, Vector2(1.335, 0.095), Vector3(0, -0.10, 0.002), Color.WHITE))
	_name = _text("", Vector3(-0.61, -0.10, 0.005), 0.029, HORIZONTAL_ALIGNMENT_LEFT)
	_why = _text("", Vector3(0, -0.157, 0), 0.019)
	_why.modulate = UiStyle.WAIT
	for row in KEYS.size():
		var count: int = KEYS[row].length()
		var row_y: float = -0.197 - row * 0.076
		var spacing := 0.1276
		for i in count:
			var letter: String = KEYS[row][i]
			var x: float = (float(i) - (count - 1) * 0.5) * spacing + 0.013
			_button(letter, letter, Vector3(x, row_y, 0), Vector2(0.122, 0.075), _key.bind(letter))
	_button("shift", "SHIFT", Vector3(-0.543, -0.349, 0), Vector2(0.20, 0.075), Callable(self, "_shift"))
	_button("back", "", Vector3(0.573, -0.349, 0), Vector2(0.165, 0.075), _back, BACKSPACE)
	if space_key:
		_button("space", "SPACE", Vector3(-0.015, -0.428, 0), Vector2(0.63, 0.075), _space)

## Two columns of four selectors (up to eight rows) in the band the bars take: each a bar with its caption small
## along the top and the value under it, an arrow at each end, at full height.
func _build_grid() -> void:
	var w := 0.405
	for i in mini(choices.size(), 8):
		var field: String = choices[i][0]
		var x: float = 0.26 + (-0.2135 if i < 4 else 0.2135)
		var y: float = 0.428 - (i % 4) * 0.093
		add_child(_quad(Vector2(w - 0.03, 0.068), Vector3(x, y, -0.001), Color(0.025, 0.12, 0.18)))
		add_child(_patch_frame(BAR_FRAME, Vector2(w, 0.086), Vector3(x, y, 0.002), Color(0.08, 0.94, 1.0) if i == 0 else Color.WHITE))
		var caption := _text(str(choices[i][1]).to_upper(), Vector3(x, y + 0.017, 0.006), 0.019)
		caption.modulate = Color(0.55, 0.85, 1.0)
		_button(field + " <", "", Vector3(x - w * 0.5 + 0.045, y, 0.007), Vector2(0.080, 0.078), _step.bind(field, -1), ARROW, true)
		_button(field + " >", "", Vector3(x + w * 0.5 - 0.045, y, 0.007), Vector2(0.080, 0.078), _step.bind(field, 1), ARROW)
		_values[field] = _text("", Vector3(x, y - 0.010, 0.006), 0.029)

func _build_portrait() -> void:
	# A small orthographic viewport crops the actual avatar at the waist (from the waist up, and
	# turnable); no proxy image or mask is needed, and the existing preview stays driven by the look.
	var viewport := SubViewport.new()
	viewport.name = "PortraitViewport"
	viewport.size = Vector2i(512, 512)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.02, 0.10, 0.16)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.75, 0.85, 0.93)
	environment.environment.ambient_light_energy = 0.8
	viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -25, 0)
	light.shadow_enabled = false
	viewport.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.02
	camera.position = Vector3(0, 1.42, 3.0)
	camera.current = true
	viewport.add_child(camera)
	_preview_holder = Node3D.new()
	viewport.add_child(_preview_holder)
	if not preview_for.is_valid():
		_preview_holder.scale = Vector3.ONE * (1.8 / 0.64)
		_build_preview()
	_mount_portrait(viewport)

func _mount_portrait(viewport: SubViewport) -> void:
	var portrait := _clipped_sprite(viewport.get_texture(), Vector2(0.49, 0.46), Vector3(-0.431, 0.242, 0), Color.WHITE, Vector2(0.49, 0.46), Vector2.ZERO, 0.028)
	add_child(portrait)
	add_child(_patch_frame(PORTRAIT_FRAME, Vector2(0.517, 0.484), Vector3(-0.431, 0.242, 0.008), Color.WHITE, true))
	# Pull the trigger on the portrait and move across it to turn the avatar round (see its back).
	_portrait_area = Area3D.new()
	_portrait_area.name = "Portrait"
	_portrait_area.position = Vector3(-0.431, 0.242, 0)
	_portrait_area.collision_mask = 0
	_portrait_area.monitoring = false
	var ps := CollisionShape3D.new()
	var pb := BoxShape3D.new()
	pb.size = Vector3(0.49, 0.46, 0.03)
	ps.shape = pb
	_portrait_area.add_child(ps)
	add_child(_portrait_area)
	_set_collision()


func _show_preview() -> void:
	if _preview != null and _preview.has_method("set_look"):
		_preview.call("set_look", look)
		_prepare_portrait()
		return
	if _preview != null:
		_preview.queue_free()
	_preview = preview_for.call(look)
	if _preview:
		_preview.scale = Vector3.ONE * (PREVIEW_H / 1.8)
		_preview_holder.add_child(_preview)
		_prepare_portrait()

func _prepare_portrait() -> void:
	# AvatarPreview also draws gameplay hands and blasters; this framing is a
	# portrait, so hide those nodes on this instance only, after every look change.
	for part in ["hand", "gun"]:
		var node := _preview.get_node_or_null(part)
		if node is Node3D:
			node.visible = false
	var viewport := get_node_or_null("PortraitViewport") as SubViewport
	if viewport:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _pause_desktop() -> void:
	if _desktop_paused or not is_instance_valid(Core.desktop) or not Core.desktop._ready_done:
		return
	_desktop_paused = true
	_desktop_was_processing = Core.desktop.is_processing()
	Core.desktop.set_process(false)
	_old_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _restore_desktop() -> void:
	if not _desktop_paused:
		return
	if is_instance_valid(Core.desktop):
		Core.desktop.set_process(_desktop_was_processing)
	Input.mouse_mode = _old_mouse_mode
	_desktop_paused = false

func _exit_tree() -> void:
	_reset_touch()
	_restore_desktop()

func _process(delta: float) -> void:
	if visible:
		_pause_desktop() # Core's desktop node can appear a frame after this panel.
	if visible and _preview != null:
		_turn += delta * TURN
		_preview.rotation.y = _turn

func _build_preview() -> void:
	var head := Node3D.new()
	head.position = Vector3(0, 0.55, 0)
	_preview_holder.add_child(head)
	_skin = _material(Color.WHITE)
	head.add_child(_mesh(_sphere(0.065), Vector3.ZERO, _skin))
	_hair = _mesh(_sphere(0.07), Vector3(0, 0.025, -0.01), _material(Color.WHITE))
	head.add_child(_hair)
	var brim := CylinderMesh.new()
	brim.top_radius = 0.06
	brim.bottom_radius = 0.08
	brim.height = 0.05
	_hat = _mesh(brim, Vector3(0, 0.08, 0), _material(Color.WHITE))
	head.add_child(_hat)
	var torso := CapsuleMesh.new()
	torso.radius = 0.07
	torso.height = 0.22
	_body = _mesh(torso, Vector3(0, -0.17, 0), _material(Color.WHITE))
	head.add_child(_body)
	for x in [-0.045, 0.045]:
		var leg := CapsuleMesh.new()
		leg.radius = 0.035
		leg.height = 0.24
		head.add_child(_mesh(leg, Vector3(x, -0.42, 0), _body.material_override))

func _button(label: String, text: String, pos: Vector3, size: Vector2, action: Callable, icon: Texture2D = null, flip_icon := false) -> Area3D:
	var a := Area3D.new()
	a.position = pos
	a.collision_layer = 0
	a.collision_mask = 0
	a.monitoring = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, size.y, 0.03)
	shape.shape = box
	a.add_child(shape) # Kept first for controller and fingertip hit testing.
	var arrow := label.ends_with(" <") or label.ends_with(" >")
	var colour := UiStyle.TEXT if arrow else KEY
	var face: MeshInstance3D
	if arrow:
		face = _sprite(ARROW, Vector2(0.047, 0.055), Vector3(0, 0, 0.003), colour)
		if flip_icon:
			face.scale.x = -1
	else:
		var visual_scale := Vector2(1.20, 0.98) if label.length() == 1 else Vector2(1.04, 0.98)
		if label == "shift":
			visual_scale.x = 1.27
		var visual_size := size * visual_scale if label != "check" else size
		face = _patch_frame(KEY_PLATE, visual_size, Vector3(0, 0, 0.001), colour)
	face.name = "Face"
	a.add_child(face)
	if label == "check":
		var face_material := face.material_override as ShaderMaterial
		face_material.set_shader_parameter("clip_enabled", true)
		face_material.set_shader_parameter("art_size", size)
		face_material.set_shader_parameter("clip_size", size - Vector2(0.026, 0.024))
		face_material.set_shader_parameter("clip_cut", 0.018)
		a.add_child(_patch_frame(BAR_FRAME, size, Vector3(0, 0, 0.004), Color(0.05, 0.98, 1.0)))
	a.set_meta("action", action)
	a.set_meta("colour", colour)
	add_child(a)
	_buttons[label] = a
	if icon and not arrow:
		var icon_size := Vector2(0.077, 0.070) if label == "check" else Vector2(0.060, 0.040)
		var ix := -0.19 if label == "check" else 0.0
		var display_icon: Texture2D = icon
		if label == "back":
			var cropped := AtlasTexture.new()
			cropped.atlas = icon
			cropped.region = Rect2(90, 79, 180, 99)
			display_icon = cropped
		a.add_child(_sprite(display_icon, icon_size, Vector3(ix, 0, 0.009), UiStyle.TEXT))
	if text != "":
		_text(text, Vector3.ZERO, 0.042 if label.length() == 1 else (0.040 if label == "shift" else 0.048), HORIZONTAL_ALIGNMENT_CENTER, a)
	return a


func _text(text: String, pos: Vector3, em: float, align := HORIZONTAL_ALIGNMENT_CENTER, parent: Node3D = self) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.font = STRONG_FONT
	l.pixel_size = em / 64.0
	l.scale.x = 0.94
	l.outline_size = 2
	l.outline_modulate = Color(0.015, 0.055, 0.10)
	l.modulate = UiStyle.TEXT
	# Text must sort after transparent key faces even at the edge of the board.
	l.render_priority = 1
	l.horizontal_alignment = align
	l.position = pos + Vector3(0, 0, 0.010)
	l.double_sided = false
	parent.add_child(l)
	return l

func _patch_frame(texture: Texture2D, size: Vector2, pos: Vector3, tint: Color, mirror := false) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var mat := ShaderMaterial.new()
	mat.shader = UI_PATCH
	mat.set_shader_parameter("sprite", texture)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("source_edge", 0.25)
	mat.set_shader_parameter("target_edge", clampf(0.024 / size.x, 0.02, 0.25))
	mat.set_shader_parameter("mirrored_corners", mirror)
	mat.set_shader_parameter("target_edge_y", 0.024 / size.y)
	if mirror:
		mat.set_shader_parameter("target_edge", 0.043 / size.x)
		mat.set_shader_parameter("target_edge_y", 0.043 / size.y)
	mat.set_shader_parameter("symmetric_ends", texture == BAR_FRAME)
	mat.set_shader_parameter("key_profile", texture == KEY_PLATE)
	return _mesh(quad, pos, mat)

func _chamfer_points(size: Vector2, cut: float) -> Array[Vector2]:
	var x := size.x * 0.5
	var y := size.y * 0.5
	return [Vector2(-x + cut, -y), Vector2(x - cut, -y), Vector2(x, -y + cut), Vector2(x, y - cut), Vector2(x - cut, y), Vector2(-x + cut, y), Vector2(-x, y - cut), Vector2(-x, -y + cut)]

func _chamfer_panel(size: Vector2, pos: Vector3, fill: Color, rim: Color, cut: float, thickness: float, rim_only := false) -> MeshInstance3D:
	# Thin metallic chamfers keep constant width on both the narrow row and wide input.
	var outer := _chamfer_points(size, cut)
	var inner := _chamfer_points(size - Vector2.ONE * thickness * 2.0, maxf(cut - thickness * 0.5, 0.002))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var next := (i + 1) % 8
		var c: Color = rim.lightened(0.18) if (outer[i].y + outer[next].y) > 0 else rim.darkened(0.22)
		for point in [outer[i], outer[next], inner[next], outer[i], inner[next], inner[i]]:
			surface.set_color(c)
			surface.add_vertex(Vector3(point.x, point.y, 0))
		if not rim_only:
			for point in [Vector2.ZERO, inner[i], inner[next]]:
				surface.set_color(fill)
				surface.add_vertex(Vector3(point.x, point.y, -0.0005))
	var material := _material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mesh(surface.commit(), pos, material)

func _slanted_key(size: Vector2, pos: Vector3, colour: Color) -> MeshInstance3D:
	# Preserve the pack key's slanted silhouette on wide keys without stretching its corners.
	var x := size.x * 0.5
	var y := size.y * 0.5
	var slope := 0.015
	var p := [Vector2(-x + slope, y), Vector2(x, y), Vector2(x - slope, -y), Vector2(-x, -y)]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in [0, 1, 2, 0, 2, 3]:
		surface.set_color(Color(0.87, 0.95, 1.0) if i < 2 else Color(0.65, 0.78, 0.94))
		surface.add_vertex(Vector3(p[i].x, p[i].y, 0))
	var material := _material(colour)
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mesh(surface.commit(), pos, material)

func _quad(size: Vector2, pos: Vector3, colour: Color) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	return _mesh(q, pos, _material(colour))

func _sprite(texture: Texture2D, size: Vector2, pos: Vector3, colour: Color) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var m := _material(colour)
	m.albedo_texture = texture
	if texture is AtlasTexture:
		# Spatial materials need explicit UV remapping; AtlasTexture's region is a Canvas API.
		var atlas := texture as AtlasTexture
		var dimensions := Vector2(atlas.atlas.get_width(), atlas.atlas.get_height())
		m.albedo_texture = atlas.atlas
		m.uv1_scale = Vector3(atlas.region.size.x / dimensions.x, atlas.region.size.y / dimensions.y, 1)
		m.uv1_offset = Vector3(atlas.region.position.x / dimensions.x, atlas.region.position.y / dimensions.y, 0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return _mesh(q, pos, m)

func _plate(size: Vector2, pos: Vector3, colour: Color) -> MeshInstance3D:
	var plate := _sprite(BUTTON_PLATE, size, pos, colour)
	(plate.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	return plate

func _clipped_sprite(texture: Texture2D, size: Vector2, pos: Vector3, colour: Color, clip_size: Vector2, clip_offset: Vector2, cut: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var material := ShaderMaterial.new()
	material.shader = UI_PATCH
	material.set_shader_parameter("sprite", texture)
	material.set_shader_parameter("tint", colour)
	material.set_shader_parameter("target_edge", 0.25) # Keep the source UVs unchanged.
	material.set_shader_parameter("clip_enabled", true)
	material.set_shader_parameter("art_size", size)
	material.set_shader_parameter("clip_size", clip_size)
	material.set_shader_parameter("clip_offset", clip_offset)
	material.set_shader_parameter("clip_cut", cut)
	return _mesh(quad, pos, material)

func _sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s

func _mesh(m: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _material(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _add_controller(c: XRController3D) -> void:
	c.button_pressed.connect(func(pressed: String):
		if pressed == "trigger_click" and _can_interact():
			_update_touch() # Mode must reflect this pose, even before the next physics tick.
			if _near_hands.get(c, false):
				return
			# Raycast on this controller at trigger time, never another hand's hover.
			var aim := CoreAim.of(c)
			var hit := _pick(aim.origin, -aim.basis.z)
			if hit and hit.collider == _portrait_area:
				_drag_c = c
				_drag_x = to_local(hit.position).x
			elif hit and hit.collider.has_meta("action"):
				_activate(hit.collider, c))
	c.button_released.connect(func(released: String):
		if released == "trigger_click" and _drag_c == c:
			_drag_c = null)
	var bar := BoxMesh.new()
	bar.size = Vector3(0.003, 0.003, 1.0)
	var ray := _mesh(bar, Vector3(0, 0, -0.5), _material(UiStyle.GLOW))
	var pivot := Node3D.new()
	pivot.top_level = true
	pivot.add_child(ray)
	c.add_child(pivot)
	_rays[c] = pivot

func _activate(button: Area3D, _controller: XRController3D) -> void:
	button.get_meta("action").call()

func _physics_process(delta: float) -> void:
	_update_anchor(delta)
	_controller_hits.clear()
	_update_touch()
	for c in _rays:
		if not is_instance_valid(c):
			continue
		var pivot: Node3D = _rays[c]
		pivot.visible = _can_interact() and not _near_hands.get(c, false)
		if not _can_interact() or _near_hands.get(c, false):
			continue
		var aim := CoreAim.of(c)
		var hit := _pick(aim.origin, -aim.basis.z)
		pivot.global_transform = aim
		pivot.scale = Vector3(1, 1, aim.origin.distance_to(hit.position) if hit else 0.6)
		if hit:
			_controller_hits[c] = hit.collider
	_update_button_colours()
	_follow_drag()

## While the trigger is held on the portrait, the pointer's sideways movement across the panel turns the avatar.
func _follow_drag() -> void:
	if _drag_c == null:
		return
	if not is_instance_valid(_drag_c) or not _can_interact() or _preview == null:
		_drag_c = null
		return
	var aim := CoreAim.of(_drag_c)
	var o := to_local(aim.origin)
	var d := global_transform.basis.inverse() * -aim.basis.z
	if absf(d.z) < 1e-4:
		return
	var x := o.x + d.x * (-o.z / d.z)   # where the ray crosses the panel's plane
	turn_by((x - _drag_x) * DRAG_TURN)
	_drag_x = x

## Turns the portrait's avatar by `radians` (the trigger drag; a test may call it).
func turn_by(radians: float) -> void:
	if _preview == null or is_zero_approx(radians):
		return
	_turn = wrapf(_turn + radians, -PI, PI)
	_preview.rotation.y = _turn
	var viewport := get_node_or_null("PortraitViewport") as SubViewport
	if viewport:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _reset_touch() -> void:
	if _touch:
		_touch.clear()
	_near_hands.clear()
	for model in _hand_poses:
		if is_instance_valid(model):
			model.forced_pose = _hand_poses[model]
	_hand_poses.clear()
	_hand_ready_after.clear()

func _update_touch() -> void:
	if not _can_interact():
		_reset_touch()
		return
	if _touch == null:
		_touch = load("res://scripts/foundation/avatar_keyboard_touch.gd").new()
	var keys := {}
	var bounds := Rect2()
	var first := true
	for label in _buttons:
		if label.length() != 1 and label not in ["space", "back", "shift"]:
			continue
		var button: Area3D = _buttons[label]
		var box: BoxShape3D = button.get_child(0).shape
		var rect := Rect2(Vector2(button.position.x, button.position.y) - Vector2(box.size.x, box.size.y) * 0.5, Vector2(box.size.x, box.size.y))
		keys[label] = rect
		bounds = rect if first else bounds.merge(rect)
		first = false
	if keys != _touch_keys:
		_touch.configure(keys, bounds, 0.01)
		_touch_keys = keys.duplicate()
	for c in _rays:
		if not is_instance_valid(c):
			continue
		var point: Vector3 = c.global_position
		var model: HandModel = null
		for child in c.get_children():
			if child is HandModel:
				model = child
				point = _finger_tip(model, point)
		var tracker := XRServer.get_tracker(c.tracker) as XRPositionalTracker
		var pose: XRPose = tracker.get_pose(c.pose) if tracker else null
		var valid := pose != null and pose.has_tracking_data
		var result: Dictionary = _touch.update(c, to_local(point), valid)
		_near_hands[c] = result.near
		if result.near and _buttons.has(result.hover):
			_controller_hits[c] = _buttons[result.hover]
		if model:
			if result.near and not _hand_poses.has(model):
				_hand_poses[model] = model.forced_pose
				model.forced_pose = "Point"
				_hand_ready_after[c] = Time.get_ticks_msec() + 200
			elif not result.near and _hand_poses.has(model):
				model.forced_pose = _hand_poses[model]
				_hand_poses.erase(model)
		# The Point animation itself must not push a key while the finger extends.
		if result.pressed != "" and Time.get_ticks_msec() >= int(_hand_ready_after.get(c, 0)):
			if _buttons.has(result.pressed) and _can_interact():
				_activate(_buttons[result.pressed], c)

func _set_face_colour(face: MeshInstance3D, colour: Color) -> void:
	if face.material_override is ShaderMaterial:
		(face.material_override as ShaderMaterial).set_shader_parameter("tint", colour)
	else:
		(face.material_override as StandardMaterial3D).albedo_color = colour

func _update_button_colours() -> void:
	for b in _buttons.values():
		var colour: Color = HOVER if _controller_hits.values().has(b) and _can_interact() else b.get_meta("colour")
		if b == _buttons.get("shift") and _shifted:
			colour = HOVER
		_set_face_colour(b.get_node("Face"), colour.darkened(0.55) if waiting else colour)
		for child in b.get_children():
			if child is Label3D:
				child.modulate = (Color(0.75, 0.83, 0.80) if b == _buttons.get("check") else Color(0.52, 0.60, 0.62)) if waiting else UiStyle.TEXT

func _input(event: InputEvent) -> void:
	if not _can_interact():
		if visible and event is InputEventKey:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_BACKSPACE:
			_back()
		elif event.keycode == KEY_SPACE:
			_space()
		elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_check()
		elif event.unicode > 0:
			var ch := char(event.unicode).to_upper()
			if ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZ'-":
				_key(ch)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var hit := _pick(cam.project_ray_origin(event.position), cam.project_ray_normal(event.position))
			if hit and hit.collider.has_meta("action"):
				hit.collider.get_meta("action").call()
				get_viewport().set_input_as_handled()

func _pick(from: Vector3, direction: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + direction * 3.0, LAYER)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	return get_world_3d().direct_space_state.intersect_ray(q)
