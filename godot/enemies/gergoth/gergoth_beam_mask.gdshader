// Gergoth beam muzzle patch (beam object draw 0x824e4538 part 1; docs/enemies/gergoth.md "Beam draw"): the exe's `dchd_mask` pixel shader
// (x1dr00.md RE pass 5: texture 0 x vertex colour where the mask texel's alpha != 0, nothing where it is 0), additive (RB_BLENDCONTROL 0x82931b60).
// TEXTURE = es10_mask with the mask UV set (u 0 at the front .. 0.5 at the back, v 1 at the top .. 0 at the bottom);
// texture 0 = es10_03 (wraps both ways, 0x824e0a70), its UV rebuilt from the mask UV: u0 = 1 - 2 u_mask - ph, v0 = 0.5 + hw / 64 x (1 - 2 v_mask).
shader_type canvas_item;
render_mode blend_add;
uniform sampler2D streaks : repeat_enable, filter_linear;
uniform float ph = 0.0;
uniform float hw = 48.0;
// Fragment COLOR already includes the mask texture. Preserve the unmasked vertex tint.
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec4 m = texture(TEXTURE, UV);
	vec2 uv0 = vec2(1.0 - 2.0 * UV.x - ph, 0.5 + hw / 64.0 * (1.0 - 2.0 * UV.y));
	vec4 t = texture(streaks, uv0) * tint;
	COLOR = m.a > 0.0 ? t : vec4(0.0);
}
