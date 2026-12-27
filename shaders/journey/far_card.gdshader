shader_type spatial;
// A distant forest (or crowd, or skyline) of flat cut-out pictures, hundreds in one draw call.
// Each tree is one card that turns round its own upright trunk to face where the student stands (
// "they should be facing me all the time"). It follows the student's position only, never the way the head points,
// so it stays still in the world as the head turns (the comfort rule); it only turns as the student walks, slowly,
// as they are 15 m and more away. INSTANCE_CUSTOM.x picks the tree from the 2 x 2 picture and .y mirrors it or not;
// COLOR shades each copy a little differently. Cut-out (no blending), unshaded: the picture already holds the tree's
// light, and the scene's haze still softens it with distance.
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform vec3 tint = vec3(0.88);

varying vec3 shade;

void vertex() {
	shade = COLOR.rgb;
	vec2 cell = vec2(mod(INSTANCE_CUSTOM.x, 2.0), floor(INSTANCE_CUSTOM.x / 2.0));
	UV = (UV + cell) * 0.5;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float h = length(MODEL_MATRIX[1].xyz);
	// the eye's place, from the inverse view matrix (both eyes are within a few cm, so they agree at this distance)
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec2 to_eye = eye.xz - origin.xz;
	to_eye = length(to_eye) > 0.001 ? normalize(to_eye) : vec2(0.0, 1.0);
	vec3 across = vec3(to_eye.y, 0.0, -to_eye.x) * INSTANCE_CUSTOM.y;
	vec3 world = origin + across * VERTEX.x * h + vec3(0.0, VERTEX.y * h, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(to_eye.x, 0.0, to_eye.y, 0.0)).xyz);
}

void fragment() {
	vec4 c = texture(atlas, UV);
	ALBEDO = c.rgb * shade * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
