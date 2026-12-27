# Puppet Master's summoned doll (vtable 0x821eb1e8, ctor 0x824b9cd8, launch 0x824b9ea0, update 0x824ba138, vt+0x84 0x824baad8; docs/enemies/puppet.md
# "Summoned doll"). Pops out 30..50 px along a random upward heading (anim 8 once), then homes on its target (anim 10 loop) with a sine bob, and
# explodes (SE_SW_GRENADE + fire burst) after its lifetime (12 s, 4 s for the crawl dolls), when the boss is gone, or when hit (flag 8: breakable,
# rule 9). Damage = the boss's ATK. Same shot interface as the other enemy shots (harmful, dead, atk, flags, hit_rects()).
# Homing read from the listing 2026-11-05 (0x824baaf0 turn blend, speed record +0x1b8, amplitude / rate records +0x184 / +0x198); ctor 0x824b9cd8: amplitude / rate / speed records 0, bob timer +0x1b4 = 1.6, speed timer +0x1cc = 1.0, wobble sign +0x1b0 = +-1 (all CONFIRMED).
class_name PuppetDoll extends EnemyProjectile

const LIFE := 12.0           # 0x821bf80c
const TURN_EARLY := 0.3      # 0x821c1240, first second of homing
const TURN_LATE := 0.6       # 0x821c5144
const SE_EXPLODE := "SE_SW_GRENADE"   # id 0x1a
const ANIM_POP := 8
const ANIM_FLY := 10

## Both summon and crawl dolls carry element 0x100, curse, strong knockback and the breakable bit.
var flags: int = 0x4002210a
var hp := 1.0
var life := LIFE
var target: Node2D = null
var owner_gone: Callable = Callable()   # true when the boss is removed / finished (+0x1d2)
var spr := StepSprite.new()
var sf: SpriteFrames
var state := 1            # 1 pop out, 2 home, 4 explode
var dir := Vector2.UP
var speed := 0.0
var accel := 0.0
var pop_t := 0.0
var path := Vector2.ZERO  # +0x17c / +0x180, the bob is added on top
var bob_amp := 0.0       # record +0x184 value (starts 0)
var bob_rate := 0.0      # record +0x198 value (starts 0)
var wob := 1.0           # +0x1b0: -1 when the launch roll rand(0, 100) > 50
var bob_ph := 0.0
var sp_t := 1.0           # +0x1cc (ctor 1.0): time since the speed record finished
var sp_from := 0.0        # speed record +0x1b8 (value = speed, from, to, t, duration)
var sp_to := 0.0
var sp_rt := 0.0
var sp_dur := 0.0
var bob_t := 1.6          # +0x1b4 (ctor DAT_821ca718 = 1.6): time since both bob records finished
var amp_rec := [0.0, 0.0, 0.0, 0.0]    # +0x184: from, to, t, duration (value = bob_amp)
var rate_rec := [0.0, 0.0, 0.0, 0.0]   # +0x198
var timer := 0.0
var mirror := false       # +0x174: set when the flight starts and with every new speed
var rng := RandomNumberGenerator.new()
var asset_dir := ""

static func make(dir_path: String, at: Vector2, p_target: Node2D, p_atk: float, p_life := LIFE) -> PuppetDoll:
	var d := PuppetDoll.new()
	d.position = at
	d.asset_dir = dir_path
	d.target = p_target
	d.atk = p_atk
	d.life = p_life
	return d

func _ready() -> void:
	rng.randomize()
	z_index = DrawOrder.DEBRIS - 1   # 0x824b9ea0: layer 5, depth 25000 + 25 x 65.536: in front of all his parts
	sf = OpdLoader.load_object(asset_dir)
	spr.sprite_frames = sf
	spr.material = OpdLoader.make_material(asset_dir)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	var n := "a%03d" % ANIM_POP
	sf.set_animation_loop(n, false)
	spr.play(n)
	_place()
	# launch 0x824b9ea0: a = rand(30, 50), heading rot(-rand(30, 150 deg)) x axis, accel = 2a / L^2 (L = anim 8 length)
	var a := rng.randf_range(30.0, 50.0)
	var h := deg_to_rad(rng.randf_range(30.0, 150.0))
	dir = Vector2(cos(h), -sin(h))
	var l := 0.0
	for i in sf.get_frame_count(n):
		l += sf.get_frame_duration(n, i)
	l = maxf(l / 60.0, 0.05)
	accel = a * 2.0 / (l * l)
	if rng.randf_range(0.0, 100.0) > 50.0:
		wob = -1.0
	path = position

func _place() -> void:
	if sf == null or not sf.has_meta("offsets"):
		return
	var offs: Dictionary = sf.get_meta("offsets")
	if offs.has(spr.animation) and spr.frame < offs[spr.animation].size():
		spr.offset = Vector2.ZERO
		spr.position = offs[spr.animation][spr.frame]
		spr.flip_h = mirror
		if mirror:
			spr.position.x = -spr.position.x - float(spr.sprite_frames.get_frame_texture(spr.animation, spr.frame).get_width())

func _frame_rects() -> Array:   # base shot 0x82481d60: the box of the current OPD frame (frames 19..30: (-4, -15, 9 x 24); frame 18 has none), mirrored with the sprite
	var out := []
	for b in HitCheck.frame_boxes(sf, spr.animation, spr.frame):
		var x: float = b.x if not spr.flip_h else -b.x - b.w
		out.append(Rect2(position + Vector2(x, b.y), Vector2(b.w, b.h)))
	return out

func hit_rects() -> Array:
	if dead or not harmful or state == 1:   # +0xc0 = 0 until it flies
		return []
	return _frame_rects()

func hurt_rect() -> Rect2:   # flag 8 of +0xb0: the player's attacks land on the same box
	var r := _frame_rects() if state != 1 else []
	return r[0] if not r.is_empty() else Rect2(position, Vector2.ZERO)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	explode()   # vt+0x30 / vt+0x84 both set state 4
	return 0.0

func cancel() -> void:
	explode()

# 0x824baaf0(dt, T, dir, to-target) (listing, 2026-11-05; the angle comes back in v1): b = 0.2 x unit(dir) + 0.8 x unit(to target) (_UNK_821f9160 / 821f8c10),
# turn = signedangle(unit(dir), b) x dt / T, dir = unit(rot(turn) x dir). T = 0.3 s (DAT_821c1240) for the first 1.0 s of homing, then 0.6 s (DAT_821c5144).
func _turn(cur: Vector2, want: Vector2, period: float, dt: float) -> Vector2:
	var a := cur.normalized()
	var b := a * 0.2 + want.normalized() * 0.8
	return cur.rotated(a.angle_to(b) * dt / period).normalized()

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	timer += dt
	if owner_gone.is_valid() and owner_gone.call():
		explode()
		return
	if target != null and not is_instance_valid(target):
		target = null
	match state:
		1:
			pop_t += dt
			speed += accel * dt
			path += dir * speed * dt
			if not spr.is_playing() and target != null:
				_face()
				state = 2   # 0x824ba85c: +0x1c0 = +0x1b8 (the record keeps the pop-out speed), +0x1d0 = 0
				timer = 0.0
				sp_from = speed
				sp_to = speed
				sp_rt = 0.0
				sp_dur = 0.0
				amp_rec = [bob_amp, bob_amp, 0.0, 0.0]
				rate_rec = [bob_rate, bob_rate, 0.0, 0.0]
				sf.set_animation_loop("a%03d" % ANIM_FLY, true)
				spr.play("a%03d" % ANIM_FLY)
		2:
			if target == null or timer >= life:
				explode()
				return
			var tp: Vector2 = target.target_point() if target.has_method("target_point") else target.position
			var to_t: Vector2 = tp - position   # 0x824486b8: the player's point +0x8d4 / +0x8d8, from where the doll is drawn (path + bob)
			if to_t.length() > 0.5:
				dir = _turn(dir, to_t.normalized(), TURN_EARLY if timer < 1.0 else TURN_LATE, dt)
			# speed record 0x8236b868 / 0x822b8160: when it has finished and 1.0 s have passed, a new speed rand(30, 60) over 0.4 s (the pop-out speed is kept until then)
			sp_rt = minf(sp_rt + dt, sp_dur)
			speed = lerpf(sp_from, sp_to, sp_rt / sp_dur) if sp_dur > 0.0 else sp_to
			if sp_rt >= sp_dur:
				sp_t += dt
				if sp_t >= 1.0:
					sp_from = speed
					sp_to = rng.randf_range(30.0, 60.0)
					sp_dur = 0.4
					sp_rt = 0.0
					sp_t = 0.0
					_face()
			path += dir * speed * dt
			# bob records: amplitude rand(30, 50) px and rate rand(60, 120 deg)/s, each over 0.8 s, re-rolled every 1.6 s once both have finished
			amp_rec[2] = minf(amp_rec[2] + dt, amp_rec[3])
			if amp_rec[3] > 0.0:
				bob_amp = lerpf(amp_rec[0], amp_rec[1], amp_rec[2] / amp_rec[3])
			rate_rec[2] = minf(rate_rec[2] + dt, rate_rec[3])
			if rate_rec[3] > 0.0:
				bob_rate = lerpf(rate_rec[0], rate_rec[1], rate_rec[2] / rate_rec[3])
			bob_ph = fposmod(bob_ph + bob_rate * dt, TAU)
			if amp_rec[2] >= amp_rec[3] and rate_rec[2] >= rate_rec[3]:
				bob_t += dt
				if bob_t >= 1.6:   # DAT_821ca718
					amp_rec = [bob_amp, rng.randf_range(30.0, 50.0), 0.0, 0.8]
					rate_rec = [bob_rate, deg_to_rad(rng.randf_range(60.0, 120.0)), 0.0, 0.8]
					bob_t = 0.0
	position = path + Vector2(0, sin(bob_ph) * bob_amp * wob) if state == 2 else path
	_place()

func _face() -> void:
	if target != null:
		var tp: Vector2 = target.target_point() if target.has_method("target_point") else target.position
		mirror = tp.x >= position.x

func explode() -> void:
	if dead:
		return
	dead = true
	harmful = false
	SePlayer.enemy_play_cue(self, SE_EXPLODE, position)   # 0x82599310(0x1a)
	if get_parent() != null:
		PuppetFx.doll_fire(get_parent(), position)   # 0x824bad00
	visible = false
	queue_free()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824baad8): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)
