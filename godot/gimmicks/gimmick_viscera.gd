# viscera (00_02 object 0; create 0x823bd0c8, vtable 0x821e7fc0, Init 0x823bd2d0, Update 0x823bd540, Draw 0x823bd910; docs/gimmicks/viscera.md "RE").
# Backdrop decoration: no collision, hit, sound or save. Built: Init params, the Update state machine (scroll, wobble phase, clock, light axis).
# Draw (0x823bd910, docs "RE pass 2"): a flat 2D "tunnel" disc of 32 segments x 24 rings around the centre, rebuilt every frame (build_arrays), layer 2 depth 5000.
# Lighting = the dchd_normalmap pixel shader, decoded from the PS3 demo's RSX microcode (tools/rsx_fp_dis.py, docs "Shader"); the light axis is read (fix 7).
class_name GimmickViscera extends Node2D

const LIGHT_MAX := PI / 6.0     # light axis amplitude (read 2026-11-16, viscera.md fix 7; was the INFERRED 0.16 sway)
const DIR := "res://assets/gimmicks_arc/viscera/"
# dchd_normalmap.fpo (14 RSX slots): L = normalize(MaterialParams[0].xyz); n = 2 tex(Material_1) - 1 (not renormalized); f = dot(L, n) / L.z
# (a flat normal gives 1 whatever the tilt); out = (tex(Material_0).rgb x f, tex.a) x vertex colour. No clamp in the shader: the 8-bit target clamps
# to 0..1 (done here explicitly). TexCoord1 = TexCoord0 (the vertex program copies it), so both textures share the UV. Material_2 / Params[1..3] unused.
const SHADER := """shader_type canvas_item;
uniform sampler2D nrm : filter_linear, repeat_enable;
uniform vec3 light_dir = vec3(0.0, 0.0, 1.0);
uniform float scroll = 0.0;
// Fragment COLOR already includes an unscrolled texture sample.
varying vec4 vertex_tint;
void vertex() {
	vertex_tint = COLOR;
}
void fragment() {
	vec2 uv = UV - vec2(scroll, 0.0);   // u = 1 - row / R - scroll: the scroll is applied here so the mesh's UVs stay fixed
	vec4 c = texture(TEXTURE, uv);
	vec3 n = texture(nrm, uv).xyz * 2.0 - 1.0;
	vec3 l = normalize(light_dir);
	float f = dot(l, n) / l.z;
	COLOR = clamp(vec4(c.rgb * f, c.a) * vertex_tint, 0.0, 1.0);
}
"""

var centre := Vector2.ZERO       # +0xe8 / +0xec
var p0 := 0                      # +0xf0
var depth_near := 1.0            # +0xf4 (p1)
var depth_far := 1.0             # +0xf8 (p2)
var depth_range := 0.0           # +0xfc = p2 - p1
var segments := 0                # +0x100 (p3)
var rows_a := 0                  # +0x104 (p4)
var rows_b := 0                  # +0x108 (p5)
var colour_a := 0                # +0x10c (p6)
var colour_b := 0                # +0x110 (p7)
var scroll := 0.0                # +0x114
var scroll_speed := 0.0          # +0x118 = 1 / p8
var wobble := 0.0                # +0x11c phase
var wobble_speed := 0.0          # +0x11c speed (pi / p9)
var clock := 0.0                 # +0x15c
var state := 0
var tex: Texture2D
var nrm: Texture2D
var mat: ShaderMaterial
var mesh := ArrayMesh.new()

static func add_to(so: Node, o: Dictionary) -> GimmickViscera:
	var g := GimmickViscera.new()
	var p: Array = o.params
	g.centre = Vector2(float(o.x), float(o.y))
	g.position = g.centre
	g.p0 = int(p[0])
	g.depth_near = GimmickLight.f32(p[1]) if p[1] is float else float(int(p[1]))
	g.depth_far = float(int(p[2]))
	g.depth_range = g.depth_far - g.depth_near
	g.segments = int(p[3])
	g.rows_a = int(p[4])
	g.rows_b = int(p[5])
	g.colour_a = int(p[6]) & 0xffffffff
	g.colour_b = int(p[7]) & 0xffffffff
	var p8 := GimmickLight.f32(p[8]) if p.size() > 8 else 0.0
	var p9 := GimmickLight.f32(p[9]) if p.size() > 9 else 0.0
	g.scroll_speed = 1.0 / p8 if p8 != 0.0 else 0.0
	g.wobble_speed = fposmod(PI / p9, TAU) if p9 != 0.0 else 0.0
	g.z_index = DrawOrder.layer_depth(2, 5000.0)   # layer 2, depth [0x828f8284] = 5000: behind the room tiles
	g.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if ResourceLoader.exists(DIR + "tex_viscera.png"):
		g.tex = load(DIR + "tex_viscera.png")
		g.nrm = load(DIR + "tex_viscera_nrm.png")
		var sh := Shader.new()
		sh.code = SHADER
		g.mat = ShaderMaterial.new()
		g.mat.shader = sh
		g.mat.set_shader_parameter("nrm", g.nrm)
		g.material = g.mat
	so.add_child(g)
	if so.has_method("on_stage_start"):
		so.on_stage_start(g.stage_start)
	else:
		g.stage_start()                     # a test parent without the hook: started at once
	return g

var started := false             # stage_start() called: vt+0x50 cleared

func stage_start() -> void:   # 0x8247c3b0
	started = true

static func colour_of(v: int) -> Color:   # p6 / p7: 0xRRGGBBAA (INFERRED byte order; 0xffffffff white, 0x333333ff dark grey)
	return Color(float((v >> 24) & 255) / 255.0, float((v >> 16) & 255) / 255.0, float((v >> 8) & 255) / 255.0, float(v & 255) / 255.0)

# Ring radii r(k, j) of the edge k (0..N), j = 0..R (0x823bd910): r(k, 0) = p1, r(k, j + 1) = r(k, j) + step x (1.2 + cos(2 pi (j % p5) / p5 + 2 pi (j / p5) / p4 + w(k))),
# w(k) = pi cos(2 pi k / N + phase) for k = 1..N - 1; edges 0 and N reuse w(1).
func edge_radii(k: int) -> PackedFloat32Array:
	var n := maxi(segments, 1)
	var rows := rows_a * rows_b
	var kk := 1 if (k == 0 or k == n) else k
	var w := PI * cos(TAU * float(kk) / float(n) + wobble)
	var step := depth_range / float(maxi(rows, 1))
	var r := PackedFloat32Array()
	r.resize(rows + 1)
	r[0] = depth_near
	for j in rows:
		r[j + 1] = r[j] + step * (1.2 + cos(TAU * float(j % rows_b) / float(rows_b) + TAU * float(j / rows_b) / float(rows_a) + w))
	return r

# Mesh arrays of the disc on a shared grid: vertex (edge k = 0..N, ring j = 0..R) = vert_index(k, j); quad (segment i, ring j) = corners (i, j+1), (i, j), (i+1, j), (i+1, j+1),
# angle of edge k = -k 2 pi / N; y-up (r cos, r sin) -> Godot y-down (r cos, -r sin); u = 1 - row / R (the scroll is the shader's `scroll`; without a material it is
# added to the UVs here), v = k / N; colour lerp(p6, p7, row / R). UVs, colours and indices never change: built once; only the positions follow the wobble.
var _uv0 := PackedVector2Array()
var _cols := PackedColorArray()
var _idx := PackedInt32Array()
var _ct := PackedFloat32Array()      # cos / sin of the edge angles
var _st := PackedFloat32Array()
var _cp := PackedFloat32Array()      # cos / sin of the ring phase 2 pi (j % p5) / p5 + 2 pi (j / p5) / p4
var _sp := PackedFloat32Array()

func vert_index(k: int, j: int) -> int:
	return k * (rows_a * rows_b + 1) + j

func _build_static() -> void:
	var n := segments
	var rows := rows_a * rows_b
	var ca := colour_of(colour_a)
	var cb := colour_of(colour_b)
	_uv0.resize((n + 1) * (rows + 1))
	_cols.resize(_uv0.size())
	_ct.resize(n + 1)
	_st.resize(n + 1)
	for k in n + 1:
		var t := -TAU * float(k) / float(n)
		_ct[k] = cos(t)
		_st[k] = sin(t)
		for j in rows + 1:
			_uv0[vert_index(k, j)] = Vector2(1.0 - float(j) / float(rows), float(k) / float(n))
			_cols[vert_index(k, j)] = ca.lerp(cb, float(j) / float(rows))
	_cp.resize(rows)
	_sp.resize(rows)
	for j in rows:
		var ph := TAU * float(j % rows_b) / float(rows_b) + TAU * float(j / rows_b) / float(rows_a)
		_cp[j] = cos(ph)
		_sp[j] = sin(ph)
	_idx.resize(n * rows * 6)
	var o := 0
	for i in n:
		for j in rows:
			var c0 := vert_index(i, j + 1)
			var c1 := vert_index(i, j)
			var c2 := vert_index(i + 1, j)
			var c3 := vert_index(i + 1, j + 1)
			_idx[o] = c0
			_idx[o + 1] = c1
			_idx[o + 2] = c2
			_idx[o + 3] = c0
			_idx[o + 4] = c2
			_idx[o + 5] = c3
			o += 6

func build_arrays() -> Array:
	var n := segments
	var rows := rows_a * rows_b
	if n <= 0 or rows <= 0:
		return []
	if _idx.is_empty():
		_build_static()
	var verts := PackedVector2Array()
	verts.resize(_uv0.size())
	var step := depth_range / float(rows)
	for k in n + 1:
		var kk := 1 if (k == 0 or k == n) else k
		var w := PI * cos(TAU * float(kk) / float(n) + wobble)
		var cw := cos(w)
		var sw := sin(w)
		var r := depth_near
		var base := vert_index(k, 0)
		var cx := _ct[k]
		var sy := -_st[k]
		verts[base] = Vector2(r * cx, r * sy)
		for j in rows:
			r += step * (1.2 + _cp[j] * cw - _sp[j] * sw)   # cos(phase_j + w) without a trig call per vertex
			verts[base + j + 1] = Vector2(r * cx, r * sy)
	var uvs := _uv0
	if mat == null and scroll != 0.0:
		uvs = _uv0.duplicate()
		for v in uvs.size():
			uvs[v].x -= scroll
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = _cols
	arr[Mesh.ARRAY_INDEX] = _idx
	return arr

func _draw() -> void:
	if tex == null:
		return
	var arr := build_arrays()
	if arr.is_empty():
		return
	if mat != null:
		mat.set_shader_parameter("scroll", scroll)
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	draw_mesh(mesh, tex)


func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	match state:
		0:   # textures loaded -> 1
			state = 1
		1:   # 0x823bd540 state 1: waits while vt+0x50 is set (stage not started)
			if not started:
				return
			scroll = fposmod(scroll + scroll_speed * dt, 1.0)
			wobble = fposmod(wobble + wobble_speed * dt, TAU)
			clock += dt
			if mat != null:
				mat.set_shader_parameter("light_dir", light_vec())
			queue_redraw()   # Draw 0x823bd910 rebuilds the disc every frame (scroll + wobble); without this the disc stood still (V 2026-12-04)

# Light axis (0x823bd540, batch 5 read): a = (pi/6) cos(pi t / 2), b = -(pi/6) sin^2(pi t / 2), t = clock; direction = (0, 0, 1) turned by a, b
# (lane order INFERRED as cellController). It is the shader's MaterialParams[0] (only the direction counts: the shader normalizes it).
func light_ab() -> Vector2:
	var h := PI * 0.5 * clock
	return Vector2(LIGHT_MAX * cos(h), -LIGHT_MAX * sin(h) * sin(h))

func light_vec() -> Vector3:
	var ab := light_ab()
	return Vector3(cos(ab.x) * sin(ab.y), -sin(ab.x), cos(ab.x) * cos(ab.y))
