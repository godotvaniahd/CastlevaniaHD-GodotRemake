// Gergoth SOUL beam muzzle patch (0x824b65f0; docs/attacks/soul/gergoth.md "Muzzle patch", AT-P3-1): the same dchd_mask rule as the boss beam's shader
// (enemies/gergoth/gergoth_beam_mask.gdshader, mask u 0 .. 0.5) but the soul object's mask UV runs u 0.2 at the front -> 1.0 at the back, and es10_03's u is
// front = -ph (k > 0) or 1 - ph (k < 0), back = front + k (never mirrored by facing). TEXTURE = es10_mask, `streaks` = es10_03.
shader_type canvas_item;
render_mode blend_add;
uniform sampler2D streaks : repeat_enable, filter_linear;
uniform float ph = 0.0;
uniform float k = 1.0;
uniform float hw = 48.0;
// Fragment COLOR already includes the mask texture. Preserve the unmasked vertex tint.
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec4 m = texture(TEXTURE, UV);
	float t = (UV.x - 0.2) / 0.8;
	float u0 = k > 0.0 ? t - ph : 1.0 - t - ph;
	vec2 uv0 = vec2(u0, 0.5 + hw / 64.0 * (1.0 - 2.0 * UV.y));
	vec4 c = texture(streaks, uv0) * tint;
	COLOR = m.a > 0.0 ? c : vec4(0.0);
}
