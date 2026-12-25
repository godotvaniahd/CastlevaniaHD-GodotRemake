// OPD selector 1 (dchd_opd_grayscale, docs/FACTS.md "OPD shader tails"): the default picture as dot(rgb, (0.299, 0.587, 0.114)).
shader_type canvas_item;
#define OPD_GRAYSCALE
#include "res://formats/palette_sprite.gdshaderinc"
