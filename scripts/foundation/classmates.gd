class_name Classmates
extends Node3D
## Everyone else in the class, drawn where they really stand, as the kid avatars they picked at the
## Avatar UI (AvatarLook, AvatarParts: body, top, bottoms, face, skin tone, hairstyle and colours), seen through
## anything virtual in the way (shaders/people/people_xray.gdshader: the walls are virtual, the people are real),
## with their first name over their head (NameTags).
##
## In place of the Core SDK's stand-in
## bodies: each avatar scaled to the student's standing height (a crouch bends the legs), the head turning with
## their head, the body with its yaw, a bare fist at each controller. Drawn waist up on low and medium graphics
## (AvatarLook.legs_at).
##
## The draw-call budget for 40 students: every part variant (a top, a face, a hairstyle...) is one MultiMesh per
## layer ("real" and "ghost"), so the class costs a draw call per variant in use, however many students share it,
## plus the x-ray pass on tops and heads. Anyone further than LOD_M (most of a 12 x 18 m gym) and every
## ghost is the far avatar: one mesh per build and two hands. A full class costs about as many draws as the old
## one-skinned-mesh stand-ins (tests/test_classmates.gd measures it), with real avatars.
##
## A game can still:
##   - ghost_for: draw a classmate as a see-through ghost from where they stand (someone in another virtual room, say);
##   - wear() / is_wearing(): put something on a classmate's head (an item named "hat" pulls the hair inside it);
##   - set_light(): light the avatars as its world is lit (default: a fixed toy light, the same everywhere);
##   - drawn = false: draw classmates its own way (count still says how many are in range);
##   - body_for / make_body: draw some classmates as the game's own body in place of their kid avatar
##     (a hero, say), keeping their name tag, floor shadow and worn items.
##
## Fed by Player from Net.snapshot_received (20 times a second), in the gym's frame, and eased between snapshots.

const BODY_SHADER := preload("res://shaders/people/people_body.gdshader")
const BLOB_SHADER := preload("res://shaders/people/people_blob.gdshader")
const GHOST_SHADER := preload("res://shaders/people/people_ghost.gdshader")
const XRAY_SHADER := preload("res://shaders/people/people_xray.gdshader")
const HAT_XRAY := preload("res://shaders/xray.gdshader")
const HAT_GHOST := preload("res://shaders/ghost.gdshader")

## Further than this and a classmate isn't drawn (the gym is 12 x 18 m, so everyone in it is).
const RADIUS := 40.0
const MAX := 40                 # classmates drawn (Config's most students in a class)
const LOOK_AHEAD := 8.0         # a fist points from the hand to here along the head's look (metres)
const SNAP_DT := 0.05           # poses ease over one snapshot interval (20 a second)
const EVERY_FRAME_M := 6.0      # a classmate nearer than this is posed every frame; beyond it, every other frame
const CULL_GROW := 1.9          # a part variant's box: round its students' origins by this (a body reaches the floor)
## Further than this, the far avatar (AvatarLook.lod_parts)... (6 and 5
## keep a class of 40 across the gym inside the old stand-ins' 80 draws, tests/test_classmates.gd)
const LOD_M := 6.0
const LOD_BACK_M := 5.0         # ...until they come nearer than this (no flicker at the line)
const TAG_LIFT := 0.08          # name tags this much over NameTags' own height, clear of a hat's crown
## Where a worn item's frame sits in the head's (eyes at the origin, -Z ahead), in the child's metres: the middle of
## the skull, just under its crown (the child's crown is 0.105 m over the eyes).
const WEAR_AT := Vector3(0.0, 0.0, 0.035)
## Inside a hat, in the head's frame (an ellipsoid from its brim up): a classmate wearing an item named "hat" has
## the hair above the brim drawn inside it (people_body.gdshaderinc), so nothing pokes through. Fits a
## builder's hard hat; a game with another hat may set the shader's hat_c and hat_r.
const HAT_INSIDE_C := Vector3(0.0, 0.035, 0.055)
const HAT_INSIDE_R := Vector3(0.135, 0.2, 0.15)
## In a classmate's instance data (the glow's place, which has no use without teams): a hat is on.
const HAT_FLAG := 2.0
## A classmate's soft shadow on the floor: this radius (m) for the child, scaled with them.
const BLOB_R := 0.3
## set_light(): how a world's light falls on an avatar (the sun's colour times SUN_K, a fill from the sky and the
## ground times the ambient and FILL_K, each colour taken TINT of the way from white).
const SUN_K := 0.42
const FILL_K := 1.15
const TINT := 0.5
## Fists turned out a little about their own forward (radians; the right hand's, the left's is the mirror) and tipped
## forward, so a thumb lies forward along the top as on a controller rather than pointing in at the body or up.
const FIST_ROLL := 0.3
const FIST_TIP := 0.8
## A student's parts: [kind, the pose it takes (0 body, 1 head, 2 left hand, 3 right hand)].
const PARTS := [["body", 0], ["legs", 0], ["head", 1], ["hair", 1], ["hand", 2], ["hand_r", 3]]
## The parts seen through walls: the top and the head, so everyone still shows through anything virtual. The legs
## are left out: up to a draw call per kind of bottoms saved, for 40 students.
const XRAY_PARTS := ["body", "head"]
const LAYERS := ["real", "ghost"]

var tags: NameTags
var count := 0       # in range now (tests and the wrist)
## A game's say in how each classmate is drawn, from where their head is (gym frame): a value below 0 draws them as
## usual; 0 to 1 draws them as a see-through ghost that much (0 hides them, and their name tag). Useful
## for classmates in another virtual room. Unset: everyone as usual.
static var ghost_for: Callable
## A ghost's colour for every ghost (gold, say), in place of each classmate's
## top colour; alpha 0 keeps their own colour. ghost_sparkle (0 to 1) adds small twinkles fixed in the world.
## ghost_for may also take the seat as a second argument (head, seat), for a game that decides by who it is.
static var ghost_tint := Color(0, 0, 0, 0)
static var ghost_sparkle := 0.0
## A game's say in a classmate's look (seat, look from the Avatar UI) -> the look to draw: a game can dress a
## player as the character they picked in its lobby. Unset: the Avatar UI's look.
static var look_for: Callable
## A game's own body for a classmate, in place of their kid avatar: body_for(seat) gives a key for the body they
## wear ("" for their usual avatar), make_body(key) builds it (a Node3D with follow(head, head_turn, left_hand,
## right_hand, stand, dt), poses in this node's frame, and set_xray(tint)). Classmates keeps one per seat, poses it
## each time it would pose their avatar, and frees it when they go or change back. A ghost (ghost_for) is drawn as
## the usual ghost. Unset: everyone as their kid avatar.
static var body_for: Callable
static var make_body: Callable
## true: a classmate's own body (body_for) is drawn as their ghost too, by calling its set_ghost(g, tint, sparkle)
## (g below 0: drawn as usual), in place of the usual ghost.
static var own_ghosts := false
## Seats the class's facilitator made teachers (Sim.teachers): their name tag says "Teacher" instead of their name.
static var teachers: Array = []
## Whether the avatars (and their name tags) are drawn. A game that draws classmates its own way sets this false;
## count still says how many are in range.
var drawn := true:
	set(v):
		drawn = v
		if not v:
			_people.clear()
			draw_info.clear()
## Whether classmates are drawn with legs, from this headset's graphics level (AvatarLook.legs_at). force_legs (0
## off, 1 on) overrides it, for tests and pictures.
var legs := true
var force_legs := -1
## What was drawn this frame, by seat: {"head" (eyes, gym frame), "ghost" (-1 as usual, else how much), "far",
## "keys" (the parts' meshes), "pose" (each part's transform)}. For tests.
var draw_info := {}

var _bodies := {}               # seat -> {"key": String, "node": Node3D} (body_for)
var _people := {}               # seat -> {"a": pose, "b": pose, "t": seconds since b, "pose": drawn now, ...}
var _worn := {}                 # seat -> item -> {"node": Node3D, "make": Callable, "kind": -1 own look / 1 ghost}
var _mm := {}                   # layer -> mesh path -> its MultiMesh's id (below)
var _mmi: Array[MultiMeshInstance3D] = []
var _mmm: Array[MultiMesh] = []
var _cnt := PackedInt32Array()
var _lo := PackedVector3Array()
var _hi := PackedVector3Array()
var _box: Array[AABB] = []
var _body_mat: ShaderMaterial
var _ghost_mat: ShaderMaterial
var _xray_mat: ShaderMaterial
var _frame := 0
var _blobs: MultiMeshInstance3D
var _here := Vector3(0, 1.6, 0)   # this student's head (gym frame), from update()

func _ready() -> void:
	_body_mat = ShaderMaterial.new()
	_body_mat.shader = BODY_SHADER
	_ghost_mat = ShaderMaterial.new()
	_ghost_mat.shader = GHOST_SHADER
	_xray_mat = ShaderMaterial.new()
	_xray_mat.shader = XRAY_SHADER
	for m: ShaderMaterial in [_body_mat, _ghost_mat, _xray_mat]:
		m.set_shader_parameter("eye_rest", AvatarParts.EYE_REST)
		m.set_shader_parameter("hip_rest", AvatarParts.HIP_REST)
		m.set_shader_parameter("hat_c", HAT_INSIDE_C)
		m.set_shader_parameter("hat_r", HAT_INSIDE_R)
	_blobs = _make_blobs()
	# every part loaded now, not when a student first wears it (a load from storage mid-session is a hitch)
	for path in AvatarLook.all_paths():
		AvatarLook.mesh(path)
	for layer in LAYERS:
		_mm[layer] = {}
	tags = NameTags.new()
	tags.name = "NameTags"
	add_child(tags)

## A student's colour (sRGB): the top colour they picked (AvatarLook.colour), or their seat's own look's until they
## pick. For their name tag, x-ray, ghost and the laptop's overview.
static func colour_of(seat: int) -> Color:
	return AvatarLook.colour(look_of(seat), seat)

## The look a classmate is drawn in: the Avatar UI's, or the game's (look_for).
static func look_of(seat: int) -> Dictionary:
	var lk: Dictionary = Net.looks.get(seat, {})
	if look_for.is_valid():
		var v: Variant = look_for.call(seat, lk)
		if v is Dictionary:
			return v
	return lk

## Lights the avatars as a world is lit: {"sun" Euler degrees of the sun's turn, "sun_colour", "sun_energy",
## "sky_horizon", "ground_horizon", "ambient"}, in the world's frame and per vertex (people_body.gdshaderinc,
## world_lit). Not called, the avatars keep a fixed toy light, as the Avatar UI's preview does.
func set_light(light: Dictionary) -> void:
	var turn := Basis(Quaternion.from_euler(Vector3(light.sun) * (PI / 180.0)))
	var to_sun := turn.z.normalized()   # a DirectionalLight3D shines along its -z
	var sun_c: Color = light.sun_colour
	sun_c = Color.WHITE.lerp(sun_c, TINT)
	var sun := Vector3(sun_c.r, sun_c.g, sun_c.b) * float(light.sun_energy) * SUN_K
	var amb := float(light.ambient) * FILL_K
	var sky_c: Color = Color.WHITE.lerp(light.sky_horizon, TINT * 0.6)
	var ground_c: Color = Color.WHITE.lerp(light.ground_horizon, TINT * 0.6)
	for m: ShaderMaterial in [_body_mat, _ghost_mat, _xray_mat]:
		m.set_shader_parameter("world_lit", true)
		m.set_shader_parameter("sun_dir", to_sun)
		m.set_shader_parameter("sun_col", sun)
		m.set_shader_parameter("sky_fill", Vector3(sky_c.r, sky_c.g, sky_c.b) * amb)
		m.set_shader_parameter("ground_fill", Vector3(ground_c.r, ground_c.g, ground_c.b) * amb)

## The materials its MultiMeshes may draw with (to compile before they're needed).
func warm_materials() -> Array:
	return [_body_mat, _ghost_mat, _xray_mat]

## The mesh those materials go on (ShaderWarmup): an avatar part, so the warm-up draws the parts' vertex layout.
func warm_mesh() -> Mesh:
	var paths := AvatarLook.all_paths()
	return AvatarLook.mesh(str(paths[0])) if paths.size() > 0 else null

## A soft dark disc under each classmate (one draw for the class), lying on the real floor.
func _make_blobs() -> MultiMeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.orientation = PlaneMesh.FACE_Y
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	var m := MultiMeshInstance3D.new()
	m.name = "Blobs"
	m.multimesh = mm
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 40, 400))   # they move: never culled as a whole
	var bm := ShaderMaterial.new()
	bm.shader = BLOB_SHADER
	bm.set_shader_parameter("blob", _blob_texture())
	bm.render_priority = 1
	m.material_override = bm
	add_child(m)
	return m

static var _blob_tex: Texture2D
static func _blob_texture() -> Texture2D:
	if _blob_tex:
		return _blob_tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			img.set_pixel(x, y, Color(1, 1, 1, (1.0 - smoothstep(0.05, 1.0, r)) * 0.7))   # soft all the way out, darkest in the middle
	_blob_tex = ImageTexture.create_from_image(img)
	return _blob_tex

# ------------------------------------------------------------------ what they wear
## Something worn on a classmate's head (a hard hat, a cap, a badge): `make` builds it (a Callable returning a Node3D
## in the head's frame: y up from the head's middle, -z the way they face), or an empty Callable takes it off. Kept
## through a change of look, drawn as a ghost with the rest of them. An item named "hat" pulls the hair inside it.
func wear(seat: int, item: String, make: Callable) -> void:
	var mine: Dictionary = _worn.get(seat, {})
	if mine.has(item):
		((mine[item] as Dictionary).node as Node).queue_free()
		mine.erase(item)
	if make.is_valid():
		var n: Node3D = make.call()
		n.visible = false   # until they're posed
		add_child(n)
		var w := {"node": n, "make": make, "kind": 0, "meshes": [], "xray": null, "ghost": null}
		var tint := _tint(seat)
		var xm := ShaderMaterial.new()
		xm.shader = HAT_XRAY
		xm.set_shader_parameter("tint", tint)
		var gm := ShaderMaterial.new()
		gm.shader = HAT_GHOST
		gm.set_shader_parameter("tint", tint)
		w.xray = xm
		w.ghost = gm
		for mi in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
			var m := mi as MeshInstance3D
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.set_meta("own_override", m.material_override)
			(w.meshes as Array).append(m)
		mine[item] = w
	if mine.is_empty():
		_worn.erase(seat)
	else:
		_worn[seat] = mine

## Whether a classmate is wearing an item (wear()).
func is_wearing(seat: int, item: String) -> bool:
	return (_worn.get(seat, {}) as Dictionary).has(item)

## A seat's colour for its x-ray and ghost (the top's colour, a little lighter, as Classmates had it).
func _tint(seat: int) -> Color:
	return AvatarLook.colour(look_of(seat), seat).lightened(0.2)

## A worn item drawn as usual (g below 0, with the x-ray pass) or as a ghost g of the way (0 hidden).
static func _worn_as(w: Dictionary, g: float) -> void:
	var kind := -1 if g < 0.0 else 1
	if int(w.kind) != kind:
		w.kind = kind
		for m: MeshInstance3D in w.meshes:
			if not is_instance_valid(m):
				continue
			m.material_override = m.get_meta("own_override", null) if kind < 0 else w.ghost
			m.material_overlay = w.xray if kind < 0 else null
	if kind > 0:
		(w.ghost as ShaderMaterial).set_shader_parameter("fade", g)

# ------------------------------------------------------------------ poses
## The class as the last snapshot has it, without this headset's own seat; `here` is this student's head.
func update(players: Array, here: Vector3) -> void:
	_here = here
	var seen := {}
	for p in players:
		var seat := int(p.seat)
		var h: Vector3 = p.head
		if Vector2(h.x - here.x, h.z - here.z).length() > RADIUS:
			continue
		seen[seat] = true
		if not drawn:
			continue
		var pose := {"head": h, "hq": p.hq as Quaternion, "lh": p.lh as Vector3, "rh": p.rh as Vector3}
		if _people.has(seat):
			var e: Dictionary = _people[seat]
			e.a = e.pose
			e.b = pose
			e.t = 0.0
		elif _people.size() < MAX:
			_people[seat] = {"a": pose, "b": pose, "t": 0.0, "pose": pose}
	for seat in _people.keys():
		if not seen.has(seat):
			_people.erase(seat)
			draw_info.erase(seat)
	for seat in _bodies.keys():
		if not seen.has(seat):
			_drop_body(seat)
	for seat in _worn.keys():   # someone gone takes off what they wore (the game puts it back if they return)
		if not seen.has(seat):
			for item in (_worn[seat] as Dictionary).keys():
				wear(int(seat), item, Callable())
	count = seen.size()

static func _blend(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	if k >= 1.0:
		return b
	var lh: Vector3 = b.lh if (a.lh as Vector3) == Vector3.ZERO or (b.lh as Vector3) == Vector3.ZERO else (a.lh as Vector3).lerp(b.lh, k)
	var rh: Vector3 = b.rh if (a.rh as Vector3) == Vector3.ZERO or (b.rh as Vector3) == Vector3.ZERO else (a.rh as Vector3).lerp(b.rh, k)
	return {"head": (a.head as Vector3).lerp(b.head, k), "hq": (a.hq as Quaternion).slerp(b.hq, k), "lh": lh, "rh": rh}

## Where each part of a student's avatar goes, in the gym's frame, scaled by s about each part's own origin. Pure, for
## tests: [body (at the eyes, turned by the head's yaw only, upright), head (at the eyes, turned with the whole head),
## left fist, right fist (each at its hand, aimed along the look)]. A hand the headset isn't tracking (zero) hangs at
## that side.
static func pose_parts(head: Vector3, hq: Quaternion, lh: Vector3, rh: Vector3, s := 1.0) -> Array:
	var look := Basis(hq.normalized())
	var f := -look.z
	var body := Basis(Vector3.UP, atan2(-f.x, -f.z))
	if lh == Vector3.ZERO:
		lh = head + body * (Vector3(-0.21, -0.66, -0.02) * s)
	if rh == Vector3.ZERO:
		rh = head + body * (Vector3(0.21, -0.66, -0.02) * s)
	var k := Vector3(s, s, s)
	var l := fist_xform(lh, head, f, -FIST_ROLL)
	var r := fist_xform(rh, head, f, FIST_ROLL)
	return [Transform3D(body.scaled_local(k), head), Transform3D(look.scaled_local(k), head),
		Transform3D(l.basis.scaled_local(k), l.origin), Transform3D(r.basis.scaled_local(k), r.origin)]

## A fist at the hand, -Z towards LOOK_AHEAD metres along where they look (presence carries no hand rotation, so
## the head's look is the best guess at how a hand is held), rolled about that by `roll` (FIST_ROLL).
static func fist_xform(hand: Vector3, head: Vector3, look_dir: Vector3, roll := 0.0) -> Transform3D:
	var to := head + look_dir.normalized() * LOOK_AHEAD - hand
	if to.length() < 0.01:
		to = look_dir
	to = to.normalized()
	var up := Vector3.UP if absf(to.y) < 0.98 else Vector3.BACK
	return Transform3D(Basis.looking_at(to, up) * Basis(Vector3.BACK, -roll) * Basis(Vector3.RIGHT, -FIST_TIP), hand)

# ------------------------------------------------------------------ drawing
func _process(delta: float) -> void:
	_draw_all(delta)

func _draw_all(delta: float) -> void:
	var want := AvatarLook.legs_at(Core.graphics.level) if Core.graphics else true
	if force_legs >= 0:
		want = force_legs == 1
	if want != legs:
		legs = want
		for seat in _people:
			(_people[seat] as Dictionary).erase("keys")
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var me := _here
	var eye := cam.global_position if cam else me
	_cnt.fill(0)
	_lo.fill(Vector3.INF)
	_hi.fill(-Vector3.INF)
	_frame += 1
	var ghost_for := Classmates.ghost_for
	_ghost_mat.set_shader_parameter("sparkle", Classmates.ghost_sparkle)
	var nb := 0   # blobs this frame
	for seat in _people:
		var e: Dictionary = _people[seat]
		e.t = float(e.t) + delta
		# their parts, again only when their look changes (looked at twice a second, staggered)
		if not e.has("keys") or (_frame + int(seat)) % 30 == 0:
			var look: Dictionary = look_of(int(seat))
			if not e.has("keys") or look != e.get("look_src", null):
				var lk := AvatarLook.normalised(look, int(seat))
				e.look_src = look.duplicate()
				e.keys = AvatarLook.parts(lk, legs)
				e.lod_keys = AvatarLook.lod_parts(lk, legs)
				e.packed = AvatarLook.packed(lk)
				e.trim_z = AvatarLook.trim_z(lk)
				e.lin = AvatarLook.colour(lk).lightened(0.2).srgb_to_linear()
				e.slots = {}
				for item in _worn.get(seat, {}):   # a new top colour: the hat's outline and ghost follow
					var w: Dictionary = _worn[seat][item]
					(w.xray as ShaderMaterial).set_shader_parameter("tint", _tint(int(seat)))
					(w.ghost as ShaderMaterial).set_shader_parameter("tint", _tint(int(seat)))
		var last: Vector3 = (e.b as Dictionary).head
		var g := -1.0
		if ghost_for.is_valid():
			g = float(ghost_for.call(last, int(seat)) if ghost_for.get_argument_count() >= 2 else ghost_for.call(last))
		var worn: Dictionary = _worn.get(seat, {})
		if g >= 0.0 and g <= 0.001:
			# a ghost faded right out: nothing drawn, nothing posed
			for item in worn:
				((worn[item] as Dictionary).node as Node3D).visible = false
			if _bodies.has(seat):
				((_bodies[seat] as Dictionary).node as Node3D).visible = false
			draw_info.erase(seat)
			e.erase("p")
			continue
		var every: int = e.get("every", 1)
		var posed: bool = not e.has("p") or (_frame + int(seat)) % every == 0
		if posed:
			var dt := delta * every
			var stand: float = e.get("stand", last.y)
			# their standing height follows them up at once and down slowly (1 cm a second), so a crouch bends the legs
			stand = maxf(last.y, move_toward(stand, last.y, 0.01 * dt))
			e.stand = stand
			e.every = 1 if me.distance_squared_to(last) < EVERY_FRAME_M * EVERY_FRAME_M else 2
			var pose := _blend(e.a, e.b, clampf(float(e.t) / SNAP_DT, 0.0, 1.0))
			e.pose = pose
			e.sc = AvatarLook.scale_for(stand)
			e.p = pose_parts(pose.head, pose.hq, pose.lh, pose.rh, e.sc)
			var far_m := LOD_BACK_M if bool(e.get("far", false)) else LOD_M
			e.far = eye.distance_squared_to(pose.head) > far_m * far_m
			# standing and present eye heights to the centimetre (the legs don't need finer), the top colour, the look
			e.custom = Color(snappedf(stand, 0.01), snappedf((pose.head as Vector3).y, 0.01),
				float(e.trim_z) + (HAT_FLAG if (_worn.get(seat, {}) as Dictionary).has("hat") else 0.0), float(e.packed))
		var head: Vector3 = (e.pose as Dictionary).head
		var ghost := g >= 0.0
		var lod := ghost or bool(e.far)
		var own := _own_body(int(seat), ghost)
		if own and own_ghosts and own.has_method("set_ghost"):
			var tint: Color = Classmates.ghost_tint if Classmates.ghost_tint.a > 0.0 else _tint(int(seat))
			own.call("set_ghost", g, tint, Classmates.ghost_sparkle)
		if own:
			if posed:
				var pz: Dictionary = e.pose
				own.call("follow", pz.head, pz.hq, pz.lh, pz.rh, float(e.stand), delta * int(e.get("every", 1)))
		else:
			var lin: Color = Classmates.ghost_tint.srgb_to_linear() if ghost and Classmates.ghost_tint.a > 0.0 else e.lin
			_add(e, "ghost" if ghost else "real", lod, Color(lin, g if ghost else 1.0))
		draw_info[seat] = {"head": head, "ghost": g, "far": e.far, "keys": e.lod_keys if lod else e.keys, "pose": e.p,
			"own": own != null}
		for item in worn:
			var w: Dictionary = worn[item]
			var n: Node3D = w.node
			# a game's own body may have its face in its own place: wear_at(), in this node's frame, at the eyes
			n.transform = (own.call("wear_at") if own and own.has_method("wear_at") else e.p[1] as Transform3D) * Transform3D(Basis(), WEAR_AT)
			n.visible = true
			_worn_as(w, g)
		if not ghost and nb < MAX:
			# a soft shadow on the floor under them
			var r := BLOB_R * float(e.sc)
			_blobs.multimesh.set_instance_transform(nb, Transform3D(Basis.from_scale(Vector3(r * 2.0, 1.0, r * 2.0)),
				Vector3(head.x, 0.01, head.z)))
			nb += 1
		var nm: String = "Teacher" if int(seat) in teachers else Net.names.get(seat, "")
		if nm != "" and (not ghost or g >= 0.99):   # no tag on a half-faded ghost
			tags.put(seat, nm, head + Vector3(0, TAG_LIFT, 0), AvatarLook.colour(look_of(int(seat)), int(seat)))
	tags.end_frame(delta)
	if _blobs.multimesh.visible_instance_count != nb:
		_blobs.multimesh.visible_instance_count = nb
	# Counts, boxes and the x-ray pass change rarely: touch the engine only when they do.
	for id in _mmi.size():
		var mi := _mmi[id]
		var n := _cnt[id]
		var mm := _mmm[id]
		if mm.visible_instance_count != n:
			mm.visible_instance_count = n
			mi.visible = n > 0
		if n > 0:
			var lo := (_lo[id] - Vector3.ONE * CULL_GROW).snapped(Vector3.ONE * 0.5) - Vector3.ONE * 0.5
			var hi := (_hi[id] + Vector3.ONE * CULL_GROW).snapped(Vector3.ONE * 0.5) + Vector3.ONE * 0.5
			var box := AABB(lo, hi - lo)
			if box != _box[id]:
				_box[id] = box
				mm.custom_aabb = box

## The game's own body a classmate wears now (body_for), made the first time; null for their usual avatar.
func _own_body(seat: int, ghost: bool) -> Node3D:
	var key: String = str(body_for.call(seat)) if body_for.is_valid() and make_body.is_valid() and (own_ghosts or not ghost) else ""
	var b: Dictionary = _bodies.get(seat, {})
	if not b.is_empty() and b.key == key:
		(b.node as Node3D).visible = true
		return b.node
	if not b.is_empty():
		_drop_body(seat)
	if key == "":
		return null
	var n: Node3D = make_body.call(key)
	if n == null:
		return null
	add_child(n)
	if n.has_method("set_xray"):
		n.call("set_xray", _tint(seat))
	_bodies[seat] = {"key": key, "node": n}
	return n

func _drop_body(seat: int) -> void:
	var b: Dictionary = _bodies.get(seat, {})
	_bodies.erase(seat)
	if not b.is_empty() and is_instance_valid(b.node):
		(b.node as Node).queue_free()

## One classmate into a layer's MultiMeshes.
func _add(e: Dictionary, layer: String, lod: bool, col: Color) -> void:
	var sk := layer + ("_far" if lod else "")
	var slots: Array = (e.slots as Dictionary).get(sk, [])
	if slots.is_empty():
		var keys: Dictionary = e.lod_keys if lod else e.keys
		for part in PARTS:
			var path: String = keys[part[0]]
			if path != "":
				slots.append([_part_mm(layer, path, part[0]), part[1]])
		e.slots[sk] = slots
	for sl in slots:
		var id: int = sl[0]
		var i := _cnt[id]
		if i >= MAX:
			continue
		var mm := _mmm[id]
		var xf: Transform3D = e.p[sl[1]]
		mm.set_instance_transform(i, xf)
		mm.set_instance_color(i, col)
		mm.set_instance_custom_data(i, e.custom)
		_lo[id] = _lo[id].min(xf.origin)
		_hi[id] = _hi[id].max(xf.origin)
		_cnt[id] = i + 1

## A part variant's MultiMesh in a layer, made the first time a student wears it there. Bodies and heads drawn as
## usual carry the x-ray pass (hands don't: a fist in front of its own owner would glow through them).
func _part_mm(layer: String, path: String, kind: String) -> int:
	if _mm[layer].has(path):
		return int(_mm[layer][path])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = AvatarLook.mesh(path)
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-30, -4, -30), Vector3(60, 16, 60))   # the shader moves legs to the floor
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	mi.name = "%s_%s" % [layer, path.get_file().get_basename()]
	mi.material_override = _ghost_mat if layer == "ghost" else _body_mat
	if layer == "real" and kind in XRAY_PARTS:
		mi.material_overlay = _xray_mat
	add_child(mi)
	var id := _mmi.size()
	_mm[layer][path] = id
	_mmi.append(mi)
	_mmm.append(mm)
	_cnt.append(0)
	_lo.append(Vector3.INF)
	_hi.append(-Vector3.INF)
	_box.append(mm.custom_aabb)
	return id

## Triangles and draw calls the classmates cost now (tests and the perf pass): their MultiMeshes, not worn items.
func cost() -> Dictionary:
	var tris := 0
	var calls := 0
	for mi in _mmi:
		if mi.visible:
			tris += _tris(mi.multimesh.mesh) * mi.multimesh.visible_instance_count
			calls += 2 if mi.material_overlay else 1
	return {"triangles": tris, "draw_calls": calls}

static func _tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += m.surface_get_array_index_len(s) / 3
	return n
