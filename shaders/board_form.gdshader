shader_type spatial;
// What lies over a text board while it forms like a bad signal (BoardReveal.FORM_SIGNAL): grey grain,
// and strips of the board that come and go until the picture holds. One quad just in front of the words, there only while
// a board forms. The grain is fixed to the board, so nothing slides as the head turns, and it keeps one brightness, so
// it never flashes.
render_mode unshaded, cull_back, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

uniform vec2 size = vec2(0.6, 0.3);      // the board's box, metres
uniform float radius = 0.02;             // the box's corners
uniform float slab = 0.0;                // 0 to 1: the dark comes over the board
uniform float u = 0.0;                   // 0 to 1: the words come out of it
uniform float fade = 1.0;
uniform float seed = 0.0;                // no two boards alike
uniform vec4 dark_col : source_color = vec4(0.03, 0.02, 0.018, 1.0);

float hash(vec2 v) {
	return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453);
}

float box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 tl = UV * size;   // metres from the box's top left, y down
	vec2 q = tl / size.y;                                                      // in board heights
	float d = box(tl - size * 0.5, size * 0.5, radius);
	float aa = max(fwidth(d), 0.0004);
	float inside = 1.0 - smoothstep(-aa, aa, d);
	vec3 c = dark_col.rgb;
	float a = inside;

	float k = floor(u * 11.0);
	float row = floor(q.y * 9.0);
	float piece = floor(q.x * 1.1 + hash(vec2(row, k + seed)) * 4.0);
	float here = step(hash(vec2(row * 3.1 + piece, k * 1.7 + seed)), smoothstep(0.08, 0.95, u) * 1.02);
	float grain = hash(floor(tl / clamp(size.y / 34.0, 0.0016, 0.0045)) + k * 3.0);
	c = mix(vec3(0.03, 0.028, 0.026), vec3(0.40, 0.36, 0.32), grain * grain * (0.35 + 0.65 * hash(vec2(row, k * 2.3))));
	float line = step(0.55, fract(q.y * 18.0)) * 0.45 * (1.0 - smoothstep(0.85, 1.0, u));
	a = inside * mix(1.0, line, here);
	c = mix(c, dark_col.rgb, here);
	a *= slab * fade;
	if (a < 0.01) {
		discard;
	}
	ALBEDO = c;
	ALPHA = a;
}
