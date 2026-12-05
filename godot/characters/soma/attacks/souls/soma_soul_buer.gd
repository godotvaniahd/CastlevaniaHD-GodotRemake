# Soma's Buer soul (RB toggle, soulset local 0x25; SO-B2-4, docs/attacks/soul/buer.md): a ring of fireballs around Soma that opens, spins, turns with his facing and closes.
# Node at the cast point, pos += (Soma body centre - pos) x 0.3 per physics frame (not dt-scaled). n = (type >> 1) + 2 fireballs (type = level - 1), spacing 2 pi / n,
# angle += (pi/2 + type x pi/8) x dt. Tilt: sign starts -1, a change of Soma's facing flips the sign and the sprite flip; tilt += sign x 2 pi x dt clamped [0, pi].
# Phase: open += pi dt to pi/2; on release (RB off / MP out / Soma gone) close -= pi dt, removed at 0. r = 50 sin(phase), alpha = sin(phase).
# Fireball i at pos + (r cos(tilt) cos(i spacing + angle), r sin(i spacing + angle)), p_gs0f anim 0 (one shared clock); one box x -5 .. +5, y -12 .. +6 per fireball in every
# state, piercing (no reaction on a hit). SE 0x6c at start.
# ROW QUIRK (docs/attacks/soul/buer.md "Row quirk", roadmap Questions for V 8): the exe reads Une's soulset row (local 0xd) for power / flags / re-hit: the caller hands
# `soul_damage_at(0xd, type)`, flags 0x80000042, knock 0, re-hit 30 frames.
# Rule 9: BREAKABLE NO (flags 0x80000042 bit 3 clear, no hurt box, no HP).
class_name SomaSoulBuer extends Node2D
const DIR := "res://assets/fx/skill/gs/gs0f"
const FOLLOW := 0.3
const RADIUS := 50.0
const TILT_RATE := 2.0 * PI
const SE_START := 0x6c
const FLAGS := 0x80000042
const REHIT := 30.0 / 59.94
const BOX := Rect2(-5.0, -12.0, 10.0, 18.0)
const ROW_LOCAL := 0xd

var power := 0.0
var dead := false
var released := false
var type := 0
var count := 2
var angle := 0.0
var tilt := 0.0
var sign_ := -1.0
var flip := false
var phase := 0.0
var facing := 1
var owner_point := Callable()
var owner_facing := Callable()
var owner_gone := Callable()
var sprites: Array = []
var anim_t := 0.0

static func count_for(type_: int) -> int:
	return (type_ >> 1) + 2

func setup_ring(level: int, p_facing: int, dmg: float) -> void:
	type = maxi(level - 1, 0)
	count = count_for(type)
	power = dmg
	facing = -1 if p_facing < 0 else 1
	set_meta("hit_flags", FLAGS)
	set_meta("knock_speed", 0.0)
	set_meta("rehit_time", REHIT)

func _ready() -> void:
	z_index = DrawOrder.ENEMY_FIRE
	for i in count:
		var s := SomaSoulFx.frame_sprite(DIR, SomaSoulFx.anim_frame(DIR, 0, 0.0))
		if s != null:
			add_child(s)
		sprites.append(s)
	Player.attack_se(self, SE_START, position)

func release() -> void:
	released = true

func radius() -> float:
	return RADIUS * sin(phase)

func ball_pos(i: int) -> Vector2:
	var a := float(i) * TAU / float(count) + angle
	var r := radius()
	return position + Vector2(r * cos(tilt) * cos(a), r * sin(a))

func hit_rects() -> Array:
	var out: Array = []
	if dead:
		return out
	for i in count:
		out.append(Rect2(ball_pos(i) + BOX.position, BOX.size))
	return out

func step(dt: float) -> void:
	if dead:
		return
	if owner_gone.is_valid() and owner_gone.call():
		released = true
	if owner_point.is_valid():
		var c = owner_point.call()
		if c != null:
			position += ((c as Vector2) - position) * FOLLOW
	if owner_facing.is_valid():
		var nf := -1 if int(owner_facing.call()) < 0 else 1
		if nf != facing:
			facing = nf
			sign_ = -sign_
			flip = not flip
	angle += (PI * 0.5 + float(type) * PI / 8.0) * dt
	tilt = clampf(tilt + sign_ * TILT_RATE * dt, 0.0, PI)
	if released:
		phase -= PI * dt
		if phase <= 0.0:
			phase = 0.0
			dead = true
			queue_free()
			return
	else:
		phase = minf(phase + PI * dt, PI * 0.5)
	anim_t += dt * OpdLoader.TICK_RATE
	var fr := SomaSoulFx.anim_frame(DIR, 0, anim_t)
	for i in count:
		var s: Sprite2D = sprites[i]
		if s == null:
			continue
		SomaSoulFx.set_frame(s, DIR, fr, flip)
		s.position = to_local(ball_pos(i))
		s.modulate.a = sin(phase)
