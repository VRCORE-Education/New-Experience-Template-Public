// Draws only where a classmate is hidden behind something, so every player stays visible through walls:
// in a gym the walls are virtual but the people are real. Used as a material_overlay on each part of a
// classmate's avatar (Classmates), in that student's colour.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, depth_test_inverted, blend_mix, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float strength = 0.55;
// Not drawn on someone close by (a classmate right in front of a friend): fades in between these distances.
// Distance is rotation-proof, so nothing slides when the head turns.
uniform float near_m = 3.0;
uniform float far_m = 5.0;
void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = tint.rgb;
	ALPHA = strength * (0.35 + 0.65 * rim) * smoothstep(near_m, far_m, length(VERTEX));
}
