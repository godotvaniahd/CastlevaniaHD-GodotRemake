// OPD selector 7 (dchd_opd_edge, docs/FACTS.md "OPD shader tails"), additive: the vertex colour on every empty texel with a filled texel left, right, above or below; nothing elsewhere.
shader_type canvas_item;
render_mode blend_add;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
float filled(sampler2D tex, ivec2 p) {
	ivec2 s = textureSize(tex, 0);
	return p.x < 0 || p.y < 0 || p.x >= s.x || p.y >= s.y ? 0.0 : texelFetch(tex, p, 0).a;
}
void fragment() {
	ivec2 p = ivec2(floor(UV * vec2(textureSize(TEXTURE, 0))));
	float around = filled(TEXTURE, p + ivec2(1, 0)) + filled(TEXTURE, p - ivec2(1, 0)) + filled(TEXTURE, p + ivec2(0, 1)) + filled(TEXTURE, p - ivec2(0, 1));
	COLOR = filled(TEXTURE, p) <= 0.0 && around > 0.0 ? tint : vec4(0.0);
}
