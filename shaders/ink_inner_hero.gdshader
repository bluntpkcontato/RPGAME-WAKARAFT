shader_type spatial;
// Linhas internas dos heróis e NPCs (stencil 1). Ver ink_inner.gdshaderinc.
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
stencil_mode read, compare_equal, 1;

#include "res://shaders/ink_inner.gdshaderinc"
