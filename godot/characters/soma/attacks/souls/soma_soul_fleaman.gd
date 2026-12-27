# Soma's Fleaman soul: one hopping flea, summon class 0x82577348 variant 2 -> member class 0x8257d190 (pool 0x1b8, vtable 0x821f2ce0),
# dispatcher 0x82488ae8 case 0x1f; docs/SOULS.md. CONFIRMED (code + VMX decode, 2026-10-23), s = facing sign:
#  spawn (state 0, 0x8257d4a8): pos = cast + (10s, -20); vx = s * 120 * frand(0.7, 1.2); vy = randint(-100, 100) * 0.1 - 70.
#  state 1: frame 8 / 9 / 10 of p_ub05 for vy < -24 / -24..24 / > 24; a wall 5 px ahead (along the velocity) reverses vx; on the floor while
#  falling: SE 0x9a, hop vy = frand(-5, 5) - 70 (randint(0, 336) < 192) else frand(-20, 20) - 220; per frame vy += 10 + 0.4 t^2
#  (t = seconds since the hop, not dt-scaled), vy <= 300; pos += v dt. After 3.0 s: harmless, state 2.
#  state 2: burn (fire effect 0x82228780, _burn_fx), alpha -= 4 per frame, SE 0xab every 5th frame, then removed.
#  Damage 0x82533878(0, 0x1f, Soma, type) = soul damage (init 0x8257d328 overwrites the summon's type-0 value); box = OPD frame box 8x18
#  (frames 6..10), picture and box about the frame pivot (75, 50). Hit response 0x8257dd08: only a guard box (0x10) reverses vx; enemy hurt boxes
#  do nothing, so it passes through and re-hits by the re-hit list. Gaps: floor/wall probe points INFERRED (host is_solid).
class_name SomaSoulFleaman extends Node2D
const SPR_DIR := "res://assets/fx/skill/ub/ub05"
const LIFE := 3.0             # 0x821be748
const VY_MAX := 300.0         # 0x821d9470
const HALF := Vector2(4, 9)   # 8x18 box
const BOX_OFS := Vector2(-3, -7)   # SO-G9e: frame box - pivot (75, 50) = (-3, -7, 8, 18)
const BODY := Vector4(0, 7, 0, -7)   # the shell body mover rect (+0x11c..0x128, SO-G1): floor (x, y + 8), ceiling (x, y - 8), sides x +- 1 at y - 7
var stage_hit: StageHit = null
var airborne := true   # mover byte +0x10c

var s := 1.0
var vel := Vector2.ZERO
var power := 0.0
var level := 1
var state := 1
var age := 0.0
var hop_t := 0.0
var alpha := 255.0
var burn_frames := 0
var harmful := true
var dead := false
var is_solid: Callable = Callable()
var rng := RandomNumberGenerator.new()
var spr: Sprite2D = null
var frame := 9
var _pngs: Array = []

func setup_soul(p_level: int, p_facing: int, dmg: float) -> void:
	level = p_level
	s = -1.0 if p_facing < 0 else 1.0
	power = dmg
	vel = Vector2(s * 120.0 * rng.randf_range(0.7, 1.2), rng.randi_range(-100, 99) * 0.1 - 70.0)

func place(origin: Vector2) -> void:
	position = origin + Vector2(10.0 * s, -20.0)

func _ready() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR_DIR + "/object.json"))
	if data != null:
		_pngs = data.frames.map(func(fr): return fr.png)
	spr = Sprite2D.new()
	spr.material = OpdLoader.make_material(SPR_DIR)
	add_child(spr)
	_set_frame(_frame_for(vel.y))
	z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 25000 (0x8257d3d8)

static func _frame_for(vy: float) -> int:
	if vy < -24.0:
		return 8
	return 9 if vy <= 24.0 else 10

func _set_frame(f: int) -> void:
	frame = f
	if spr and f < _pngs.size():
		ShotSprite.place(spr, SPR_DIR, f, s < 0)   # about the frame pivot, as its box

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

func step(dt: float) -> void:
	if dead:
		return
	if state == 2:
		burn_frames += 1
		alpha -= 4.0
		if burn_frames % 5 == 0:
			Player.attack_se(self, 0xab, position)   # SE_EN_FIRE_OUT
		if spr:
			spr.modulate.a = maxf(alpha, 0.0) / 255.0
		if alpha <= 0.0:
			dead = true
			queue_free()
		return
	_set_frame(_frame_for(vel.y))
	if airborne and vel.x != 0.0 and ShellMover.wall(stage_hit, is_solid, position + Vector2(signf(vel.x) * 5.0, 0)):   # right-wall probe at (x + 5 unit(v).x, y) while airborne
		vel.x = -vel.x
	elif not airborne and vel.y >= 0.0:
		Player.attack_se(self, 0x9a, position)
		hop_t = 0.0
		if rng.randi_range(0, 0x14f) < 0xc0:
			vel.y = rng.randf_range(-5.0, 5.0) - 70.0
		else:
			vel.y = rng.randf_range(-20.0, 20.0) - 220.0
	hop_t += dt
	vel.y = minf(vel.y + 10.0 + 0.4 * hop_t * hop_t, VY_MAX)
	position += vel * dt
	var r := ShellMover.run(stage_hit, is_solid, position, vel, dt, BODY)
	position = r.pos
	airborne = r.airborne
	age += dt
	if age > LIFE:
		state = 2
		harmful = false
		vel = Vector2.ZERO
		_burn_fx()

# Burn (state 2 sub 0, gap pass 2): burst emitter 0x82228780 at the flea, radius 10, 0.7 s, 30 p_com00 anim-0 objects (v (0, -5), accel (0, -frand(100, 400))), and a second at
# (x, y + 10), radius 6, 0.4 s, 31 flame blobs (drift (frand(-0.5, 0.5), -frand(1, 1.5)), damping frand(0.85, 0.95), colour 0xffcc7f99, fade after 0.6 s). They free themselves.
func _burn_fx() -> void:
	var par := get_parent()
	if par == null:
		return
	var r := rng
	FxBurst.start(par, position, 10.0, 0.7, 30, func(p: Vector2) -> void:
		var f := AttackFx.spark(par, 0, p)   # 0x8222d4d0: additive (0x8257dea0)
		if f != null:
			f.vel = Vector2(0, -5)
			f.accel = Vector2(0, -r.randf_range(100.0, 400.0)))
	FxBurst.start(par, position + Vector2(0, 10), 6.0, 0.4, 31, func(p: Vector2) -> void:
		AttackFx.blob(par, p, Vector2(r.randf_range(-0.5, 0.5), -r.randf_range(1.0, 1.5)), Vector2(r.randf_range(0.85, 0.95), r.randf_range(0.85, 0.95)), FxBlob.COLOR, 0.6))

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func hit_rects() -> Array:
	if not harmful or dead:
		return []
	var ox := BOX_OFS.x if s > 0.0 else -(BOX_OFS.x + HALF.x * 2.0)   # mirrored with the part flip
	return [Rect2(position + Vector2(ox, BOX_OFS.y), HALF * 2.0)]

func remove() -> void:
	pass
