# Dracula form 3 S7 Demonic Megiddo (union object 0x8251ddb8, 0x220 bytes, vtable 0x821eead0, union id 2 = unionset record 146; Load 0x8251e288, Init 0x8251e490, slot +0x14 0x8251ed98,
# update 0x8251ede0, region 0x8251e978, draw 0x8251f8b0; docs/enemies/DRA3.md "RE pass 4" item U + fix list 6). The player's Dual Crush dome as DRA3 casts it: placed at the floor point
# below P; radius R = 192 (DRA3 sets 0xc0), 32 rings x 32 segments, rise speed 1.0. Clock > 3.0 s -> ended. State 0 (rise): u += speed x pi/2 x dt (1 s to pi/2) -> state 1 (hold); the dome
# scale / height / region factor = sin u; centre y = floor - rise_px sin u (DRA3 +0x208 = 58, player ctor 16); every 0.1 s five particles while fewer than 80. State 2 (collapse, after the end, speed x -0.5): u falls to 0 over
# 2 s, alpha = sin(1.5 u) while u <= pi/3; removed when no particle is left and u = 0. REGION (states 0 / 1 only): three circles of radius 0.75 R sin u = 144 sin u at (x, y - 48), (x + 48,
# y - 24), (x - 48, y - 24) (y = the rising centre). Particles: rise speed frand(48, 96), ring point (cos t, sin t) x (R + rand(0, 16)) x sin u, start y frand(-12, -6), size frand(0.3, 0.7), spin
# frand(-pi/2, pi/2), alpha 0.8 + frand(0, 0.2), fade frand(0.5, 1.0) / s, atlas cell rand(0, 6) of the 4 x 4 grid, 32 x 32 quad, layer 3, 1 in 4 in the front list. Draw: back floor ring,
# back particles, the dome, front particles, all through a view tilted 20 deg (0.349 rad). Power: p' = p + (p / 64 + 0.25) x ATK with p = unionset record 146 attack (TU 130; the DRA3
# caller applies it). SE_WAZA_MEGIDO3 at the point. Rule 9: NOT breakable (flags from 0x82533088(9, 2) carry no bit 8).
# Dome built to RE pass 5 (DRA3.md): ring table from the pole, segment oscillators, colour fronts, UV 4 x 8 + scroll clocks, pass 1 dchd_dm (sp02_00), pass 2 dchd_notex (black shell).
# RE pass 8 (2026-11-14): floor ring 0x8251ffb8 = 32 quads (inner radius R s, outer s (R + 33 s)), dchd_notex, colour dword int(255 x +0x190) inside (black, alpha) and 0 outside,
# normal blend (layer 3, blend 0); particles 0x8251f900 = sp02_01 (+0x1a4) through dchd_default, vertex colour white x int(255 x alpha), ADDITIVE (layer 3, blend 1), back list then front list.
class_name DraculaMegiddo extends Node2D

const TILT := 0.349
const RINGS := 32
const SEGS := 32
const R0 := 192.0
const RISE_PX := 58.0
const END_AT := 3.0
const MAX_PARTICLES := 80
const PARTICLE_EVERY := 0.1
const SE_START := "SE_WAZA_MEGIDO3"

var boss: Node = null
var atk := 0.0
var flags := 0x40000102
var harmful := true
var dead := false
var radius := R0
var rise_px := RISE_PX           # +0x208: DRA3 sets 58; the player union ctor leaves 16
var floor_pt := Vector2.ZERO     # +0x210 (the centre at u = 0: +0x30 = +0x210 - +0x208 sin u)
var state := 0
var u := 0.0
var speed := 1.0
var clock := 0.0
var scroll := [0.0, 0.0, 0.0, 0.0]
var ended := false
var parts: Array = []            # {x, z, y, rise, size, rot, spin, a, fade, cell, front}
var pt := 0.0
var _tex_dome: Texture2D = null
var _tex_part: Texture2D = null

func s() -> float:
	return sin(u)

func centre() -> Vector2:   # the rising centre
	return floor_pt + Vector2(0.0, -rise_px * sin(u))

func circles() -> Array:   # [[centre, radius]] only in states 0 / 1
	if state > 1:
		return []
	var c := centre()
	var r := 0.75 * radius * s()
	return [[c + Vector2(0, -48), r], [c + Vector2(48, -24), r], [c + Vector2(-48, -24), r]]

func hit_rects() -> Array:
	if dead:
		return []
	var out := []
	for c in circles():
		if c[1] > 0.0:
			out.append(Rect2(c[0] - Vector2(c[1], c[1]), Vector2(c[1], c[1]) * 2.0))
	return out

func hits_rect(r: Rect2) -> bool:
	if dead:
		return false
	for c in circles():
		if DraculaGeo.circle_hits_rect(c[0], c[1], r):
			return true
	return false

func alpha() -> float:
	return sin(1.5 * u) if (state == 2 and u <= PI / 3.0) else 1.0

func _ready() -> void:
	z_index = DrawOrder.EFFECT_ORTHO
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_tex_dome = DraculaFx.tex("sp02_00")
	_tex_part = DraculaFx.tex("sp02_01")
	_init_tables()
	set_fronts(0.0, 0.0)
	var sh := Shader.new()
	sh.code = DM_SHADER
	_dome_mat = ShaderMaterial.new()
	_dome_mat.shader = sh
	var bk := FrontPass.new()   # back particle list (additive), drawn after the ring, before the dome
	bk.m = self
	bk.front = false
	bk.material = DraculaFx.add_material()
	add_child(bk)
	var p1 := DomePass.new()
	p1.m = self
	p1.pass_no = 1
	p1.material = _dome_mat
	add_child(p1)
	var p2 := DomePass.new()
	p2.m = self
	p2.pass_no = 2
	add_child(p2)
	var fr := FrontPass.new()
	fr.m = self
	fr.material = DraculaFx.add_material()
	add_child(fr)
	position = floor_pt
	SePlayer.play_cue(SE_START, floor_pt)

func _spawn_particles() -> void:
	var sn := s()
	for i in 5:
		var t := randf() * TAU
		var rr := (radius + float(randi() % 16)) * sn
		parts.append({"x": cos(t) * rr, "z": sin(t) * rr, "y": randf_range(-12.0, -6.0), "rise": randf_range(48.0, 96.0),
			"size": randf_range(0.3, 0.7), "rot": randf_range(0.0, PI), "spin": randf_range(-PI / 2.0, PI / 2.0),
			"a": 0.8 + randf_range(0.0, 0.2), "fade": randf_range(0.5, 1.0), "cell": randi() % 6, "front": randi() % 4 == 0})

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	if dead:
		return
	if boss == null or not is_instance_valid(boss) or boss.get("removed") == true:
		dead = true
		queue_free()
		return
	clock += dt
	if clock > END_AT and not ended:
		ended = true
	scroll[0] = fposmod(scroll[0] + dt, 1.0)   # two UV scroll pairs: +dt and +3 dt
	scroll[1] = fposmod(scroll[1] + dt, 1.0)
	scroll[2] = fposmod(scroll[2] + 3.0 * dt, 1.0)
	scroll[3] = fposmod(scroll[3] + 3.0 * dt, 1.0)
	match state:
		0:
			u += speed * PI * 0.5 * dt
			if u >= PI * 0.5:
				u = PI * 0.5
				state = 1
			if ended:
				state = 2
				speed *= -0.5
			_emit(dt)
		1:
			_emit(dt)
			if ended:
				state = 2
				speed *= -0.5
		2:
			u = maxf(u + speed * PI * 0.5 * dt, 0.0)
	for p in parts:
		p.y -= p.rise * dt
		p.rot += p.spin * dt
		p.a -= p.fade * dt
	parts = parts.filter(func(p): return p.a > 0.0)
	if state == 2 and u <= 0.0 and parts.is_empty():
		dead = true
		harmful = false
		queue_free()
		return
	harmful = state <= 1
	update_fronts(dt, sin(u), sin(u))
	queue_redraw()
	for c in get_children():
		(c as CanvasItem).queue_redraw()

func _emit(dt: float) -> void:
	pt += dt
	if pt >= PARTICLE_EVERY:
		pt -= PARTICLE_EVERY
		if parts.size() < MAX_PARTICLES:
			_spawn_particles()

# ---- dome tables (RE pass 5, Init 0x8251e490 / colour fronts 0x8251f5d8 / draw 0x82520510)
var ring_rad := PackedFloat32Array()     # 33 records: rad = R sin(k pi / 64), h = R cos(k pi / 64); record 0 = the pole, 32 = the floor circle
var ring_h := PackedFloat32Array()
var seg_cos := PackedFloat32Array()      # 33 records (32 = a copy of 0)
var seg_sin := PackedFloat32Array()
var seg_lim: Array = []                  # per segment [lim0..3] = frand(0, 0.6)
var seg_osc: Array = []
var seg_spd: Array = []                  # frand(0.1, 0.6)
var ring_c: Array = []                   # per ring [c0, c1, c2, c3] (0..255)
var _dome_mat: ShaderMaterial = null

const DM_SHADER := """
shader_type canvas_item;
// dchd_dm (decoded, DRA3.md RE pass 5): rgb = tex.rgb x (1 - G) x vertex rgb, a = vertex alpha (the texture alpha is not used)
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec3 t = texture(TEXTURE, UV).rgb;
	COLOR = vec4(t * (1.0 - tint.g) * tint.rgb, tint.a);
}
"""

func _init_tables() -> void:
	ring_rad.resize(RINGS + 1)
	ring_h.resize(RINGS + 1)
	ring_c.clear()
	for k in RINGS + 1:
		ring_rad[k] = radius * sin(float(k) * PI / 64.0)
		ring_h[k] = radius * cos(float(k) * PI / 64.0)
		ring_c.append([255.0, 255.0, 255.0, 0.0])
	seg_cos.resize(SEGS + 1)
	seg_sin.resize(SEGS + 1)
	seg_lim.clear()
	seg_osc.clear()
	seg_spd.clear()
	for j in SEGS:
		var t := float(j) * TAU / float(SEGS)
		seg_cos[j] = cos(t)
		seg_sin[j] = sin(t)
		var lim := []
		var spd := []
		for c in 4:
			lim.append(randf_range(0.0, 0.6))
			spd.append(randf_range(0.1, 0.6))
		seg_lim.append(lim)
		seg_osc.append(lim.duplicate())
		seg_spd.append(spd)
	seg_cos[SEGS] = seg_cos[0]
	seg_sin[SEGS] = seg_sin[0]
	seg_lim.append(seg_lim[0].duplicate())
	seg_osc.append(seg_osc[0].duplicate())
	seg_spd.append(seg_spd[0].duplicate())

# 0x8251f5d8(dt, this, c) for c = 1, 2, 3: segment oscillators bounce between 0 and lim, then the ring colour front of channel c
func update_fronts(dt: float, sn: float, hn: float) -> void:
	for j in SEGS + 1:
		for c in range(1, 4):
			var o: float = seg_osc[j][c] + seg_spd[j][c] * dt
			if o <= 0.0:
				o = 0.0
				seg_spd[j][c] = -seg_spd[j][c]
			elif o >= seg_lim[j][c]:
				o = seg_lim[j][c]
				seg_spd[j][c] = -seg_spd[j][c]
			seg_osc[j][c] = o
	set_fronts(sn, hn)

func set_fronts(sn: float, hn: float) -> void:
	var k1 := int(sn * 12.8)    # int(+0x180 x 0.32 x 40)
	var k2 := int(sn * 9.6)     # int(+0x180 x 0.32 x 30)
	var k3 := int(hn * 19.2)    # int(+0x184 x 0.32 x 60)
	for k in RINGS + 1:
		var rc: Array = ring_c[k]
		rc[0] = 255.0
		rc[1] = 255.0
		rc[2] = 255.0
		rc[3] = 0.0
		if k >= k1:
			rc[1] = clampf(255.0 - float(k - k1) * 637.5 / 32.0, 0.0, 255.0)
		if k >= k2:
			rc[2] = clampf(255.0 - float(k - k2) * 1530.0 / 32.0, 0.0, 255.0)
		if k >= k3:
			rc[3] = clampf(float(k - k3) * 765.0 / 32.0, 0.0, 255.0)

func vert_byte(k: int, j: int, c: int) -> float:   # int(ring c x (1 + seg osc[c])) clamped 255
	return minf(float(int(float(ring_c[k][c]) * (1.0 + float(seg_osc[j][c])))), 255.0)

func dome_uv(j: int, k: int, cu: float, cv: float) -> Vector2:   # the texture repeats 4 x around, 8 x pole to floor
	return Vector2(float(j % 4) * 0.25 + cu, float(k % 8) * 0.125 + cv)

# 3D point (x right, h up, z toward the viewer) -> screen offset about the floor point, through the 20 degree tilt
func _proj(x: float, h: float, z: float) -> Vector2:
	return Vector2(x, -h * cos(TILT) + z * sin(TILT))

func _dome_pt(j: int, k: int, sn: float, origin: Vector2) -> Vector2:
	return origin + _proj(seg_cos[j] * ring_rad[k] * sn, ring_h[k] * sn, seg_sin[j] * ring_rad[k] * sn)

class DomePass extends Node2D:
	var m: DraculaMegiddo = null
	var pass_no := 1
	func _draw() -> void:
		if m != null:
			m._draw_dome(self, pass_no)

class FrontPass extends Node2D:   # one particle list (0x8251f900 with the front / back flag), additive
	var m: DraculaMegiddo = null
	var front := true
	func _draw() -> void:
		if m != null:
			m._draw_particles(self, front, Vector2(0.0, -m.rise_px * sin(m.u)))

func _draw_dome(ci: CanvasItem, pass_no: int) -> void:
	var sn := sin(u)
	if sn <= 0.001 or _tex_dome == null:
		return
	var origin := Vector2(0.0, -rise_px * sn)
	var al := alpha()
	var cu: float = scroll[0]
	var cv: float = scroll[2]
	# One vertex per grid point and one call per pass: 2048 quads that each worked out four shared points took 10 ms a frame. The texture repeats, so the uv of
	# dome_uv may run on instead of starting again every 4 segments / 8 rings.
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for k in RINGS + 1:
		var rad := ring_rad[k] * sn
		var rise := ring_h[k] * sn
		for j in SEGS + 1:
			pts.append(origin + _proj(seg_cos[j] * rad, rise, seg_sin[j] * rad))
			if pass_no == 1:   # 0xRRGGBBAA: R = c0, G = c1, B = c2, A = 255 x +0x190
				cols.append(Color(vert_byte(k, j, 0) / 255.0, vert_byte(k, j, 1) / 255.0, vert_byte(k, j, 2) / 255.0, al))
				uvs.append(Vector2(float(j) * 0.25 + cu, float(k) * 0.125 + cv))
			else:              # dchd_notex: black, alpha = ring c3 x (1 + osc3) x +0x190
				cols.append(Color(0, 0, 0, vert_byte(k, j, 3) / 255.0 * al))
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _dome_indices(), pts, cols, uvs, PackedInt32Array(), PackedFloat32Array(),
		_tex_dome.get_rid() if pass_no == 1 else RID())

static var _dome_idx := PackedInt32Array()

static func _dome_indices() -> PackedInt32Array:   # two triangles per quad: (j, k) (j + 1, k) (j + 1, k + 1) and (j, k) (j + 1, k + 1) (j, k + 1)
	if _dome_idx.is_empty():
		var w := SEGS + 1
		for k in RINGS:
			for j in SEGS:
				var a := k * w + j
				_dome_idx.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
	return _dome_idx

func _draw() -> void:
	var sn := sin(u)
	if sn <= 0.001 and parts.is_empty():
		return
	var origin := Vector2(0.0, -rise_px * sn)   # local: the node sits on the floor point
	var al := alpha()
	var R := radius * sn
	# floor ring (32 quads, inner R s, outer s (R + 33 s), black: alpha inside, 0 outside)
	var fo := Vector2.ZERO
	var Ro := sn * (radius + 33.0 * sn)   # outer edge: s x (R + 33 s) (0x8251ffb8: fVar12 = s x 33 + R, times s)
	for i in SEGS:
		var a0 := TAU * float(i) / float(SEGS)
		var a1 := TAU * float(i + 1) / float(SEGS)
		var q := PackedVector2Array([
			fo + _proj(R * cos(a0), 0.0, R * sin(a0)), fo + _proj(R * cos(a1), 0.0, R * sin(a1)),
			fo + _proj(Ro * cos(a1), 0.0, Ro * sin(a1)), fo + _proj(Ro * cos(a0), 0.0, Ro * sin(a0))])
		var ci := Color(0, 0, 0, float(int(al * 255.0)) / 255.0)   # dword int(255 x +0x190): black with that alpha
		var co := Color(0, 0, 0, 0)
		draw_polygon(q, PackedColorArray([ci, ci, co, co]))

func _draw_particles(ci: CanvasItem, front: bool, origin: Vector2) -> void:
	if _tex_part == null:
		return
	for p in parts:
		if p.front != front:
			continue
		var sp := origin + _proj(p.x, -p.y, p.z)
		ci.draw_set_transform(sp, p.rot, Vector2.ONE * p.size)
		var cell := int(p.cell)
		var src := Rect2(float(cell % 4) * 32.0, float(cell / 4) * 32.0, 32.0, 32.0)
		ci.draw_texture_rect_region(_tex_part, Rect2(-16, -16, 32, 32), src, Color(1, 1, 1, clampf(p.a, 0.0, 1.0)))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
