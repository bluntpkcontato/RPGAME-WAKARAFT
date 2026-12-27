shader_type spatial;
// Linhas internas dos monstros (stencil 2). Ver ink_inner.gdshaderinc.
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
stencil_mode read, compare_equal, 2;

#include "res://shaders/ink_inner.gdshaderinc"
