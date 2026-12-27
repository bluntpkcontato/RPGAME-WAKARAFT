shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
// Chão das Terras Nevadas: neve fofa, trilha pisada, gelo do lago e paredão de rocha.
// COLOR vem de snow_map.gd: r = distância da trilha, g = margem do gelo.
#include "res://shaders/snow_surface.gdshaderinc"
