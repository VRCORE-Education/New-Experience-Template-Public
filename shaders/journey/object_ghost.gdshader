// The gold ghost for objects: a classmate's held or pulled-apart animal, and the spot a
// student's own object left behind, show as see-through sparkly gold. It works on
// any model: one material shared by every ghost, so a gym full of them stays cheap. Unlike a classmate's ghost it
// does not draw through walls (an object is not a real person). Facing and world position only, twinkles fixed in
// the world, so nothing slides when the head turns.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform float fade = 1.0;
uniform float sparkle = 1.0;

float _hash3(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.25);
	ALPHA = fade * (0.28 + 0.5 * rim);
	if (sparkle > 0.0) {
		vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float h = _hash3(floor(world * 60.0));
		float tw = 0.5 + 0.5 * sin(TIME * (2.0 + 4.0 * h) + h * 40.0);
		float on = step(1.0 - 0.1 * sparkle, h) * tw;
		ALBEDO = mix(ALBEDO, vec3(1.0, 0.98, 0.85), on);
		ALPHA = max(ALPHA, fade * on * 0.95);
	}
}
