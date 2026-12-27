// A classmate's avatar seen through anything virtual in the way, only where it's hidden (depth test inverted), in
// their colour: the overlay on KidClassmates' bodies and heads, so every student stays visible through the rooms'
// walls (the walls are virtual, the people are real). shaders/xray.gdshader's look on the kid avatar's shape
// (people_body.gdshaderinc): not drawn on someone close by, fading in between near_m and far_m. Distance only, so
// nothing slides when the head turns. COLOR.a scales it per instance.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, depth_test_inverted, blend_mix, fog_disabled, shadows_disabled;

#include "res://shaders/people/people_body.gdshaderinc"

uniform float strength = 0.55;
uniform float near_m = 3.0;
uniform float far_m = 5.0;

void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(v_team.rgb, vec3(1.0), 0.2);
	ALPHA = strength * (0.35 + 0.65 * rim) * smoothstep(near_m, far_m, length(VERTEX)) * v_team.a;
}
