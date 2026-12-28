// Indexed sprite shader body (docs/SPRITES.md "Godot import"), shared by palette_sprite*.gdshader; the including file sets shader_type
// and the render_mode blend (the exe's sprite blend mode +0x8c, docs/EFFECTS.md "Blend modes": 0 normal, 1 add, 2 sub).
// Sprite textures store the palette-bank entry per pixel: R = low byte, G = high byte of 16*palette+v, A = 0 where transparent.
// `palette` is the object's .col (4096x1). `palette_offset` shifts every pixel by N palettes (16 entries each): variant N of a
// character whose cells all use palette 0 (Soma: variants 0-7 are palettes 0-7).
uniform sampler2D palette : filter_nearest, repeat_disable;
uniform int palette_offset = 0;
// shift_all: the exe's sprite palette shift (+0x54) for effect objects: cell palette + shift modulo 256 on every pixel (Aliorumnas's
// spell triangle 37 + 0xff and streaks 97 + 0xc3 both land on palette 36, docs/enemies/maze.md; INFERRED wrap rule)
uniform bool shift_all = false;
// palette roll (sprite +0x8e..+0x98, resolver P0.z / P0.w): the 16 entries of one bank turned by roll_n; -1 = off
uniform int roll_bank = -1;
uniform int roll_n = 0;
// The exe's resolver (P0.x, docs/re/rsx_fragment_programs.md): one tap, or - for art not drawn 1:1 - the bilinear mix of four RESOLVED taps (a transparent tap counts as
// (0, 0, 0, 0)). The index itself is never blended: each tap is a texelFetch, whatever texture filter the node inherits (the one-tap path needs the nearest filter). On for menu art and the HUD digits (OpdLoader).
uniform bool smooth_taps = false;
varying vec4 tint;   // modulate / self_modulate (vertex COLOR), lost when fragment() overwrites COLOR
void vertex() {
	tint = COLOR;
}
vec4 resolve(vec4 t) {
	ivec2 b = ivec2(round(t.rg * 255.0));
	int e = b.x + b.y * 256;
	// colour variants only shift the body banks 0-7; other banks (Alucard's wolf, bank 22) keep their own palette (V 2026-10-25: the wolf went black, INFERRED)
	if (shift_all) {
		e = (((e >> 4) + palette_offset) & 255) * 16 + (e & 15);
	} else if (e < 128) {
		e += palette_offset * 16;
	}
	e &= 4095;
	if ((e >> 4) == roll_bank) {
		e = roll_bank * 16 + ((e + roll_n) & 15);
	}
	// dchd_opd_default resolver (docs/re/rsx_fragment_programs.md): the palette alpha (255 - 17 A of the .col) is the output alpha;
	// the index texel alpha only gates (0 -> transparent); rgb is zeroed where the palette alpha is 0; then * vertex colour.
	vec4 p = t.a > 0.0 ? texelFetch(palette, ivec2(e, 0), 0) : vec4(0.0);
	if (p.a <= 0.0) {
		p = vec4(0.0);
	}
	return p;
}
bool inside(ivec2 at, ivec2 size) {
	return all(greaterThanEqual(at, ivec2(0))) && all(lessThan(at, size));
}
void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	vec2 at = UV * vec2(size);
	vec4 p;
	if (smooth_taps) {
		at -= 0.5;
		ivec2 i = ivec2(floor(at));
		vec2 f = fract(at);
		// TEXTURE is read here and not in a function: the engine's shader compiler reports an error when a built-in texture is passed on
		vec4 t[4];
		for (int k = 0; k < 4; k++) {
			ivec2 c = i + ivec2(k & 1, k >> 1);
			t[k] = inside(c, size) ? resolve(texelFetch(TEXTURE, c, 0)) : vec4(0.0);
		}
		p = mix(mix(t[0], t[1], f.x), mix(t[2], t[3], f.x), f.y);
	} else {
		p = resolve(texture(TEXTURE, UV));   // the node needs the nearest filter
	}
#ifdef OPD_CONSTCOLOR
	// OPD selector 3 uses resolved alpha only to decide whether to draw the vertex colour.
	COLOR = p.a > 0.0 ? tint : vec4(0.0);
#elif defined(OPD_GRAYSCALE)
	COLOR = vec4(vec3(dot(p.rgb * tint.rgb, vec3(0.299, 0.587, 0.114))), p.a * tint.a);
#else
	COLOR = p * tint;
#endif
}
