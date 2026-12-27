// A classmate's soft shadow on the ground (KidClassmates): SunShadows' blob, drawn on whatever virtual ground is
// under their real feet. Students stand on the gym floor, but a room's ground (dirt, a walkway, a floor slab) can sit
// up to about 15 cm higher, so the blob lies on the real floor and is pulled `lift` metres towards the eye before
// the depth test: it shows on any ground a little above it, and anything really between the eye and the classmate
// still covers it. Moving a point along its own line of sight keeps it on the same spot of the screen, in each eye,
// so it doesn't slide when the head turns.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D blob : source_color, filter_linear;
uniform vec4 shade : source_color = vec4(0.1, 0.08, 0.15, 1.0);
uniform float lift = 0.3;

void vertex() {
	vec3 vp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = length(vp);
	POSITION = PROJECTION_MATRIX * vec4(vp * (max(d - lift, 0.05) / d), 1.0);
}

void fragment() {
	ALBEDO = shade.rgb;
	ALPHA = texture(blob, UV).a * shade.a;
}
