// Alucard's Mist (alucard_mist.gd, CHARACTER_PHYSICS.md "Alucard" Mist draw). The `fog` frame (OPD 78) is an intensity map:
// 4-bit value v = 1 at the rim .. 15 in the centre. Drawn through C_X2BASE.COL palette row 11 (grey ramp 16..247; the exe's compositor
// 0x823d42b0 takes the `fog` part's byte +0xe = 11, CONFIRMED 2026-11-22, AL-P3-1), added onto the background (CONFIRMED 2026-11-20).
// Row 11 has no alpha byte (0 on all 16 entries): palette alpha 255, so the row is drawn at full alpha where v > 0. The shader outputs the palette alpha (255 - 17 A of the .col)
// times the vertex colour, like dchd_opd_default (PS3-OPD-3).
shader_type canvas_item;
render_mode blend_add;
uniform sampler2D palette : filter_nearest, repeat_disable;
uniform int mist_palette = 11;
varying vec4 tint;   // per-vertex colour: alpha flicker from the effect mesh
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	ivec2 b = ivec2(round(t.rg * 255.0));
	int v = (b.x + b.y * 256) & 15;
	vec4 p = (t.a > 0.0 && v > 0) ? texelFetch(palette, ivec2(mist_palette * 16 + v, 0), 0) : vec4(0.0);
	if (p.a <= 0.0) {
		p = vec4(0.0);
	}
	COLOR = p * tint;
}
