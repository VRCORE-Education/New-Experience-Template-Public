// Full-view fade used for teleports and pause (drawn on a small sphere around the head).
shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform vec4 color : source_color = vec4(0.0, 0.0, 0.0, 0.0);
void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
