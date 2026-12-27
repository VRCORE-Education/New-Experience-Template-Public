shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform sampler2D sprite : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float source_edge = 0.25;
uniform float target_edge = 0.05;
uniform bool mirrored_corners = false;
uniform float target_edge_y = 0.06;
uniform bool symmetric_ends = false;
uniform bool key_profile = false;
uniform bool clip_enabled = false;
uniform vec2 art_size = vec2(1.0);
uniform vec2 clip_size = vec2(1.0);
uniform vec2 clip_offset = vec2(0.0);
uniform float clip_cut = 0.0;
float nine_x(float p) {
	if (p < target_edge) return p * source_edge / target_edge;
	if (p > 1.0 - target_edge) return 1.0 - (1.0 - p) * source_edge / target_edge;
	return source_edge + (p - target_edge) * (1.0 - 2.0 * source_edge) / (1.0 - 2.0 * target_edge);
}
void fragment() {
	if (clip_enabled) {
		vec2 point = (UV - vec2(0.5)) * art_size + clip_offset;
		vec2 edge = clip_size * 0.5 - abs(point);
		if (min(edge.x, edge.y) < 0.0 || edge.x + edge.y < clip_cut) discard;
	}
	vec2 uv = vec2(nine_x(UV.x), UV.y);
	if (symmetric_ends) uv.x = max(uv.x, 1.0 - uv.x);
	if (mirrored_corners) {
		float py = min(UV.y, 1.0 - UV.y);
		float sy = py < target_edge_y ? py * source_edge / target_edge_y : source_edge + (py - target_edge_y) * (0.5 - source_edge) / (0.5 - target_edge_y);
		uv = vec2(min(nine_x(UV.x), 1.0 - nine_x(UV.x)), sy);
	}
	if (key_profile) uv.y = UV.y < 0.87 ? UV.y * 0.73 / 0.87 : 0.73 + (UV.y - 0.87) * 0.27 / 0.13;
	vec4 c = texture(sprite, uv) * tint;
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.08;
}
