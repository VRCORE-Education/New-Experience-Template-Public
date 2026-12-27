// A classmate standing in another trade room, drawn as a soft see-through ghost in their colour (Classmates, when
// Classmates.ghost_for says so). Unlike xray.gdshader it draws whether or not something is in front, and through
// everything: the people are real, and a ghost only shows when they are within a few metres. `fade` (0 to 1) is
// how much of the ghost shows. Distance and facing only, so nothing slides when the head turns.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, depth_test_disabled, blend_mix, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float fade = 1.0;
void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.25);
	ALPHA = fade * (0.3 + 0.5 * rim);
}
