# Soul drop object: class 0x82239560 (vtable 0x821e1170, update 0x822398d0), spawned only by the soul roll 0x82243248 at the dead enemy.
# docs/SOULS.md "Soul drop object". A p_com00 orb (anim 0 ani_fire00, additive: +0x5b / sprite +0x8c = 1 at 0x8223a600) that fades in, homes in on the local player, bursts on touch,
# fades out and then posts the pick-up event 0x104 (handler 0x82460f40: soul level + 1, name notice).
#   SoulDrop.spawn(parent, pos, soul_id, player, on_absorb)   # on_absorb(soul_id, player) when the pick-up event fires
# CONFIRMED (code, re-read 2026-12-25): states and timings, homing 0x82239eb0 / 0x8223b228 (steer()), touch box 0x8223a420 (+-12 px), sounds, and every part, each in the palette row
# of its kind (table 0x821de128, sprite +0x54 = shift of every pixel; the rows are red / blue / yellow by themselves, as V saw them):
# body = p_com00 frame 0x1fe "soul_L" (0x82239da0); spawn burst 0x8223a600 = 2 x 3 copies of anim 0x20 (class 0x821e11b8, init 0x8223b5b0), additive, scale 1 / 2, 0 / 30 / 60 deg, grow to
# x2.1 and fade in 0.3 s; trail 0x8223b5e8 (DropTrail); sparkles 0x8223a910; absorb burst 0x8223ac78 = the same copies at 4.2 / 2.1 on the player, shrinking and fading in 0.6 s, with
# the emitter 0x8222b708 (8 sparkles on a ring of 60 px over 0.3 s, pulled in with 500 px/s2); ring 0x8223af90 (SoulRing) on the player.
class_name SoulDrop extends Node2D

const COM := "res://assets/fx/common/com00"
const BODY_FRAME := 0x1fe                         # "soul_L" 12 x 12 (0x82239da0)
const TRAIL_FRAME := 0x1f6                        # "uz" 24 x 24 (0x8223b5e8)
const ANIM := 0x20                                # the burst copies: 0x8223b5b0 writes +0x66 (not the ctor's 0). # the orb copies 0x8223a600: base ctor 0x82233840 leaves +0x66 = 0 (ani_fire00); vt+0x38(5) after the ctor (0x82243248) is the render LAYER (+0x30 = 5, copied to the children)
# Per kind (0x8246ec70: 0 bullet, 1 guardian, 2 enchant), table 0x821de128 rows of 0x18 bytes: palette rows for the orb (+0),
# the spawn / absorb particles (+4), the trail (+8), the sparkles (+0xc), then two RGBA colours (+0x10, +0x14).
const KIND_PAL := [[0, 0xfc, 0x1d, 0xfc], [4, 0, 0x1e, 0], [2, 0xfe, 0x1f, 0xfe]]
const KIND_RGBA :=[[0xcc101080, 0xff2020c8], [0x1010cc80, 0x2020ffc8], [0xcccc1080, 0xffff20c8]]
const FADE_IN := 3.3333333                        # state 0: alpha = clamp(t x 3.333) x 192 (0x821df7c8, 0x82103bec)
const ALPHA_MAX := 192.0 / 255.0
const HOME_AT := 0.1                              # state 0: homing (+0x8c) and the trail start at t >= 0.1 (0x821037d8)
const APPEAR := 0.3                               # state 0 -> 1 at t >= 0.3 (0x821c1240)
const SPARK_EVERY := 0.05                         # state 1: a sparkle every 0.05 s (0x821bfa40)
const FADE_OUT := 5.0                             # state 2: alpha = (1 - t x 5) x 255 (0x821d8700, 0x821ddf30)
const ABSORB_WAIT := 0.593939                     # state 2 -> 3 at t >= sqrt(0.24) x 0.6 + 0.3 (0x821e0148 is a double, 0x821c5144)
const POST_WAIT := 0.5                            # state 3: pick-up event after 0.5 s (0x82103838)
const SPREAD := 45.0                              # homing state 0: first direction = away from the player, turned by a random -45..45 deg (0x821da1ec, 0x821d8028)
const SPEED_0 := 450.0                            # start speed (0x82103c28)
const ACCEL := 400.0                              # speed += 400/s (0x821eb7e0)
const SPEED_1 := 600.0                            # homing state 1 ends at 600 (0x821c6d4c)
const SPEED_MAX := 650.0                          # homing state 2: speed up to 650 while heading at the target (0x821de180)
const SPEED_MIN := 50.0                           # ... and down to 50 while not (0x821c4524)
const TURN0 := 0.5                                # +0xa8 at spawn (0x82103838); state 2: (clamp(t / 3) + 1) x 0.5 (0x821df680)
const TURN_T1 := 0.4                              # homing state 1: time constant of the turn (0x821c06c4)
const TURN_T2 := 0.05                             # homing state 2 (0x821bfa40)
const BOX := Vector2(24, 24)                      # touch box: position +-12 (0x8223a420)
const PARTICLE_ANIMS := [0x1f, 0x1b, 0x23, 0x1e, 0x1c, 0x25, 0x28, 0x24, 0x1d]   # 0x8222db70: particle type -> p_com00 anim
const SPRAY_TYPES := [3, 4, 5, 8]                 # 0x8223be00
const BURST_ROT := PI / 6.0                       # pi/2 (0x828f5c64) x 1/3 (0x821df680)
const BURST_GROW := 2.1                           # 0x821c0aac
const ABSORB_SCALE := 4.2                         # 0x821e0200; second ring 4.2 - 2.1
const ABSORB_LIFE := 0.6                          # 0x821c5144
const SPRAY_LIFE := 0.489898                      # sqrt(0.24) (0x821e0148, a double)
const SPRAY_N := 8
const SPRAY_T := 0.3
const SPRAY_R := 60.0
const SPRAY_PULL := 500.0                         # 0x821cbb08

static var _com: SpriteFrames

var soul_id := 0
var kind := 0
var player: Node2D
var on_absorb: Callable = Callable()
var state := 0                                    # +0x74
var t := 0.0                                      # +0x84
var homing := false                               # +0x8c
var home_state := 0                               # +0x78
var home_t := 0.0                                 # +0x88
var dir := Vector2.UP                             # +0x9c/+0xa0
var speed := 0.0                                  # +0xa4
var turn := TURN0                                 # +0xa8
var alpha := 0.0                                  # +0x57 / 255
var done := false
var _spark_t := 0.0
var _orb: Sprite2D
var _trail: DropTrail
var _spray_n := 0
var _spray_t := 0.0

static func spawn(parent: Node, pos: Vector2, p_soul_id: int, p_player: Node2D, p_on_absorb: Callable) -> SoulDrop:
	var d := SoulDrop.new()
	d.position = pos
	d.soul_id = p_soul_id
	d.kind = SomaSouls.drop_kind(p_soul_id)
	d.player = p_player
	d.on_absorb = p_on_absorb
	parent.add_child(d)
	return d

func _init() -> void:
	z_index = DrawOrder.FRONT

func _ready() -> void:
	SePlayer.play_cue("SE_PL_SOUL", position)   # spawn 0x82239da0 -> 0x82239218(SE_PL_SOUL, x, y)
	if not FileAccess.file_exists(COM + "/object.json"):
		return
	if _com == null:
		_com = OpdLoader.load_object(COM)
	_orb = picture(BODY_FRAME, KIND_PAL[kind][0])
	add_child(_orb)
	_burst.call_deferred(self, [1.0, 2.0], SoulFx.GROW, APPEAR)   # 0x8223a600
	_apply_alpha()

static func _rgba(v: int) -> Color:
	return Color8((v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff)

## The palette row is a shift of every pixel (sprite +0x54, 0x823d2648 / 0x823d31c8).
static func _material(blend: int, pal: int) -> ShaderMaterial:
	var m := OpdLoader.make_material(COM, blend)
	m.set_shader_parameter("palette_offset", pal)
	m.set_shader_parameter("shift_all", true)
	return m

static func picture(frame: int, pal: int) -> Sprite2D:   # one still frame about the point
	var f: Dictionary = _com.get_meta("frames")[frame]
	var s := Sprite2D.new()
	s.texture = load(COM + "/" + f.png)
	s.material = _material(OpdLoader.BLEND_NORMAL, pal)
	s.centered = false
	s.offset = Vector2(f.ox, f.oy)
	return s

# Orb copies on `on` (the drop, or the player at the absorb): 3 per ring at 0 / 30 / 60 deg, alpha 0 -> 1 in the first fifth of their life (0x8223b488).
func _burst(on: Node2D, scales: Array, mode: int, life: float) -> void:
	if _com == null or get_parent() == null:
		return
	for sc in scales:
		for k in 3:
			var s := SoulFx.new()
			s.setup(ANIM, _material(OpdLoader.BLEND_ADD, KIND_PAL[kind][1]), float(sc), BURST_ROT * k, life, mode)
			s.fade_in = 0.2 * life
			s.follow = on
			s.position = position
			add_sibling(s)

func _sparkle(type: int, at: Vector2, vel: Vector2, life: float) -> SoulFx:   # particle class 0x8222db70: anim by type, tween mode 3 = fades and shrinks
	if _com == null or get_parent() == null:
		return null
	var s := SoulFx.new()
	s.setup(PARTICLE_ANIMS[type], _material(OpdLoader.BLEND_NORMAL, KIND_PAL[kind][3]), randf_range(0.7, 1.3), randf() * TAU, life, SoulFx.SHRINK)
	s.position = at
	s.vel = vel
	add_sibling(s)
	return s

func _spark() -> void:   # 0x8223a910: random type 0..7, 80..100 px/s at -60..60 deg off the backward direction
	var back := -dir if dir.length_squared() > 0.0 else Vector2.DOWN
	var v := back.rotated(deg_to_rad(randf_range(-60.0, 60.0))) * randf_range(80.0, 100.0)
	_sparkle(randi() % 8, position, v, randf_range(0.6, 1.0))

func _spray_step(dt: float) -> void:   # emitter 0x8222b708 on the player: one at once, then every 0.3 / 7 s, on the ring (0x8222b910)
	_spray_t += dt
	while _spray_n < SPRAY_N and _spray_t >= SPRAY_T / float(SPRAY_N - 1) * _spray_n:
		_spray_n += 1
		var p := _sparkle(SPRAY_TYPES[randi() % 4], _target() + Vector2.from_angle(randf() * TAU) * SPRAY_R, Vector2.ZERO, SPRAY_LIFE)
		if p != null:
			p.scale = Vector2.ONE
			p.size0 = 1.0
			p.rotation = 0.0
			p.pull = _target

func _target() -> Vector2:   # 0x82448730: the player's point (INFERRED: body box centre)
	if player != null and player.has_method("body_rect"):
		return player.body_rect().get_center()
	return player.position + Vector2(0, -24) if player != null else position

func touching() -> bool:   # 0x8223a420: hit query against the target player (mask 0x40000002)
	if player == null or not is_instance_valid(player):
		return false
	var me := Rect2(position - BOX * 0.5, BOX)
	var body: Rect2 = player.body_rect() if player.has_method("body_rect") else Rect2(player.position + Vector2(-8, -48), Vector2(16, 48))
	return me.intersects(body)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if done or dt <= 0.00001:
		return
	t += dt
	match state:
		0:
			alpha = clampf(t * FADE_IN, 0.0, 1.0) * ALPHA_MAX
			if not homing and t >= HOME_AT:
				homing = true
				if _com != null and get_parent() != null:   # 0x8223a828
					_trail = DropTrail.new()
					_trail.setup(self, KIND_PAL[kind][2])
					add_sibling(_trail)
			if t >= APPEAR:
				state = 1; t = 0.0
		1:
			_spark_t += dt
			if _spark_t >= SPARK_EVERY:
				_spark_t = 0.0
				_spark()
			if touching():
				_burst(player, [ABSORB_SCALE, ABSORB_SCALE - BURST_GROW], SoulFx.SHRINK, ABSORB_LIFE)   # 0x8223ac78
				SePlayer.play_cue("SE_PL_SOUL_GET", position)
				homing = false
				state = 2; t = 0.0
		2:
			alpha = clampf(1.0 - t * FADE_OUT, 0.0, 1.0)
			_spray_step(dt)
			if t >= ABSORB_WAIT:
				_ring()   # 0x8223af90
				state = 3; t = 0.0
		3:
			if t >= POST_WAIT:
				done = true
				if on_absorb.is_valid():
					on_absorb.call(soul_id, player)
				queue_free()
	if homing:
		_home(dt)
	_apply_alpha()

func _home(dt: float) -> void:   # 0x82239eb0
	home_t += dt
	var to := _target() - position
	match home_state:
		0:
			dir = -(to.normalized() if to != Vector2.ZERO else Vector2.DOWN).rotated(deg_to_rad(randf_range(-SPREAD, SPREAD)))
			speed = SPEED_0
			home_state = 1
		1:
			position += dir * speed * dt
			dir = steer(dir, to, turn, TURN_T1, dt)
			speed += ACCEL * dt
			if speed >= SPEED_1:
				speed = SPEED_1
				home_state = 2
				home_t = 0.0
		2:
			position += dir * speed * dt
			turn = (clampf(home_t / 3.0, 0.0, 1.0) + 1.0) * 0.5
			dir = steer(dir, to, turn, TURN_T2, dt)
			if dir.dot(to) > 0.0 and speed < SPEED_MAX:
				speed = minf(speed + ACCEL * dt, SPEED_MAX)
			else:
				speed = maxf(speed - ACCEL * dt, SPEED_MIN)

## 0x8223b228(k, dt, time): mix = unit(d) (1 - k) + unit(to) k, k in 0..1; d turns by angle(d -> mix) x dt / time.
static func steer(d: Vector2, to: Vector2, k: float, time: float, dt: float) -> Vector2:
	k = clampf(k, 0.0, 1.0)
	var mix := d.normalized() * (1.0 - k) + to.normalized() * k
	if mix == Vector2.ZERO:
		return d
	return d.rotated(d.angle_to(mix) / time * dt).normalized()

func _ring() -> void:
	if player == null or not is_instance_valid(player) or get_parent() == null:
		return
	var g := SoulRing.new()
	g.outer = _rgba(KIND_RGBA[kind][0])
	g.inner = _rgba(KIND_RGBA[kind][1])
	g.at = _target
	g.position = _target()
	add_sibling(g)

func _apply_alpha() -> void:
	if _orb != null:
		_orb.modulate.a = alpha

## One effect sprite of the drop (tween 0x822338e0 / 0x822339d8: bit 1 alpha 1 -> 0, bit 2 scale 1 -> 0, bit 4 scale 1 -> 2.1, over `life`).
class SoulFx extends AnimatedSprite2D:
	const SHRINK := 3
	const GROW := 5
	var life := 1.0
	var mode := 3
	var age := 0.0
	var size0 := 1.0
	var fade_in := 0.0
	var vel := Vector2.ZERO
	var follow: Node2D = null
	var pull := Callable()   # point the sparkles fall into (0x8222b7e0)
	func setup(anim: int, mat: ShaderMaterial, sc: float, rot: float, p_life: float, p_mode: int) -> void:
		sprite_frames = SoulDrop._com
		material = mat
		centered = false
		size0 = sc
		rotation = rot
		life = p_life
		mode = p_mode
		z_index = DrawOrder.FRONT
		var n := "a%03d" % anim
		SoulDrop._com.set_animation_loop(n, true)
		animation = n
		frame_changed.connect(_place)
		play(n)
		_place()
		_look()
	func _place() -> void:
		offset = SoulDrop._com.get_meta("offsets")[animation][frame]
	func _look() -> void:
		var k := clampf(1.0 - age / life, 0.0, 1.0)
		scale = Vector2.ONE * size0 * (k if mode & 2 else 1.0 + (SoulDrop.BURST_GROW - 1.0) * (1.0 - k))
		modulate.a = k * (clampf(age / fade_in, 0.0, 1.0) if fade_in > 0.0 else 1.0)
	func _physics_process(dt: float) -> void:
		dt = minf(dt, Player.DT_MAX)
		age += dt
		if age >= life:
			queue_free()
			return
		if follow != null:
			if not is_instance_valid(follow):
				queue_free()
				return
			position = follow.body_rect().get_center() if follow.has_method("body_rect") else follow.position
		elif pull.is_valid():
			var to: Vector2 = pull.call() - position
			if to.length() < 1.0 or vel.dot(to) < 0.0:   # arrived or past the point
				queue_free()
				return
			vel = to.normalized() * (vel.length() + SoulDrop.SPRAY_PULL * dt)
			position += vel * dt
		else:
			position += vel * dt
		_look()

## Trail 0x8223b5e8 (update 0x8223b820, draw 0x8223bb20): 24 copies of frame 0x1f6 along the way of the last 0.27 s (at most 30 points, Catmull-Rom 0x825fe538). Copy i: u = i / 24, place sin(u) of the
## way back, scale frand(0.8, 1) x (1.15 - u), any angle, mirrored at random, alpha byte clamp((1 - u) x 160, 8, 160); after the touch all of it fades in 0.2 s.
class DropTrail extends Node2D:
	const N := 24
	const WAY := 0.27
	const POINTS := 30
	var own: SoulDrop = null
	var pts: Array = []   # [point, age], newest first
	var fade_t := 0.0
	var copies: Array = []
	func setup(p_own: SoulDrop, pal: int) -> void:
		own = p_own
		z_index = DrawOrder.FRONT
		for i in N:
			var s := SoulDrop.picture(SoulDrop.TRAIL_FRAME, pal)
			s.visible = false
			copies.append(s)
			add_child(s)
	func at(q: float) -> Vector2:   # q = 0 now .. 1 = 0.27 s ago
		var i := 1
		while i < pts.size() - 1 and clampf(pts[i][1] / WAY, 0.0, 1.0) < q:
			i += 1
		var a: float = clampf(pts[i - 1][1] / WAY, 0.0, 1.0)
		var b: float = clampf(pts[i][1] / WAY, 0.0, 1.0)
		var p0: Vector2 = pts[maxi(i - 2, 0)][0]
		var p3: Vector2 = pts[mini(i + 1, pts.size() - 1)][0]
		return (pts[i - 1][0] as Vector2).cubic_interpolate(pts[i][0], p0, p3, clampf((q - a) / (b - a), 0.0, 1.0) if b > a else 1.0)
	func _physics_process(dt: float) -> void:
		dt = minf(dt, Player.DT_MAX)
		if own == null or not is_instance_valid(own):
			queue_free()
			return
		for p in pts:
			p[1] += dt
		pts.push_front([own.position, 0.0])
		while pts.size() > POINTS or (pts.size() > 2 and pts[-2][1] >= WAY):
			pts.pop_back()
		var fade := 1.0
		if own.state >= 2:
			fade_t += dt
			fade = clampf(1.0 - 5.0 * fade_t, 0.0, 1.0)
			if fade_t >= 0.2:
				queue_free()
				return
		for i in N:
			var s: Sprite2D = copies[i]
			s.visible = pts.size() > 2
			if not s.visible:
				continue
			var u := i / float(N)
			s.position = at(sin(u))
			s.scale = Vector2.ONE * randf_range(0.8, 1.0) * (1.15 - u)
			s.rotation = randf() * TAU
			s.flip_h = randi() % 100 < 50
			s.modulate.a = int(fade * clampf((1.0 - u) * 160.0, 8.0, 160.0)) / 255.0

## Ring 0x8223af90 (class 0x8224ff80, ring path 0x82235e68) round the player for 0.5 s: r = 30 + 120 t - 120 t^2, inner edge at 0.9 .. 0.98 r, alpha 1 - e, e = 1 - t / 0.05, then t / 0.45.
class SoulRing extends Node2D:
	const LIFE := 0.5
	var outer := Color.WHITE
	var inner := Color.WHITE
	var at := Callable()
	var t := 0.0
	func _init() -> void:
		z_index = DrawOrder.FRONT
	func _physics_process(dt: float) -> void:
		t += minf(dt, Player.DT_MAX)
		if t >= LIFE:
			queue_free()
			return
		if at.is_valid():
			position = at.call()
		queue_redraw()
	func _draw() -> void:
		var r := 30.0 + 120.0 * t - 120.0 * t * t
		var e := clampf(1.0 - t / 0.05 if t < 0.05 else t / 0.45, 0.0, 1.0)
		var ri := r * lerpf(0.9, 0.98, e)
		var co := Color(outer, outer.a * (1.0 - e))
		var ci := Color(inner, inner.a * (1.0 - e))
		for i in 32:
			var a := Vector2.from_angle(TAU * i / 32.0)
			var b := Vector2.from_angle(TAU * (i + 1) / 32.0)
			draw_polygon(PackedVector2Array([a * r, b * r, b * ri, a * ri]), PackedColorArray([co, co, ci, ci]))
