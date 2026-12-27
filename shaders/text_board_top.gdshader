shader_type spatial;
// A text board drawn over the world: heads-up prompts only (docs/text-guidelines.md, kind 1). See text_board.gdshaderinc.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
#include "res://shaders/text_board.gdshaderinc"
