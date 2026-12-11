# Ghost ("sf_bor"), docs/enemies/sf_bor.md (checklist 2026-11-02): Think 0x82352ae8 read from the decompile + listing, constants from default.pe.
# States: 0 appear, 1 fade-in + drift, 2 chase, 4 death, 5 hidden (3 has no writer in the class: dead code, not built).
# Movement model (CONFIRMED): a unit direction +0xf3b8/+0xf3bc is nudged by random accelerations, normalised (0x82454930), and the velocity is
# direction x speed; the body never accelerates in px/s.
class_name EnemyGhost extends EnemyBase
const S_APPEAR := 0
const S_FADE := 1
const S_CHASE := 2
const S_DYING := 4
const S_GONE := 5
const PIVOT := Vector2(24, 22)   # every OPD frame's pivot = the exe position (part 0); the art hangs from it
const NOTICE_BOX := 100.0        # 0x8224f0f8(100, -100, ...), 0x821c4464 / 0x821d8780
const HOME_FAR := 64.0           # 0x821d6c94
const SPAWN_FAR_SQ := 22500.0    # 0x821dfeb8: 150 px from the spawn point

var room_at: Callable = Callable()
var s := 20.0                    # base speed 0x820f8cdc (hard 30, 0x821bfa84)
var counter := 0.0               # +0xf3d0, += dt x 60; the alpha byte while fading in
var frame_n := 0
var dir := Vector2.RIGHT         # +0xf3b8 / +0xf3bc
var acc := Vector2.ZERO          # +0xf3c0 / +0xf3c4
var speed := 20.0                # +0xf3dc
var home := Vector2.ZERO         # +0xf3b0 / +0xf3b4: part 0 at state 0
var spawn := Vector2.ZERO        # +0x50
var home_room := 0               # +0xe4: the spawn room
var opaque := false              # +0xf3e9

func _room(p: Vector2) -> int:
	return room_at.call(p) if room_at.is_valid() else 0

func _tp() -> Vector2:   # +0x60: the target player's body middle
	return target.target_point() if target.has_method("target_point") else target.position

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	origin_shift = -PIVOT
	super.setup(dir_path, enemy_json, p_target, is_hard)

func _pivot_x() -> float:
	return 0.0

func _init_state() -> void:   # Init 0x823526e8: no flip at Init (it turns later: 0x82242960 / 0x82242a88 in states 1 / 2), no probe
	s = 30.0 if hard else 20.0
	speed = s
	facing = art_dir
	z_index = DrawOrder.FRONT   # Init: part vt+0xb0(5) on every part = sprite +0x78 = render layer 5 (in front of the players); vt+0xc0(0) = sprite
	                            # +0xa4 (packet cache flag of the frame draw 0x823d2648, nothing visible); depth (u16 +6) x 0.001 + 0x82921154 orders
	                            # overlapping ghosts only (Godot: tree order)
	play(1, true)
	state = S_APPEAR

# 0x82242960 (listing 2026-11-08): a non-zero velocity +0x80 sets the part flip and +0x78: vel.x <= 0 -> flip 0 / (-1, 0) (the art faces left),
# else flip 2 / (1, 0).
func _face_vel() -> void:
	if not vel.is_zero_approx():
		facing = -1 if vel.x <= 0.0 else 1

# 0x82242a88(point): n = normalize(point - position +0x58) (skipped for a zero delta); n.x > 1e-5 (0x8210378c) -> right, n.x < -1e-5 -> left,
# else unchanged.
func _face_point(p: Vector2) -> void:
	var d := p - position
	if d.is_zero_approx():
		return
	var n := d.normalized()
	if n.x > 1e-5:
		facing = 1
	elif n.x < -1e-5:
		facing = -1

func _think(dt: float) -> void:
	frame_n += 1
	var f := dt * 60.0
	match state:
		S_APPEAR:   # state 0: SE 0x3d at part 0, home = part 0, initial direction angle pi / (int((x + y) x 0.1) % 55 + 1)
			SePlayer.play(0x3d, position)   # SE_EN_GHOST_SHUTSUGEN
			counter = 0.0
			opaque = false
			home = position
			spawn = position
			home_room = _room(position)
			play(1, true)
			var ang := PI / float(int((position.x + position.y) * 0.1) % 0x37 + 1)
			dir = Vector2(cos(ang), sin(ang)).normalized()
			_set_alpha(0.0)
			vel = Vector2.ZERO
			state = S_FADE
		S_FADE:
			if counter >= 255.0:
				_set_alpha(255.0)
				opaque = true
			else:
				_set_alpha(float(int(counter)))
			var ax := rng.randf_range(0.0, 0.02)
			var ay := rng.randf_range(0.0, 0.02)
			var wob := rng.randf_range(0.8, 1.2)
			var far := (spawn - position).length() > HOME_FAR or _room(position) != home_room
			# toward home on both axes; far from home / outside the spawn room the pull is (a + 0.03) x dt x 60 (a second dt x 60 below)
			var px := ax
			var py := ay
			if far:
				px = (ax + 0.03) * f
				py = (ay + 0.03) * f
			px = px if position.x <= home.x else -px
			py = py if position.y <= home.y else -py
			dir = (dir + Vector2(px, py) * f).normalized()
			speed = s + sin(counter * 0.01) * (s * 0.05) * wob * f
			if int(counter) % 10 == 0:   # every 10th count: 0x82242960 faces along the current velocity, then the velocity is refreshed
				_face_vel()
				vel = dir * speed
				var to_sp := spawn - position
				if to_sp.length_squared() > SPAWN_FAR_SQ:
					vel += to_sp.normalized() * speed * 0.5 * f
			counter += f
			if opaque and target and _room(_tp()) == _room(position):
				var d2 := _tp() - position
				if absf(d2.x) <= NOTICE_BOX and absf(d2.y) <= NOTICE_BOX:
					state = S_CHASE
					counter = 0.0
		S_CHASE:
			if target == null:
				return
			var d := _tp() - position
			if int(counter) % 50 == 1:   # every 50th count: 0x82242a88 faces the target point +0xf3a8, then new accelerations toward the player
				_face_point(_tp())
				# frand(0, 0.02) x 2 (0x821c2cb4); on Hard (save +0xfc4) two more frand(0, 0.04) (0x821d5368) are rolled but their results are
				# never used (listing 0x82353018..0x82353040: f1 is dropped, f28 / f27 stay the 0.02 pair): Hard does not change the chase accel
				var ax2 := rng.randf_range(0.0, 0.02)
				var ay2 := rng.randf_range(0.0, 0.02)
				acc = Vector2(ax2 if position.x <= _tp().x else -ax2, ay2 if position.y <= _tp().y else -ay2)
			var dist := d.length()
			if dist >= 150.0:
				speed = s
			elif dist > 0.0:
				speed = (2.0 - dist / 150.0) * s   # 0x821dfe30 = 1/150, 0x82102fdc = 1
			dir = (dir + acc * f).normalized()
			counter += f
			vel = dir * speed
		S_DYING:   # Think state 4
			SePlayer.play(0x38, position)   # SE_EN_ZAKO_OUT_SMALL
			vel = Vector2.ZERO
			_death_effects()
			state = S_GONE
		S_GONE:   # state 5: hidden (+0x15 = 0)
			removed = true
			visible = false
			vel = Vector2.ZERO

func _set_alpha(a: float) -> void:   # the sprite colour alpha byte
	modulate.a = a / 255.0

# While the alpha byte is < 127.5 only a +-5 px box with flags 0x40000008 (bit 0 clear: touches players, cannot be hit); then the OPD boxes.
func boxes() -> Array:
	if modulate.a * 255.0 < 127.5:
		return [Rect2(position - Vector2(5, 5), Vector2(10, 10))]
	return super.boxes()

func hurt_boxes() -> Array:
	return super.hurt_boxes() if hittable() else []

func contact_boxes() -> Array:
	return super.contact_boxes() if hittable() else boxes()

func hittable() -> bool:
	return modulate.a * 255.0 >= 127.5

func _on_death() -> void:   # OnDeath 0x823548c0: base rewards, state 4, sub 0, counter 0; the effects run in the next Think
	vel = Vector2.ZERO
	state = S_DYING
	counter = 0.0

# Think state 4: p_com00 anim 0 (ctor 0x8222d4d0 type 0 ani_fire00, additive; vt+0x38(5) = render layer 5, not an anim) at part 0, scale 1.5, velocity (0, -10), acceleration (0, -300); then the puff emitter
# 0x82354398: radius 5, 0.2 s, int(6 x +0x88 scale) + 1 = 7 objects, factory 0x82354498 = the Fleaman burn blob (drift (0, -frand(0.2, 0.5)),
# damping frand(0.85, 0.95) per axis, colour 0xFFCC7F99, fade after 0.3 s).
func _death_effects() -> void:
	var par := get_parent()
	if par == null:
		return
	var at := position
	var big := FxSprite.spark(par, 0, at, 5)   # PS3-sf_bor-1: ctor 0x8222d4d0 type 0 (anim 0, additive), the 5 is the render layer (vt+0x38 0x822337c0)
	if big != null:
		big.scale = Vector2.ONE * 1.5
		big.vel = Vector2(0.0, -10.0)
		big.accel = Vector2(0.0, -300.0)
	var r := rng
	FxBurst.start(par, at, 5.0, 0.2, 7, func(p: Vector2) -> void:
		FxBlob.spawn(par, p, Vector2(0.0, -r.randf_range(0.2, 0.5)), Vector2(r.randf_range(0.85, 0.95), r.randf_range(0.85, 0.95)), FxBlob.COLOR, 0.3))

func _reset() -> void:   # Reset 0x82354920: shown, state 0, counter 0, opaque flag cleared, anim 1
	_set_alpha(0.0)
	counter = 0.0
	opaque = false
	vel = Vector2.ZERO
	visible = true
	removed = false
	state = S_APPEAR
