# Une ("sf_une") per docs/enemies/sf_une.md. Factory 0x82354a40 (0xf3b8 bytes, vtable 0x821e4fe0, name "sf_une"), Think 0x82354e58,
# wake test 0x82354c28, hit hook vt+0x84 0x82354c10, OnDeath 0x823554d8. A plant hidden in the floor: a small bud (part list +0xf8,
# INFERRED = OPD frame 0) until a player comes within 128 x 64 px (same room, or a clear line between them) or it is hit; then SE 0x99,
# sprout anim A_UNE0 once and the bite loop A_UNE1 for good. It never moves or turns. Death: SE 0x38, debris blobs + flame sparks, 0.5 s fade.
class_name EnemyUne extends EnemyBase
const S_HIDDEN := 0
const S_SPROUT := 1
const S_GROW := 2
const S_BITE := 3
const S_DEAD := 4
const S_GONE := 5

const WAKE := Vector2(128, 64)        # +0xf3a8 = 0x80, +0xf3ac = 0x40 (ctor), open box around the body point (0x82354c28)
const SE_SPROUT := 0x99
const SE_DIE := 0x38
const FADE := 0.5                     # 0x82103838: alpha 255 - t * 2 * 255 (0x821d8f38, 0x821ddf30)

var param := 0
var room_at: Callable = Callable()   # stage room id at a point (0x823c3150)
var woken := false                    # +0xf3b4, set by any hit (vt+0x84)
var fade_t := 0.0                     # +0xf3b0

# vt+0x8 0x82354b00: the body (list +0x108) hidden, the bud shown. The object position is the frame pivot (63, 63) of every frame (OPD header +0x21 /
# +0x23, subtracted from draw and box coords, exe 0x823d34e0), so the canvas point (63, 63) sits on the object position (was (64, 66), INFERRED). Init
# 0x82354b68: bud box (canvas 61..67, 60..66 = pivot-relative y -3..3) with y0 / y1 each -1 -> y1 = 2 -> probe point y1 - 1 = 1 below the position on the
# floor row of the generic first-frame drop (`stage_objects` EXE_DROP 2.0: position.y = surface - 2, i.e. the bud bottom row 64 on the floor row, sunk 1 px).
func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-5: the base terrain step (EnemyBase._terrain_frame); the exe point = the position (the frame pivot)

func _init_state() -> void:
	origin_shift = Vector2(-63, -63)
	exe_terrain.clear()
	register_frame_box(0, -1, -1)   # Init 0x82354b68: the bud box with top / bottom - 1 -> 0x82243b90; +0x11d stays 1
	facing = art_dir   # neither Load, Init nor Think calls the sprite flip vt+0x70: the set.dat flip never mirrors her (the art stays as baked)
	show_frame(0)
	state = S_HIDDEN

# 0x82354c28: the target point +0x60 (the player's body middle, feet - 20.5) against body part 0 of the bud list (0x822400e0(this, 0, 1) = the object position
# + the part offset, which nothing writes = the position): int(dx) in (-128, 128) and int(dy) in (-64, 64) (strict, ints truncate toward zero), and the
# same room id at both points (0x823c3150), or else no tile on the line part point -> target point (0x823c37d0, mode 3).
func _target_point() -> Vector2:
	if target == null:
		return Vector2(9999, 9999)
	return target.target_point() if target.has_method("target_point") else target.position + Vector2(0, -20.5)

func _sees_target() -> bool:
	if target == null:
		return false
	var tp := _target_point()
	var dx := int(tp.x - position.x)
	var dy := int(tp.y - position.y)
	if dx <= -int(WAKE.x) or dx >= int(WAKE.x) or dy <= -int(WAKE.y) or dy >= int(WAKE.y):
		return false
	if not room_at.is_valid() or room_at.call(tp) == room_at.call(position):
		return true
	return not _wall_between(position, tp)

func _wall_between(a: Vector2, b: Vector2) -> bool:   # stage line probe 0x823c37d0 mode 3 (StageHit.ray_hit)
	if hit != null:
		return hit.ray_hit(a, b, 3)
	var n := int(a.distance_to(b) / 4.0)   # no stage grid (tests): point samples
	for i in range(1, n):
		if _solid(a.lerp(b, float(i) / n)):
			return true
	return false

func _think(dt: float) -> void:
	match state:
		S_HIDDEN:
			if _sees_target() or woken:   # the wake test runs first (its result and the +0xf3b4 flag are ORed)
				state = S_SPROUT
				SePlayer.play(SE_SPROUT, position)
		S_SPROUT:   # list +0xf8 hidden, body shown, anim 0 once; +0x1c8 = 1
			sf.set_animation_loop(&"a000", false)
			spr.play(&"a000")
			state = S_GROW
		S_GROW:   # anim 0 ended -> anim 1 looped
			if anim_finished():
				play(1, true)
				state = S_BITE
		S_DEAD:
			if fade_t < FADE:   # both parts get the colour (c, c, c, c), c = 255 - int(t x 2 x 255): RGB darkens with the alpha (all four bytes equal)
				var c := clampf(1.0 - fade_t * 2.0, 0.0, 1.0)
				modulate = Color(c, c, c, c)
				fade_t += dt
			else:
				visible = false
				removed = true
				state = S_GONE

func _on_hit_alive() -> void:   # vt+0x84 0x82354c10
	woken = true

func _on_death() -> void:   # 0x823554d8: base OnDeath, body part +0x4c = 0 (anim paused), +0xf3b0 = 0, debris 0x823551a8 + puff 0x823553c8, SE 0x38
	fade_t = 0.0
	spr.speed_scale = 0.0
	SePlayer.play(SE_DIE, position)
	state = S_DEAD
	_death_fx()

# Body part 0's position (0x822400e0(this, 0, 0)): the object position + the part offset (+0x10 / +0x14, written only by part vt+0x38, which no Une or base
# routine calls) = the object position (the frame pivot).
func _body_point() -> Vector2:
	return position

# Both effects run on their own nodes under the stage, so they outlive the Une (V 2026-10-30, Cave Troll puffs).
# Debris 0x823551a8: emitter 0x82228780 at (x, y + 8) (DAT_828f709c), disc radius 4, 0.5 s (0x828f70a0), 1 + int(20 x scale) = 21 flame blobs 0x824970a0 made by
# 0x823550a8: drift (rand(-0.2, 0.2), rand(-1, -0.5)) px per tick, damping rand(0.85, 0.95) per axis, colour 0xFFCC7F99, fade starts after 0.5 s (+0xbc).
# Puff 0x823553c8: emitter at (x, y - 8), radius 7, 0.5 s, 20 sparks 0x823552f8 = effect 0x8222d4d0 type 0 (p_com00 anim 0 ani_fire00, played once),
# velocity (0, -0.5), acceleration (0, rand(-400, -100)) px/s^2.
func _death_fx() -> void:
	var par := get_parent()
	if par == null:
		return
	var c := _body_point()
	FxBurst.start(par, c + Vector2(0, 8), 4.0, 0.5, 21, func(at: Vector2) -> void:
		FxBlob.spawn(par, at, Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-1.0, -0.5)),
			Vector2(rng.randf_range(0.85, 0.95), rng.randf_range(0.85, 0.95)), FxBlob.COLOR, 0.5))
	FxBurst.start(par, c + Vector2(0, -8), 7.0, 0.5, 20, func(at: Vector2) -> void:
		var f := FxSprite.spark(par, 0, at)
		if f != null:
			f.vel = Vector2(0, -0.5)
			f.accel = Vector2(0, rng.randf_range(-400.0, -100.0))
			f.z_index = DrawOrder.ENEMY)   # emitter 0x823553c8: layer 3, depth 10000 (the blobs' 0x823551a8: 65535)

func _reset() -> void:
	modulate = Color.WHITE
	spr.speed_scale = 1.0
	woken = false
	_init_state()
