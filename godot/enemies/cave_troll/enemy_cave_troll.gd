# Cave Troll ("cyupa") per docs/enemies/cyupa.md (vtable 0x821e3ca8, Think 0x822fe178, driver vt+0x6c 0x822fda28). It never walks: it
# hops (2), turns (4), lashes its tongue (6), jumps and spins to aim the tongue (5) and sparks at close range (7); state 3 picks by |dx|.
# Two sprite layers in the exe (frame part +0xf8 and anim part +0x108[0], one shown at a time) share `spr` here (show_frame / play);
# the effect parts +0x108[1] (anim 6) and +0x108[2] (anim 7, 48 x 48 box) are fx1 / fx2. Movement = the base enemy terrain step (EnemyTerrain,
# the 1:1 port of the mover 0x82241f10 + resolve 0x82243ea8) with g = 0.7 and the probe lists Init registers from body box 0.
# Stage hooks: is_solid (stage_objects), spawn_shot(node) for the tongue.
class_name EnemyCaveTroll extends EnemyBase
## the set.dat point is the exe position = the frame pivot (81, 39), 25 px above the feet; Init 0x822fd578 -> 0x82243b08(this, 0) = body box 0 bottom - 1 (1 px above the feet) -> EXE_DROP
func place_at(set_point: Vector2) -> void:
	position = set_point + Vector2(0, FEET_BELOW)
	staged = true   # the stage runs the exe's first-frame drop (StageObjects.EXE_DROP)

func _init() -> void:
	origin_shift = Vector2(-81, -64)   # frame pivot (81, 39) = exe position; feet (box bottom, canvas y 64) = Godot position
const FEET_BELOW := 25.0
const BODY := Vector2(0, -FEET_BELOW)          # exe position (sprite part 0) relative to the feet

const S_SETUP := 0
const S_WAIT := 1
const S_HOP := 2
const S_DECIDE := 3
const S_TURN := 4
const S_SPIN := 5
const S_LASH := 6
const S_SPARK := 7
const S_DEATH := 9
const S_GONE := 10

const G := 0.7                     # +0xe8 (0x82103bc8), base fall vy += g (600 dt + pi T^2)
const WAKE := Vector2(300, 150)    # 0x8224eeb8 box -300..300 x -150..150
const HOP_V := Vector2(60, -150)   # x along the facing
const NEAR := 30.0                 # |dx| < 30 -> spark
const MID := 70.0                  # < 70 -> lash
const FAR := 100.0                 # < 100 -> spin (both sides clear), else hop / turn
const PATH := 60.0                 # 0x823004c0: line test 60 px from exe position + (0, 20)
const SPIN_VY := -300.0
const SPIN_STEPS := 24.0           # rotation step = angle / 24 (Hard 18) x 1.001 per update
const SPIN_HOLD := 48.0            # ticks the aimed tongue is held
const BACK_V := Vector2(-60, -60)  # x along the facing: hop back after the aimed tongue
const LASH_WAIT := 0.5             # Hard 0.3
const LASH_HOLD := 1.0
const SPARK_BOX := 30.0            # vt+0x9c extra attack rect +-30 around the exe position
const DEATH_V := Vector2(-100, -200)
const SE_LAND := 0x5c              # SE_EN_CHUPA_CHAKUCHI
const SE_DEATH := 0x5e             # SE_EN_CHUPA_OUT
const SE_SPARK := 0x60             # SE_EN_CHUPA_SPARK

var sub := 0                       # +0xf3c8
var t := 0.0                       # +0xf3dc
var t2 := 0.0                      # +0xf3d8
var rot := 0.0                     # +0xf400 sprite rotation
var rot_step := 0.0                # +0xf404
var rot_goal := 0.0                # +0xf408
var latch := false                 # +0xf412
var lash_ready := false            # +0xf41c
var sparking := false              # +0xf414
var fx2_alpha := 1.0               # +0xf40c
var aim := Vector2.RIGHT
var grav := false                  # +0x11d
var grounded := false              # not +0x126 (0x82240348(this, 1, 0) with the lists registered)
var terrain := EnemyTerrain.new()  # +0x58.. / probe lists +0x130..+0x1b0 / +0x125, +0x126, +0x11d, g +0xe8
const BODY_RECT := [-3, -11, 5, 25]  # Init 0x822fd578 -> 0x82243b08(this, 0): body box 0 (frame 0: canvas (78, 28)..(86, 64) - pivot (81, 39))
var _prev_pt := Vector2.INF
var head_bump := false             # 0x822403e0 (+0x1a8 = head probe count): ceiling probe 0x823c29c8 > 0 at the exe point + HEAD
const HEAD := Vector2(1, -10)      # 0x82243b90 from Init's body box 0 (-3, -11, 5, 25): (floor((x0 + x1) / 2), y0 + 1) = +0x130 / +0x134
var tongue: EnemyCaveTrollTongue = null
var spawn_shot: Callable = Callable()
var fx1 := StepSprite.new()
var fx2 := StepSprite.new()
var sparks := 0                    # puffs made (+0xf3e4)

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	for f in [fx1, fx2]:
		f.sprite_frames = sf
		f.material = OpdLoader.make_material(dir, OpdLoader.BLEND_ADD)   # Init 0x822fd578: sprite +0x8c = 1 on both
		f.centered = false
		f.visible = false
		f.z_index = 1
		add_child(f)
	fx2.z_index = -1   # depth 9934.5 (the body 10000, fx1 10065.5): the spark ball lies behind the troll
	fx1.modulate.a = float(0x7f) / 255.0   # vt+0x8c 0xffffff7f
	fx2.modulate.a = float(0xcc) / 255.0   # 0xffffffcc
	fx1.frame_changed.connect(_place_fx.bind(fx1))
	fx2.frame_changed.connect(_place_fx.bind(fx2))

func _dir() -> float:
	return 1.0 if facing > 0 else -1.0

func body() -> Vector2:
	return position + BODY

func _se(id: int) -> void:
	SePlayer.play(id, body())

var staged := false                # placed by StageObjects (first-frame exe drop there); tests drop it here
func _init_state() -> void:   # Init 0x822fd578: flip from the set.dat facing, drop to the floor; state 0 then sets g and 1
	if not staged:
		_snap_floor()
	show_frame(0)
	grav = true
	state = S_SETUP
	terrain.g = G
	terrain.register_rect(BODY_RECT[0], BODY_RECT[1], BODY_RECT[2], BODY_RECT[3])

# ---- movement: the exe order (base update 0x82241300 / tick 0x822417e0): mover vt+0x74 (pos += v dt, step capped at 8 px per 1/60 s)
# before the driver + Think, the resolve 0x82243ea8 (tile push-out through the registered lists, airborne gravity g x (600 dt + 0.4 T^2))
# after it. The terrain works on the exe point (body()); the Godot position is the feet 25 px below.
func _physics_process(dt: float) -> void:
	own_move = true
	var d := minf(dt, Player.DT_MAX)
	var run := not removed and not puppet and active and not petrified and state != S_GONE
	if run:
		_ensure_init()
		terrain.pos = body()
		terrain.vel = vel
		terrain.movable = true
		terrain.move(d)
		position = terrain.pos - BODY
	super(dt)
	if run and not removed and state != S_GONE:
		_terrain_step(d)

func _terrain_step(dt: float) -> void:
	if _prev_pt == Vector2.INF:
		_prev_pt = body()
	if hit != null and terrain.registered:
		terrain.pos = body()
		terrain.prev = _prev_pt
		terrain.vel = vel
		terrain.gravity_on = grav
		terrain.air_t = fall_t
		terrain.resolve(hit, dt)
		position = terrain.pos - BODY
		vel = terrain.vel
		fall_t = terrain.air_t
		grounded = not terrain.in_air
	_prev_pt = body()

## Check the walk from the body pivot, 20 pixels below part zero.
func _clear(side: float) -> bool:
	return _walk_ray_clear(body() + Vector2(0, 20), side * PATH)

func _tgt() -> Vector2:   # +0x60 (0x82448730): the player's body centre
	if target == null:
		return body()
	return target.target_point() if target.has_method("target_point") else target.position

func _player_in_wake_box() -> bool:   # 0x8224eeb8 (same-room test omitted)
	if target == null:
		return false
	var d := _tgt() - body()
	return absf(d.x) <= WAKE.x and absf(d.y) <= WAKE.y

func _face_point() -> void:   # 0x82242a88 / the state 5..7 vector compare: face the target (right on equal x)
	facing = 1 if _tgt().x >= body().x else -1

func _head_bump() -> bool:   # 0x822403e0: 0x823c29c8(int(x + 1), int(y - 10)) > 0
	var p := body() + HEAD
	if hit != null:
		return hit.ceil_ofs(int(p.x), int(p.y), true) > 0
	return _solid(p)

func _think(dt: float) -> void:
	head_bump = _head_bump()
	_drive(dt)
	match state:
		S_SETUP:
			grav = true
			state = S_WAIT
		S_WAIT:
			if _player_in_wake_box():
				_face_point()
				_go(S_HOP)
		S_HOP: _hop(dt)
		S_DECIDE: _decide(dt)
		S_TURN: _turn(dt)
		S_SPIN: _spin(dt)
		S_LASH:
			if sub == 0:
				_face_point()
				vel.x = 0.0
				sub = 1
				t = 0.0
				show_frame(3)
			elif sub == 1 and lash_ready:
				lash_ready = false
				sub = 2
				t = 0.0
				show_frame(11)
		S_SPARK: _spark(dt)
		S_DEATH: _death(dt)
		S_GONE:
			removed = true
			visible = false
	if state != S_GONE and state != S_DEATH and not (state == S_SPARK and sub == 2) and fx2.visible:   # spark ball fades in 10 updates
		fx2.modulate.a = fx2_alpha * float(0xcc) / 255.0
		if fx2_alpha <= 0.0:
			fx2.visible = false
			fx2_alpha = 1.0
		else:
			fx2_alpha -= 0.1 * dt * 60.0

func _go(s: int) -> void:
	state = s
	sub = 0

# ---- 2 hop: v = (dir 60, -150), frames 5 (2 ticks), 1, 2 (vy > -36), 3 (vy > 36); landing: SE 0x5c, state 3
func _hop(dt: float) -> void:
	match sub:
		0:
			_unrotate()
			vel = Vector2(_dir() * HOP_V.x, HOP_V.y)
			grounded = false
			show_frame(5)
			sub = 1
			t2 = 0.0
		1:
			t2 += dt * 60.0
			if t2 > 2.0:
				show_frame(1)
				sub = 2
		2, 3:
			if sub == 2 and vel.y > -36.0:
				show_frame(2)
				sub = 3
			elif sub == 3 and vel.y > 36.0:
				show_frame(3)
				sub = 4
			if head_bump:
				sub = 4
				show_frame(3)
				vel.y = 0.0
		4:
			if vel.y == 0.0 and grounded:
				_land()
				return
	if sub > 0 and grounded and vel.y >= 0.0 and state == S_HOP:   # Think tail: on the ground (0x82240348) with vy >= 0
		_land()

func _land() -> void:
	_se(SE_LAND)
	_go(S_DECIDE)

# ---- 3 decide (0x822fe6ac, CONFIRMED): frame 4 for 0.1 s, then frame 0 and every update until one fits:
# |dx| < 30 -> 7, < 70 -> 6, < 100 -> 5 if both sides clear, else facing away -> 4, else 2 if the way ahead is clear.
func _decide(dt: float) -> void:
	if sub == 0:
		_unrotate()
		vel.x = 0.0
		show_frame(4)
		sub = 1
		t = 0.0
		return
	t += dt
	if t <= 0.1:
		return
	show_frame(0)
	var dx := _tgt().x - body().x
	var ax := absf(dx)
	var next := -1
	if ax < NEAR:
		next = S_SPARK
	elif ax < MID:
		next = S_LASH
	elif ax < FAR:
		if _clear(1.0) and _clear(-1.0):
			next = S_SPIN
	elif (_dir() > 0.0 and dx < 0.0) or (_dir() < 0.0 and dx > 0.0):
		next = S_TURN
	elif _clear(_dir()):
		next = S_HOP
	if next >= 0:
		_go(next)

# ---- 4 turn: anim 2 once; at its end (and 0.2 s) the facing flips, then |dx| >= 100 -> 2, >= 70 -> 5, else 6
func _turn(dt: float) -> void:
	if sub == 0:
		vel.x = 0.0
		play(2, false)
		sub = 1
		t = 0.0
		return
	if anim_finished() and t > 0.2:
		var ax := absf(body().x - _tgt().x)
		facing = -facing
		show_frame(0)
		t2 = 0.0
		_go(S_HOP if ax >= FAR else (S_SPIN if ax >= MID else S_LASH))
		return
	t += dt

# ---- 5 spin: anim 5 once, jump (vy -300), 0.5 s later spin one turn plus the aim in 24 updates (Hard 18), tongue (max 9) for 48 ticks,
# hop back (dir -60, -60), unwind while falling, land -> 3. Gravity is off while spinning / holding (vel 0).
func _spin(dt: float) -> void:
	match sub:
		0:
			rot_goal = 0.0
			rot_step = 0.0
			rot = 0.0
			latch = false
			_face_point()
			vel.x = 0.0
			play(5, false)
			sub = 1
			t = 0.0
		1:
			t += dt
			if anim_finished() and t > 0.2:
				vel.y = SPIN_VY
				grounded = false
				sub = 2
				show_frame(18)
				t = 0.0
		2:
			t += dt
			if head_bump:
				show_frame(3)
				sub = 5
				vel.y = 0.0
				return
			if t > 0.5:
				_aim()
				show_frame(19)
				sub = 3
				t2 = 0.0
		3:
			grav = false
			vel = Vector2.ZERO
			fall_t = 0.0
			if not latch:
				rot += rot_step * dt * 60.0
				_set_rot(rot)
			else:
				t = 0.0
				sub = 4
		5:
			if not latch:
				rot -= rot_step * dt * 60.0
				_set_rot(rot)
				if (rot_goal > 0.0 and rot <= 0.0) or (rot_goal < 0.0 and rot >= 0.0):
					latch = true
			if latch:
				rot = 0.0
				_set_rot(0.0)
			show_frame(3)
			if grounded and vel.y >= 0.0:
				_se(SE_LAND)
				_unrotate()
				_go(S_DECIDE)

# 0x82300008(exe point, player point) (listing 2026-11-07): n = normalize(player - point); a = acos(n.y) (0x825c02c8, clamped), negated when
# n.x > 0. Goal = a + 2 pi when the sprite is unflipped (facing left), a - 2 pi when flipped (right); step = goal / 24 (Hard 18) x 1.001.
# `rot` is the exe angle (counter-clockwise on screen, FACTS); the tongue direction at the latch is s x (cos r, -sin r) (driver
# 0x822fdf74..0x822fe0f0, s = +0xf3e0 = facing sign), so the tongue leaves along (s n.y, s n.x): the exe's aim is mirrored across the
# diagonal (it meets the player only on the 45 deg line). Replicated as read (CONFIRMED lanes).
static func aim_angle(p: Vector2, q: Vector2) -> float:
	var n := (q - p).normalized()
	var a := acos(clampf(n.y, -1.0, 1.0))
	return -a if n.x > 0.0 else a

static func wrap_trunc(r: float) -> float:   # x - trunc(x / 2 pi) x 2 pi (fctid of r x 0x821df6bc, 0x821df6c0)
	return r - float(int(r * (1.0 / TAU))) * TAU

func _aim() -> void:
	var a := aim_angle(body(), _tgt())
	rot_goal = a + TAU if facing < 0 else a - TAU
	rot_step = rot_goal / (18.0 if hard else SPIN_STEPS) * 1.001

func _set_rot(r: float) -> void:
	rot = r
	_place_sprite()

func _unrotate() -> void:   # 0x823003e0: every part's rotation 0
	rot = 0.0
	_place_sprite()

func _place_sprite() -> void:
	super._place_sprite()
	spr.rotation = -rot   # exe angle counter-clockwise -> Godot clockwise
	if rot != 0.0:
		spr.position = BODY + (spr.position - BODY).rotated(-rot)

# ---- vt+0x6c driver 0x822fda28 (runs before the Think: one spawn per attack): tongue spawns and the hold timers
func _drive(dt: float) -> void:
	if tongue != null and (not is_instance_valid(tongue) or tongue.dead):
		tongue = null
	if state == S_SPIN:
		if sub == 3:
			if (rot_goal > 0.0 and rot_goal <= rot) or (rot_goal < 0.0 and rot <= rot_goal):
				latch = true
			if latch:
				var r := wrap_trunc(rot_goal)
				_set_rot(wrap_trunc(r))
				aim = Vector2(cos(r), -sin(r)) * _dir()   # s x (cos r, -sin r)
				_spawn_tongue(body() + aim * 9.0, aim, 9.0)
		elif sub == 4:
			if tongue != null:   # sub 4: point + (9 s cos r, 1 - 9 s sin r) with r = +0xf400
				tongue.position = body() + Vector2(cos(rot), -sin(rot)) * _dir() * 9.0 + Vector2(0, 1)
			t += dt * 60.0
			if t > SPIN_HOLD:
				grav = true
				vel = Vector2(BACK_V.x * _dir(), BACK_V.y)
				grounded = false
				sub = 5
				t = 0.0
				latch = false
	elif state == S_LASH:
		var mouth := body() + Vector2(_dir() * 10.0, -2.0)
		if sub == 1:
			t += dt
			if t > (0.3 if hard else LASH_WAIT):
				lash_ready = true
				_spawn_tongue(mouth, Vector2(_dir(), 0), 5.0)
		elif sub == 2:
			if tongue != null:
				tongue.position = mouth
			t += dt
			if t > LASH_HOLD:
				_go(S_DECIDE)

func _spawn_tongue(at: Vector2, d: Vector2, max_len: float) -> void:
	var tg := EnemyCaveTrollTongue.new()
	tg.position = at
	tg.dir = d.normalized()
	tg.max_len = max_len
	tg.life = 1.5                     # +0x1d8 = 1.5 (0x821c67c8)
	tg.atk = atk
	tg.setup(asset_dir, sf.get_meta("frames")[0x22], spr.material)
	tongue = tg
	if spawn_shot.is_valid():
		spawn_shot.call(tg)
	else:
		get_parent().add_child(tg)

# ---- 7 spark: face; anim 3 once; after it ends (and 12 ticks) frame 15, fx1 appears with chance 16 / 256 per update; at 120 ticks
# anim 4 (frames 12 / 13) with the spark ball fx2, the +-30 attack rect, SE 0x60 every 15 ticks and a puff every 0.1 s for 120 ticks.
func _spark(dt: float) -> void:
	match sub:
		0:
			_face_point()
			vel.x = 0.0
			play(3, false)
			sub = 1
			t = 0.0
		1:
			t += dt * 60.0
			if anim_finished() and t > 12.0:
				show_frame(15)
				if rng.randi_range(0, 255) < 16 and not fx1.visible:
					_show_fx(fx1, 6)
			if t > 120.0:
				play(4, true)
				t = 0.0
				t2 = 0.0
				sub = 2
				fx1.visible = false
				fx2_alpha = 1.0
				fx2.modulate.a = float(0xcc) / 255.0
				_show_fx(fx2, 7)
		2:
			sparking = true
			if _new_tick(t2, 15):
				_se(SE_SPARK)
			if t >= 0.1:
				t = 0.0
				_puff(false)
			t += dt
			t2 += dt * 60.0
			if t2 > 120.0:
				t = 0.0
				t2 = 0.0
				sparking = false
				_go(S_DECIDE)

# The exe tests `(int)ticks % n == 0` each update: true once per integer tick at 60 Hz. Fires once when the integer tick is new.
var _last_tick := -1
func _new_tick(ticks: float, n: int) -> bool:
	var ti := int(ticks)
	if ti % n != 0 or ti == _last_tick:
		return false
	_last_tick = ti
	return true

func _show_fx(f: AnimatedSprite2D, anim: int) -> void:
	sf.set_animation_loop("a%03d" % anim, true)
	f.visible = true
	f.play("a%03d" % anim)
	_place_fx(f)

# Effect frames 20..33 carry their own pivots ((81, 39) for 20..27, (63, 31) for 28..33): drawn so the pivot sits on the exe position.
func _place_fx(f: AnimatedSprite2D) -> void:
	if f.sprite_frames == null or f.animation == &"" or not sf.get_meta("offsets").has(f.animation):
		return
	var offs: Array = sf.get_meta("offsets")[f.animation]
	if f.frame >= offs.size():
		return
	var steps: Array = sf.get_meta("steps")[f.animation]
	var piv := _fx_pivot(int(steps[f.frame]) if f.frame < steps.size() else 0)
	var o: Vector2 = offs[f.frame] - piv + BODY
	var tex := f.sprite_frames.get_frame_texture(f.animation, f.frame)
	var w := tex.get_width() if tex else 0
	f.flip_h = facing != art_dir
	f.position = Vector2(-(o.x + w) if f.flip_h else o.x, o.y)

static func _fx_pivot(frame: int) -> Vector2:
	return Vector2(63, 31) if frame >= 28 and frame <= 33 else Vector2(81, 39)

# 0x823005e8 / 0x82300800 / 0x82300ad8: a 0xa8-byte effect with frame 28 + rand(0, 4). Mode 0 (spark): scale 1 + 8 t, alpha 76.5 - 250 t.
# Mode 1 (death): scale 0.5 (vt+0x28(0.5), +0x8c), speed 100 + rand(-50, 50) x 0.5 in a random direction, alpha 204 - (300 + rand(-500, 500) x 0.1) t
# with the rand re-rolled every update (0x82300ad8), as here. Cosmetic, no hit.
const DEATH_PUFF_PAL := 0x3e
var _death_puff_mat: ShaderMaterial = null
func _puff(death: bool) -> void:
	sparks += 1
	var fr: int = 28 + rng.randi_range(0, 4)
	var f = sf.get_meta("frames")[fr]
	if f.png == null or get_parent() == null:
		return
	var s := Sprite2D.new()
	s.texture = OpdLoader.held(asset_dir + "/" + f.png)
	s.material = fx1.material   # both modes additive (0x82300800)
	if death:   # mode 1 (0x82300800): +0x58 = 0x3e -> sprite +0x54 = palette shift 0x3e on every pixel (maze.md / frdm.md, shift_all)
		if _death_puff_mat == null and fx1.material is ShaderMaterial:
			_death_puff_mat = (fx1.material as ShaderMaterial).duplicate()
			_death_puff_mat.set_shader_parameter("palette_offset", DEATH_PUFF_PAL)
			_death_puff_mat.set_shader_parameter("shift_all", true)
		if _death_puff_mat != null:
			s.material = _death_puff_mat
	s.centered = false
	s.offset = Vector2(f.ox, f.oy) - Vector2(63, 31)
	s.position = body()
	s.z_index = DrawOrder.ENEMY + 1
	var alpha := 204.0 if death else 76.5
	var fade := 250.0
	var vel_p := Vector2.ZERO
	if death:
		var a := deg_to_rad(float(rng.randi_range(0, 359)))
		vel_p = Vector2(cos(a), sin(a)) * (100.0 + float(rng.randi_range(-50, 49)) * 0.5)
	s.modulate.a = alpha / 255.0
	if death:
		s.scale = Vector2(0.5, 0.5)
	get_parent().add_child(s)
	# The puff runs itself (a tween on its own node): the troll is removed while the last death puffs are still alive, and puffs updated by the
	# troll froze on screen for good (V 2026-10-30).
	if death:   # each update: alpha -= (300 + rand(-500, 500) x 0.1) dt, a fresh rand per update (0x82300ad8); removed at alpha <= 0
		var st := {"a": alpha, "last": 0.0, "p0": s.position}
		var r := rng
		var step := func(t: float) -> void:
			st.a -= (300.0 + float(r.randi_range(-500, 499)) * 0.1) * (t - st.last)
			st.last = t
			s.position = st.p0 + vel_p * t
			s.modulate.a = maxf(st.a, 0.0) / 255.0
			if st.a <= 0.0:
				s.queue_free()
		var tw_d := s.create_tween()
		tw_d.tween_method(step, 0.0, alpha / 250.0, alpha / 250.0)   # longest possible life (fade rate >= 250)
		tw_d.tween_callback(s.queue_free)
		return
	var life := alpha / fade
	var tw := s.create_tween().set_parallel()
	tw.tween_property(s, "modulate:a", 0.0, life)
	tw.tween_property(s, "scale", Vector2.ONE * (1.0 + 8.0 * life), life)
	tw.chain().tween_callback(s.queue_free)

# ---- boxes: every shown part's frame boxes (0x82245af8 walks both lists), fx2's 48 x 48 box, the spark rect while +0xf414
func boxes() -> Array:
	if state >= S_DEATH:
		return []
	return super.boxes()

func contact_boxes() -> Array:
	var out := super.contact_boxes()
	if state >= S_DEATH:
		return out
	if fx2.visible:
		var bx := -23.0
		if facing != art_dir:
			bx = -(bx + 48.0)
		out.append(Rect2(body() + Vector2(bx, -23.0), Vector2(48, 48)))   # box (40, 8, 48, 48) - pivot (63, 31)
	if sparking:
		out.append(Rect2(body() - Vector2(SPARK_BOX, SPARK_BOX), Vector2(SPARK_BOX, SPARK_BOX) * 2.0))
	return out

func _exit_tree() -> void:   # destructor 0x822fd358: a live tongue (+0xf418 handle) is cut (+0x32c = 3)
	if tongue != null and is_instance_valid(tongue):
		tongue.cancel()
	tongue = null

func _on_hit_alive() -> void:   # vt+0x84 0x82300138: a hit wakes the waiting troll into a hop
	if state == S_WAIT:
		_go(S_HOP)

# OnDeath 0x82300158: rewards (base), the tongue is cut, spark off, state 9. Sub 0: SE 0x5e, effects hidden, v = (dir x -100, -200)
# with dir = +1 and the sprite flipped (facing right) only when exe x < player x, else -1 / unflipped (CONFIRMED, decompile 0x822fe178 case 9),
# frame 19. Sub 1: colour RGBA (a, 0x1f, 0x1f, a), a = 255 - 255 t / 60 ticks (byte lanes CONFIRMED), rotation = t x (dir > 0 ? 10 : -10)
# rad/s (exe angle: counter-clockwise for dir > 0), a death puff every 2 ticks; at 60 ticks state 10: hidden, removed.
func _on_death() -> void:
	if tongue != null and is_instance_valid(tongue):
		tongue.cancel()
	tongue = null
	sparking = false
	state = S_DEATH
	sub = 0

func _death(dt: float) -> void:
	if sub == 0:
		_se(SE_DEATH)
		var d := 1.0 if body().x < _tgt().x else -1.0
		facing = 1 if d > 0.0 else -1
		fx1.visible = false
		fx2.visible = false
		vel = Vector2(d * DEATH_V.x, DEATH_V.y)
		grav = true
		grounded = false
		show_frame(19)
		t = 0.0
		t2 = 0.0
		spin_dir = d
		sub = 1
		return
	t += dt * 60.0
	t2 += dt
	var a := maxf(255.0 - t * (1.0 / 60.0) * 255.0, 0.0) / 255.0
	spr.modulate = Color(a, 31.0 / 255.0, 31.0 / 255.0, a)
	_set_rot(t2 * (10.0 if spin_dir > 0.0 else -10.0))
	if _new_tick(t2 * 60.0, 2):
		_puff(true)
	if t >= 60.0:
		state = S_GONE
		visible = false
		removed = true
		vel = Vector2.ZERO
var spin_dir := 1.0

func _reset() -> void:
	if tongue != null and is_instance_valid(tongue):
		tongue.cancel()
	tongue = null
	spr.modulate = Color.WHITE
	fx1.visible = false
	fx2.visible = false
	sparking = false
	latch = false
	lash_ready = false
	rot = 0.0
	position = spawn_pos
	sub = 0
	_init_state()
