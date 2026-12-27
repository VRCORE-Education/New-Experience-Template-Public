class_name AvatarPreview
extends Node3D
## A student's own avatar in a look, standing at its origin and facing +Z: what the Avatar UI shows beside its
## choices (AvatarPanel.preview_for), so a student sees the avatar their classmates will see. The same parts and
## shader as Classmates, at the old adult avatars' size (SHOW_EYE; the panel scales it), hands bare.

## The eye height it's shown at (m): the Avatar UI's portrait is framed for the old adult avatars' eyes (1.66), so the
## child is shown near that size, a little under so the tallest hair (a top knot, a high ponytail) stays in the frame.
const SHOW_EYE := 1.56

var look := {}
var _mms := {}      # part kind -> MultiMeshInstance3D
var _mat: ShaderMaterial

static func make(lk: Dictionary) -> AvatarPreview:
	var p := AvatarPreview.new()
	p.set_look(lk)
	return p

## Rebuilds the parts for a new look (only those that changed).
func set_look(lk: Dictionary) -> void:
	look = AvatarLook.normalised(lk)
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = Classmates.BODY_SHADER
		_mat.set_shader_parameter("eye_rest", AvatarParts.EYE_REST)
		_mat.set_shader_parameter("hip_rest", AvatarParts.HIP_REST)
	var parts := AvatarLook.parts(look)
	var eye := Vector3(0, AvatarParts.EYE_REST, 0)
	# facing +Z (towards the student): the avatar's own -Z turned half round
	var face := Basis(Vector3.UP, PI)
	var poses := {"body": Transform3D(face, eye), "legs": Transform3D(face, eye), "head": Transform3D(face, eye), "hair": Transform3D(face, eye),
		"hand": Transform3D(face * Basis(Vector3.UP, -0.25), eye + face * Vector3(-0.24, -0.6, -0.22)),
		"hand_r": Transform3D(face * Basis(Vector3.UP, 0.25), eye + face * Vector3(0.24, -0.6, -0.22))}
	var k := SHOW_EYE / AvatarParts.EYE_REST
	for kind in poses:
		var xf: Transform3D = poses[kind]
		poses[kind] = Transform3D(xf.basis.scaled(Vector3(k, k, k)), xf.origin * k)
	var custom := Color(AvatarParts.EYE_REST, AvatarParts.EYE_REST, AvatarLook.trim_z(look) + 1.0, AvatarLook.packed(look))
	for kind in poses:
		var path: String = parts[kind]
		var mi: MultiMeshInstance3D = _mms.get(kind)
		if mi == null:
			mi = MultiMeshInstance3D.new()
			mi.name = kind
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.instance_count = 1
			mi.multimesh = mm
			mi.material_override = _mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_mms[kind] = mi
		mi.visible = path != ""
		if path == "":
			continue
		var mesh := AvatarLook.mesh(path)
		if mi.multimesh.mesh != mesh:
			mi.multimesh.mesh = mesh
			mi.multimesh.instance_count = 1
		mi.multimesh.set_instance_transform(0, poses[kind])
		mi.multimesh.set_instance_color(0, Color(AvatarLook.colour(look).srgb_to_linear(), 0.0))
		mi.multimesh.set_instance_custom_data(0, custom)
