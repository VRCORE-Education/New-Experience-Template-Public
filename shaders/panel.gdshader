shader_type spatial;
// Rounded text box drawn on a quad: dark fill, thin bright border, soft edge. Always on top. Colours from UiStyle.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, fog_disabled;

uniform vec2 size = vec2(0.66, 0.16);       // metres, matches the quad
uniform float radius = 0.025;
uniform float border = 0.0035;
uniform vec4 fill : source_color = vec4(0.07, 0.085, 0.11, 0.88);
uniform vec4 edge : source_color = vec4(0.37, 0.78, 0.86, 0.95);
uniform float fade = 1.0;

float box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float d = box(p, size * 0.5, radius);
	float aa = fwidth(d);
	float inside = 1.0 - smoothstep(-aa, aa, d);
	float ring = 1.0 - smoothstep(-aa, aa, abs(d + border * 0.5) - border * 0.5);
	vec4 c = mix(fill, edge, ring);
	ALBEDO = c.rgb;
	ALPHA = c.a * inside * fade;
}
