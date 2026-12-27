// Night vision over a room camera's picture (RoomScreen): brighter and green. Drawn only while it is on.
shader_type canvas_item;
uniform sampler2D behind : hint_screen_texture, filter_nearest;
uniform float gain = 2.2;
void fragment() {
	vec3 c = texture(behind, SCREEN_UV).rgb;
	float light = 1.0 - exp(-dot(c, vec3(0.35, 0.5, 0.15)) * gain);
	COLOR = vec4(mix(c, light * vec3(0.5, 1.25, 0.55), 0.85), 1.0);
}
