## Charlotte's Sickle Moon (learningset local 22, global 1883), CHARLOTTE.md 3c. CONFIRMED from the exe (Ghidra 2026-10-31, constants from default.pe):
## - factory case 22 (0x82489774) calls the ctor 0x824de900 (0x1bc bytes, vtable 0x821ec830) directly: facing flag 0 (right) -> dir (1, 0), else (-1, 0)
##   (`addic / subfe / and 2`); damage (8, 0x16) = its row (11 / 88), re-hit o28 15 f; per-level scale +0x1ac = 1.0 + 0.1 x type (table 0x821c6778);
##   a player owner: spawn at cast point + (25 dir, -4) (0x821f89c0, 0x821f8d50), kept as an offset from the owner (+0x1a4) and re-applied every frame
##   until the launch (it rides the caster);
## - sprite data/opd/skill/es/p_es00.opd static frame 18 "minidevil" (0x824deda8, 0x82483918(.., 0x12)), centred; a trail effect (0x74 bytes, id 0x12,
##   handle +0x19c) follows it from the launch (cosmetic, not built);
## - update 0x824df150: first frame: base angle +0x190 = atan(-dir.y / dir.x) + (dir.x > 0 ? pi : 0); state 1 (1.5 s, 0x821c67c8): with u = t / 1.5,
##   angle = base +- 5 x (u - 2) x 2 pi x u (a fast spin slowing to a stop, 5 turns), scale = level scale x u, alpha = 255 u, cue 0x1b every 0.3 s
##   (0x828ffe14); at 1.5 s: accel = dir x 1500 (0x821f9990), angle = base, cue 0x41, state 2 (flies on its own); every frame
##   v += accel x dt, |v| capped at 500 (0x821cbb08);
## - hit region 0x824dfde8 (vt+0x78): square, half 10 x sprite scale (0x82103b00), on from the first frame until a contact (+0x17c);
## - contacts: tile (vt+0x6c), guard box (+0x7c) and enemy hurt box (+0x80) all go to 0x824dfd88: remember the scale, hit off, state 3: cue 0x31, then for
##   0.3 s (0x821c1240) accel = -v x 10, alpha = (1 - 3.333 t) x 178.5, scale = (1 + 5 t) x remembered scale, angle = base -+ 6.667 x 2 pi t; then removed.
## SM-T1 / SM-P1 (CONFIRMED 2026-11-19): every part additive; at the launch an AfterimageTrail (frame 18, life 0.1 s, scale0 1.0, interval 0.02 s) follows the moon until the
## contact (deleted in state 3's second update); the tile probe is position + normalize(v) x 3 x scale (+0x34).
## ROT-1: Godot rotation = -exe angle (`_draw_state`). SM-S1: contact spark burst (`_contact_spark`). INFERRED: alpha 1 at the launch, the cull (the shared 60 s shot age).
class_name CharlotteSickleMoon extends CharlotteSpellObj

const SPR := "res://assets/fx/skill/es/es00"
const FRAME := 18
const OFFSET := Vector2(25.0, -4.0)   # 0x821f89c0, 0x821f8d50
const SPIN_T := 1.5                   # 0x821c67c8
const TURNS_K := 5.0                  # 0x821d8700
const ACC := 1500.0                   # 0x821f9990
const VMAX := 500.0                   # 0x821cbb08
const HALF := 10.0                    # 0x82103b00
const CUE_SPIN := 0x1b
const CUE_SPIN_EVERY := 0.3           # 0x828ffe14
const CUE_LAUNCH := 0x41
const CUE_END := 0x31
const END_T := 0.3                    # 0x821c1240
const END_BRAKE := 10.0               # 0x821f89d0
const END_FADE := 3.333333            # 0x821df7c8
const END_ALPHA := 178.5              # 0x821d948c
const END_GROW := 5.0                 # 0x821d8700
const END_SPIN := 6.666667            # 0x821df918
const SPARK_OFFSET := 10.0            # 0x821f89d0
const SPARK_RADIUS := 0.01            # 0x821c8af0 (radius and duration)
const SPARK_COUNT := 6
const SPARK_DAMP := 0.95              # 0x821ca2b4
const SPARK_FADE_AFTER := 0.1         # 0x821037d8
const SPARK_ALPHA := 204.0            # colour 0x828ffe28 = 0xffffffcc
const CULL := 60.0  # DS-C1: the shared 60 s shot age

var heading := Vector2.RIGHT          # +0x188
var state := 1
var t := 0.0                          # +0x184
var cue_t := 0.0                      # +0x1a0
var base_angle := 0.0                 # +0x190
var scale_max := 1.0                  # +0x1ac
var scale_v := 0.0
var rot := 0.0                        # sprite angle (vt+0x64)
var scale_end := 0.0                  # +0x1b0
var alpha := 0.0
var vel := Vector2.ZERO
var acc := Vector2.ZERO
var ended_sub := 0                    # +0x1b8
var follow := Callable()              # caster cast point (player owner); empty for an enemy owner
var is_solid := Callable()
var spr: Sprite2D = null
var trail: AfterimageTrail = null     # SM-T1

static func scale_for(type: int) -> float:
	return 1.0 + 0.1 * clampi(type, 0, 8)

## Player cast: `cast_point` = the caster's cast point, `type` = level - 1.
static func make(facing: int, dmg: float, cast_point: Vector2, type: int, follow_cb := Callable()) -> CharlotteSickleMoon:
	var s := CharlotteSickleMoon.new()
	s.dir = -1 if facing < 0 else 1
	s.heading = Vector2(s.dir, 0.0)
	s.power = dmg
	s.scale_max = scale_for(type)
	s.follow = follow_cb
	s.position = cast_point + Vector2(OFFSET.x * s.dir, OFFSET.y)
	s.base_angle = base_angle_of(s.heading)
	s.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
	return s

static func base_angle_of(h: Vector2) -> float:
	var a := atan(-h.y / h.x) if h.x != 0.0 else (-PI / 2.0 if h.y > 0.0 else PI / 2.0)
	return a + PI if h.x > 0.0 else a

func _ready() -> void:
	var p := make_part(SPR, 0)
	p.steps = [{"frame": FRAME, "dur": 1}]
	p.cur = -1
	_show(p, 0.0)
	spr = p.spr
	spr.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)   # SM-T1: additive
	_draw_state()

func _start_trail() -> void:   # 0x82233d28(0.1, 1.0, 0.02), placed on the moon at the launch
	if trail != null or spr == null:
		return
	trail = AfterimageTrail.new()
	trail.z_index = -1
	trail.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_NORMAL)   # 0x824dee50: colour +0x68 = 0x0000ffff, blend byte +0x56 left at 0
	trail.colour = Color8(0, 0, 0xff)
	trail.set_frame_source(spr.texture, spr.offset, false, false)
	add_child(trail)
	trail.start(0.1, 1.0, 0.02)
	trail.record_frame(global_position, spr.rotation)

func _stop_trail() -> void:
	if trail != null:
		trail.hide_trail()
		trail.queue_free()
		trail = null

## SM-S1 (`NSShotImp::AddSparkChild` = `0x824e0100`, once at the contact; CONFIRMED 2026-12-12): a burst emitter `0x82228780` at position + (10, 0)
## (`0x821f89d0`), radius 0.01 (`0x821c8af0`), duration 0.01, 6 objects, factory `0x824dfff0` = a flame blob `0x824970a0`: drift (frand(-2, 2), frand(-2, 2))
## px per tick (`0x828ffe18..24`), damping 0.95 (`0x821ca2b4`), colour `0x828ffe28` = white alpha 204, fade after 0.1 s (`0x821037d8`), no rise (+0xc8 = 0).
## The emitter and the blobs run and free themselves; the moon's own fade is unchanged.
func _contact_spark() -> void:
	var host := get_parent()
	if host == null:
		return
	FxBurst.start(host, position + Vector2(SPARK_OFFSET, 0.0), SPARK_RADIUS, SPARK_RADIUS, SPARK_COUNT, func(p: Vector2) -> void:
		AttackFx.blob(host, p, Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0)), Vector2(SPARK_DAMP, SPARK_DAMP), Color.WHITE, SPARK_FADE_AFTER, SPARK_ALPHA, false))

func _draw_state() -> void:
	if spr == null:
		return
	spr.scale = Vector2(scale_v, scale_v)
	spr.rotation = -rot   # ROT-1: Godot rotation = -exe angle
	spr.modulate.a = clampf(alpha / 255.0, 0.0, 1.0)

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	var h := HALF * scale_v
	return [Rect2(position - Vector2(h, h), Vector2(h, h) * 2.0)]

func on_hit(_e: Node2D) -> void:
	contact()

## 0x824dfd88: any contact (tile, guard box, enemy hurt box) outside state 3.
func contact() -> void:
	if state == 3:
		return
	scale_end = scale_v
	harmful = false
	state = 3
	ended_sub = 0

func step(dt: float) -> void:
	age += dt
	position += vel * dt   # base 0x824823a0 moves first, the update 0x824df150 accelerates after it
	match state:
		1:
			t += dt
			if t >= SPIN_T:
				acc = heading * ACC
				rot = base_angle
				scale_v = scale_max
				alpha = 255.0
				Player.attack_se(self, CUE_LAUNCH, position)
				state = 2
				_start_trail()
			else:
				var u := t / SPIN_T
				var f := (u - 2.0) * TAU * u * TURNS_K
				rot = base_angle + f if heading.x > 0.0 else base_angle - f
				scale_v = scale_max * u
				alpha = 255.0 * u
				cue_t += dt
				if cue_t > CUE_SPIN_EVERY:
					cue_t = 0.0
					Player.attack_se(self, CUE_SPIN, position)
			if follow.is_valid():
				position = follow.call() + Vector2(OFFSET.x * dir, OFFSET.y)
		3:
			if ended_sub == 0:
				t = 0.0
				Player.attack_se(self, CUE_END, position)
				ended_sub = 1
				_stop_trail()   # 0x822329c8: the trail object is deleted
				_contact_spark()
			else:
				t += dt
				if t <= END_T:
					acc = -vel * END_BRAKE
					alpha = (1.0 - t * END_FADE) * END_ALPHA
					scale_v = (t * END_GROW + 1.0) * scale_end
					var a := t * TAU * END_SPIN
					rot = base_angle + a if heading.x <= 0.0 else base_angle - a
				else:
					dead = true
	vel += acc * dt
	if vel.length() > VMAX:
		vel = vel.normalized() * VMAX
	if trail != null and state == 2:
		trail.record_frame(global_position, spr.rotation)
	if state != 3 and ShotTileHit.touch(is_solid, position + vel.normalized() * 3.0 * scale_v) != 0:   # SM-P1: +0x34
		contact()
	if age > CULL:
		dead = true
	_draw_state()
