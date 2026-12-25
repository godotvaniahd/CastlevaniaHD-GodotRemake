// Bloody Cross aura (draws 0x82513218 / 0x825140d8, material dchd_captured): the captured screen, shifted by up to 4 px (UV = the shift in pixels, y up), times the vertex colour (150, 0, 0): dark red.
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
void fragment() {
	COLOR = vec4(texture(screen_tex, SCREEN_UV + vec2(UV.x, -UV.y) * SCREEN_PIXEL_SIZE).rgb * COLOR.rgb, COLOR.a);
}
