# Death's orbiting ghost (state 6 "bourei", class 0x824ad2f8, vtable 0x821eae40, size 0x26c; update 0x824ad6b0, region 0x824add40, draw 0x824adb18; read 2026-11-09).
# Three are made at the boss point with start angles 0 / 0x821dfdec / 0x821dfffc (0, 2.094, 4.189) and one random spin side for all three (0x822c3740); flags 0x40001001,
# power = the owner's ATK (int). A skull (p_sgami00 anim 0x23, frames 2..4, looping, offset 48 x radius scale on the circle) and a ribbon (anim 0x22, frames 5 / 6 mapped on
# an 8-segment strip along the circle, 36 px wide frame, half width 4.5 x scale) trailing it. CONFIRMED timeline (clock +0x170 per state, +0x16c total):
#   state 0: fade in, alpha = clock x 1.4286 until 0.7 s; state 1: hold 1.0 s; state 2 (5.0 s): radius scale += 0.5994 dt (starts 1.0), angle += (Hard 1.25 : 1) x side x
#   0.0471 x dt x 59.94 (2.82 rad/s), ribbon length (+0x188) += 1.1988 dt up to 1.2566 (starts 0.5236); state 3 (1.5 s): the same with the side factor 1.2 (side 1: -1),
#   length -= 0.5994 dt down to 0.1745 with the ribbon alpha (length - 0.1745) / 0.768 below 0.9425; state 4: removed. Total 8.2 s.
# Hit regions (0x824add40): four quads of a 5-row arc strip (half width 4.5 x scale around radius 48 x scale, row angle step length / 8), registered in states 2 and 3 only.
# NOT breakable (rule 9: flags without bit 3, no hurt slot). Read 2026-11-10 (Opus, 0x824ad3e8 / 0x824ad6b0 / 0x824ada98 / 0x824adb18 / 0x824add40; 0x822d2870 = plain sin):
# the skull (part 0) stays at its Load offset (48 sin a0, -48 cos a0) from the start angle a0 (before the +-60 deg), scales 0 -> 1 over 0.7 s (t x 1.4286, vt+0x50:
# scale, not alpha), from 2.0 s fades alpha (3.0 - t) x 255 and is hidden at <= 1 (about 3 s); only the ribbon part turns. Hit quads (world, + the object point): rows at
# phi = a + pi (+ tail / 2 for side 0) + k x tail / 8, k = 0..4, point (-cos phi, sin phi) x (48 +- w) x radius scale. Ribbon grid (8 quads, 9 rows): quad k alpha
# k x 0x24 (side 1: 0xff - k x 0x24; 0 -> 0x10), vertex 0 = inner row k (u 0), 1 / 2 = outer rows k / k + 1, 3 = inner k + 1. The ribbon is drawn on the hit arc
# (rows phi = a + pi + k x tail / 8, k = 0..8: CONFIRMED 2026-11-12 from the grid builder 0x823d46c8: the caller-written grid keeps the flip only in the UVs, table
# 0x821d4808: side 0 reverses v, side 1 reverses u), state 3 scales each quad alpha by (1 - t x 0.666667) (0x824adc38); re-hit 1.0 s.
class_name DeathGhost extends EnemyProjectile

const RADIUS := 48.0
const HALF_W := 4.5
const FADE_IN := 0.7
const HOLD := 1.0
const ORBIT := 5.0
const OUT := 1.5
const R_RATE := 0.5994
const A_RATE := 0.04712389 * 59.94
const TAIL0 := 0.5235988
const TAIL_UP := 1.1987998
const TAIL_MAX := 1.2566371
const TAIL_MIN := 0.1745329
const TAIL_FADE := 0.9424778
const STATE3_ROW_K := 0.666667   # 0x821db770
const ANIM_SKULL := 0x23
const ANIM_RIBBON := 0x22

var boss: Node = null
var centre := Vector2.ZERO
var angle := 0.0                 # +0x180
var side := false                # +0x168
var hard := false
var flags := 0x40001001
var rehit := 1.0
var state := 0
var clock := 0.0                 # +0x16c
var t := 0.0                     # +0x170
var rscale := 1.0                # +0x184
var tail := TAIL0                # +0x188
var alpha := 0.0
var ribbon_alpha := 1.0
var skull: DeathPart = null
var a0 := 0.0                    # start angle (the skull's Load offset)
var skull_scale := 0.0
var skull_alpha := 1.0
var ribbon: DeathPart = null

func _init() -> void:
	harmful = false   # until its own code switches it on

func _ready() -> void:
	z_index = DrawOrder.FRONT + 3   # 0x824ad3e8: layer 5, skull depth 25003, ribbon 25002
	var fr := DeathScythe.frames()
	skull = DeathPart.make(fr, DeathScythe._mat, 0.0, 0)
	skull.visible = true
	add_child(skull)
	skull.play_anim(ANIM_SKULL, true, true)
	ribbon = DeathPart.make(fr, DeathScythe._mat, 1.0, -1)
	ribbon.visible = false
	add_child(ribbon)
	ribbon.play_anim(ANIM_RIBBON, true, true)
	ribbon.frame_changed.connect(queue_redraw)
	a0 = angle
	angle += -1.0471976 if side else 1.0471976   # Load: the start angle plus 60 degrees toward the spin side
	position = Vector2.ZERO
	harmful = true
	_place()

func _dir() -> float:
	return -1.0 if side else 1.0

func _pt(a: float, r: float) -> Vector2:   # the skull's Load offset: 0 = straight above, increasing clockwise on screen
	return centre + Vector2(sin(a), -cos(a)) * r

func _arc(phi: float, r: float) -> Vector2:   # 0x824add40 / 0x824adb18 rows: (-cos phi, sin phi) x r
	return centre + Vector2(-cos(phi), sin(phi)) * r

func _place() -> void:
	skull.extra = _pt(a0, RADIUS)   # the node sits at the parent origin: points are parent-local
	skull.alpha = skull_alpha
	skull.place()
	skull.position = skull.extra
	skull.scale = Vector2.ONE * skull_scale
	queue_redraw()

## The four quads of the hit region (states 2 and 3): rows on the arc next to the skull.
func hit_rects() -> Array:
	var out := []
	if dead or state < 2 or state > 3:
		return out
	var wdt := (1.0 if tail * 57.2957795 >= 90.0 else tail * 57.2957795 * 0.011111111) * 9.0 * 0.5
	var step := tail * 0.125
	var a := angle + PI + (0.0 if side else tail * 0.5)
	var prev_o := _arc(a, (RADIUS + wdt) * rscale)
	var prev_i := _arc(a, (RADIUS - wdt) * rscale)
	for k in 4:
		a += step
		var o := _arc(a, (RADIUS + wdt) * rscale)
		var i := _arc(a, (RADIUS - wdt) * rscale)
		out.append(HitQuad.new(PackedVector2Array([prev_o, o, i, prev_i])))
		prev_o = o
		prev_i = i
	return out

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	clock += dt
	if skull.visible and clock > 2.0:   # DAT_821d8f38 / DAT_821be748: alpha (3.0 - t) x 255, hidden once it is <= 1
		skull_alpha = clampf(3.0 - clock, 0.0, 1.0)
		if int(skull_alpha * 255.0) <= 1:
			skull.visible = false
	match state:
		0:
			skull_scale = minf(clock * (1.0 / FADE_IN), 1.0)   # vt+0x50 = scale (0x82103bc8 = 0.7 s, x 1.4286)
			if clock >= FADE_IN:
				skull_scale = 1.0
				t = 0.0
				state = 1
		1:
			t += dt
			if t > HOLD:
				t = 0.0
				state = 2
		2, 3:
			var f := (1.25 if hard else 1.0) * (-1.0 if side else (1.0 if state == 2 else 1.2))
			rscale += dt * R_RATE
			angle += f * A_RATE * dt
			if state == 2:
				tail = minf(tail + dt * TAIL_UP, TAIL_MAX)
			else:
				tail -= dt * R_RATE
				if tail < TAIL_FADE:
					ribbon_alpha = clampf((tail - TAIL_MIN) / (TAIL_FADE - TAIL_MIN), 0.0, 1.0)
					tail = maxf(tail, TAIL_MIN)
			t += dt
			if t > (ORBIT if state == 2 else OUT):
				t = 0.0
				state += 1
		_:
			dead = true
			queue_free()
			return
	_place()

func row_v(k: int) -> float:   # 0x823d46c8 / 0x821d4808: flip mode 1 (side 0) reverses v, mode 2 (side 1) reverses u
	return float(k) / 8.0 if side else 1.0 - float(k) / 8.0

func row_u(outer: bool) -> float:
	return (0.0 if outer else 1.0) if side else (1.0 if outer else 0.0)

func quad_alpha(k: int) -> int:   # 0x824adb18 colour byte of quad k; state 3: x (1 - t x 0.666667) (0x824adc38..0x824adcac), truncated
	var ab: int = k * 0x24
	if side:
		ab = 0xff - ab
	ab &= 0xff
	if ab == 0:
		ab = 0x10
	if state == 3:
		ab = maxi(int(float(ab) * (1.0 - t * STATE3_ROW_K)), 0)
	return ab

func _draw() -> void:
	if state < 2 or ribbon == null:
		return
	var tex: Texture2D = ribbon.sprite_frames.get_frame_texture(ribbon.animation, ribbon.frame)
	if tex == null:
		return
	var wdt := (1.0 if tail * 57.2957795 >= 90.0 else tail * 57.2957795 * 0.011111111) * 9.0 * 0.5
	var step := tail * 0.125
	var a := angle + PI
	var rows := 8
	var prev_o := _arc(a, (RADIUS + wdt) * rscale)
	var prev_i := _arc(a, (RADIUS - wdt) * rscale)
	for k in rows:
		a += step
		var o := _arc(a, (RADIUS + wdt) * rscale)
		var i := _arc(a, (RADIUS - wdt) * rscale)
		var v0 := row_v(k)
		var v1 := row_v(k + 1)
		var u_in := row_u(false)
		var u_out := row_u(true)
		var ab := quad_alpha(k)
		var c := Color(1, 1, 1, ab / 255.0 * ribbon_alpha)   # one alpha per quad (0x824adb18)
		draw_polygon(PackedVector2Array([prev_i, prev_o, o, i]), PackedColorArray([c, c, c, c]),
			PackedVector2Array([Vector2(u_in, v0), Vector2(u_out, v0), Vector2(u_out, v1), Vector2(u_in, v1)]), tex)
		prev_o = o
		prev_i = i
