# Merman water shot: one projectile of the spit (ctor 0x824f7098, base 0x82534a18 type 8/9, vtable 0x821ed440, 0x184 bytes),
# docs/enemies/fm68.md "Shot (spit)". Same interface as EnemyBone for player_damage.gd (harmful, dead, atk, flags, hit_rects()).
# CONFIRMED: start vx = 300 * facing, vy = 0; start jitter x + rand(0,5) along the facing, y + rand(-5,5); update vt+0x68 0x824f7588:
# |vx| += 200*dt capped at 500; scale +0x17c grows 1 -> 10 at 30/s. Damage = owner ATK (0x82533878: an enemy owner (type word bit 2) returns
# its +0xa8 for every category, CONFIRMED 2026-11-07). Attack box vt+0x78 0x824f73a8 (CONFIRMED 2026-10-18): x +- 1.8*scale, y +- (1 + 0.2*b),
# b = byte +0x9e = 0 (holder created with r9 = 0 at 0x822df704) -> a flat strip 3.6..36 px wide, 2 px tall. Look: draw vt+0x24
# 0x824f7638 (listing 2026-11-07, CONFIRMED): one 17-vertex fan (angle step 2 pi x 0.0625), centre colour 0xffffffff (opaque white), rim
# 0x4080ff00 (RGBA: (64, 128, 255) with alpha 0), x = scale cos(a) x 2, y = -(1 + 0.2 b) sin(a) x 2; blend state 0x82931b4c = the plain sprite
# default (not additive). Sprite set "uy00"
# (0x821ecdf4) is not drawn. No cull, no lifetime of its own. Wall (corrected 2026-12-25): the shared step 0x824823a0 tests the tile at x + scale ahead (+0x34, written by
# the update 0x824f7588) and the slot vt+0x6c 0x8249c280 removes the shot; the ice element shows its wall effect (+0x15b = 1). LEAK_GUARD is a non-exe safety cull.
class_name EnemyMermanShot extends EnemyProjectile
const SPEED := 300.0
const ACCEL := 200.0
const VMAX := 500.0
const GROW := 30.0
const SCALE_MAX := 10.0
const LEAK_GUARD := 8000.0   # NOT in the exe; only stops a leak off every arena
var facing := 1
var vx := 0.0
var scale_f := 1.0
## The spit inherits ice damage from Splash Needle.
var flags: int = 0x40000202
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 9)
var start := Vector2.ZERO
# is_solid: StageHit.point

const BOX_K := 1.8
const DRAW_K := 2.0            # 0x824f7638: 0x821d8f38
const HALF_H := 1.0            # 1 + 0.2 * byte +0x9e (0)

func _draw() -> void:
	var rim := Color(64.0 / 255.0, 128.0 / 255.0, 1.0, 0.0)
	for i in 16:
		var a0 := TAU * i / 16.0
		var a1 := TAU * (i + 1) / 16.0
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(cos(a0) * scale_f, sin(a0) * HALF_H) * DRAW_K, Vector2(cos(a1) * scale_f, sin(a1) * HALF_H) * DRAW_K]),
			PackedColorArray([Color.WHITE, rim, rim]))

func _ready() -> void:
	z_index = 5

func launch(pos: Vector2, dir: int, power: float, rng: RandomNumberGenerator) -> void:
	facing = dir
	atk = power
	position = pos + Vector2(rng.randf_range(0.0, 5.0) * dir, rng.randf_range(-5.0, 5.0))
	start = position
	vx = SPEED * dir
	z_index = 5

func step(dt: float) -> void:
	if dead:
		return
	if scale_f < SCALE_MAX:
		scale_f = minf(scale_f + GROW * dt, SCALE_MAX)
		queue_redraw()
	position.x += vx * dt   # base 0x824823a0 moves first, the update accelerates after it
	vx = minf(vx + ACCEL * dt, VMAX) if vx > 0.0 else maxf(vx - ACCEL * dt, -VMAX)
	var tip := position + Vector2(signf(vx) * scale_f, 0.0)
	if ShotTileHit.touch(is_solid, tip) != 0:
		ShotTileHit.once(self, tip)
		on_guarded()
		return
	if absf(position.x - start.x) > LEAK_GUARD:
		dead = true
		visible = false
		queue_free()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func hit_rects() -> Array:
	if not harmful or dead:
		return []
	var h := BOX_K * scale_f
	return [Rect2(position - Vector2(h, HALF_H), Vector2(2 * h, 2 * HALF_H))]

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED +0x90 0x8249c280): the shot touched Alucard's guard region.
func on_guarded() -> void:   # removed
	dead = true
	harmful = false
	visible = false
	queue_free()
