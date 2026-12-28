# Lerajie ("snip0") per docs/enemies/snip0.md. Think 0x822e3fb8, state +0xf3a4 with a requested next state +0xf3a8 applied by 0x822e40b0.
# A rifleman: stands and turns now and then; once a player is within 384 px it faces them every second and either fires a ricochet shot
# (sight line, then a bullet along the bounced path) or, when the player is closer than 64 px, jumps back. A jump that meets a wall ends
# clinging to it; from the wall it fires again, or jumps off after 5 s without a target.
class_name EnemyLerajie extends EnemyBase

const S_IDLE := 0        # anim 0
const S_JUMP_FWD := 1    # anim 14 / 15
const S_JUMP_BACK := 2
const S_SHOOT := 3       # ground: anim 4 / 6 aim, +1 fire, 2 rest
const S_WALL := 4        # anim 12, no gravity
const S_WALL_SHOOT := 5  # anim 8 / 10 aim, +1 fire, 12 rest
const S_DEATH := 6
const S_GONE := 7

const AWARE_DIST := 384.0      # 0x821db650
const NEAR := 64.0             # 0x821d6c94: closer -> jump back
const TURN_BASE := 1.5         # 0x821c67c8 (+ frand(0, 1) after the first)
const TICK := 1.0              # 0x82102fdc
const JUMP_V := Vector2(150.0, -250.0)   # 0x821c4468, 0x821db648
const AIM_TIME := 0.85         # 0x821d8eb8
const LAND_DELAY := 0.04       # 0x821d5368: airborne this long before a landing counts
const WALL_GIVE_UP := 5        # 0x821d8700: unaware 1 s ticks on the wall, then jump off (y + 15)
const WALL_SNAP := 15.0        # 0x821f8a70
const WALL_PROBE_UP := 24.0    # 0x821cba90
const HEAD_PROBE := 51.0       # Init: (0, frame 0 box 0 top + 1) = -52 + 1
const FADE := 1.3333           # 0x828f6724: death darkening time
const RIFLE_LIFE := 0.44444    # 0x8292018c (static init: 1.3333 / 3)
const RIFLE_SPIN := 9.42478    # 0x82920190 (3 pi rad/s)
const RIFLE_V := Vector2(80.0, -150.0)   # state 6 entry: x away from the facing
const RIFLE_START := Vector2(10.0, -30.0) # state-6 entry: frame part vt+0x38((10 unmirrored / -10 mirrored, -30)) (0x82103b00 / 0x821c123c, 0x821d49a4); the +24 on the part-0 temp is a dead store (listing 2026-11-09)
const SMOKE_EVERY := 0.02      # 0x821c2cb4
const ASH_MAX := 240           # 0xf0
const ASH_COLS := 10
const ASH_ROWS := 24
# shot per aim anim (0x824f1b00): angle deg (0 = facing, + = down), muzzle offset (x by facing)
const SHOTS := {4: [330.0, Vector2(21, -41)], 6: [30.0, Vector2(21, -18)], 8: [45.0, Vector2(27, -7)], 10: [30.0, Vector2(38, -10)]}

var sub := 0                   # +0xf3ac
var turn_t := TURN_BASE        # +0xf3b8
var tick_t := TICK             # +0xf3bc
var count := 0.0               # +0xf3b0 (seconds unaware / aim timer / air time)
var aware := false             # +0xf3cc
var any_dir := false           # +0xf3cd: aware of a player behind too (idle only); ctor 0, the state 0 ENTRY sets 1 (not run at spawn)
var anim := 0                  # +0xf3d0
var shot: EnemyRicochetShot = null   # +0xf3e4
var spawn_shot: Callable = Callable()
var sounds: Array = []         # tests: cue names
var on_se: Callable = Callable()
var _air_t := 0.0
var _body_t := 0.0             # +0xf3c4: body darkening timer (1.3333 -> 0)
var _smoke_t := 0.0            # +0xf3c0
var _rifle_life := 0.0         # +0xf3c8
var _rifle_T := 0.0            # +0xf3b0 as the rifle's fall clock
var _rifle_v := Vector2.ZERO   # +0xf3d4 / +0xf3d8
var _rifle: Node2D = null      # the second sprite list +0xf8 (frame 30)
var _cells: Node2D = null      # the 240 ash cells
var _ash: Array = []           # +0xf3ec records
var _ash_made := 0             # +0xf3f8
var staged := false            # placed by StageObjects (first-frame exe drop there); tests drop it in Init
## frame pivot (0, 0): the set.dat point is the feet; Init 0x822e3d60 probes box 0 bottom - 1 -> EXE_DROP
func place_at(set_point: Vector2) -> void:
	position = set_point
	staged = true   # the stage runs the exe's first-frame drop (StageObjects.EXE_DROP)

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-3: the base terrain step (EnemyBase._terrain_frame); the exe point = the position (frame pivot (0, 0) = the feet)

# Init 0x822e3d60: plays anim +0xf3d0 (0), hides the rifle part, adds the head probe (0, box 0 top + 1) and the floor probe (0, box 0 bottom - 1)
# of frame 0 (box (-3, -52, 6, 52)), then the base first-frame drop 0x82240cb0 (100 px ray; StageObjects EXE_DROP "snip0" 0). The ctor state is
# state 0 with NO state entry run (request +0xf3a8 = -1): +0xf3cd = 0 (front-only awareness), clocks 1.0 / 1.5 from the ctor.
func _init_state() -> void:
	exe_terrain.clear()
	exe_terrain.add_head(Vector2(0.0, -HEAD_PROBE))   # inline head (0, box 0 top + 1)
	exe_terrain.add_foot(Vector2(0.0, -1.0))   # 0x82243ac0 (0, box 0 bottom - 1)
	if not staged:
		_snap_floor()
	state = S_IDLE
	sub = 0
	tick_t = TICK
	turn_t = TURN_BASE
	any_dir = false
	_play(0, true)

# The frame pivot is (0, 0) in every frame: the object point = the feet, and the exe flips the part about the pivot (x = 0), not the box centre.
func _pivot_x() -> float:
	return 0.0

func _cue(name: String) -> void:
	sounds.append(name)
	SePlayer.play_cue(name, position)   # cues by name; on_se only carries numeric ids

func _play(a: int, loop := false) -> void:
	anim = a
	play(a, loop)

func _enter(s: int) -> void:   # 0x822e40b0 (bdz switch)
	var prev := state
	state = s
	sub = 0
	vel = Vector2.ZERO
	exe_terrain.air_t = 0.0
	exe_terrain.gravity_on = s != S_WALL and s != S_WALL_SHOOT   # state entry 0x822e40b0: +0x11d = 1; the wall cling entries clear it
	match s:
		S_IDLE:
			tick_t = TICK
			turn_t = TURN_BASE
			any_dir = true
			_play(0, true)
		S_JUMP_FWD, S_JUMP_BACK:
			var away := -1.0 if s == S_JUMP_BACK else 1.0
			vel = Vector2(JUMP_V.x * float(facing) * away, JUMP_V.y)
			_air_t = 0.0
			_play(14)
			_cue("SE_EN_RERAIE_JUMP")
		S_SHOOT:
			count = AIM_TIME
			_play(4 if rng.randi() % 2 == 0 else 6)
		S_WALL:
			tick_t = TICK
			any_dir = false
			_play(12)
		S_WALL_SHOOT:
			count = AIM_TIME
			_play(8 if rng.randi() % 2 == 0 else 10)
		S_DEATH:   # 0x822e40b0 case 6 (listing 0x822e4330..0x822e4518)
			_cue("VX_RERAIE_OUT")
			_smoke_t = 0.0
			_rifle_life = RIFLE_LIFE
			_body_t = FADE
			_ash_made = 0
			# +0xf3b0 is NOT reset: the rifle's fall clock T goes on from the air time / idle count / aim timer the state had
			_rifle_T = _air_t if (prev == S_JUMP_FWD or prev == S_JUMP_BACK) else count
			_rifle_v = Vector2(-RIFLE_V.x * float(facing), RIFLE_V.y)   # thrown backwards
			_show_rifle()
			if prev == S_WALL or prev == S_WALL_SHOOT:
				sub = 4
				_play(16)
			else:
				sub = 5
				_play(17)

var room_at: Callable = Callable()

# Target point: 0x822e5c38 copies +0x60 / +0x64 (the player's body centre) to +0xf3dc / +0xf3e0 every frame; the facing / distance helper
# 0x822e4990 reads that copy.
func _tp() -> Vector2:
	return target.target_point() if target.has_method("target_point") else target.position

# 0x822e5c38, every frame: the target point within 384 px of part 0 and the room id at the point equal to the room id at part 0 + (0, -16)
# (0x821f89f0, y lane only; re-read 2026-10-31) is noticed; away from the idle stance only when in front (target to the right or level with
# it: only while facing right; to the left: only while facing left). A target point with both coordinates <= 1e-5 counts as none.
func _update_aware() -> void:
	aware = false
	if target == null:
		return
	var p := _tp()
	if p.x <= 0.00001 and p.y <= 0.00001:
		return
	if room_at.is_valid() and room_at.call(p) != room_at.call(position + Vector2(0, -16)):
		return
	var d := p - position
	if d.length() > AWARE_DIST:
		return
	if any_dir or (d.x >= 0.0 and facing == 1) or (d.x < 0.0 and facing == -1):
		aware = true

func _face_player() -> void:   # 0x822e4990: level with the player counts as to the right
	facing = 1 if _tp().x - position.x >= 0.0 else -1

# Driver 0x822e3e90: base driver, then while petrified the shot handle +0xf3e4 gets the release request 0x82487e28 (shot vt+0x5c: removed
# while still held) and is cleared.
func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if petrified and shot != null:
		if is_instance_valid(shot):
			shot.stop()
		shot = null

func _think(dt: float) -> void:
	if state == S_GONE:
		return
	_update_aware()
	match state:
		S_IDLE: _idle(dt)
		S_JUMP_FWD, S_JUMP_BACK: _air(dt)
		S_SHOOT, S_WALL_SHOOT: _shoot(dt)
		S_WALL:
			tick_t -= dt
			if tick_t < 0.0:
				_wall_tick()
		S_DEATH: _death(dt)

func _idle(dt: float) -> void:   # 0x822e4990
	turn_t -= dt
	tick_t -= dt
	if turn_t < 0.0:
		turn_t = rng.randf_range(0.0, 1.0) + TURN_BASE
		facing = -facing
	if tick_t < 0.0:
		tick_t = TICK
		if not aware:
			count += 1.0
			return
		_face_player()
		# distance = sqrt(dx^2 + dy^2) from the sprite part to the target, >= 64 shoots (CONFIRMED form; the part is taken as the position)
		_enter(S_SHOOT if (_tp() - position).length() >= NEAR else S_JUMP_BACK)

func _wall_tick() -> void:   # 0x822e4c78
	tick_t = TICK
	if aware:
		_enter(S_WALL_SHOOT)
		return
	count += 1.0
	if count > float(WALL_GIVE_UP):
		position.y += WALL_SNAP
		_enter(S_JUMP_FWD)

# 0x822e4d38: base gravity; anim 15 once falling; a wall on the moving side (two probes, at the feet and 24 px up) -> cling;
# on the ground after 0.04 s in the air -> SE_PL_LAND_1, idle.
func _air(dt: float) -> void:
	_air_t += dt
	if _wall_hit():   # 0x822e4f48 runs before the anim switch; the flip write faces away from the wall (CONFIRMED)
		facing = 1 if vel.x <= 0.0 else -1
		position.y -= WALL_SNAP
		_enter(S_WALL)
		count = 0.0
		return
	if anim == 14 and vel.y >= 0.0:
		_play(15)
	if not exe_terrain.in_air and _air_t > LAND_DELAY:   # +0x126 clear (0x82240348): on the ground after 0.04 s in the air
		_cue("SE_PL_LAND_1")
		_enter(S_IDLE)

# 0x822e4f48: two point probes on the part 0 point itself and 24 px above it (0x821cba90): the left-edge helper 0x823c2468 for vx <= 0, the
# right-edge helper 0x823c2720 otherwise (StageHit.edge_l / edge_r: cells with bit 2, not slopes); both must be non-zero. Without a StageHit
# (tests) any solid point counts.
func _wall_hit() -> bool:
	var a := position
	var b := position + Vector2(0, -WALL_PROBE_UP)
	if hit != null:
		if vel.x <= 0.0:
			return hit.edge_l(int(a.x), int(a.y), true) != 0 and hit.edge_l(int(b.x), int(b.y), true) != 0
		return hit.edge_r(int(a.x), int(a.y), true) != 0 and hit.edge_r(int(b.x), int(b.y), true) != 0
	return _solid(a) and _solid(b)

func _shoot(dt: float) -> void:   # 0x822e46d0
	match sub:
		0:   # the shot object exists from the first frame: it traces the path and shows the sight line
			_cue("VX_RERAIE_ATK1")
			_cue("SE_EN_S_GUNMAN_SOUTEN")
			var spec: Array = SHOTS[anim]
			var off: Vector2 = spec[1]
			shot = EnemyRicochetShot.new()
			shot.atk = atk
			shot.is_solid = is_solid
			shot.hit = hit
			shot.frames = sf   # the bullet sprite is frame 29 of the enemy's own OPD (PS3-snip0-2)
			shot.bullet_material = spr.material
			shot.aim(position + Vector2(off.x * float(facing), off.y), spec[0], facing)
			if spawn_shot.is_valid():
				spawn_shot.call(shot)
			else:
				get_parent().add_child(shot)
			sub = 1
		1:
			count -= dt
			if count < 0.0:
				_play(anim + 1)
				_cue("VX_RERAIE_ATK2" if state == S_SHOOT else "VX_RERAIE_ATK3")
				_cue("SE_EN_S_GUNMAN_RIFLE")
				if is_instance_valid(shot):
					shot.release()
				sub = 2
		2:
			if anim_finished():
				_play(2 if state == S_SHOOT else 12)
				sub = 3
		3:
			if is_instance_valid(shot) and not shot.dead:
				return
			shot = null
			_enter(S_IDLE if state == S_SHOOT else S_WALL)

# 0x822e5148 (CONFIRMED values, snip0.md "Death effects"). Subs 4 (wall: falls in anim 16, lands -> anim 17) and 5 (anim 17 at once) share the
# tail: the shot handle is released, the rifle part (frame 30) flies for 0.444 s, and when the rifle timer is out and the anim is 17 -> sub 6.
# Sub 6: the body darkens (colour (c, c, c, 255), c = 255 x timer / 1.3333; NOT an alpha fade) for 1.3333 s -> sub 7: 240 ash cells of the
# body frame are released 2..4 a frame, each rises, spins and shrinks; when all 240 are done -> sub 8 (hidden) -> state 7 (removed).
# Subs 6 and 7: a p_com00 smoke puff every 0.02 s.
func _death(dt: float) -> void:
	match sub:
		4, 5:
			if shot != null:   # 0x82487e28 on the handle (shot vt+0x5c: an unfired shot is removed, a flying one keeps going), handle cleared
				if is_instance_valid(shot):
					shot.stop()
				shot = null
			if sub == 4:   # on the ground: timer reset, anim 17, velocity 0 (the sub stays 4 until the tail below)
				if not exe_terrain.in_air:   # 0x82240348: on the ground -> velocity 0, +0x120 = 0, anim 17; +0x11d stays 1 (0x822e5428..0x822e5474 writes none)
					exe_terrain.air_t = 0.0
					vel = Vector2.ZERO
					_play(17)
			_rifle_life -= dt
			if _rifle_life < 0.0:
				_rifle_life = 0.0
				_hide_rifle()
				if anim == 17:
					sub = 6
			_update_rifle(dt)
		6:
			_body_t -= dt
			if _body_t < 0.0:
				_body_t = 0.0
				sub = 7
				count = 1.0   # +0xf3b0 = 1.0
			var c := clampf(_body_t / FADE, 0.0, 1.0)
			spr.modulate = Color(c, c, c, 1.0)
		7:
			_ash_step(dt)
	if sub == 6 or sub == 7:
		_smoke_t += dt
		if _smoke_t > SMOKE_EVERY:
			_smoke_t = 0.0
			_smoke_puff()
	if sub == 8:
		state = S_GONE
		visible = false
		removed = true

func _show_rifle() -> void:   # the second sprite list +0xf8: frame 30 (anim 19), hidden since Init, shown at the death entry
	if _rifle == null:
		_rifle = Node2D.new()
		var s := StepSprite.new()
		s.sprite_frames = sf
		s.material = spr.material
		s.centered = false
		_rifle.add_child(s)
		s.play("a019")
		var o: Vector2 = sf.get_meta("offsets")["a019"][0]
		SpriteFlip.place(s, o, facing != art_dir, 0.0)
		add_child(_rifle)
	_rifle.position = Vector2(-RIFLE_START.x if facing != art_dir else RIFLE_START.x, RIFLE_START.y)
	_rifle.rotation = 0.0
	_rifle.modulate = Color.WHITE
	_rifle.visible = true

func _hide_rifle() -> void:
	if _rifle != null:
		_rifle.visible = false

# Rifle update (tail of 0x822e5148): pos += v x dt; T += dt; vy += g x 0.8 x T x T x 0.5 + g x dt x 600 (g = +0xe8 = 1; the first term has no dt,
# as written); alpha = 255 x timer / 0.444; rotation = (-1 unmirrored / +1 mirrored) x 3 pi x T.
func _update_rifle(dt: float) -> void:
	if _rifle == null or not _rifle.visible:
		return
	_rifle.position += _rifle_v * dt
	_rifle_T += dt
	_rifle_v.y += 0.8 * _rifle_T * _rifle_T * 0.5 + dt * 600.0
	_rifle.modulate.a = clampf(_rifle_life / RIFLE_LIFE, 0.0, 1.0)
	_rifle.rotation = (1.0 if facing != art_dir else -1.0) * RIFLE_SPIN * _rifle_T

# p_com00 effect object 0x8222d4d0 type 0 (anim 0): position part 0 + (+-6 x facing side + frand(-12, 12), -24 + frand(-24, 24)), vel (0, -5),
# accel (0, -frand(100, 400)); the effect plays once and frees itself.
func _smoke_puff() -> void:
	var par := get_parent()
	if par == null:
		return
	var at := position + Vector2(6.0 * float(facing) + rng.randf_range(-12.0, 12.0), -24.0 + rng.randf_range(-24.0, 24.0))
	var f := FxSprite.spark(par, 0, at)
	if f != null:
		f.vel = Vector2(0.0, -5.0)
		f.accel = Vector2(0.0, -rng.randf_range(100.0, 400.0))

# Sub 7: up to 240 records, 2..4 new a frame (clamped); record {offset 0, vy -frand(50, 150), angle 0, alpha 1, spin frand(-pi, pi), fade -frand(0.5, 1),
# done}; update offset += vy dt, angle += spin dt, alpha += fade dt (< 0 -> 0 + done). Each record is one cell of the body frame cut into 10 x 24
# (draw 0x822e5a08: cell rotated by its angle, shrunk by its alpha, moved up by its offset; only cells with a record are drawn).
func _ash_step(dt: float) -> void:
	if _cells == null:
		_make_cells()
	if _ash_made < ASH_MAX:
		var n := mini(rng.randi_range(2, 4), ASH_MAX - _ash_made)
		for i in n:
			_ash.append({"off": 0.0, "vy": -rng.randf_range(50.0, 150.0), "ang": 0.0, "a": 1.0, "spin": rng.randf_range(-PI, PI), "fade": -rng.randf_range(0.5, 1.0), "done": false})
			_ash_made += 1
	spr.visible = false
	var done := 0
	for i in _ash.size():
		var r: Dictionary = _ash[i]
		if not r.done:
			r.off += r.vy * dt
			r.ang += r.spin * dt
			r.a += r.fade * dt
			if r.a < 0.0:
				r.a = 0.0
				r.done = true
		if r.done:
			done += 1
		var cell: Sprite2D = _cells.get_child(i)
		cell.visible = not r.done
		# 0x822e5a08 (listing 2026-11-09): the quad's corners (relative to the part point = the feet) x alpha, rotated by the angle about that point
		# (0x82239170, y-up mesh: CCW on screen = Godot -angle), then y - offset in the y-up mesh = up on screen by -offset
		cell.scale = Vector2.ONE * r.a
		cell.rotation = -r.ang
		cell.position = (_cell_pos[i] * r.a).rotated(-r.ang) + Vector2(0.0, r.off)
	for j in range(_ash.size(), _cells.get_child_count()):   # quads without a record keep their place: the black body crumbles from the top
		_cells.get_child(j).visible = true
	if done == ASH_MAX:
		sub = 8

var _cell_pos: Array = []

func _make_cells() -> void:   # the current body frame (28, anim 17) cut into 10 columns x 24 rows (0x823d4ef8 args 10, 0x18)
	_cells = Node2D.new()
	add_child(_cells)
	var f = sf.get_meta("frames")[28]
	var tex := OpdLoader.held("%s/frames/%03d.png" % [asset_dir, 28]) as Texture2D
	var w := int(f.w)
	var h := int(f.h)
	var mirror := facing != art_dir
	for r in ASH_ROWS:
		var y0 := (r * h) / ASH_ROWS
		var y1 := ((r + 1) * h) / ASH_ROWS
		for c in ASH_COLS:
			var x0 := (c * w) / ASH_COLS
			var x1 := ((c + 1) * w) / ASH_COLS
			var s := Sprite2D.new()
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(x0, y0, maxi(x1 - x0, 1), maxi(y1 - y0, 1))
			s.texture = at
			s.material = spr.material
			s.centered = true
			s.modulate = Color(0, 0, 0, 1)   # the part colour at sub 7 is (0, 0, 0, 255)
			var cx := float(f.ox) + (float(x0) + float(x1)) * 0.5
			var cy := float(f.oy) + (float(y0) + float(y1)) * 0.5
			var p := Vector2(-cx if mirror else cx, cy)   # mirrored about the pivot x = 0
			s.visible = false
			_cell_pos.append(p)
			s.position = p
			_cells.add_child(s)

func _on_death() -> void:
	if state == S_DEATH or state == S_GONE:
		return
	_enter(S_DEATH)

func hurt_boxes() -> Array:
	return [] if state >= S_DEATH else super.hurt_boxes()

func contact_boxes() -> Array:
	return [] if state >= S_DEATH else super.contact_boxes()

func _reset() -> void:
	if is_instance_valid(shot):
		shot.queue_free()
	shot = null
	modulate.a = 1.0
	spr.modulate = Color.WHITE
	spr.visible = true
	visible = true
	for n in [_rifle, _cells]:
		if n != null:
			n.queue_free()
	_rifle = null
	_cells = null
	_cell_pos.clear()
	_ash.clear()
	count = 0.0
	sounds.clear()
	position = spawn_pos
	staged = false
	_init_state()
