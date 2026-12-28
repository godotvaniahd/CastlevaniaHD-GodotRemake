# Glasya Labolas death part and its 67 burning pieces (docs/enemies/grasha.md "Death"), plus the shared smoke puff 0x823229a8.
# Load 0x82320498: 0x82242c88(this, 0x15) makes the death part +0xf8[0] = a sprite part (vtable 0x821e1330) showing the enemy's own OPD frame 21,
# hidden (vt+0x20(0)); frame 21 is a pile of 67 cells (rock chunks) laid out in the body's shape. Per cell i the load resets a piece record:
#   +0xf3fc + 8i A pos, +0xf614 + 8i B velocity, +0xf82c + 8i C cell centre, +0xfa44 + 4i angle, +0xfb50 + 4i spin, +0xfc5c + 4i fall time,
#   +0xfd68 + 4i alpha (0xff), byte +0xfe74 + i falling (0).
# Think 0x82320d70 state 8 sub 1: after 1 s the part is shown (colour 0xffffffff, mirrored like the body: body vt+0x74 -> +0xf3f0 -> part vt+0x70);
# it draws below the body (part list +0xf8 before +0x108 in 0x82241ba0, depth +0.001 per part). Sub 2: +0xf3ed = 1 (pieces on), every A = the
# enemy position (+0x58), spin = frand(-0.1, 0.1) (0x821df98c, 0x821037d8), state 9. State 9: each piece not yet falling starts with
# rand(0, 4) == 0 (b exclusive: 1 in 4 per frame, 0x821c070c). Every frame while +0xf3ed (listing 0x82322308..0x823225f0):
#   C = part vt+0x9c(i, flip) (0x8225c4c0 -> 0x823d5918: cell centre ox + w / 2, oy + h / 2, x negated when flipped); A += B dt;
#   tile = 0x823c31d8(int(A.x + C.x), int(A.y + C.y)) != 0 (any tile type, outside the map = 3): hit -> if alpha > 0 burn 0x82322d28;
#   else if falling: t += dt, angle -= spin, B.y += 9.8 t + frand(0, 3) (0x821c9b20, 0x821be748; per frame, no dt).
# Burn 0x82322d28(i): alpha = 0, puff 0x823229a8(0.2, A + C), burnt counter +0xf3e4 += 1; state 9 removes the enemy (+0x15 = 0, vt+0x44(0))
# once the counter is >= 67 (`cmpwi 0x43`).
# Draw 0x82322b00: before +0xf3ed it draws each cell 10 times per frame (index +0xf3f8 cycling 0..66) with the skip-draw flag 1 (r9 = 1 ->
# 0x823d5008 byte 0x57: only the cell texture cache 0x823d55a8 is filled, nothing is drawn), then the normal enemy draw 0x82241ba0. With
# +0xf3ed it draws only the 67 cells: part vt+0xa0(-C) (0x8225c598: sprite offset +0x74 / +0x76) then vt+0x18(angle, A, i, flip, 0xffffff00 |
# alpha, 0) -> 0x823d5008: the cell quad is centred on its own centre and rotated by the angle around it, at A + C (matrix origin = pos -
# offset, 0x823d69e0). Angle in radians, y-up (Godot rotation = -angle).
# Godot: the cells are the single-cell frames 0..20 of the same OPD (same sheet rect and flag); composed in index order they are pixel-identical
# to frame 21 (checked 2026-10-31), so one node serves as the whole death part (sub 1) and as the pieces (state 9). Child of the enemy, below its
# body sprite; freed with the enemy. Mirroring is about the exe origin (the enemy's _pivot_x() = 0).
class_name GlasyaDeath extends Node2D

const N := 67                     # cells of frame 21 (0x43)
# p_grasha.opd frame 21 cells (tools/opdinfo.mjs): [ox, oy, w, h, single-cell frame with the same sheet rect and flag]
const CELLS := [
	[6, -38, 16, 8, 9], [-30, -16, 16, 16, 18], [-26, -38, 16, 24, 15], [-43, -63, 16, 8, 9], [-47, -59, 16, 16, 18], [-36, -62, 16, 24, 15], [2, -96, 8, 8, 3], [-43, -49, 12, 16, 12],
	[14, -38, 12, 16, 12], [14, -28, 16, 24, 15], [2, -16, 16, 16, 18], [24, -16, 8, 16, 6], [16, -8, 16, 8, 9], [-8, -16, 8, 16, 6], [-18, -8, 16, 8, 9], [-10, -18, 8, 8, 3],
	[-14, -30, 12, 16, 12], [-6, -28, 8, 16, 6], [-16, -42, 16, 16, 18], [-6, -42, 16, 24, 15], [-39, -43, 16, 8, 9], [-29, -48, 16, 24, 15], [-20, -48, 12, 16, 12], [10, -36, 8, 16, 6],
	[6, -38, 8, 8, 3], [6, -32, 8, 8, 0], [-16, -82, 16, 24, 15], [-8, -82, 16, 8, 9], [4, -86, 16, 16, 18], [-14, -68, 16, 16, 18], [-14, -60, 8, 16, 6], [14, -88, 16, 8, 9],
	[16, -84, 8, 16, 6], [-6, -80, 16, 24, 15], [2, -74, 16, 16, 18], [-4, -62, 16, 8, 9], [26, -74, 8, 8, 3], [18, -86, 16, 16, 18], [22, -90, 16, 8, 9], [-8, -56, 8, 16, 7],
	[-14, -48, 8, 8, 3], [14, -78, 8, 16, 6], [-26, -80, 16, 24, 15], [-40, -82, 16, 8, 9], [-30, -80, 8, 16, 6], [-36, -78, 8, 8, 3], [-28, -84, 16, 8, 9], [-24, -64, 16, 16, 18],
	[-26, -72, 8, 16, 6], [-16, -88, 12, 16, 12], [-10, -92, 12, 16, 12], [-2, -94, 8, 8, 3], [0, -90, 8, 8, 0], [-20, -54, 12, 16, 12], [24, -34, 16, 8, 9], [34, -34, 8, 8, 3],
	[38, -34, 8, 8, 0], [40, -34, 16, 8, 10], [50, -36, 8, 8, 0], [18, -34, 16, 8, 9], [-24, -28, 8, 16, 6], [-14, -22, 8, 16, 7], [6, -26, 12, 16, 12], [4, -28, 8, 8, 3],
	[-4, -24, 16, 8, 9], [12, -18, 8, 8, 3], [-20, -22, 8, 16, 6],
]
const SPIN := 0.1                 # spin = frand(-0.1, 0.1) rad per frame (0x821df98c / 0x821037d8)
const GRAV := 9.8                 # B.y += 9.8 t + frand(0, 3) per frame (0x821c9b20, 0x821be748)
const JITTER := 3.0
const START_ODDS := 4             # rand(0, 4) == 0 (0x821c070c)
const BURN_PUFF := 0.2            # 0x82322d28 -> 0x823229a8(0.2, ..) (0x82103d38)

var rng: RandomNumberGenerator = null   # the enemy's +0x04 seed
var tile_hit: Callable = Callable()     # (x: int, y: int) -> bool: 0x823c31d8 != 0
var fx_parent: Node = null              # where the puffs go (the enemy's parent: effect list 0x822328e8)
var pieces: Array = []                  # Sprite2D per cell
var a := PackedVector2Array()           # +0xf3fc (local: offset from the enemy position)
var b := PackedVector2Array()           # +0xf614 px/s
var c := PackedVector2Array()           # +0xf82c cell centre (mirrored)
var ang := PackedFloat32Array()         # +0xfa44 rad (y-up)
var spin := PackedFloat32Array()        # +0xfb50
var fall_t := PackedFloat32Array()      # +0xfc5c s
var alpha := PackedInt32Array()         # +0xfd68
var falling := PackedByteArray()        # +0xfe74
var started := false                    # +0xf3ed
var burnt := 0                          # +0xf3e4 during state 9

# Built at the first show (state 8 sub 1 after 1 s): the death part as 67 cells at rest, mirrored like the body.
static func make(enemy: EnemyBase, mirrored: bool, pivot: float) -> GlasyaDeath:
	var d := GlasyaDeath.new()
	d.rng = enemy.rng
	d.fx_parent = enemy.get_parent()
	var data = JsonCache.read(enemy.asset_dir + "/object.json")
	for i in N:
		var cell: Array = CELLS[i]
		var s := Sprite2D.new()
		s.texture = OpdLoader.held(enemy.asset_dir + "/" + data.frames[cell[4]].png)
		s.material = enemy.spr.material
		s.centered = true   # the cell quad is centred on its centre (offset -C)
		s.flip_h = mirrored
		var cx := float(cell[0]) + float(cell[2]) * 0.5
		var cy := float(cell[1]) + float(cell[3]) * 0.5
		d.c.append(Vector2(2.0 * pivot - cx if mirrored else cx, cy))
		d.a.append(Vector2.ZERO)
		d.b.append(Vector2.ZERO)      # DAT_82931880 (zero vector)
		d.ang.append(0.0)
		d.spin.append(0.0)
		d.fall_t.append(0.0)
		d.alpha.append(0xff)
		d.falling.append(0)
		s.position = d.c[i]
		d.add_child(s)
		d.pieces.append(s)
	enemy.add_child(d)
	enemy.move_child(d, 0)   # below the body sprite
	return d

# State 8 sub 2: pieces on.
func start() -> void:
	started = true
	for i in N:
		a[i] = Vector2.ZERO   # the enemy position (+0x58)
		spin[i] = rng.randf_range(-SPIN, SPIN)

# State 9 head: each piece not yet falling starts with odds 1 in 4.
func start_falls() -> void:
	for i in N:
		if rng.randi() % START_ODDS == 0 and falling[i] == 0:
			falling[i] = 1

# Piece update after the state switch (every frame with +0xf3ed). `origin` = the enemy position.
func step(dt: float, origin: Vector2) -> void:
	if not started:
		return
	var k := dt * 60.0   # per-frame steps of the 60 Hz Think
	for i in N:
		a[i] += b[i] * dt
		var p := origin + a[i] + c[i]
		if tile_hit.is_valid() and tile_hit.call(int(p.x), int(p.y)):
			if alpha[i] > 0:
				burn(i, p)
		elif falling[i] == 1:
			fall_t[i] += dt
			ang[i] -= spin[i] * k
			b[i].y += (fall_t[i] * GRAV + rng.randf_range(0.0, JITTER)) * k
		var s: Sprite2D = pieces[i]
		s.position = a[i] + c[i]
		s.rotation = -ang[i]
		s.visible = alpha[i] > 0   # colour 0xffffff00 | alpha: 0xff until burnt, then 0

# 0x82322d28(this, i)
func burn(i: int, at: Vector2) -> void:
	alpha[i] = 0
	pieces[i].visible = false
	GlasyaDeath.puff(fx_parent, at, BURN_PUFF, rng)
	burnt += 1

# 0x823229a8(bias, this, at): one p_com00 smoke object 0x8222dd18 (0x90 B, depth 65535 = 0x821df724, layer 3) with the argument block
# {pos, life frand(0.1, 0.8), start scale frand(0.1, 0.4), end scale frand(bias + 0.4, bias + 0.8), colour 0xffffff80, rise frand(0, 32), type 2}
# (listing 0x823229dc..0x82322a70). The ctor (0x8222dd18, listing 0x8222dd64..0x8222de28): anim 0x21 ani_smoke02 looping (+0x68 = 1),
# velocity (0, -rise) px/s (+0x18), scale +0x48 / +0x4c = start, 0x822338e0(life, mode 5): bit 1 alpha byte x (life - age) / life, bit 4 scale x
# (1 + (end / start - 1) age / life) = linear start -> end; removed at age >= life (update 0x822339d8). The type word +0x8c (2) is not read by
# the class's own slots. Added to the effect list (0x822328e8), so it outlives the enemy and frees itself.
static func puff(parent: Node, at: Vector2, bias: float, r: RandomNumberGenerator) -> FxSprite:
	if parent == null or not is_instance_valid(parent):
		return null
	var life := r.randf_range(0.1, 0.8)          # 0x821037d8, 0x821c497c
	var s0 := r.randf_range(0.1, 0.4)            # 0x821c06c4
	var s1 := r.randf_range(bias + 0.4, bias + 0.8)
	var rise := r.randf_range(0.0, 32.0)         # 0x821bf808
	var s := FxSprite.spawn(parent, 0x21, at, true)
	if s == null:
		return null
	s.life = life
	s.scale = Vector2.ONE * s0
	s.grow = (s1 - s0) / life
	s.alpha = 128.0 / 255.0                      # colour 0xffffff80
	s.fade_out = true
	s.modulate.a = s.alpha
	s.vel = Vector2(0.0, -rise)
	s.z_index = DrawOrder.EFFECT_ORTHO + 1      # layer 3, depth 65535: above the depth-25000 effects, below layer 5
	return s
