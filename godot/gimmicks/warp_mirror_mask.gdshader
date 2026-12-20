// The clip group contains the background and the palette-mapped player.
// Both passes reject only zero mask alpha. Keep the group's own opacity.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D group_texture : hint_screen_texture, filter_nearest, repeat_disable;

void fragment() {
	COLOR = COLOR.a > 0.0 ? textureLod(group_texture, SCREEN_UV, 0.0) : vec4(0.0);
}
