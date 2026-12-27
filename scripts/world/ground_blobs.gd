class_name GroundBlobs
extends MultiMeshInstance3D
## Soft round shadows on the floor under the place's movers (Journey), everything a student can pick up and the three guides. They move, so the baked shade (GroundShade)
## leaves them out. One MultiMesh, one draw. A blob lies on the real floor and is pulled a little towards the eye
## before the depth test, so it shows on a scene's ground a few centimetres up too, and never slides when the head
## turns (a point moved along its own line of sight stays on the same spot of the screen).
## View only: each headset draws its own from what its own student sees.

const MAX := 120
const MOVER := 0.8            # a mover's blob, times its widest side
const PIECE := 0.6            # a piece's, times its widest side
const GUIDE := 0.9            # a guide's blob, metres across at life size
const HIGH := 0.6             # resting higher than this (a table, a branch): no blob on the floor under it
const LIFT_FADE := 1.5        # a carried thing's blob shrinks to half by this height above the floor

static var inst: GroundBlobs
var _mat: ShaderMaterial

func _ready() -> void:
	inst = self
	name = "GroundBlobs"
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.orientation = PlaneMesh.FACE_Y
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	multimesh = mm
	_mat = ShaderMaterial.new()
	_mat.shader = _shader()
	_mat.set_shader_parameter("blob", _texture())
	_mat.render_priority = 2
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 10, 120))   # they move: never culled as a whole
	set_meta("no_shade", true)

func _exit_tree() -> void:
	if inst == self:
		inst = null

## How dark the blobs are, from the mood's baked-shade colour: the same darkness as the shade under a tree,
## faint in the cloud's mist.
static func set_shade(shade: Color) -> void:
	if inst and inst._mat:
		inst._mat.set_shader_parameter("strength", clampf((1.0 - shade.get_luminance()) / 0.55, 0.0, 1.0))

func _process(_dt: float) -> void:
	if multimesh == null:
		return
	var n := 0
	var jp := get_parent()
	var kit: Variant = jp.get("kit") if jp else null
	if kit is Node and (kit as Node).get("things") is Dictionary:
		var things: Dictionary = (kit as Node).get("things")
		for id in things:
			if n >= MAX:
				break
			var t: Dictionary = things[id]
			var g := t.get("g") as Grabbable
			if g == null or not is_instance_valid(g) or not g.is_visible_in_tree():
				continue
			var p := g.global_position
			var held := g.holder >= 0 or bool(t.get("held", false))
			if p.y > HIGH and not held:
				continue
			if p.y < -0.3:
				continue
			var mover := str(t.get("kind", "")) == "mover"
			var side := maxf(g.size.x, g.size.z)
			var size := clampf(side * MOVER, 0.15, 1.6) if mover else 2.0 * clampf(side * PIECE, 0.06, 0.6)
			size *= 1.0 - clampf(p.y / LIFT_FADE, 0.0, 1.0) * 0.5
			multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(size, 1.0, size)), Vector3(p.x, 0.01, p.z)))
			n += 1
	if Guides.inst and Guides.inst.is_visible_in_tree():   # The three guides on the bank (they move: no baked shade)
		for who in Guides.inst._people:
			var r: Variant = (Guides.inst._people[who] as Dictionary).get("root")
			if n >= MAX or not (r is Node3D) or not is_instance_valid(r) or not (r as Node3D).is_visible_in_tree():
				continue
			var gp := (r as Node3D).global_position
			if absf(gp.y) > HIGH:
				continue
			var gs := clampf((r as Node3D).global_basis.get_scale().x, 0.1, 3.0)   # the guides shrink and grow with the world
			multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(GUIDE * gs, 1.0, GUIDE * gs)), Vector3(gp.x, 0.01, gp.z)))
			n += 1
	multimesh.visible_instance_count = n

static var _tex: Texture2D
static func _texture() -> Texture2D:
	if _tex:
		return _tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			img.set_pixel(x, y, Color(1, 1, 1, (1.0 - smoothstep(0.05, 1.0, r)) * 0.7))   # soft all the way out
	_tex = ImageTexture.create_from_image(img)
	return _tex

static func _shader() -> Shader:
	var s := Shader.new()
	s.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D blob : source_color, filter_linear;
uniform vec4 shade : source_color = vec4(0.1, 0.08, 0.15, 1.0);   // a cool dark, up to 70% (the texture)
uniform float strength = 1.0;
uniform float lift = 0.25;
void vertex() {
	vec3 vp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = length(vp);
	POSITION = PROJECTION_MATRIX * vec4(vp * (max(d - lift, 0.05) / d), 1.0);
}
void fragment() {
	ALBEDO = shade.rgb;
	ALPHA = texture(blob, UV).a * shade.a * strength;
}
"""
	return s
