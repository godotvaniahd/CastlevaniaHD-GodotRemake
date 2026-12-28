# Dracula form 2 (class `x1dr01`, the beast; ctor 0x82279b68, vtable 0x821e22e0; docs/enemies/x1dr01.md, RE pass 2 2026-11-09 Opus). Built 2026-11-10 (Sonnet).
# Think 0x8227b2e8 over S0 idle 0x8227b9a0, S1 leap 0x8227be58, S2 turn 0x8227c538, S3 cast fireball 0x8227c708, S4 big leap 0x8227c928, S5 beam 0x8227d348, S6 ghost heads 0x8227dcc0,
# S7 death 0x8227de50; picker 0x8227e198, choose 0x822808f8. P = the hip pivot (feet = P + 70). Art faces left (flip 0), mirrored about P when facing right (as form 1, INFERRED).
# Borrowed objects: Gergoth's beam (EnemyGergothBeam, power ATK x 1.5), Gergoth dust (GergothDust), the Dullahan ghost head (EnemyGhostChaser), Final Guard's flame chain (FinalGuardShot via
# DraculaCastFireball), the afterimage object (AfterimageTrail). Every hit box = 0x40000009 (hurt + contact). INFERRED stand-ins: (the morph is built to RE pass 5: DraculaMorphGrid)
# the beam's charge effect and its stop call (the borrowed beam fades on its own timeline), the second boss track (0x82599f08(1) not wired), arena x constants (200 / 450 / 320) as read.
class_name DraculaForm2 extends EnemyBase

signal boss_music_extra   # S7 sub 3: 0x82599f08(1) switches to the stage record's third cue (00_08 BGM_3_B3)

enum {S_IDLE, S_LEAP, S_TURN, S_CAST, S_BIG, S_BEAM, S_GHOST, S_DEATH}

const SE_HENSIN := 0x164
const SE_RAY := 0x165
const GHOST_OFF := 30.0
const FEET := 70.0

var players: Array = []
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()

var sub := 0
var t := 0.0
var aclock := 0.0
var busy := false
var phase := 0                  # picker phase +0xf3b0
var clock_a := 0.0
var clock_b := 0.0
var last1 := -1                 # +0xf4b0 / b4
var last2 := -1
var room0 := 0
var row_t := 5.0               # +0xf434 (ctor 5): the pillar row timer with 2+ players
var latch_row := false         # +0xf43b
var landed_flag := false
var landing_anim := false
var ray_t := 0.0
var counter := 0
var latch_cast := false
var latch_ray := false
var latch_ghost := false
var beam: EnemyGergothBeam = null
var trail: AfterimageTrail = null
var part1: DeathPart = null     # cast effect (anim 12)
var part0: DeathPart = null     # frame 7 hover pose
var m_grid: DraculaMorphGrid = null   # frame part [1] (x1dr01 frame 13) as the moved vertex grid (RE pass 5)
var m_new: DeathPart = null     # frame part [2] (dra3 frame 53)
var m_glow: DeathPart = null
var voice_t := 0.0
var morph_on := false
var morph_k := 0.0
var glow_clock := 0.0
var glow_base := 0.0
var handover := false
var ghosts: Array = []

func _init() -> void:
	art_dir = -1
	boss = true
	exe_terrain = EnemyTerrain.new()   # BT-6: the base terrain step (EnemyBase._terrain_frame); the exe point P = the position (the hip pivot)

func _pivot_x() -> float:
	return 0.0

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	sf = DraculaFx.frames2()
	spr.sprite_frames = sf
	spr.material = DraculaFx.mat2()
	spr.animation_finished.connect(_cycle)
	spr.animation_looped.connect(_cycle)
	trail = AfterimageTrail.new()
	trail.z_index = -1
	add_child(trail)
	trail.setup(sf, 1, DraculaFx.mat2())
	part1 = DeathPart.make(sf, DraculaFx.mat2(), 1.0, 2)
	add_child(part1)
	part0 = DeathPart.make(sf, DraculaFx.mat2(), 1.0, 1)
	add_child(part0)
	part0.show_frame(7)
	m_new = DeathPart.make(DraculaFx.frames3(), DraculaFx.mat3(), 0.0, 3)
	add_child(m_new)
	m_new.show_frame(53)
	m_glow = DeathPart.make(DraculaFx.frames3(), DraculaFx.mat3(), 0.0, 4)
	m_glow.material = DraculaFx.const_material(DraculaFx.mat3())   # constcolor + additive
	add_child(m_glow)
	m_glow.show_frame(53)

func _cycle() -> void:
	busy = false

func _se(id: int) -> void:
	SePlayer.play(id, position)

func _cue(c: String) -> void:
	SePlayer.play_cue(c, position)

func _plist() -> Array:
	var out := []
	for p in (players if not players.is_empty() else ([target] if target != null else [])):
		if is_instance_valid(p):
			out.append(p)
	return out

func _tpt() -> Vector2:
	if target != null and is_instance_valid(target):
		return _pt_of(target)
	return position

func _room(p: Vector2) -> int:
	return int(room_at.call(p)) if room_at.is_valid() else 0

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and bool(is_solid.call(p))

func _d() -> float:
	return 1.0 if facing > 0 else -1.0

func _anim(n: int, loop := false, force := false) -> void:
	var an := "a%03d" % n
	if not force and spr.animation == an and spr.is_playing():
		return
	sf.set_animation_loop(an, loop)
	spr.speed_scale = 1.0
	busy = true
	aclock = 0.0
	spr.play(an)
	_place_sprite()
	if trail.shown:
		trail.set_anim(n)

func _floor_dist() -> float:   # px from the feet to the floor (256 = none)
	for i in 256:
		if _solid(position + Vector2(0, FEET + i)):
			return float(i)
	return 256.0

func _wall_dist(from: Vector2, s: float) -> float:   # tile ray 2048 px (0x823c37d0 mode 3); 2048 = no wall
	if hit != null:
		var o := Vector2(int(from.x), int(from.y))
		var h := hit.ray_cast(o, o + Vector2(s * 2048.0, 0), 3, true)
		if h == Vector2.INF:
			return 2048.0
		var edge := hit.edge_r(int(h.x), int(h.y), true) if s > 0.0 else hit.edge_l(int(h.x), int(h.y), true)
		return absf(h.x + edge - from.x)
	var x := 0.0
	while x < 2048.0:
		if _solid(from + Vector2(s * x, 0)):
			return x
		x += 4.0
	return 2048.0

func _snap(off: float) -> void:
	for i in 256:
		if _solid(position + Vector2(0, i)):
			position.y = position.y + i - off
			return

func _init_state() -> void:   # 0x8227a778
	_anim(0, true, true)
	state = S_IDLE
	sub = 0
	_snap(FEET)
	room0 = _room(position)
	part1.visible = false
	part0.visible = false
	if m_grid != null:
		m_grid.clear()
	m_new.visible = false
	m_glow.visible = false

func activate() -> void:
	active = true
	visible = true

# Init 0x8227a778: floor probe (0, 70), wall probes (48, 0) (48, 16) (48, -16); +0x11d = 1 (host gravity; S5 switches it off / on).
func _register_probes() -> void:
	exe_terrain.clear()
	exe_terrain.gravity_on = true
	exe_terrain.add_foot(Vector2(0.0, FEET))
	for wy in [0.0, 16.0, -16.0]:
		exe_terrain.add_wall(Vector2(48.0, wy))

func start_from(pos: Vector2, face: int) -> void:   # 0x8227a110
	position = pos
	facing = 1 if face > 0 else -1
	visible = true
	spr.visible = true
	_snap(FEET)
	_register_probes()
	room0 = _room(position)

func _to(s: int) -> void:   # 0x82279ff0
	state = s
	sub = 0
	t = 0.0

# ---- picker 0x8227e198 / choose 0x822808f8
func _roll() -> int:
	return rng.randi() % 10

func choose(dist: float) -> int:
	var r := _roll()
	var x := position.x
	var pick := 4
	if x <= 200.0 or x >= 450.0:
		if dist > 192.0:
			pick = 3 if r < 3 else (6 if r < 6 else 4)
		else:
			pick = 1 if (dist > 128.0 and r < 5) else 4
	elif absf(x - 320.0) < 32.0:
		pick = 5 if r < 7 else (6 if r == 7 else 3)
	else:
		var dr := _wall_dist(position + Vector2(0, -64), 1.0)
		var dl := _wall_dist(position + Vector2(0, -64), -1.0)
		var mid := absf(x - 320.0)
		if facing > 0 and dr > dl:
			if mid >= 64.0:
				pick = 6 if r < 3 else (3 if r < 6 else 1)
			else:
				pick = 5 if r < 2 else (6 if r < 5 else (3 if r < 8 else 1))
		elif facing < 0 and dl > dr:
			if mid >= 64.0:
				pick = 3 if r < 3 else (6 if r < 6 else 1)
			else:
				pick = 5 if r < 2 else (3 if r < 5 else (6 if r < 8 else 1))
		else:
			pick = 4
	if pick == last1 and (pick == 3 or pick == 6):   # repeat rule
		var r2 := _roll()
		if r2 < 5:
			pick = 6 if pick == 3 else 3
		else:
			pick = 4 if r2 < 8 else 1
	last2 = last1
	last1 = pick
	return pick

func _in_room(p: Vector2) -> bool:
	return not room_at.is_valid() or _room(p) == room0

func _picker(dt: float) -> void:
	match phase:
		0:
			clock_a += dt
			clock_b += dt
			if clock_a > 1.0:
				clock_a = 0.0
				phase = 1
			if clock_b > 2.5:
				phase = 2
		1:
			clock_b += dt
			var dx := _tpt().x - position.x
			if (_d() > 0.0 and dx < 0.0) or (_d() < 0.0 and dx > 0.0):
				_to(S_TURN)
				phase = 0
			else:
				phase = 2 if _in_room(_tpt()) else 0
		2:
			_to(choose((_tpt() - position).length()))
			phase = 0
			clock_b = 0.0

func _think(dt: float) -> void:
	aclock += dt
	match state:
		S_IDLE: _s_idle(dt)
		S_LEAP: _s_leap(dt)
		S_TURN: _s_turn(dt)
		S_CAST: _s_cast(dt)
		S_BIG: _s_big(dt)
		S_BEAM: _s_beam(dt)
		S_GHOST: _s_ghost(dt)
		S_DEATH: _s_death(dt)
	_row_clock(dt)
	if beam != null and is_instance_valid(beam):
		beam.position = position + Vector2(30.0 * _d(), 0.0)
	_aux()
	_trail_record()
	_morph_update(dt)

func _trail_record() -> void:
	if trail.shown:
		trail.record(global_position, facing != art_dir, 0.0)

func _s_idle(dt: float) -> void:
	_anim(0, true)
	vel.x = 0.0
	_picker(dt)

# ---- S1 leap at the player
func _land_check(near: float) -> void:   # shared air logic of S1 / S4
	if vel.y > 0.0 and not landing_anim and _floor_dist() < near:
		landing_anim = true
		_anim(2, false, true)
	if vel.x != 0.0:
		var s := 1.0 if vel.x > 0.0 else -1.0
		for i in 32:
			if _solid(position + Vector2(48.0 * s + s * i, 0.0)):
				vel.x = 0.0
				break
	if landing_anim and _floor_dist() < 16.0 and vel.y >= 0.0:
		landed_flag = true
		vel.y = 0.0
		vel.x = 0.0
		_snap(FEET)
		_dust3(position + Vector2(0, FEET))
		_cue("SE_BS_GEGOS_FOOT")
		trail.stop()

func _s_leap(dt: float) -> void:
	match sub:
		0:
			_anim(1, false, true)
			vel.x = 0.0
			sub = 1
		1:
			if aclock > 0.5:
				var dx := clampf(_tpt().x - position.x, -192.0, 192.0)
				vel = Vector2(rng.randf_range(0.5, 1.0) * dx, -300.0)
				trail.start(0.25, 1.0, 0.05)
				trail.set_anim(1)
				_cue("SE_BS_GEGOS_JUMP")
				landing_anim = false
				landed_flag = false
				sub = 2
		2:
			_land_check(128.0)
			if landed_flag and not busy:
				_to(S_IDLE)
				phase = 0

# ---- S2 turn
func _s_turn(_dt: float) -> void:
	if sub == 0:
		_anim(9, false, true)
		sub = 1
	elif aclock > 1.25:
		facing = -facing if facing != 0 else 1
		_anim(0, true, true)
		_to(S_IDLE)

# ---- S3 cast fireball
func _s_cast(dt: float) -> void:
	match sub:
		0:
			_anim(7, false, true)
			sub = 1
		1:
			if not busy:
				part1.visible = true
				part1.mirror = facing != art_dir
				part1.play_anim(12, false, true)
				sub = 2
		2:
			if not part1.busy:
				latch_cast = true
				part1.visible = false
				t = 0.0
				sub = 3
		3:
			t += dt
			if t > 3.0:
				_to(S_IDLE)

# ---- S4 big leap
func _s_big(dt: float) -> void:
	match sub:
		0:
			_anim(10, false, true)
			sub = 1
		1:
			if not busy:
				_anim(11, false, true)
				sub = 2
		2:
			if aclock > 0.25:
				var dr := _wall_dist(position + Vector2(0, -128), 1.0)
				var dl := _wall_dist(position + Vector2(0, -128), -1.0)
				dr = 0.0 if dr >= 2048.0 else dr
				dl = 0.0 if dl >= 2048.0 else dl
				var s := 1.0 if dr > dl else -1.0
				var far := maxf(dr, dl)
				vel = Vector2(s * minf((far - 32.0) * 0.5, 192.0), -400.0)
				_cue("SE_BS_GEGOS_JUMP")
				trail.start(0.25, 1.0, 0.05)
				trail.set_anim(11)
				ray_t = 0.0
				landing_anim = false
				landed_flag = false
				sub = 3
		3:
			ray_t += dt
			if ray_t > 0.2125 and not landing_anim:
				ray_t = 0.0
				latch_ray = true
			_land_check(160.0)
			if landed_flag and not busy:
				_to(S_IDLE)
				phase = 0

# ---- S5 beam
func _s_beam(dt: float) -> void:
	match sub:
		0:
			_anim(7, false, true)
			sub = 1
		1:
			if not busy:
				_charge_beam()
				_cue("SE_BS_GEGOS_VACUUM")
				t = 0.0
				sub = 2
		2:
			t += dt
			if t > 2.5:
				_fire_beam()
				spr.visible = false
				part0.visible = true
				part0.mirror = facing == art_dir   # the hover pose (frame 7) is drawn facing right: seen in the render, INFERRED
				exe_terrain.gravity_on = true
				vel = Vector2(-200.0 * _d(), -200.0)
				t = 0.0
				sub = 3
		3:
			t += dt
			if vel.y > 0.0 and exe_terrain.gravity_on:
				exe_terrain.gravity_on = false
				vel.y = 0.0
			if not exe_terrain.gravity_on:
				vel.x = move_toward(vel.x, 0.0, 150.0 * dt)
			if t > 2.0:
				if beam != null and is_instance_valid(beam):
					beam.stop()   # 0x824e16e0 at 2.0 s (RE pass 7 B): the 1.0 s fade; cancel only on death / removal (the beam keeps following until it ends)
				exe_terrain.gravity_on = true
				spr.visible = true
				part0.visible = false
				_anim(2, false, true)
				vel = Vector2.ZERO
				_dust3(position + Vector2(0, FEET))
				sub = 4
		4:
			if not busy:
				_to(S_IDLE)
				phase = 0

# Sub 1 end (0x8227d348, listing 0x8227da20..0x8227dc50): the beam gets +0x164 = 2 facing right / 0 facing left, aim normalize(d, 0.5),
# origin and charge point P + (30 d, 0), start 0x824e1558 (the charge effect); +0x189 = 0 from Load: no charge strip.
func _charge_beam() -> void:
	if beam != null and is_instance_valid(beam):
		beam.cancel()
	var b := EnemyGergothBeam.new()
	b.position = position + Vector2(30.0 * _d(), 0.0)
	b.dir = Vector2(_d(), 0.5).normalized()
	b.k = 1 if _d() > 0.0 else -1
	b.atk = atk * 1.5
	b.hold_t = -1.0   # no owner stop timer in the beam: S5 sub 3 calls stop() 2.0 s after the shot (the beam's own hold is 5.0 s)
	b.is_solid = is_solid
	beam = b
	_spawn(b)
	b.start_charge()

# Sub 2 at 2.5 s: flags 0x40000001, fire 0x824e1620.
func _fire_beam() -> void:
	if beam == null or not is_instance_valid(beam) or beam.dead:
		_charge_beam()
	beam.flags = 0x40000001
	beam.fire()

# ---- S6 ghost heads
func _s_ghost(dt: float) -> void:
	match sub:
		0:
			_anim(7, false, true)
			sub = 1
		1:
			if not busy:
				counter = 0
				t = 0.0
				sub = 2
		2:
			t += dt
			if t > (0.5 if hard else 0.75):
				t = 0.0
				latch_ghost = true
				counter += 1
				if counter >= 5:
					t = 0.0
					sub = 3
		3:
			t += dt
			if t > 1.0:
				_to(S_IDLE)

func _spawn(n: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(n)
	elif get_parent() != null:
		get_parent().add_child(n)

# With 2+ players, every 5 s: does anybody stand in the side room at (700, 450)? Then a row of fire pillars goes in there (0x8227b2e8 end -> 0x822811e8). Never alone.
const ROW_ROOM := Vector2(700, 450)
const ROW_AT := Vector2(620, 450)   # 0x8291f6f4 (static init 0x827d43a8)
func _row_clock(dt: float) -> void:
	var ps := _plist().filter(func(p): return is_instance_valid(p))
	if ps.size() < 2 or state == S_DEATH or not room_at.is_valid():
		return
	row_t -= dt
	if row_t > 0.0:
		return
	row_t = 5.0
	for p: Node2D in ps:
		if _room(player_room_point(p)) == _room(ROW_ROOM):
			latch_row = true

func _aux() -> void:
	var d := _d()
	if latch_cast:
		latch_cast = false
		var f := DraculaCastFireball.new()
		f.boss = self
		f.position = position + Vector2(30.0 * d, 0.0)
		f.kind = 2 if facing > 0 else 0
		f.dirv = Vector2(d, 1.0)
		f.atk = atk * 1.25
		f.is_solid = is_solid
		f.spawn_shot = spawn_shot
		_spawn(f)
	if latch_ray:
		latch_ray = false
		_se(SE_RAY)
		for dx in [0.0, 64.0, -64.0]:
			var r := DraculaRay.new()
			r.boss = self
			r.position = position + Vector2(dx, FEET)
			r.atk = atk
			r.is_solid = is_solid
			_spawn(r)
	if latch_row:
		latch_row = false
		var c := DraculaPillarCtl.new()
		c.boss = self
		c.base = ROW_AT
		c.type = 3
		c.atk = atk * 1.25
		c.is_solid = is_solid
		c.room_at = room_at
		c.spawn_shot = spawn_shot
		_spawn(c)
	if latch_ghost:
		latch_ghost = false
		var cb := func() -> Array: return _plist()
		var g := EnemyGhostChaser.launch(position + Vector2(GHOST_OFF * d, 0.0), facing, atk, cb)
		g.is_solid = is_solid
		CharlotteBound.tag(g, self)   # BS-C2: Ghost Chaser 1882
		ghosts.append(g)
		_spawn(g)

func _dust3(at: Vector2) -> void:   # 0x8227e518: three puffs of the Gergoth dust call
	var b := rng.randf_range(1.0, 2.0)
	var e := rng.randf_range(2.0, 3.0)
	var vy := rng.randf_range(-60.0, -30.0)
	var vx := rng.randf_range(0.0, 30.0)
	var sp := rng.randf_range(-PI / 100.0, PI / 100.0)
	var x := at.x
	for i in 3:
		if i == 1:
			x += 16.0
		elif i == 2:
			x -= 16.0
			vx = -vx
		var d := GergothDust.spawn(get_parent(), Vector2(x, at.y), Vector2(vx, vy), b, e, sp)
		if d != null:
			d.z_index = DrawOrder.EFFECT_ORTHO + 1   # no vt+0x38(5) here: the effect base's layer 3, behind Gergoth's layer 5

# ---- S7 death / transformation
func _s_death(dt: float) -> void:
	match sub:
		0:
			_anim(8, false, true)
			if beam != null and is_instance_valid(beam):
				beam.cancel()
			beam = null
			SePlayer.play_cue("VX_DRA_CHANGE2")   # 0x82599468: no point, full level everywhere
			voice_t = 4.14
			exe_terrain.gravity_on = false
			vel = Vector2.ZERO
			sub = 1
		1:
			voice_t -= dt
			if voice_t <= 0.0:
				SePlayer.play_cue("VX_DRA_CHANGE4")   # 0x82599468
				voice_t = 3.37
				sub = 2
		2:
			voice_t -= dt
			if aclock > 0.3:
				spr.pause()
				spr.visible = false
				_prepare_morph()
				glow_base = 0.0
				handover = false
				sub = 3
		3:
			voice_t -= dt
			if voice_t <= 0.0:
				morph_on = true
				morph_k = 0.0
				glow_clock = 0.0
				_se(SE_HENSIN)
				boss_music_extra.emit()
				sub = 4
		4:
			morph_k = minf(morph_k + 0.5 * dt, 1.0)
			if morph_k >= 1.0:
				sub = 5

func _on_death() -> void:   # 0x8227b8b0
	vel.x = 0.0
	part1.visible = false
	state = S_DEATH
	sub = 0
	trail.stop()

# morph 0x8227e6c8: the Bezier vertex grid of part [1] + snapshots (DraculaMorphGrid form-2 rules), part [2] additive, constcolor glow (offset + 5), compounding handover fade (RE pass 5)
func _prepare_morph() -> void:
	if m_grid != null:
		m_grid.queue_free()
	m_grid = DraculaMorphGrid.new()
	add_child(m_grid)
	m_grid.setup(sf, 13, DraculaFx.frames3(), 53, facing != art_dir, true, DraculaFx.mat2_add())
	m_new.visible = true
	m_new.mirror = facing != art_dir
	m_new.alpha = 0.0
	m_new.material = DraculaFx.mat3_add()
	m_glow.visible = false

## Rebuild even on a late first packet. Only the host advances the glow clock.
func net_morph(shown: bool, on: bool, k: float, glow: float) -> void:
	morph_on = on
	if not shown:
		if m_grid != null and m_grid.active:
			m_grid.clear()
		m_new.visible = false
		m_glow.visible = false
		return
	if not m_new.visible or m_grid == null:
		_prepare_morph()
	morph_k = k
	glow_base = glow
	handover = false
	m_glow.visible = k > 0.75 and glow > 0.0
	_morph_update(0.0)

func _morph_update(dt: float) -> void:
	if not morph_on or handover:
		return
	var k := morph_k
	if k < 1.0:
		m_grid.update(k, float(facing))
		var s := 0.75 + 0.25 * k * k
		m_new.alpha = k * k
		m_new.scale = Vector2.ONE * s
		m_new.extra = Vector2(0.0, (1.0 - s) * 50.0 + 5.0)
		if k > 0.75:
			m_glow.visible = true
			m_glow.scale = Vector2.ONE * (4.0 - 12.0 * (k - 0.75))
			glow_base = float(int(32.0 if k <= 0.9 else (k - 0.9) * 96.0 + 32.0))   # the short +0xf42c
			m_glow.alpha = glow_base / 255.0
			m_glow.extra = Vector2(0.0, 5.0)
	else:
		if m_grid != null:
			m_grid.clear()
		m_new.material = DraculaFx.mat3()
		m_new.alpha = 1.0
		m_new.scale = Vector2.ONE
		m_new.extra = Vector2(0.0, 5.0)
		if not puppet:
			glow_clock += dt
			glow_base = float(int((2.0 - glow_clock) * 0.5 * glow_base))   # compounding, truncated (~23 updates from 40)
		m_glow.scale = Vector2.ONE
		m_glow.extra = Vector2(0.0, 5.0)
		m_glow.alpha = maxf(glow_base, 0.0) / 255.0
		if glow_base <= 0.0:
			handover = true
			m_glow.visible = false
	m_new.place()
	m_glow.place()

func finish_handover() -> void:
	m_new.visible = false
	if m_grid != null:
		m_grid.clear()
	m_glow.visible = false
	visible = false
	active = false
	removed = true

# boxes: every OPD box of the shown body = 0x40000009
func _shown() -> bool:
	return active and spr.visible and not morph_on and state != S_DEATH

func hurt_boxes() -> Array:
	return boxes() if _shown() else []

func contact_boxes() -> Array:
	return boxes() if _shown() else []

func hittable() -> bool:
	return state != S_DEATH or hp > 0.0

func _exit_tree() -> void:
	removed = true
	for g in ghosts:
		if is_instance_valid(g):
			g.queue_free()
	if beam != null and is_instance_valid(beam):
		beam.cancel()
