shader_type spatial;
// Sem gravar profundidade e com prioridade baixa: o corpo afunda, mas o aviso de golpe
// e o anel do herói, que ficam rente ao chão, continuam aparecendo por cima da neve.
render_mode depth_draw_never, diffuse_lambert_wrap, specular_schlick_ggx;
// Neve funda com rastro, sobre o chão das Terras Nevadas: neve fofa, trilha pisada, gelo do lago e paredão de rocha.
// COLOR vem de snow_map.gd: r = distância da trilha, g = margem do gelo.
#define DEEP
#include "res://shaders/snow_surface.gdshaderinc"
