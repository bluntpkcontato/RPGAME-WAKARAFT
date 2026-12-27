shader_type spatial;
// Contorno dos monstros de superfície plana de dois lados (asas). Ver toon_outline.gdshaderinc.
render_mode unshaded, cull_disabled, depth_draw_never;
stencil_mode read, compare_not_equal, 2;
#include "res://shaders/toon_outline.gdshaderinc"
