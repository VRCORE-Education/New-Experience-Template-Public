shader_type spatial;
// A text board in the world: hidden by things in front of it like any object. See text_board.gdshaderinc.
// depth_draw_always: the face writes depth, so words on a board further away never show through a nearer board.
render_mode unshaded, cull_disabled, depth_draw_always, blend_mix, shadows_disabled, fog_disabled;
#include "res://shaders/text_board.gdshaderinc"
