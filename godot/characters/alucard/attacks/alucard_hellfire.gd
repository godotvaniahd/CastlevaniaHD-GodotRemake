# Hellfire (dark magic 2, global id 1853): the flame Alucard's B cast pushes (roadmap M2/06, CHARACTERS.md "Alucard spells").
# Path (CONFIRMED, default.xex title update): DLL cast push (category 4) -> host factory category 2 = 0x824886c0 -> id 2: alloc 0x1a8, ctor 0x824d8518
# (vtable 0x821ec430, sprite data/opd/skill/ub/p_ub11.opd, anim index 1 looped by 0x82483720 / 0x8225cec0). The player cast passes the facing flag as the
# 4th argument (flag 0 -> +0x194 = 2 -> sign +1, else -1). Alucard's tap cast goes through the spawner 0x82534c58(8, 0x12) -> 0x82535150, which makes THREE of these with the
# 5th argument (+0x1a0 variant) 0, 1, 2; variant 0 flies straight, 1 and 2 sway (see _slope; variant 1 plays sound 0x162 = SE_BS_DRA_FIRE).
# - Spawn: position = the cast point (no rise, unlike the spirit); state 0 (one update) sets the direction vector (+0x164) = (sign, 0), the slope +0x168 = 0,
#   speed +0x184 = 10 (+0x188 step 10), scale +0x190 = 0, remembers the room id at the start (+0x178, 0x823c3150).
# - Update 0x824d8880, state 1: child scale vt+0x50(+0x190), then +0x190 += 0.1 up to 1.0; velocity +0x44 = (dir.x * speed, slope * speed) = (+-speed, 0)
#   px/s; speed += 10 per update up to 300 (0x821d9470) (so 10, 20 .. 300 px/s: 600 px/s^2); every update with int(timer * 100) even emits a flame puff (0x824d94b8);
#   timer += dt; alpha byte = 153 - fade (+0x18c) via vt+0x8c; once timer > 1.5 s fade += 32 per update, alpha < 0 -> state 3 (removed); timer > 10 -> state 3.
# - Puff (0x824d94b8, emitter 0x82228780: 1 particle in a disc of radius 10 x scale, 0x82103b00) = flame blob 0x824970a0 (0x824d9728 facing right / 0x824d95d0
#   left: +0x194 != 0 = right, it gives direction +1 at 0x824d88b0; class Puff below): colour 0xFFCC7F99 (RGBA), starts 10 px x scale ahead of the point, drift x = rand[1, 3] px per tick BACKWARD, damped by rand[0.8, 0.95] per tick per axis,
#   rise 0.5 px per tick, 5 sub-blobs at rand[-8, 8] offsets moving out at rand[2, 3] px per tick along rand[200, 340] deg (damped x 0.8 per tick); alpha 153,
#   after 0.2 s it fades by rand[8, 16] per tick; gone at alpha 0 or after 3.2 s.
# - Burst (state 2): emitter 0x82228780 (10 px disc, 0.1 s, 7 objects, layer 5) of 0x824d9390 = a rising fire 0x8222d4d0 (v (0, -rand[1, 5]), accel (0, -rand[100, 400])), 0x824d9880 = int(scale x 4) + 1 blobs over 0.3 s in
#   a 3 px disc 8 px lower (0x821f8980 = +8), rising 0.5..2 px per tick; both 10 px x scale ahead.
#   Total life 1.5 s + about 5 updates. Travel about 380 px unless a wall stops it.
# - Collision 0x824d9b10 (after the move, not for hit kinds 1 and 8): a tile at the position with a non-zero collision byte (0x823c2230 = the dynamic overlay byte only) or a different room id
#   60 px ahead (0x823c3150) than at the start -> state 2 (not when already 3). State 2: velocity 0, child visible off (vt+0x20(0)), the burst -> state 3 -> removed.
# - Hit response (after-hit slot 0x82538f58 -> vt+0x84 0x824d9ae8 = state 2): only when 0x8224fdd0 accepts the partner: a region with flag 0x10, or an object
#   whose type bits (+8) are 2 (player), 8 (shot) or 0x20 (weapon object). Enemies are type 4 / 0x40, so the flame flies through enemies (CONFIRMED from the
#   type flags of the base ctors 0x8223fbb0 = 4, 0x824457b8 = 2).
# - Damage: 0x82533878 category 2 id 2 (d = o1c + (o1e - o1c) * 0.125 * type * mastery, then d + (d/64 + 0.25) * INT); re-hit 0x82533c60 = rec+0x28 / 59.94 (1 frame:
#   the flame hits every tick it overlaps). No hit response found: it flies through enemies (INFERRED, +0x1a4 == 1 -> state 2 has no writer in this class).
# Blob draw (CONFIRMED 2026-10-29, 0x824975d0 -> 0x8223ce18 -> 0x8223c9e0): no texture (pointer 0 = the default white), one 1 x 1 px quad per point (blob + 5 sub-blobs),
# +0x30 = 3 = layer 3, untextured 1 px quads (CONFIRMED, HF-R1 read).
# Box = the frame boxes unscaled (AL-I-9, CONFIRMED 0x824844b8 -> 0x8225c398 -> 0x823d34e0, +0xc1 = 0). Facing left = a 180 degree turn of the sprite about its origin (angle +0x180, set once in state 0; part flip byte stays 0), the box is never mirrored (HF-R1, CONFIRMED); sub-blob wobble built 2026-11-21 (HF-W1, cos law of 0x82497288);
# the blobs' +0x30 = 3 = a draw layer, normal alpha, the flame sprite additive (0x824d8640); the spark of the burst (generic hit spark anim). No Hellfire screenshot yet (roadmap Questions for V).
class_name AlucardHellfire extends Node2D
const SPRITE := "res://assets/fx/skill/ub/ub11"
const ANIM := "a001"
const SPEED_START := 10.0
const SPEED_STEP := 10.0
const SPEED_MAX := 300.0            # 0x821d9470
const SCALE_STEP := 0.1             # 0x821037d8
const ALPHA0 := 153.0               # 0x821dfe90
const FADE_AFTER := 1.5             # 0x821c67c8
const FADE_STEP := 32.0             # 0x821bf808
const LIFE_MAX := 10.0              # 0x82103b00
const AHEAD := 60.0                 # 0x821f89a0
const PROBE := 10.0                 # tile probe +0x34 = unit(v) x 10 (0x824d8c70)

var dir := 1.0
var variant := 0                    # +0x1a0: 0 straight, 1 sinks toward +15 px (sound 0x162), 2 rises toward -15 px (slope law MEASURED)
var y0 := 0.0                       # +0x170 spawn y
var speed := SPEED_START
var scale_v := 0.0                  # +0x190, applied to the child before the increment
var applied := 0.0                  # scale of the child this frame
var timer := 0.0                    # +0x17c
var fade := 0.0                     # +0x18c
var power := 0.0
var dead := false
var exploded := false
var started := false
var vel := Vector2.ZERO
var slope := 0.0                    # +0x168, stored for the next update
var is_solid := Callable()          # StageHit.point: the base tile contact (set by CharacterSpells._add_shot)
var overlay_at := Callable()        # 0x823c2230 overlay byte test (StageHit.overlay_point); set by _add_shot (AL-I-2)
var room_of := Callable()           # room id at a pixel (StageHit.room_px), set by _add_shot
var room0 := -1                     # +0x178 room id at the start
var spr := StepSprite.new()
var vis := Node2D.new()
var puffs: Array = []
var emit_acc := 0

const PUFF_COLOR := Color(1.0, 0.8, 127.0 / 255.0)   # 0xFFCC7F99
const PUFF_ALPHA := 153.0
const BLOB_HALF := 0.5            # 0x8223ce18 quad corners (DAT_821d89e8 = -0.5): a 1 px square per point, not a soft disc

class Puff:   # flame blob 0x824970a0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO               # px per tick
	var damp := Vector2.ONE
	var t := 0.0
	var fade := 0.0
	var scale := 1.0
	var subs: Array = []                  # [offset, velocity (px per tick)]
	var wob_phase := 0.0                  # HF-W1: +0xc0 = randi(0, 360) deg
	var wob_rate := 0.0                   # +0xc4 = randf_range(-5, 5)

func setup_spell(facing: int, dmg: float, cast_point: Vector2) -> void:
	position = cast_point
	y0 = cast_point.y
	dir = -1.0 if facing < 0 else 1.0
	power = dmg

func _ready() -> void:
	z_index = DrawOrder.FRONT   # layer 5 (0x824d8758)
	add_child(vis)
	if ResourceLoader.exists(SPRITE + "/object.json") or FileAccess.file_exists(SPRITE + "/object.json"):
		spr.sprite_frames = OpdLoader.load_object(SPRITE)
		spr.material = OpdLoader.make_material(SPRITE, OpdLoader.BLEND_ADD)   # load 0x824d8640 / 0x824d9c90: every part additive
		spr.centered = false
		vis.add_child(spr)
		spr.frame_changed.connect(_place)
		spr.play(ANIM)
		_place()
	vis.scale = Vector2.ZERO

func _place() -> void:
	if spr.sprite_frames == null or not spr.sprite_frames.has_animation(spr.animation):
		return
	var o: Vector2 = spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame]
	var tex := spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	var w := tex.get_width() if tex else 0
	var h := tex.get_height() if tex else 0
	var left := dir < 0.0   # HF-R1: facing left = the sprite turned 180 degrees about its origin (angle +0x180, vt+0x64), not flipped: mirrored in x and y
	spr.flip_h = left
	spr.flip_v = left
	spr.position = Vector2(-(o.x + w), -(o.y + h)) if left else o

# Variants (+0x1a0, spawner 0x82535150 makes 0, 1, 2): 1 sinks, 2 rises, both toward a band edge 15 px off the spawn y. MEASURED (Xenia log `alu_hell`, 9 flames):
# the slope +0x168 = +-(edge - y) / 15 exactly (1.0 at the start, 0 at the edge; the earlier sqrt(2) factor was wrong: the sway never overshot the 15 px), it is stored
# after the move and used by the NEXT update (1-tick lag), and the position integrates the velocity of the previous update (vel at update n moves the object at n + 1).
func _slope() -> float:   # HF-S1 (0x824d8880): by variant parity; outside the band test the slope keeps its last value
	if variant % 2 == 1:
		if position.y < y0 + 15.0:
			return (y0 + 15.0 - position.y) / 15.0
	elif variant != 0:
		if position.y > y0 - 15.0:
			return -(position.y - (y0 - 15.0)) / 15.0
	return slope

# Update 0x824d8880: one step per tick (k = ticks of this frame, 1 at 60 Hz).
func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	var k := dt * 60.0
	_tick_puffs(dt)
	if exploded:
		if puffs.is_empty():
			dead = true
			queue_free()
		return
	if not started:   # state 0
		started = true
		if variant == 1:
			Player.attack_se(self, 0x162, position)   # SE_BS_DRA_FIRE
		if room_of.is_valid():
			room0 = room_of.call(position)
		return
	applied = scale_v
	vis.scale = Vector2(applied, applied)
	scale_v = minf(scale_v + SCALE_STEP * k, 1.0)
	position += vel * dt   # the velocity of the previous update (MEASURED)
	vel = Vector2(dir * speed, slope * speed)
	slope = _slope()
	speed = minf(speed + SPEED_STEP * k, SPEED_MAX)
	emit_acc = int(timer * 100.0)
	if emit_acc % 2 == 0:
		_emit(1, position + Vector2(10.0 * scale_v * dir, 0.0), 10.0 * scale_v)   # 0x824d9044..0x824d90d4, radius 10 x scale (0x824d9538)
	timer += dt
	var alpha := ALPHA0 - fade
	if timer > FADE_AFTER:
		fade += FADE_STEP * k
	if alpha < 0.0 or timer > LIFE_MAX:
		dead = true
		queue_free()
		return
	spr.modulate.a = alpha / 255.0
	var tip := position + vel.normalized() * PROBE
	var tile := ShotTileHit.touch(is_solid, tip)   # the slot 0x824d9b10 runs on the base tile contact only, not for the types 1 and 8
	if tile != 0:
		ShotTileHit.once(self, tip)
	if tile == 0 or tile == 1 or tile == 8:
		return
	if overlay_at.is_valid() and overlay_at.call(position):
		_explode()   # 0x823c2230 = the dynamic overlay byte only (plain grid walls read 0; AL-I-2, CONFIRMED)
	elif room_of.is_valid() and room0 >= 0 and room_of.call(position + vel.normalized() * AHEAD) != room0:
		_explode()   # 0x823c3150: another room 60 px ahead

## CC-AL-1 (0x82538f58 -> vt+0x84 0x824d9ae8): the first flag-8 contact (enemy body, candle, breakable shot) bursts it like a wall; the filter does not let it pass through enemies.
func on_hit(_e: Node2D) -> void:
	if not exploded:
		_explode()

func _explode() -> void:   # state 2 (0x824d88e8): hidden, two burst emitters; the object itself goes with its last trail ember
	exploded = true
	vel = Vector2.ZERO
	vis.visible = false
	var par := get_parent()
	if par == null:
		return
	var at := position + Vector2(10.0 * scale_v * dir, 0.0)
	FxBurst.start(par, at, 10.0, 0.1, 7, func(q: Vector2) -> void:   # factory 0x824d9390, layer 5
		var f := FxSprite.front(AttackFx.spark(par, 0, q))
		if f != null:
			f.vel = Vector2(0.0, -randf_range(1.0, 5.0))
			f.accel = Vector2(0.0, -randf_range(100.0, 400.0)))
	FxBurst.start(par, at + Vector2(0.0, 8.0), 3.0, 0.3, int(4.0 * scale_v) + 1, func(q: Vector2) -> void:   # 0x824d9880, factory 0x824d99b8, layer 3
		AttackFx.blob(par, q, Vector2(0.0, -randf_range(0.5, 2.0)), Vector2(randf_range(0.85, 0.95), randf_range(0.85, 0.95)), PUFF_COLOR, 0.4, 127.0))


func _emit(n: int, at: Vector2, radius: float) -> void:   # flame blobs 0x824970a0
	for i in n:
		var p := Puff.new()
		var a := randf_range(0.0, TAU)
		p.pos = at + Vector2(cos(a), sin(a)) * sqrt(randf_range(0.0, radius * radius))
		p.vel = Vector2(randf_range(1.0, 3.0) * -dir, 0.0)   # backward: 0x824d9728 (facing right) negates it, 0x824d95d0 (left) does not
		p.damp = Vector2(randf_range(0.8, 0.95), randf_range(0.8, 0.95))
		p.scale = maxf(applied, 0.3)
		for k in 5:
			var b := deg_to_rad(randf_range(200.0, 340.0))
			p.subs.append([Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)), Vector2(cos(b), sin(b)) * randf_range(2.0, 3.0)])
		puffs.append(p)
	queue_redraw()

func _tick_puffs(dt: float) -> void:
	var k := dt * 60.0
	for p in puffs:
		p.t += dt
		p.pos += (p.vel + Vector2(0.0, -0.5)) * k
		p.vel *= Vector2(pow(p.damp.x, k), pow(p.damp.y, k))
		for s in p.subs:
			s[0] += s[1] * k
			s[1] *= pow(0.8, k)
		if p.t > 0.2:
			p.fade += randf_range(8.0, 16.0) * k
	puffs = puffs.filter(func(p): return p.fade < PUFF_ALPHA and p.t <= 3.2)
	queue_redraw()

func _draw() -> void:
	for p in puffs:   # draw 0x824975d0 -> 0x8223ce18: one untextured quad (texture 0 = the default white, 0x8223c9e0) per point: the blob point + its 5 sub-blobs,
		var c := PUFF_COLOR   # corners +-0.5 (DAT_821d89e8) = 1 x 1 px, colour bytes +0xb8..+0xba, alpha 153 - fade, blend mode 3 (CONFIRMED geometry)
		c.a = (PUFF_ALPHA - p.fade) / 255.0
		var at: Vector2 = p.pos - position
		draw_rect(Rect2(at - Vector2(BLOB_HALF, BLOB_HALF), Vector2(BLOB_HALF, BLOB_HALF) * 2.0), c)
		for s in p.subs:
			draw_rect(Rect2(at + s[0] - Vector2(BLOB_HALF, BLOB_HALF), Vector2(BLOB_HALF, BLOB_HALF) * 2.0), c)

func hit_rects() -> Array:
	if dead or exploded or not started:
		return []
	var out := []
	if spr.sprite_frames != null:
		for b in HitCheck.frame_boxes(spr.sprite_frames, spr.animation, spr.frame):
			out.append(SpriteFlip.box(b, position, false))   # AL-I-9 / HF-R1: unscaled, from the first update; never mirrored or rotated (0x823d34e0 with flip byte 0)
		if not out.is_empty():
			return out
	return [Rect2(position - Vector2(10, 6), Vector2(20, 12))]
