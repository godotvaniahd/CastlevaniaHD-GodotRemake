# Amalaric Sniper arrow: shot class "amala" (vtable 0x821ea258, update 0x82497f68), docs/enemies/amala.md "Arrow".
# Same interface as EnemyBone for player_damage.gd (harmful, dead, atk, flags, hit_rects()).
# CONFIRMED: velocity = dir * 60 * 10, no gravity, dir not normalized: state 8 shot dir (+-1, 1) -> (+-600, +600) = ~849 px/s
# 45 deg down-forward (VMX128 decompile 2026-10-19); burst arrows unit dir -> 600 px/s; base-shot +0x44 starts zero so the first fly frame
# does not move; removed after 10 s; damage = owner ATK (0x82497c54).
# Sprite: p_amala frame 57 (8x48 vertical arrow, art points up) rotated to the flight direction (INFERRED frame choice: the only arrow-shaped frame besides the diagonal 16)
# State 3 (spun off, 0x82497f68): set by the sniper's OnDeath 0x822f2490 on every live burst arrow: no box (0x824988c8 boxes only in
# state 2), spin +0x188 = frand(-0.25, 0.25) rad per frame, vy += 600 dt (0x821c6d4c), fade 480 alpha/s (0x821dff8c), removed at 10 s or
# alpha 0. State 2 with +0x190 set (owner destructor 0x822ed0e8): harmless, spin +-0.5 rad/frame by the x sign, same fade, keeps flying.
# State 4 (knocked away by a player hit, 2026-11-07): see take_player_hit. Wall contact (PC-O4): _tile_knock. Cue 0x57 at the launch.
class_name EnemyArrow extends EnemyProjectile
const SPEED := 600.0
const LIFETIME := 10.0
# OPD p_amala frame 57 box 16x16 at (49,58); art 8x48 at (53,52) points up, centre (57,76) -> box centre 10 px toward the tip.
# Rotated to flight: centre (+10*facing, 0). Sprite centred on the frame centre (ShotSprite, INFERRED anchor).
const BOX := Rect2(-8, -8, 16, 16)   # tip offset added in hit_rects()
var facing := 1
var dir := Vector2.ZERO        # +0x174/+0x178 flight direction (velocity = dir * 600); zero = (facing, 0)
var held := false            # +0x199 = 0: burst arrow waiting for release (sniper state 9)
## The sniper soul row gives the enemy arrow piercing damage and strong knockback.
var flags: int = 0x4002008a
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_SOUL, 9)
var knock_strong: bool = true  # The negative knock value on soul row 9 also sets the strong flag.
var age := 0.0
var moved_frames := 0
var on_sound: Callable = Callable()
var _first := true
var stage_hit: StageHit = null   # PC-O4: set by the Sniper (null = no tile contact)
var launch_room := -1            # PC-O4: shell +0x15f / +0x180, the room under the spawn point on the first update
var spun := false            # state 3
var fading := false          # state 2 with +0x190 (owner destroyed)
var spin := 0.0              # +0x188 rad per frame
# vel: +0x44 px/s in state 3
var fade := 0.0              # +0x194 alpha counter
var _spr: Node2D = null

func _ready() -> void:
	var spr := ShotSprite.make("res://assets/enemies/amala", 57)
	if dir == Vector2.ZERO: dir = Vector2(facing, 0)
	spr.offset = Vector2(0, 4)   # frame 57's art lies 4 px below its pivot (57, 72)
	spr.rotation = dir.angle() + PI * 0.5   # art points up
	add_child(spr)
	_spr = spr
	z_index = 5

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	if knocked:
		_knock_step(dt)
		return
	if spun or fading:
		_fade_step(dt)
		return
	if held:
		return
	if launch_room < 0 and stage_hit != null:
		launch_room = stage_hit.room_px(position)
	if _first:   # state 0 -> 2, sound 0x57 SE_EN_AMALA_ARROW; +0x44 still zero this frame
		_first = false
		if on_sound.is_valid(): on_sound.call(0x57, position)
		else: SePlayer.enemy_play(self, 0x57, position)
	else:
		position += dir * SPEED * dt
		moved_frames += 1
		if _tile_knock():
			return
	age += dt
	if age > LIFETIME:
		dead = true
		visible = false
		queue_free()

# Rule 9: breakable. The init slot 0x82497c10 ORs 8 into the hit flags +0xb0 when +0x19c == 1 (the OPD-sprite branch, frame 57 = the
# drawn arrow), the target bit. A hit (vt+0x30 0x82498bc8 -> vt+0x84 0x82498c28: +0x199 = 1, and in state 2 vt+0x90 0x82498c50) knocks it
# away: state 4, timer 0, velocity (+120 if vx < 0 else -120, -160) (0x821c3110 / 0x821c3114), no box; update: vy += 588 dt while vy < 300
# (0x821df910 / 0x821d9470), heading += 15.708 dt (0x821dfac0, + when vx < 0, else -), alpha 255 - 425 t (0x821df97c / 0x821df7cc),
# removed after 0.6 s (0x821c5144). Read 2026-11-07.
var knocked := false         # state 4

func hurt_rect() -> Rect2:
	var r := hit_rects()
	return r[0] if not r.is_empty() else Rect2(Vector2(-1e9, -1e9), Vector2.ZERO)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if dead or held or knocked or spun or fading:
		return 0.0
	var vx := 0.0 if _first else dir.x * SPEED   # +0x44 (zero on the first fly frame)
	knocked = true
	harmful = false
	age = 0.0
	vel = Vector2(120.0 if vx < 0.0 else -120.0, -160.0)
	return 0.0

## PC-O4 (amala.md "Tile contact"): tile byte exactly 2 or 3 at the arrow while flying and the forward room trace passes -> the knock-away of state 4 (vt+0x90), no damage.
func _tile_knock() -> bool:
	if stage_hit == null:
		return false
	var t := stage_hit.tile_px(int(floor(position.x)), int(floor(position.y)))
	if (t == 2 or t == 3) and ShotTilePrecheck.passes(stage_hit, position, dir * SPEED, launch_room):
		ShotTileHit.once(self, position)
		take_player_hit(0.0, 0, position)
		return true
	return false

func _knock_step(dt: float) -> void:   # update 0x82497f68 state 4
	position += vel * dt   # base 0x824823a0 moves first, the update accelerates after it
	if vel.y < 300.0:
		vel.y += 588.011 * dt
	var turn := (1.0 if vel.x < 0.0 else -1.0) * dt * 15.708
	if _spr: _spr.rotation -= turn
	age += dt
	modulate.a = clampf((255.0 - 425.0 * age) / 255.0, 0.0, 1.0)
	if age > 0.6:
		dead = true
		visible = false
		queue_free()

# 0x822f2490 (sniper OnDeath): +0x164 = 3. Held arrows have +0x44 = 0 (only state 2 writes it); flying ones keep their velocity.
func spin_off(rand_spin: float) -> void:
	if dead: return
	vel = Vector2.ZERO if held or _first else dir * SPEED
	held = false
	spun = true
	harmful = false
	spin = rand_spin

# 0x822ed0e8 (sniper destructor): +0x190 += 1. Held (state 1) -> state 3; flying (state 2) -> harmless, spin -0.5 / +0.5 by the x sign.
func owner_gone() -> void:
	if dead: return
	if held:
		spin_off(0.0)
		return
	fading = true
	harmful = false
	vel = dir * SPEED
	spin = -0.5 if dir.x < 0.0 else 0.5

func _fade_step(dt: float) -> void:
	position += vel * dt   # base 0x824823a0 moves first, the update accelerates after it
	if spun:
		vel.y += 600.0 * dt
	if _spr: _spr.rotation -= spin * dt * 60.0   # sprite angle = -(+0x184), +0x184 += +0x188 per frame
	fade += 480.0 * dt
	modulate.a = clampf(1.0 - fade / 255.0, 0.0, 1.0)
	age += dt
	if age > LIFETIME or fade > 254.0:
		dead = true
		visible = false
		queue_free()

func release() -> void:
	held = false
	visible = true

func hit_rects() -> Array:
	if not harmful or dead or held:
		return []
	var d := dir if dir != Vector2.ZERO else Vector2(facing, 0)
	return [Rect2(position + d.normalized() * 10.0 + BOX.position, BOX.size)]

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x82498bc8 -> vt+0x84 0x82498c28): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)

## The shot hurt a player (message 2, 0x82498bc8 -> 0x82498c28): knocked away.
func on_player_hit() -> void:
	on_guarded()
