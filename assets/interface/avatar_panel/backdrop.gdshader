shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform sampler2D vignette : source_color, filter_linear_mipmap;
uniform sampler2D blurred : source_color, filter_linear_mipmap;
void fragment() {
	vec2 uv = UV;
	vec3 ink = vec3(0.018, 0.050, 0.083);
	float blue = exp(-dot((uv - vec2(0.18, 0.25)) * vec2(2.2, 2.6), (uv - vec2(0.18, 0.25)) * vec2(2.2, 2.6)));
	float teal = exp(-dot((uv - vec2(0.78, 0.70)) * vec2(3.0, 3.0), (uv - vec2(0.78, 0.70)) * vec2(3.0, 3.0)));
	float warm = exp(-dot((uv - vec2(0.91, 0.34)) * vec2(5.0, 4.0), (uv - vec2(0.91, 0.34)) * vec2(5.0, 4.0)));
	float edge = texture(vignette, uv).r;
	vec3 photo = texture(blurred, uv).rgb;
	float grey = dot(photo, vec3(0.21, 0.72, 0.07));
	vec3 ambient = mix(vec3(grey) * vec3(0.65, 0.85, 1.0), photo, 0.20);
	ALBEDO = (ink * 1.8 + ambient * 0.32 + blue * vec3(0.025, 0.07, 0.11) + teal * vec3(0.015, 0.055, 0.06) + warm * vec3(0.07, 0.045, 0.025)) * mix(0.8, 1.0, edge);
}
