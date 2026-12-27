// A classmate's avatar as usual: opaque, unshaded, its own fixed toy lighting (people_body.gdshaderinc).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled, shadows_disabled;

#include "res://shaders/people/people_body.gdshaderinc"

void fragment() {
	ALBEDO = v_col;
}
