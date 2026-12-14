// The exe's sheet render layer 5 = pixel shader "dchd_opd_optcam" (optical camouflage; shader name table at the sprite draw 0x823d1938: 0 default,
// 1 grayscale, 2 negaposi, 3 constcolor, 4 addspot, 5 optcam, 6 mask, 7 edge). Decoded from data/arc/shader.arc dchd_opd_optcam.gsp (Xenos microcode,
// docs/enemies/imp.md "Optcam"): the palette sprite colour as palette_sprite.gdshader, then where the sprite alpha is not 0
//   q  = (p - c) / h                       p = pixel, c / h = centre / half size of the sprite quad in screen pixels (shader c5)
//   p' = c + h q |sin(q)|^power            (sin argument wrapped to [-pi, pi): 2 pi frac(q / 2 pi + 0.5) - pi)
//   out = mix(sprite, screen capture at p', amount)
// The part colour (vt+0x8c, Godot modulate) is not used: the optcam vertex shader exports only the texture coordinate.
// amount = sprite +0x4c (ctor 1.0), power = sprite +0x50 (ctor 0.5), both shader c6.zw. Alpha 0 pixels output 0.
// Users: the Imp (part vt+0x1c 0x8225cd88 -> 0x823d6ed0 forces the shader index to 5) and the glow object 0x821eb500 (draw 0x822348e8: the Bone Pillar
// fireball glow, additive). Shared body; the including file sets shader_type and the render_mode blend (sprite +0x8c).
uniform sampler2D palette : filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float amount = 0.0;
uniform float power = 0.5;
uniform vec2 quad_center = vec2(0.0);
uniform vec2 quad_half = vec2(1.0);
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	ivec2 b = ivec2(round(t.rg * 255.0));
	int e = (b.x + b.y * 256) & 4095;
	vec4 col = t.a > 0.0 ? texelFetch(palette, ivec2(e, 0), 0) : vec4(0.0);   // resolved alpha = palette alpha (index alpha only gates)
	if (col.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec2 p = SCREEN_UV / SCREEN_PIXEL_SIZE;
		vec2 q = (p - quad_center) / max(quad_half, vec2(0.0001));
		vec2 w = 6.2831853 * fract(q * 0.15915494 + 0.5) - 3.1415927;
		vec2 s = abs(sin(w));
		vec2 k = power == 0.0 ? vec2(1.0) : pow(s, vec2(power));
		vec2 pp = quad_center + quad_half * q * k;
		vec3 scr = texture(screen_tex, pp * SCREEN_PIXEL_SIZE).rgb;
		COLOR = vec4(mix(col.rgb, scr, amount), col.a);   // no vertex colour: the optcam VS exports only o0.xy (dchd_opd_default also exports o1 = colour)
	}
}
