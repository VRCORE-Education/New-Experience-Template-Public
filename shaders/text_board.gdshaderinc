// The text board (docs/text-style.md, VRCORE Experience Text Guidelines): a cream face in a frame of the world's
// material, a short accent bar, an optional thin rule under the title, an optional tail pointing at a speaker and an
// optional accent dot. ring > 0.5 draws only the frame line (floor paint, slots). One quad, no texture.
uniform vec2 size = vec2(0.6, 0.3);          // the box in metres (the quad also has `tail` below it)
uniform float frame = 0.02;                  // frame width, metres
uniform vec4 face_col : source_color = vec4(0.984, 0.957, 0.902, 1.0);
uniform vec4 frame_col : source_color = vec4(0.478, 0.306, 0.176, 1.0);
uniform vec4 accent_col : source_color = vec4(0.914, 0.706, 0.298, 1.0);
uniform float bar = 1.0;                     // 1: the accent bar at the top left
uniform vec4 rule = vec4(0.0);               // x, y from the box's top left, width, height (metres); width 0: none
uniform float tail = 0.0;                    // tail height below the box, metres
uniform float tail_x = 0.0;                  // tail tip, metres from the centre
uniform float dot_r = 0.0;                   // accent dot radius (counters), metres; 0: none
uniform vec2 dot_at = vec2(0.0);             // dot centre from the box's top left
uniform float ring = 0.0;                    // 1: only the frame line, no face (floor paint, slot boxes)
uniform float pill = 0.0;                    // 1: fully round ends
uniform float pill_r = 0.0;                  // pill: end radius in metres (a tag of more lines); 0: half the height
uniform float fade = 1.0;
// Forming as a reader walks up (scripts/foundation/board_reveal.gd): form 0 is not there yet, 1 is whole.
// form_style picks how the face forms: 0 grows up from the bottom, 1 gathers in from the middle, 2 the frame draws
// itself round then the face fills, 3 unrolls from the top, 4 settles in from scattered specks, 5 a shine crosses it.
uniform float form = 1.0;
uniform int form_style = 0;

float fb_hash(vec2 v) {
	return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.5453);
}


float fb_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	float h = size.y;
	vec2 p = vec2((UV.x - 0.5) * size.x, h * 0.5 - UV.y * (h + tail));   // metres from the box centre, y up
	vec2 tl = vec2(p.x + size.x * 0.5, h * 0.5 - p.y);                    // metres from the top left, y down
	float r = pill > 0.5 ? (pill_r > 0.0 ? min(pill_r, h * 0.5) : h * 0.5) : frame * 1.4;
	float d = fb_box(p, size * 0.5, r);
	float aa = max(fwidth(d), 0.0004);
	float inside = 1.0 - smoothstep(-aa, aa, d);
	float in_frame = smoothstep(-frame - aa, -frame + aa, d);             // 1 on the frame band
	vec3 c = mix(face_col.rgb, frame_col.rgb, in_frame);
	float a = inside;
	if (ring > 0.5) {
		a = inside * in_frame;
		c = frame_col.rgb;
	}
	// tail: a triangle under the box, in the frame colour
	if (tail > 0.0) {
		float top = -h * 0.5 + frame;
		float t = clamp((p.y - (-h * 0.5 - tail)) / (tail + frame), 0.0, 1.0);
		float half_w = tail * 0.85 * t;
		float in_tail = step(-h * 0.5 - tail, p.y) * step(p.y, top) * (1.0 - smoothstep(half_w - aa, half_w + aa, abs(p.x - tail_x)));
		c = mix(c, frame_col.rgb, in_tail * (1.0 - inside * (1.0 - in_frame)));
		a = max(a, in_tail);
	}
	// accent bar: just under the top frame, at the left, about 3 times as long as it is tall
	if (bar > 0.5 && ring < 0.5) {
		float bh = frame * 0.6;
		float bx = step(frame * 2.2, tl.x) * step(tl.x, frame * 2.2 + bh * 5.0);
		float by = step(frame, tl.y) * step(tl.y, frame + bh);
		c = mix(c, accent_col.rgb, bx * by);
	}
	if (rule.z > 0.0) {
		float rx = step(rule.x, tl.x) * step(tl.x, rule.x + rule.z);
		float ry = step(rule.y, tl.y) * step(tl.y, rule.y + rule.w);
		c = mix(c, accent_col.rgb, rx * ry);
		a = max(a, rx * ry * inside);
	}
	if (dot_r > 0.0) {
		float dd = length(tl - dot_at) - dot_r;
		c = mix(c, accent_col.rgb, 1.0 - smoothstep(-aa, aa, dd));
	}
	// forming: how much of the face is there (a), with a thin amber edge where it is forming
	if (form < 0.999) {
		float f = clamp(form, 0.0, 1.0);
		float ht = h + tail;
		float yb = (p.y + h * 0.5 + tail) / ht;                      // 0 at the bottom, 1 at the top
		float edge_w = 0.06;
		float lead = 0.0;                                              // where the forming edge is, in "reveal" units
		float at = 0.0;                                                // this point's reveal time, 0 to 1
		if (form_style == 0) {
			at = yb;
		} else if (form_style == 1) {
			vec2 n = p / (size * 0.5);
			at = clamp(length(n) * 0.72 + fb_hash(floor(tl / 0.02)) * 0.12, 0.0, 1.0);
		} else if (form_style == 2) {
			float ang = fract(atan(p.y, -p.x) / 6.28318 + 0.25);       // round from the top middle
			at = in_frame > 0.5 ? ang * 0.5 : 0.5 + clamp(length(p / (size * 0.5)) * 0.5, 0.0, 0.5);
		} else if (form_style == 3) {
			at = 1.0 - yb;
		} else if (form_style == 4) {
			at = fb_hash(floor(tl / 0.018)) * 0.9;
		} else {
			at = 0.0;
		}
		lead = f * (1.0 + edge_w) - edge_w;
		float shown = smoothstep(at - 0.002, at + 0.002, lead + edge_w * 0.2);
		float rim = shown * (1.0 - smoothstep(0.0, edge_w, lead - at));
		if (form_style == 5) {
			// a shine crosses the whole board once it has turned round
			float diag = (tl.x / size.x + tl.y / h * 0.35) / 1.35;
			rim = 1.0 - smoothstep(0.0, 0.07, abs(diag - (f * 1.4 - 0.2)));
			shown = 1.0;
		}
		a *= shown;
		c = mix(c, accent_col.rgb, rim * 0.85);
	}
	if (!FRONT_FACING && ring < 0.5) {
		c = frame_col.rgb;   // the back of a board is plain frame material, never mirrored words
	}
	if (a * fade < 0.01) {
		discard;
	}
	ALBEDO = c;
	ALPHA = a * fade;
}
