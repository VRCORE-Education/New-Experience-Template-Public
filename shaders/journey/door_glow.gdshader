shader_type spatial;
// The open way out (JourneyWorld and JourneyHall): a soft gold light filling the gap,
// brightest low down and fading toward the top and the sides, breathing slowly (under 1 Hz, never a flash). Gold
// means go; no floor arrows. Fixed in the world: nothing depends on the
// view, so it stays put as the head turns.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 colour : source_color = vec4(1.0, 0.78, 0.3, 1.0);
uniform float strength = 0.75;

void fragment() {
	float side = 1.0 - abs(UV.x - 0.5) * 2.0;
	float low = UV.y;   // a quad's UV.y is 0 at its top and 1 at its foot
	float breathe = 0.8 + 0.2 * sin(TIME * 2.2);
	float a = smoothstep(0.0, 0.45, side) * smoothstep(0.0, 0.75, low) * strength * breathe;
	ALBEDO = colour.rgb * a;
}
