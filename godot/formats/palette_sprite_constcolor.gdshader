// OPD selector 3. Draw the additive vertex colour wherever the indexed sprite resolves opaque or translucent.
shader_type canvas_item;
render_mode blend_add;
#define OPD_CONSTCOLOR
#include "res://formats/palette_sprite.gdshaderinc"
