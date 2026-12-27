// A day sky as a dome worked out per vertex (SceneLight): the procedural sky's own sums (its gradient curves and the sun's glow)
// done once a vertex instead of once a pixel. Godot's per-pixel sky cost about 1.7 ms of the Pico's 11.1 ms frame.
// Fixed in the world's orientation (only its centre follows the eye, as a sky does), so it never slides
// when the head turns. It sits just inside the camera's far plane and writes no depth.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled, shadows_disabled, skip_vertex_transform;

uniform vec3 sky_top : source_color;
uniform vec3 sky_horizon : source_color;
uniform vec3 ground_horizon : source_color;
uniform vec3 ground_bottom : source_color;
uniform float sky_curve = 0.15;
uniform float ground_curve = 0.02;
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0);
uniform float sun_energy = 1.0;
uniform float sun_min = 0.0087;    // radians: the disc's edge (half a degree)
uniform float sun_max = 0.349;     // radians: the glow's edge (20 degrees)
uniform float sun_curve = 0.15;
uniform float radius = 300.0;     // just inside the camera's far plane (SceneLight sets it)

varying vec3 colour;

void vertex() {
	vec3 d = normalize(VERTEX);
	float v_angle = acos(clamp(d.y, -1.0, 1.0));
	vec3 c;
	if (d.y >= 0.0) {
		float k = 1.0 - v_angle / (PI * 0.5);
		c = mix(sky_horizon, sky_top, clamp(1.0 - pow(1.0 - k, 1.0 / sky_curve), 0.0, 1.0));
		float a = acos(clamp(dot(to_sun, d), -1.0, 1.0));
		vec3 sun = sun_colour * sun_energy;
		if (a < sun_min) {
			c = sun;
		} else if (a < sun_max) {
			float k2 = (a - sun_min) / (sun_max - sun_min);
			c = mix(sun, c, clamp(1.0 - pow(1.0 - k2, 1.0 / sun_curve), 0.0, 1.0));
		}
	} else {
		float k = (v_angle - PI * 0.5) / (PI * 0.5);
		c = mix(ground_horizon, ground_bottom, clamp(1.0 - pow(1.0 - k, 1.0 / ground_curve), 0.0, 1.0));
	}
	colour = c;
	// the dome is centred on the eye (a sky is infinitely far), just inside the far plane; it writes no depth, so
	// anything nearer covers it
	POSITION = PROJECTION_MATRIX * vec4((VIEW_MATRIX * vec4(d, 0.0)).xyz * radius, 1.0);
}

void fragment() {
	ALBEDO = colour;
}
