# fafniFloor (Gergoth's breakable floor, set.dat class fafniFloor, class index 41, vtable 0x821e7b38), docs/gimmicks/fafniFloor.md.
# Init: x snapped down to 16, y = (y + 15) snapped to 16 (the floor row). Scan right from x+448 in 16 px steps (up to x+512) for a
# wall cell: the floor spans x .. wall (INFERRED: 512 when none is found; wall = blocks from the side, type bit 0x02).
# Intact: the row tiles are solid (type 3) and a box collider (x-16, y) .. (end+16, y+16) is registered (StageMover).
# Gergoth's message 0x207 (payload: impact point, byte): byte 0 = cracked from above (state 2: pieces pop, then fall),
# byte 1 = stomped (state 3: pieces fly away from the impact point). Both clear the row tiles and the big collider. STOMPED then keeps TWO quad
# colliders (0x823b3540 state 3, never removed by the update): the notch Gergoth stands in during his anim 0x1e. Corners (CONFIRMED, fafniFloor.md / gergoth.md fix list G-Q1; L = (x - 1, y)
# the left end, I = the impact point, W = the floor width (INFERRED = the scanned span)): quad A = L, I + (16, 16), I + (16, 32), L + (0, 16); quad B = I + (-16, 16), L + (W, 0), L + (W, 16),
# I + (-16, 32). The top surface is the line between the two top corners (top_y); every collision test uses the slanted quad. The handler 0x823b3de0 ignores a message only in CRACKED, so his
# anim-0x1f crack ray (byte 0) turns a STOMPED floor into a CRACKED one: SE_GM_KABE_KOWARERU (0x102), the quads go, the pieces fall. Intact picture: the whole 448x16 frame; broken: the 11 OPD parts (ox, w) cut from that frame.
# Dust (task M7/04): 4 puffs at the impact on a stomp, 2 per piece when it starts to fall (counts CONFIRMED); the dust effect values are read (fix 5, batch 5).
# Piece motion read 2026-11-16 (docs/gimmicks/fafniFloor.md "Piece motion RE"): cracked = delay |P - I| x 0.002 + rand(0, 0.25), vy0 rand(60, 90), vy += t x 9.8 per tick, spin decay;
# stomp = a static tilted pose; layer 3, depth 20000 - h6 x 0.001 x i; each piece turns about its own part centre. Only the message method exists here: Gergoth (roadmap 29) is not in Godot yet.
class_name GimmickFafniFloor extends StageMover
## A state number alone cannot rebuild the tiles or the two impact-dependent quads.
signal floor_changed(kind: int, impact: Vector2)
const NET_VARS: Array[String] = []
const DIR := "res://assets/gimmicks/gyuka0"
const PARTS := [[0, 64], [32, 64], [96, 64], [80, 32], [144, 64], [232, 48], [264, 64], [304, 80], [176, 80], [352, 48], [384, 64]]   # p_hd_gyuka.opd frame 0: part ox, w (h 16)
const SCAN_FROM := 448
const SCAN_TO := 512
const FALL_G := 9.8      # vy += t x 9.8 per 1/60 s update (0x821c9b20; the step 0x823b4148 is per update, not scaled by dt)
const RIGHT_END := 504.0 # 0x821f98a0: the stomp pose's hard-coded right end (the real width is 448..512)
const FALL_OUT := 2000.0 # a fallen piece is hidden this far below the row (the exe has no life / floor test: it leaves the view; cleanup only)
const SE_BREAK := 0x102   # SE_GM_KABE_KOWARERU
const STOMP_DUST := 4   # state 3: 4 dust effects per piece (0x823b4360 -> 0x823b47c0)
const FALL_DUST := 2    # state 2: 2 dust effects per falling piece, on its first active frame (0x823b4148)
const DUST_TINT := Color8(0x99, 0x66, 0x33)   # colour word 0x996633ff
const INTACT := 0
const CRACKED := 2
const STOMPED := 3
var state := INTACT
var hit: StageHit
var tx0 := 0            # first tile x of the row
var tx1 := 0            # tile x end (exclusive)
var ty := 0             # row tile y
var box := Rect2()      # collider rect (world)
var spr: Sprite2D = null
var pieces: Array = []  # dictionaries: node, vel, spin, mode, wait, t, a, age
var rng := RandomNumberGenerator.new()
var dust_n := 0         # dust puffs requested (tests)
var quads: Array = []   # the two STOMPED collider rects (Quad movers)
var _so: Node = null    # the StageObjects that owns the mover lists

# one quad collider of a stomped floor (record 0x821e1948, kind 3 = solid 0x20000003)
class Quad extends StageMover:
	var pts := PackedVector2Array()   # [top-left, top-right, bottom-right, bottom-left] (parent coordinates)
	var r := Rect2()
	func rect() -> Rect2:
		return r
	func set_pts(p: PackedVector2Array) -> void:
		pts = p
		var lo := p[0]
		var hi := p[0]
		for v in p:
			lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
			hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
		r = Rect2(lo, hi - lo)
	func contains(p: Vector2) -> bool:   # StageHit.mover_solid: the players' tests see the slanted quad too, not its bounding rect
		return Geometry2D.is_point_in_polygon(p + Vector2(0.5, 0.5), pts)
	func probe_contains(p: Vector2) -> bool:   # the slanted quad itself (0x821e1948), for the enemies' probes (StageHit.box_at)
		return Geometry2D.is_point_in_polygon(p, pts)
	# Uphill: the exe's walker lifts his feet onto the slant (floor probe 0x823c2d80, which sees room objects); player.gd probes the tiles only (M9/01 BOX-PL-1), so
	# a player who walks against the rising surface is set one pixel on and one up here. At most 4 px a frame, 1 px of height each.
	func update(_dt: float, players: Array) -> void:
		for p in players:
			if not is_instance_valid(p) or p.dead or not p.on_ground or int(p.get("walk_dir")) == 0: continue
			var s := signi(int(p.walk_dir))
			var b: Rect2 = p.col_box()
			for k in 4:
				var x := int(floor(p.fx))
				var y := int(floor(p.fy))
				var ex := x + s + int(b.end.x if s > 0 else b.position.x)
				if not contains(Vector2(ex, y - 1)) or contains(Vector2(ex, y - 2)) or p._blocked(x + s, y - 1): break
				p.fx += s
				p.fy = float(y - 1)
				p.position = Vector2(floorf(p.fx), floorf(p.fy))
	func top_y(x: float) -> float:   # the top surface: linear between the two top corners
		var a := pts[0]
		var b := pts[1]
		if b.x == a.x:
			return a.y
		return lerpf(a.y, b.y, clampf((x - a.x) / (b.x - a.x), 0.0, 1.0))

static func add_to(so: Node, o: Dictionary) -> GimmickFafniFloor:
	var f := GimmickFafniFloor.new()
	var x := (int(o.x) >> 4) << 4
	var y := ((int(o.y) + 15) >> 4) << 4
	f.position = Vector2(x, y)
	f.z_index = DrawOrder.layer_depth(3, 20000.0)   # layer 3, depth 20000 (the intact frame and the pieces)
	f.hit = so.hit
	f._so = so
	f.solid = true
	f.tx0 = x >> 4
	f.ty = y >> 4
	var span := SCAN_TO
	for d in range(SCAN_FROM, SCAN_TO + 1, 16):
		if (f.hit.type_at(f.tx0 + d / 16, f.ty) & 0x02) != 0:
			span = d
			break
	f.tx1 = f.tx0 + span / 16
	f.box = Rect2(x - 16, y, span + 32, 16)
	f.spr = Sprite2D.new()
	f.spr.centered = false
	f.spr.texture = load(DIR + "/frames/000.png")
	f.spr.material = OpdLoader.make_material(DIR)
	f.add_child(f.spr)
	f._set_row(3)
	so.add_child(f)
	so.hit.movers.append(f)
	so.movers.append(f)
	return f

func rect() -> Rect2:
	return box

func _set_row(t: int) -> void:
	for tx in range(tx0, tx1):
		hit.set_type(tx, ty, t)

# Gergoth's 0x207 message. byte 0 = cracked from above, byte 1 = stomped; impact = the impact point (parent coordinates).
# Ignored only by a CRACKED floor (0x823b3de0); a STOMPED floor takes byte 0 and becomes CRACKED.
func message(byte: int, impact: Vector2) -> void:
	if state == CRACKED or (byte != 0 and byte != 1):
		return
	if state == STOMPED:
		if byte != 0:
			return   # a second stomp finds the notch, not the floor (not reachable: Gergoth's stomp search skips broken floors)
		_crack_stomped(impact)
		floor_changed.emit(byte, impact)
		return
	state = CRACKED if byte == 0 else STOMPED
	enabled = false
	_set_row(0)
	spr.visible = false
	for i in PARTS.size():
		pieces.append(_make_piece(i, impact))
	for i in PARTS.size():   # depth 20000 - w x 0.001 x i: piece 0 on top (same z, later in the tree = nearer), so piece 10 goes first
		move_child(pieces[i].node, 0)
	if state == STOMPED:
		_make_quads(impact)
	else:
		SePlayer.play(SE_BREAK, impact)
	floor_changed.emit(byte, impact)

func _make_quads(impact: Vector2) -> void:
	var l := position + Vector2(-1.0, 0.0)
	var w := float((tx1 - tx0) * 16)
	var shapes := [
		PackedVector2Array([l, impact + Vector2(16, 16), impact + Vector2(16, 32), l + Vector2(0, 16)]),
		PackedVector2Array([impact + Vector2(-16, 16), l + Vector2(w, 0), l + Vector2(w, 16), impact + Vector2(-16, 32)])]
	for sh in shapes:
		var q := Quad.new()
		q.solid = true
		q.set_pts(sh)
		quads.append(q)
		add_child(q)
		q.position = Vector2.ZERO
		hit.movers.append(q)
		if _so != null:
			_so.movers.append(q)

# STOMPED -> CRACKED (0x823b3de0 byte 0): the quads and colliders are cleared, SE_GM_KABE_KOWARERU, the pieces fall (0x823b3e80 / 0x823b4148).
# The stomp's pieces keep their positions and start the state-2 fall (the exe's state-2 init rebuilds them: INFERRED that the stomp's debris is not reset).
func _crack_stomped(impact: Vector2) -> void:
	state = CRACKED
	for q in quads:
		hit.movers.erase(q)
		if _so != null:
			_so.movers.erase(q)
		q.queue_free()
	quads.clear()
	for i in pieces.size():   # the cracked setup 0x823b3e80 re-arms every piece (pose / position kept: it only writes the motion fields)
		_crack_setup(pieces[i], PARTS[i], impact)
	SePlayer.play(SE_BREAK, impact)

# Dust 0x823b47c0 -> 0x8222df60 (batch 5 "Dust value roles", fix 5): p_com00 anim 0x21 played once (tween duration -1 = the anim length), colour 0x996633ff, at P + (frand(+-50), frand(+-50)),
# velocity (frand(-120, 120), frand(-120, -30)), acceleration (0, 128), scale frand(1, 2) -> frand(2, 3), spin rate frand(-pi/10, pi/10) rad/s with the angle += rate x age every frame, alpha 1 -> 0 (tween mode bits 1 + 4 + 8), layer 5.
const DUST_ANIM := 0x21
var dust_last: FxSprite = null   # the last puff (tests)
func _dust(at: Vector2, n: int, _spread := 0.0) -> void:
	dust_n += n
	for k in n:
		rng.randf_range(0.4, 0.6)   # drawn and discarded (an RNG step)
		var pos := at + Vector2(rng.randf_range(-50.0, 50.0), rng.randf_range(-50.0, 50.0))
		var sp := FxSprite.front(FxSprite.spawn(self, DUST_ANIM, pos, false))   # layer 5 (0x823b47c0)
		if sp == null:
			continue
		var vel := Vector2(rng.randf_range(-120.0, 120.0), rng.randf_range(-120.0, -30.0))
		var s0 := rng.randf_range(1.0, 2.0)
		var s1 := rng.randf_range(2.0, 3.0)
		var rot := rng.randf_range(-PI / 10.0, PI / 10.0)
		var sf := sp.sprite_frames
		var ln := 0.0   # one play of the anim = the tween length
		for fi in sf.get_frame_count(sp.animation):
			ln += sf.get_frame_duration(sp.animation, fi)
		ln /= maxf(sf.get_animation_speed(sp.animation), 0.001)
		sp.vel = vel
		sp.accel = Vector2(0.0, 128.0)
		sp.scale = Vector2.ONE * s0
		sp.grow = (s1 - s0) / ln
		sp.spin = rot   # rate w; the angle += w x age every frame (fix 6)
		sp.spin_accumulates = true
		sp.life = ln
		sp.fade_out = true
		sp.modulate = DUST_TINT
		sp.z_index = DrawOrder.FRONT
		dust_last = sp

func _part_p(part: Array) -> Vector2:   # P = the piece origin + the part offset (local to the floor origin)
	return Vector2(part[0], 0)

func _crack_setup(p: Dictionary, part: Array, impact: Vector2) -> void:   # 0x823b3e80
	var d: Vector2 = (position + _part_p(part)) - impact
	p.mode = CRACKED
	p.wait = d.length() * 0.002 + rng.randf_range(0.0, 0.25)
	p.vel = Vector2(0, rng.randf_range(60.0, 90.0))
	var sp := rng.randf_range(0.1, 0.2)
	p.spin = -sp if d.x < 0.0 else sp
	p.a = rng.randf_range(0.0, 0.001)
	p.t = 0.0
	p.ts = 0.0
	p.spin_done = false
	p.dust_done = false

func _stomp_setup(p: Dictionary, part: Array, impact: Vector2) -> void:   # 0x823b4360: a static tilted pose
	var o := position
	var l1 := maxf((impact - o).length(), 1.0)
	var l2 := maxf((impact - (o + Vector2(RIGHT_END, 0))).length(), 1.0)
	var d: Vector2 = (o + _part_p(part)) - impact
	var n: Sprite2D = p.node
	var jit := rng.randf_range(-PI / 8.0, PI / 8.0)
	if d.x >= 0.0:
		n.rotation = atan(16.0 / l2) + jit
		n.position.y -= d.length() * 16.0 / l2
	else:
		n.rotation = -atan(16.0 / l1) + jit
		n.position.y -= d.length() * 16.0 / l1
	p.mode = STOMPED
	_dust(_part_p(part), STOMP_DUST)

func _make_piece(i: int, impact: Vector2) -> Dictionary:
	var part: Array = PARTS[i]
	var n := Sprite2D.new()
	n.texture = spr.texture
	n.region_enabled = true
	n.region_rect = Rect2(part[0], 0, part[1], 16)
	n.centered = true
	n.material = spr.material
	n.position = Vector2(part[0] + part[1] * 0.5, 8)
	add_child(n)
	var p := {"node": n, "vel": Vector2.ZERO, "spin": 0.0, "mode": state, "wait": 0.0, "t": 0.0, "a": 0.0, "ts": 0.0, "spin_done": false, "dust_done": false}
	if state == STOMPED:
		_stomp_setup(p, part, impact)
	else:
		_crack_setup(p, part, impact)
	return p

func step(dt: float) -> void:   # state 2 update 0x823b3bd0 -> fall step 0x823b4148 (per update: ticks = dt x 60); state 3 has no update path (static pose)
	var ticks := dt * 60.0
	for p in pieces:
		if p.mode != CRACKED:
			continue
		var n: Sprite2D = p.node
		p.wait -= dt
		if p.wait > 0.0:
			continue
		if not p.dust_done:   # first active frame: 2 dust effects
			p.dust_done = true
			_dust(n.position, FALL_DUST)
		n.position += p.vel * dt
		p.t += dt
		p.vel.y += p.t * FALL_G * ticks
		n.rotation += p.spin * ticks
		if not p.spin_done:   # the rate decays toward 0 by a x ts^2 per update and stops when it crosses 0
			p.ts += dt
			var dec: float = p.a * p.ts * p.ts * ticks
			if absf(p.spin) <= dec:
				p.spin = 0.0
				p.spin_done = true
			else:
				p.spin -= signf(p.spin) * dec
		if n.position.y > FALL_OUT:
			n.visible = false
