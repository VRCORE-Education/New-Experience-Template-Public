// A classmate standing in another trade room, as a soft see-through ghost in their colour: shaders/ghost.gdshader's
// look on the kid avatar's shape (people_body.gdshaderinc), for KidClassmates' ghost layer. How much of the ghost
// shows comes per instance in COLOR.a (Classmates.ghost_for, from TradeRooms). Draws through everything, because the
// people are real. Distance and facing only, so nothing slides when the head turns.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, depth_test_disabled, blend_mix, fog_disabled, shadows_disabled;

#include "res://shaders/people/people_body.gdshaderinc"

// Twinkles (0 none, 1 many): small bright points fixed in the world, so they never slide when the head turns
// (Classmates.ghost_sparkle).
uniform float sparkle = 0.0;

float _hash3(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(v_team.rgb, vec3(1.0), 0.25);
	ALPHA = v_team.a * (0.3 + 0.5 * rim);
	if (sparkle > 0.0) {
		vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 cell = floor(world * 28.0);
		float h = _hash3(cell);
		float tw = 0.5 + 0.5 * sin(TIME * (2.0 + 4.0 * h) + h * 40.0);
		float on = step(1.0 - 0.12 * sparkle, h) * tw;
		ALBEDO = mix(ALBEDO, vec3(1.0, 0.98, 0.85), on);
		ALPHA = max(ALPHA, v_team.a * on * 0.95);
	}
}
