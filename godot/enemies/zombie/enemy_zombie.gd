# Zombie ("zombi") per docs/ENEMY_AI.md "Zombie". States: 4 hidden, 0 rise, 1 rising, 2 walk, 3 sink, 5 death.
# OPD anims: 0 deru, 1 aruki, 2 kaeru. Stage hooks (optional Callables): floor_below(pos, len) -> bool, room_at(pos) -> int.
class_name EnemyZombie extends EnemyBase
const S_RISE := 0
const S_RISING := 1
const S_WALK := 2
const S_SINK := 3
const S_HIDDEN := 4
const S_DEAD := 5
const WALK_SPEED := 30.0        # px/s (hard 45, anim x1.5)
const WALK_MAX := 10.0          # s before sinking
const EDGE_AHEAD := 16.0        # px, times the facing, on BOTH axes (0x8236ef2c): to the right it looks 16..32 px under the feet, to the left 16 px above..the feet row
const EDGE_DEPTH := 16.0        # px

var timer := 0.0
var walk_t := 0.0
var rise_room := -1
var floor_below: Callable = Callable()
var room_at: Callable = Callable()
var fade := 0.0
# Death (OnDeath 0x8236f458 + Think state 5, read 2026-11-15): frame 16 "sini", 7 parts flung / dropped by 0x82247d00 and moved by the part integrator 0x82247fd0
# (gravity +0xf354 = 400, restitution 0.1). Mode by the hit contact point (+0x1bc / +0x1c0, 0x823c70a8): LOW = position.y - 20 < contact y.
const DIE_FRAME := 16
const DIE_PARTS := [[-12, -34, 16, 8], [-11, -42, 16, 8], [-3, -37, 8, 16], [-16, -24, 24, 24], [-10, -38, 16, 16], [-5, -24, 16, 24], [6, -6, 8, 8]]   # [ox, oy, w, h] in OPD part order
const DIE_GRAVITY := 400.0      # 0x821eb7e0
const DIE_REST := 0.1           # 0x821037d8
const LOW_DY := -20.0           # 0x821f8b00 (4 lanes)
var parts: Array = []           # [sprite, velocity, spin (Godot), alpha, fade step, integrator delay, contact count]
var die_wait := 0.0             # +0xf410 = 1.0: part 3 waits while it runs down (only part 3's turn counts it)
var _hit_dir := Vector2.ZERO    # +0x1b4
var _hit_power := 0.0           # +0x1cc
var _hit_point := Vector2.INF   # +0x1bc / +0x1c0
# Zone walk rect +0xf388..+0xf394 (x0, y0, x1, y1), checked when +0xf384 is set (spawned by a zone, 0x8236ed30): the zombie stays while
# x0 < x < x1 and y0 - 16 < y < y1 + 16 (0x8224fb40, strict).
var has_zone := false
var zone_rect := Rect2()
const ZONE_MARGIN := 16.0

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-2: the base terrain step (EnemyBase._terrain_frame); the exe point is the feet (pivot (0, 0))

func _init_state() -> void:   # Init 0x8236e790: 0x82243b08(this, 8) probes, state 4, wait rand(1,20)*0.1 s
	register_frame_box(8)
	state = S_HIDDEN
	timer = rng.randi_range(1, 19) * 0.1
	visible = false

func _in_zone() -> bool:
	return position.x > zone_rect.position.x and position.x < zone_rect.end.x \
		and position.y > zone_rect.position.y - ZONE_MARGIN and position.y < zone_rect.end.y + ZONE_MARGIN

func _room(p: Vector2) -> int:
	return room_at.call(p) if room_at.is_valid() else 0

func _think(dt: float) -> void:
	match state:
		S_HIDDEN:
			timer -= dt
			if timer <= 0.0:
				hp = max_hp
				visible = true
				state = S_RISE
		S_RISE:
			rise_room = _room(position + Vector2(0, -16))
			play(0, false)
			if target:
				facing = 1 if target.position.x >= position.x else -1
			vel = Vector2.ZERO
			state = S_RISING
			SePlayer.play_cue("SE_EN_ZOMBI_COME", position)   # Think 0x8236f400 (enemies/SOUNDS.md)
			if randf() < 0.5: SePlayer.play_cue("VX_ZONBIE_COME", position)   # 0x8236f42c, 50 %
		S_RISING:
			if anim_finished():
				play(1, true, 1.5 if hard else 1.0)
				vel.x = (45.0 if hard else WALK_SPEED) * facing
				walk_t = 0.0
				state = S_WALK
		S_WALK:
			walk_t += dt
			var sink := walk_t > WALK_MAX
			# 0x8236ed0c: the flags of the base collision 0x82243ea8: +0x114 only a side foot has ground, +0x124 on a slope, +0x115 the step in x was cut
			if exe_terrain.edge or exe_terrain.slope or exe_terrain.wall_hit:
				sink = true
			if has_zone and not _in_zone():
				sink = true
			if _room(position) != rise_room:
				sink = true
			if floor_below.is_valid() and not floor_below.call(position + Vector2.ONE * EDGE_AHEAD * facing, EDGE_DEPTH):
				sink = true
			if sink:
				play(2, false)
				vel = Vector2.ZERO
				state = S_SINK
		S_SINK:
			if anim_finished():
				visible = false
				position = spawn_pos
				timer = rng.randi_range(1, 9) * 0.1
				state = S_HIDDEN
		S_DEAD:
			_dying(dt)

# 0x82246df0: +0x1b4 = unit(region vector) or unit(victim - attacker centre), +0x1cc = attacker knock speed, +0x1bc / +0x1c0 = the contact point 0x823c70a8
# (weighted by the two regions' half diagonals; here the midpoint of the attacker and hurt-box centres, the attacker's size is not handed over).
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	var hb := hurt_boxes()
	var vc: Vector2 = hb[0].get_center() if not hb.is_empty() else position + Vector2(0, -20)
	if hit_from != Vector2.INF or hit_vec != Vector2.ZERO:
		var src := hit_from if hit_from != Vector2.INF else vc
		_hit_dir = hit_vec.normalized() if hit_vec != Vector2.ZERO else (vc - src).normalized()
		_hit_power = maxf(hit_knock, 0.0)
		_hit_point = (vc + src) * 0.5
	elif target != null and is_instance_valid(target):
		_hit_dir = (position - target.position).normalized()
		_hit_power = 0.0
		_hit_point = vc
	return super(power, flags, dragon_helm, berserker)

func _rand_sign() -> float:   # rand(0, 10) < 5 -> -1
	return -1.0 if rng.randi_range(0, 9) < 5 else 1.0

# Velocity along +0x1b4: +0x1cc == 0 -> turn frand(0.26, 0.52), or frand(-0.52, 0.26) when x > 0 (the exe's own bounds), speed frand(25, 50);
# else turn frand(0.26, 0.52) x k (negated when x > 0, k = 0.5 when y > 0), speed +0x1cc x frand(lo, 1.2).
func _fling_v(u: Vector2, lo: float) -> Vector2:
	if _hit_power == 0.0:
		var t0 := rng.randf_range(-0.52, 0.26) if u.x > 0.0 else rng.randf_range(0.26, 0.52)
		return u.rotated(t0) * rng.randf_range(25.0, 50.0)
	var k := 0.5 if u.y > 0.0 else 1.0
	var t := rng.randf_range(-0.52 * k, -0.26 * k) if u.x > 0.0 else rng.randf_range(0.26 * k, 0.52 * k)
	return u.rotated(t) * _hit_power * rng.randf_range(lo, 1.2)

func _on_death() -> void:   # OnDeath 0x8236f458
	vel = Vector2.ZERO
	state = S_DEAD
	SePlayer.play_cue("SE_EN_ZOMBI_OUT", position)   # 0x8236ff10
	if rng.randi_range(0, 9) > 4:   # 0x8236ff20: rand(0, 10) > 4 = 50 %, skipped while the rise voice handle +0xf3bc still plays (not tracked here)
		SePlayer.play_cue("VX_ZONBIE_OUT", position)
	_clear_parts()
	spr.visible = false
	die_wait = 1.0
	if sf == null or not sf.has_meta("frames"):
		return
	var f = sf.get_meta("frames")[DIE_FRAME]
	var tex := OpdLoader.held("%s/frames/%03d.png" % [asset_dir, DIE_FRAME]) as Texture2D
	if tex == null:
		return
	var mirror := facing != art_dir
	var u := _hit_dir
	var low := _hit_point != Vector2.INF and position.y + LOW_DY < _hit_point.y
	for i in DIE_PARTS.size():
		var pd: Array = DIE_PARTS[i]
		var sp := Sprite2D.new()
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(pd[0] - f.ox, pd[1] - f.oy, pd[2], pd[3])
		sp.texture = at
		sp.material = spr.material
		sp.centered = true
		sp.flip_h = mirror
		sp.top_level = true
		sp.z_index = z_index
		var cx: float = pd[0] + pd[2] * 0.5
		if mirror:
			cx = 2.0 * _pivot_x() - cx
		add_child(sp)
		sp.global_position = to_global(Vector2(cx, pd[1] + pd[3] * 0.5) + origin_shift)
		var v := Vector2.ZERO
		var spin := 0.0
		var step := 2
		var delay := 0.0
		var odd := i == 3 or i == 5 or i == 6
		if low:
			if odd:   # 0x8236f994: spin +-pi, no velocity, integrator delay 1.0, fade step 2
				spin = PI * _rand_sign()
				delay = 1.0
			else:   # flung: spin frand(0.314, 4 pi), speed lo 0.5
				v = _fling_v(u, 0.5)
				spin = rng.randf_range(0.314159, 12.566371) * (1.0 if v.x > 0.0 else -1.0)   # exe negative when vx > 0; exe angle = -Godot rotation
				step = rng.randi_range(2, 4)
		else:
			if odd or u.y < 0.0:   # 0x8236faf4: flung, speed lo 0.8
				v = _fling_v(u, 0.8)
				spin = rng.randf_range(0.314159, 12.566371) * (1.0 if v.x > 0.0 else -1.0)
				step = rng.randi_range(2, 4)
			else:   # 0x8236fa9c: spin +-frand(pi / 2, 3 pi / 2), no velocity (it falls in place), fade step 2
				spin = rng.randf_range(PI * 0.5, PI * 1.5) * _rand_sign()
		parts.append([sp, v, spin, 255, step, delay, 0])

# Part integrator 0x82247fd0 (EnemyParts.step): delay > 0 -> only the delay runs; every contact counts +1 and runs the part hook vt+0xa4 0x823700a0.
func _integrate_parts(dt: float) -> void:
	for i in parts.size():
		var p: Array = parts[i]
		var sp: Sprite2D = p[0]
		if float(p[5]) > 0.0:
			p[5] = float(p[5]) - dt
			continue
		var r := EnemyParts.step(hit, sp.global_position, p[1], float(p[2]), DIE_REST, DIE_GRAVITY, dt)
		p[1] = r.vel
		p[2] = r.spin
		sp.global_position = r.pos
		sp.rotation = wrapf(sp.rotation + float(p[2]) * dt, -PI, PI)
		if r.contact:
			p[6] = int(p[6]) + 1
			_on_part_contact(i)

# Part hook vt+0xa4 0x823700a0 (CONFIRMED listing): parts 3, 5, 6 do nothing; every other part only at its first contact (count < 2): slot alpha +0x34 = 0 and
# the part alpha +0xf3c0 + 4 x index = 0, so it vanishes, and the additive p_com00 puff (anim 8, palette row 5, layer 5, 0.433 s, effect 0x82233840) appears at the
# slot point (the part sprite position).
func _on_part_contact(i: int) -> void:
	if i == 3 or i == 5 or i == 6:
		return
	var p: Array = parts[i]
	if int(p[6]) < 2:
		p[3] = 0
		(p[0] as Sprite2D).modulate.a = 0.0
		FxSprite.contact_puff(get_parent(), (p[0] as Sprite2D).global_position)

# Think state 5 (0x8236e9e0): part 3 waits while +0xf410 runs down (counted on its own turn only); every other part (and part 3 after) loses its fade step
# per update while alpha > 0; an update where no part faded ends the death (state 6, removed).
func _dying(dt: float) -> void:
	_integrate_parts(dt)
	var any := false
	for i in parts.size():
		var p: Array = parts[i]
		if i == 3 and die_wait > 0.0:
			die_wait -= dt
			continue
		if int(p[3]) > 0:
			p[3] = maxi(int(p[3]) - int(p[4]), 0)
			(p[0] as Sprite2D).modulate.a = float(p[3]) / 255.0
			any = true
	if not any:
		_clear_parts()
		removed = true
		visible = false

func _clear_parts() -> void:
	for p in parts:
		if is_instance_valid(p[0]):
			p[0].queue_free()
	parts.clear()

func _exit_tree() -> void:
	_clear_parts()

func _reset() -> void:
	_clear_parts()
	spr.visible = true
	_hit_point = Vector2.INF
	_hit_power = 0.0
	_hit_dir = Vector2.ZERO
	modulate.a = 1.0
	position = spawn_pos
	_init_state()

# 0x823700f0: only the walk and the sink use the shared box rule (hurt and contact); while he rises his box is 0x40000008 = he can be hit, touching him does no harm.
func contact_boxes() -> Array:
	return super.contact_boxes() if state == S_WALK or state == S_SINK else []
