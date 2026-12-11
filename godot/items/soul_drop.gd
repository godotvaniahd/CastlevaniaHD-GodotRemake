# Soul drop object: class 0x82239560 (vtable 0x821e1170, update 0x822398d0), spawned only by the soul roll 0x82243248 at the dead enemy.
# docs/SOULS.md "Soul drop object". A p_com00 orb (anim 0 ani_fire00, additive: +0x5b / sprite +0x8c = 1 at 0x8223a600) that fades in, homes in on the local player, bursts on touch,
# fades out and then posts the pick-up event 0x104 (handler 0x82460f40: soul level + 1, name notice).
#   SoulDrop.spawn(parent, pos, soul_id, player, on_absorb)   # on_absorb(soul_id, player) when the pick-up event fires
# CONFIRMED (code): states and timings, speeds, kind palettes and colours (table 0x821de128), sounds SE_PL_SOUL / SE_PL_SOUL_GET.
# CONFIRMED children: spawn burst 0x8223a600 (2 x 3 orb copies, scale 1 / 2, rotation 0 / 30 / 60 deg, grow x1 -> x2.1 and fade in 0.3 s;
# tween helper 0x822338e0 mode 5), absorb burst 0x8223ac78 (scale 4.2 / 2.1, fade 0.6 s, mode 3), sparkles 0x8223a910 (particle class
# 0x8222db70, random type 0..7 -> p_com00 light / kira anims, scale 0.7..1.3, random rotation, 80..100 px/s at -60..60 deg off the
# backward direction, fade 0.6..1.0 s), absorb spray 0x8223be00 (types 3, 4, 5, 8, fade 1.27 s).
# INFERRED: the steering law (VMX helpers 0x8223b228 / 0x8222ada8 not readable: turn toward the target at rate x 360 deg/s), the first
# direction (up, +-45 deg), the touch box (16 x 16), the spray's count and launch (emitter 0x8222b708, gravity 500), the trail
# (0x8223a828, class 0x8223b5e8, VMX) as a ribbon in table colour +0x14, the 0x8223af90 effect on the player as a short glow in colour +0x10.
# The table colours (+0x10 / +0x14) are not read by any decompiled function (only by VMX code).
class_name SoulDrop extends Node2D

const COM := "res://assets/fx/common/com00"
const ANIM := 0                                   # the orb copies 0x8223a600: base ctor 0x82233840 leaves +0x66 = 0 (ani_fire00); vt+0x38(5) after the ctor (0x82243248) is the render LAYER (+0x30 = 5, copied to the children)
# Per kind (0x8246ec70: 0 bullet, 1 guardian, 2 enchant), table 0x821de128 rows of 0x18 bytes: palette rows for the orb (+0),
# the spawn / absorb particles (+4), the trail (+8), the sparkles (+0xc), then two RGBA colours (+0x10, +0x14).
const KIND_PAL := [[0, 0xfc, 0x1d, 0xfc], [4, 0, 0x1e, 0], [2, 0xfe, 0x1f, 0xfe]]
const WHITE_PAL := 0xfc                          # palette row that turns p_com00 white (kind 0 bursts / sparkles use it)
const KIND_RGBA :=[[0xcc101080, 0xff2020c8], [0x1010cc80, 0x2020ffc8], [0xcccc1080, 0xffff20c8]]
const FADE_IN := 3.3333333                        # state 0: alpha = clamp(t x 3.333) x 192 (0x821df7c8, 0x82103bec)
const ALPHA_MAX := 192.0 / 255.0
const HOME_AT := 0.1                              # state 0: homing (+0x8c) and the trail start at t >= 0.1 (0x821037d8)
const APPEAR := 0.3                               # state 0 -> 1 at t >= 0.3 (0x821c1240)
const SPARK_EVERY := 0.05                         # state 1: a sparkle every 0.05 s (0x821bfa40)
const FADE_OUT := 5.0                             # state 2: alpha = (1 - t x 5) x 255 (0x821d8700, 0x821ddf30)
const ABSORB_WAIT := 1.0625                       # state 2 -> 3 at t >= sqrt(1.615) x 0.6 + 0.3 (0x821e0148, 0x821c5144)
const POST_WAIT := 0.5                            # state 3: pick-up event after 0.5 s (0x82103838)
const SPREAD := 45.0                              # homing state 0: first direction random -45..45 deg (0x821da1ec, 0x821d8028)
const ACCEL := 400.0                              # speed += 400/s (0x821eb7e0)
const SPEED_1 := 600.0                            # homing state 1 ends at 600 (0x821c6d4c)
const SPEED_MAX := 650.0                          # homing state 2: speed up to 650 while heading at the target (0x821de180)
const SPEED_MIN := 50.0                           # ... and down to 50 while not (0x821c4524)
const TURN0 := 0.5                                # +0xa8 at spawn (0x82103838); state 2: (clamp(t / 3) + 1) x 0.5 (0x821df680)
const BOX := Vector2(16, 16)                      # touch box (INFERRED)
const PARTICLE_ANIMS := [0x1f, 0x1b, 0x23, 0x1e, 0x1c, 0x25, 0x28, 0x24, 0x1d]   # 0x8222db70: particle type -> p_com00 anim
const SPRAY_TYPES := [3, 4, 5, 8]                 # 0x8223be00
const BURST_ROT := PI / 6.0                       # pi/2 (0x828f5c64) x 1/3 (0x821df680)
const BURST_GROW := 2.1                           # 0x821c0aac
const ABSORB_SCALE := 4.2                         # 0x821e0200; second ring 4.2 - 2.1
const ABSORB_LIFE := 0.6                          # 0x821c5144
const SPRAY_LIFE := 1.2708                        # sqrt(1.615) (0x821e0148)

static var _com: SpriteFrames
static var _mat: ShaderMaterial     # additive (the orb)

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
var _orb: AnimatedSprite2D
var _trail: Line2D
var _points: Array = []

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
	_trail = Line2D.new()
	_trail.width = 6.0
	_trail.top_level = true
	_trail.z_index = DrawOrder.FRONT - 1
	var c := _rgba(KIND_RGBA[kind][1])
	_trail.gradient = Gradient.new()
	_trail.gradient.set_color(0, Color(c, 0.0))
	_trail.gradient.set_color(1, c)
	add_child(_trail)
	if not FileAccess.file_exists(COM + "/object.json"):
		return
	if _com == null:
		_com = OpdLoader.load_object(COM)
		_mat = OpdLoader.make_material(COM, OpdLoader.BLEND_ADD)
		_com.set_meta("mat_normal", OpdLoader.make_material(COM))   # the particles
	_orb = _sprite(KIND_PAL[kind][0])
	add_child(_orb)
	_burst.call_deferred([1.0, 2.0], BURST_GROW, APPEAR)   # 0x8223a600
	_apply_alpha()

static func _rgba(v: int) -> Color:
	return Color8((v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff)

# Every part is drawn in the kind colour (V 2026-10-24: red / blue / yellow): the white palette row 0xfc tinted with the table colour +0x14
# (INFERRED use of the colours, matches the fan port's Soul_Red / Blue / Yellow). `pal` (the table's palette row) is kept for reference only.
func _sprite(_pal: int, anim := ANIM) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	s.sprite_frames = _com
	s.material = (_mat if anim == ANIM else _com.get_meta("mat_normal")).duplicate()   # the orb copies are additive (0x8223a600); the sparkle particles keep normal blend (class 0x8222db70 not read)
	s.material.set_shader_parameter("palette_offset", WHITE_PAL)
	s.self_modulate = Color(_rgba(KIND_RGBA[kind][1]), 1.0)
	s.centered = false
	var n := "a%03d" % anim
	s.play(n)
	s.frame_changed.connect(func(): s.offset = _com.get_meta("offsets")[n][s.frame])
	s.offset = _com.get_meta("offsets")[n][0]
	return s

# Orb copies on the drop (children: they follow it): 3 per ring at 0 / 30 / 60 deg, ring scales `scales`, growing to x`grow`, fading in `life`.
func _burst(scales: Array, grow: float, life: float) -> void:
	if _com == null:
		return
	for sc in scales:
		for k in 3:
			var s := _sprite(KIND_PAL[kind][1])
			s.rotation = BURST_ROT * k
			s.scale = Vector2.ONE * float(sc)
			add_child(s)
			var tw := s.create_tween()
			tw.set_parallel()
			tw.tween_property(s, "modulate:a", 0.0, life)
			if grow != 1.0:
				tw.tween_property(s, "scale", Vector2.ONE * float(sc) * grow, life)
			tw.chain().tween_callback(s.queue_free)

# A free particle (class 0x8222db70) at the drop: anim by type, own drift / gravity, fading over `life`.
func _particle(type: int, pal: int, vel: Vector2, life: float, gravity := 0.0) -> void:
	if _com == null:
		return
	var s := _sprite(pal, PARTICLE_ANIMS[type])
	s.top_level = true
	s.global_position = global_position
	s.scale = Vector2.ONE * randf_range(0.7, 1.3)   # 0x82103bc8 .. 0x821da27c
	s.rotation = randf() * TAU                        # 0 .. 2 pi (0x828f5c60)
	s.z_index = DrawOrder.FRONT - 1
	add_sibling(s)
	var end := s.global_position + vel * life + Vector2(0, 0.5 * gravity * life * life)
	var tw := s.create_tween()
	tw.set_parallel()
	if gravity == 0.0:
		tw.tween_property(s, "global_position", end, life)
	else:
		var p0 := s.global_position
		tw.tween_method(func(u: float): s.global_position = p0 + vel * u + Vector2(0, 0.5 * gravity * u * u), 0.0, life, life)
	tw.tween_property(s, "modulate:a", 0.0, life)
	tw.chain().tween_callback(s.queue_free)

func _spark() -> void:   # 0x8223a910: random type 0..7, 80..100 px/s at -60..60 deg off the backward direction
	var back := -dir if dir.length_squared() > 0.0 else Vector2.DOWN
	var v := back.rotated(deg_to_rad(randf_range(-60.0, 60.0))) * randf_range(80.0, 100.0)
	_particle(randi() % 8, KIND_PAL[kind][3], v, randf_range(0.6, 1.0))

func _spray() -> void:   # emitter 0x8222b708 / 0x8223be00 at the player: types 3, 4, 5, 8 (count, launch INFERRED; gravity 500 0x821cbb08)
	for i in 8:
		var v := Vector2.UP.rotated(randf_range(-1.2, 1.2)) * randf_range(60.0, 140.0)
		_particle(SPRAY_TYPES[randi() % 4], KIND_PAL[kind][3], v, SPRAY_LIFE, 500.0)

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
			if t >= APPEAR:
				state = 1; t = 0.0
		1:
			_spark_t += dt
			if _spark_t >= SPARK_EVERY:
				_spark_t = 0.0
				_spark()
			if touching():
				_burst([ABSORB_SCALE, ABSORB_SCALE - BURST_GROW], 1.0, ABSORB_LIFE)   # 0x8223ac78
				_spray()
				SePlayer.play_cue("SE_PL_SOUL_GET", position)
				homing = false
				state = 2; t = 0.0
		2:
			alpha = clampf(1.0 - t * FADE_OUT, 0.0, 1.0)
			if t >= ABSORB_WAIT:
				_glow()   # 0x8223af90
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
			dir = Vector2.UP.rotated(deg_to_rad(randf_range(-SPREAD, SPREAD)))
			home_state = 1
		1:
			position += dir * speed * dt
			dir = _steer(dir, to, turn, dt)
			speed += ACCEL * dt
			if speed >= SPEED_1:
				speed = SPEED_1
				home_state = 2
				home_t = 0.0
		2:
			position += dir * speed * dt
			turn = (clampf(home_t / 3.0, 0.0, 1.0) + 1.0) * 0.5
			dir = _steer(dir, to, turn, dt)
			if dir.dot(to) > 0.0 and speed < SPEED_MAX:
				speed = minf(speed + ACCEL * dt, SPEED_MAX)
			else:
				speed = maxf(speed - ACCEL * dt, SPEED_MIN)
	_points.push_front(position)
	if _points.size() > 8:
		_points.pop_back()
	_trail.points = PackedVector2Array(_points)

static func _steer(d: Vector2, to: Vector2, rate: float, dt: float) -> Vector2:   # INFERRED: turn at most rate x 360 deg/s
	if to.length_squared() < 0.0001:
		return d
	var a := d.angle_to(to)
	var step := rate * TAU * dt
	return d.rotated(clampf(a, -step, step)).normalized()

func _glow() -> void:   # INFERRED look of 0x8223af90 (an effect object on the player): a short flash in the kind colour
	if player == null or not is_instance_valid(player) or not player.has_method("body_rect"):
		return
	var g := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		pts.append(Vector2.RIGHT.rotated(TAU * i / 16.0) * 20.0)
	g.polygon = pts
	g.color = _rgba(KIND_RGBA[kind][0])
	g.top_level = true
	g.global_position = player.body_rect().get_center()
	g.z_index = DrawOrder.FRONT
	add_sibling(g)
	var tw := g.create_tween()
	tw.set_parallel()
	tw.tween_property(g, "scale", Vector2(1.6, 1.6), 0.5)
	tw.tween_property(g, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(g.queue_free)

func _apply_alpha() -> void:
	if _orb != null:
		_orb.modulate.a = alpha
	if _trail != null:
		_trail.modulate.a = alpha if homing else 0.0
