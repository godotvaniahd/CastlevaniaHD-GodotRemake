// OPD selector 7 (dchd_opd_edge, docs/FACTS.md "OPD shader tails"), additive: the vertex colour on every empty texel with a filled texel left, right, above or below; nothing elsewhere.
shader_type canvas_item;
render_mode blend_add;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
const ivec2 AT[5] = {ivec2(0, 0), ivec2(1, 0), ivec2(-1, 0), ivec2(0, 1), ivec2(0, -1)};
void fragment() {
	ivec2 s = textureSize(TEXTURE, 0);
	ivec2 p = ivec2(floor(UV * vec2(s)));
	float a[5];
	for (int k = 0; k < 5; k++) {   // TEXTURE is read here and not in a function: the engine's shader compiler reports an error when a built-in texture is passed on
		ivec2 c = p + AT[k];
		a[k] = c.x < 0 || c.y < 0 || c.x >= s.x || c.y >= s.y ? 0.0 : texelFetch(TEXTURE, c, 0).a;
	}
	COLOR = a[0] <= 0.0 && a[1] + a[2] + a[3] + a[4] > 0.0 ? tint : vec4(0.0);
}
