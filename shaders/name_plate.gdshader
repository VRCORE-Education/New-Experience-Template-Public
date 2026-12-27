shader_type spatial;
// A name tag (NameTags), a text board pill (docs/text-guidelines.md, kind 3): a cream face, a rim of the world's frame material,
// Ink letters, a short bar in the student's seat colour under the name, and the name itself, read from the shared names texture (NameTags' atlas). One
// MultiMesh draws every tag, so a whole class's tags cost one draw call.
//   INSTANCE_CUSTOM: x = width (m), y = height (m), z = fade (0..1),
//                    w = the name's slot in the atlas + its width there in px / 1024 (-1: no name drawn yet)
//   COLOR: the seat colour
// It writes depth (outside the pill is discarded), so a nearer tag hides the ones behind it.
render_mode unshaded, cull_back, depth_draw_always, blend_mix, fog_disabled, shadows_disabled;

uniform vec4 fill : source_color = vec4(0.984, 0.957, 0.902, 1.0);
uniform vec4 edge : source_color = vec4(0.478, 0.306, 0.176, 1.0);
uniform vec4 text_colour : source_color = vec4(0.137, 0.137, 0.161, 1.0);
uniform float border = 0.0034;   // metres at scale 1
uniform sampler2D names : filter_linear_mipmap, repeat_disable;
uniform vec4 atlas = vec4(2048.0, 1024.0, 512.0, 64.0);   // atlas w, h, slot w, h (px)
uniform float m_per_px = 0.0012;                           // metres per atlas pixel at scale 1
uniform vec2 pad = vec2(0.032, 0.012);

varying vec3 size;    // width, height, fade
varying vec3 seat;
varying float slot_info;

void vertex() {
	size = INSTANCE_CUSTOM.xyz;
	slot_info = INSTANCE_CUSTOM.w;
	seat = COLOR.rgb;
	VERTEX.xy *= size.xy;
}

float box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * size.xy;
	p.y = -p.y;
	float r = size.y * 0.5;              // a pill: fully round ends
	float d = box(p, size.xy * 0.5, r);
	float aa = max(fwidth(d), 0.0002);
	float inside = 1.0 - smoothstep(-aa, aa, d);
	float ring = 1.0 - smoothstep(-aa, aa, abs(d + border) - border * 0.5);
	vec3 body = fill.rgb;   // flat: no lift, no glow (docs/text-guidelines.md)
	// the seat colour: a short bar under the name
	float bw = min(size.x * 0.32, 0.05);
	float bar_y = -size.y * 0.5 + border * 3.2;
	float bar = (1.0 - smoothstep(bw * 0.5 - aa, bw * 0.5 + aa, abs(p.x)))
		* (1.0 - smoothstep(border * 0.55 - aa, border * 0.55 + aa, abs(p.y - bar_y)));
	vec3 c = mix(body, seat, bar * 0.95);
	c = mix(c, edge.rgb, ring);
	float a = mix(fill.a, 1.0, max(ring * edge.a, bar));
	// the name: its slot's pixels mapped onto the plate's middle, the text as wide as the plate less its padding
	// (sampled whatever the pixel, then masked: a texture read inside a branch has no reliable mip level)
	float s = floor(max(slot_info, 0.0));
	float px = fract(max(slot_info, 0.0)) * 1024.0;
	float cols = atlas.x / atlas.z;
	vec2 origin = vec2(mod(s, cols) * atlas.z + 2.0, floor(s / cols) * atlas.w);
	float text_w = size.x - pad.x * 2.0;
	// sideways: across the text's width; up and down: the slot's height at the atlas's scale, centred
	vec2 q = vec2((p.x + text_w * 0.5) / max(text_w, 0.001) * px, atlas.w * 0.5 - p.y / m_per_px);
	vec2 qc = clamp(q, vec2(0.5), vec2(max(px - 0.5, 0.5), atlas.w - 0.5));
	float cover = texture(names, (origin + qc) / atlas.xy).r;
	float in_text = step(0.0, slot_info) * step(0.0, q.x) * step(q.x, px) * step(0.0, q.y) * step(q.y, atlas.w);
	cover *= in_text;
	c = mix(c, text_colour.rgb, cover);
	a = max(a, cover);
	if (inside * size.z < 0.02) {
		discard;
	}
	ALBEDO = c;
	ALPHA = a * inside * size.z;
}
