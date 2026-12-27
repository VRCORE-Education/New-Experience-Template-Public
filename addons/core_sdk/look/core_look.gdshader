// Recolours a character drawn from a shared texture atlas, so every student can
// have their own skin, hair, clothing and trim colours with one material and no
// extra draw calls. Per-vertex lighting keeps it cheap on the Pico.
//
// mask_tex lines up with the atlas, one mask pixel per atlas swatch cell (a
// 64 x 64 mask for a 4096 atlas of 64 px swatches), sampled nearest. R marks
// skin, G hair, B clothing, A trim; 0 keeps the atlas colour. The chosen colour
// is scaled by the pixel's brightness relative to its swatch's centre, so
// painted shading inside the swatch survives the swap, in whatever colour space
// the renderer samples in.
shader_type spatial;
render_mode vertex_lighting, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : hint_default_transparent, filter_nearest;
uniform vec4 skin_color : source_color = vec4(0.82, 0.61, 0.45, 1.0);
uniform vec4 hair_color : source_color = vec4(0.23, 0.15, 0.09, 1.0);
uniform vec4 cloth_color : source_color = vec4(0.94, 0.92, 0.85, 1.0);
uniform vec4 trim_color : source_color = vec4(0.71, 0.33, 0.24, 1.0);
uniform vec4 tint : source_color = vec4(1.0);

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	vec4 m = texture(mask_tex, UV);
	vec3 c = base;
	float pick = max(max(m.r, m.g), max(m.b, m.a));
	if (pick > 0.5) {
		vec3 target = m.r > 0.5 ? skin_color.rgb : (m.g > 0.5 ? hair_color.rgb : (m.b > 0.5 ? cloth_color.rgb : trim_color.rgb));
		vec2 cells = vec2(textureSize(mask_tex, 0));
		vec3 centre = textureLod(albedo_tex, (floor(UV * cells) + 0.5) / cells, 0.0).rgb;
		c = clamp(target * (luma(base) / max(luma(centre), 0.01)), 0.0, 1.0);
	}
	ALBEDO = c * tint.rgb;
}
