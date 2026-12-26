# Moldy Corpse ("matan0") per docs/enemies/matan0.md. Think 0x8232ed70 (state +0xf3a4, sub +0xf4d8), vt+0x6c spore spawn 0x8232ebd0.
# States: 0 setup, 1 wait, 2 rise, 3 stand, 4 walk, 5 turn, 6 spores, 8 death, 9 gone. OPD anims (matan0): 0 idle, 1 crouch, 2 wiggle, 3/4/5 rise,
# 6 walk (64 ticks), 7 spore puff, 8 turn, 9 death. Feet-origin OPD (no origin shift).
class_name EnemyMoldyCorpse extends EnemyBase
const S_SETUP := 0
const S_WAIT := 1
const S_RISE := 2
const S_STAND := 3
const S_WALK := 4
const S_TURN := 5
const S_SPORE := 6
const S_DEAD := 8
const S_GONE := 9
const SEE_NEAR := 200.0      # 0x82330848(-200, 200): wake / walk range (x), 0x821c0694 / 0x821d7aa4
const SPORE_NEAR := 100.0    # 0x82330848(-100, 100): spore range, 0x821d8780 / 0x821c4464
const SEE_RIGHT_CUT := 20.0  # the range's right edge is hi - 20 (0x820f8cdc)
const SEE_UP := 100.0        # player y >= y - 100 (0x821c4464)
const SEE_DOWN := 80.0       # player y <= y + 80 (0x821d64d0)
const STAND_WAIT := 1.0      # state 3: +0xf4e4 >= 1.0 (0x82102fdc)
const WALK_BASE := 10.0      # vel.x = dir * (acc + 10) (0x82103b00), px/s
const WALK_ACC := 3.0        # acc +3 per frame outside the stop windows (0x821be748)
const TURN_SPEED := 10.0     # state 5 vel.x = 10 * old dir (0x821f89d0)
const GRAVITY_STEP := 5.0    # airborne: vel.y += 5 per frame (0x821f8a10)
const EDGE_AHEAD := 15.0     # 0x82330b90: probe at x + dir * 15 (0x821c4528)
const EDGE_DEPTH := 5.0      # no floor within 5 px below -> stop
const PUFF_TICK := 10        # state 6 sub 1 -> spawn after anim tick 10
const SPORE_AT := Vector2(10.0, -30.0)   # vt+0x6c: part pos + (dir * 10, -30) (0x82103b00, 0x821f8c30)
const SPORE_TYPE := 2        # burst type 2 -> 4 + 4 spores (0x824dad38)
const DEATH_HOLD := 100      # death: anim tick > 100 -> fade (0x821c4464)
const FADE_STEP := 8.0       # alpha -= 8 per frame (0x821c0328)
const SE_KINOKO := 0x63      # SE_EN_MOLDCORPS_KINOKO (SE_EN_MOLDCORPS_OUT 0x64 is played by each cap piece, MoldPart)

var sub := 0                 # +0xf4d8
var t := 0.0                 # +0xf4e4
var acc := 0.0               # +0xf4e0
var wiggles := 0             # +0xf4ec
var fade := 0.0              # +0xf4f0
var part_flip := false       # Init 0x8232e910: every +0xf8 part mirrored (vt+0x70(2)) when +0x78 >= 0 (facing right); turning flips only the body
var threads_on := false      # thread records armed (0x8232fa00 first call; t only grows, so once per enemy object)
var parts: Array = []        # live MoldPart nodes (threads 0..3, caps 4 / 5)
var walk_dir := 1            # +0xf4d0
var floor_below: Callable = Callable()   # stage hook (pos, len) -> bool floor within len below
var spawn_shot: Callable = Callable()

func _init() -> void:
	exe_terrain = EnemyTerrain.new()   # BT-2: the base terrain step (EnemyBase._terrain_frame); the exe point is the feet (pivot (0, 0))

func _init_state() -> void:
	track_passes()
	register_frame_box(0)   # Init 0x8232e910 -> 0x82243b08(this, 0)
	state = S_SETUP
	sub = 0
	part_flip = facing > 0

func _pivot_x() -> float:   # the exe mirrors the body about the frame pivot (0, 0) = the object point, not the body box centre
	return 0.0

# Target point: the Think head copies +0x60 / +0x64 (the player's body centre) to +0xf4c8 / +0xf4cc (listing 0x8232ed8c..0x8232eda8); the check,
# the walk's behind test and the turn's face call (0x82242a88(this, +0xf4c8)) all read it.
func _tp() -> Vector2:
	return target.target_point() if target.has_method("target_point") else target.position

# 0x82330848: target point inside [x + lo, x + hi - 20] x [y - 100, y + 80] of part 0 and the room id at part 0 + (0, -20) (0x821f8b00 added to the
# splatted y only; same code as grasha's 0x82322610) equal to the room id at the target point. CONFIRMED.
func player_near(lo: float, hi: float) -> bool:
	if target == null:
		return false
	var p := _tp()
	if p.x < position.x + lo or p.x > position.x + hi - SEE_RIGHT_CUT:
		return false
	if p.y < position.y - SEE_UP or p.y > position.y + SEE_DOWN:
		return false
	if room_at.is_valid():
		return room_at.call(position + Vector2(0, -20)) == room_at.call(p)
	return true
var room_at: Callable = Callable()

func _think(dt: float) -> void:
	var dir := facing   # +0xf4e8 (1 = flipped sprite = facing right)
	# Think head: the four thread parts 0x8232fa00(this, 0..3) run in every state but 0 / 1 / 2 (also 8 / 9: a corpse killed before it stood
	# up starts them at death). The first call arms each record; MoldPart then steps itself once per frame.
	if state != S_SETUP and state != S_WAIT and state != S_RISE:
		_start_threads()
	match state:
		S_SETUP:
			play(0, true)
			state = S_WAIT
		S_WAIT:
			if player_near(-SEE_NEAR, SEE_NEAR):
				state = S_RISE
				sub = 0
		S_RISE:
			match sub:
				0:
					play(1, false); sub = 1
				1:
					vel.x = 0.0
					if anim_finished():
						play(2, false); sub = 2; wiggles = 0
				2:
					if anim_finished():
						wiggles += 1
						if wiggles > 2:
							SePlayer.play(SE_KINOKO, position)
							play(3, false); sub = 3
						else:
							spr.frame = 0   # replay the wiggle
							spr.play(spr.animation)
				3:
					if anim_finished():
						play(4, false); sub = 4
				4:
					if anim_finished():
						play(5, true); sub = 0; state = S_STAND; t = 0.0; wiggles = 0
			if sub >= 3:   # 0x8232f0dc: rising, they already fly once it breaks open
				_start_threads()
		S_STAND:
			vel.x = 0.0
			t += dt
			if player_near(-SEE_NEAR, SEE_NEAR) and pass_end() and t >= STAND_WAIT:
				t = 0.0
				state = S_WALK
				sub = 0
		S_WALK:
			if sub == 0:
				play(6, true); sub = 1
			else:
				walk_dir = dir
				var k := _tick()
				if (k > 18 and k <= 34) or (k > 50 and k <= 64):
					acc = 0.0
				else:
					acc += WALK_ACC * dt * 60.0
				vel.x = (acc + WALK_BASE) * walk_dir
				# listing 0x8232f334..0x8232f480: n = unit(target - body); behind = n.x < 0 facing right / n.x > 0 facing left (strict).
				# Both rand(0, 100) rolls (0..99) run every frame; the spore roll comes second, so it overrides a turn picked this frame.
				var behind := target != null and signf(_tp().x - position.x) == -dir
				var turn_roll := rng.randi_range(0, 99)
				if behind and turn_roll == 0:
					t = 0.0; acc = 0.0
					state = S_TURN
					play(8, false)
				t += dt
				if rng.randi_range(0, 99) == 0 and player_near(-SPORE_NEAR, SPORE_NEAR):
					t = 0.0; acc = 0.0; sub = 0
					state = S_SPORE
				if not _walkable():
					vel.x = 0.0
		S_TURN:
			vel.x = TURN_SPEED * walk_dir
			if anim_finished():
				if target != null:   # 0x82242a88(this, +0xf4c8)
					facing = 1 if _tp().x >= position.x else -1
				state = S_WALK
				t = 0.0; acc = 0.0
				play(6, true); sub = 1
		S_SPORE:
			match sub:
				0:
					vel.x = 0.0
					play(7, false); sub = 1; wiggles = 0; t = 0.0
				1:
					if _tick() > PUFF_TICK:
						sub = 2
				2:
					_spores()
					sub = 3
				3:
					if anim_finished():
						sub = 0; state = S_WALK; t = 0.0; wiggles = 0
		S_DEAD:
			if sub == 0:
				SePlayer.play_cue("VX_MOLDCORPS_OUT", position)
				vel.x = 0.0
				play(9, false)
				# 0x8232ff80(-dir, 4) / (dir, 5): the two mushroom caps (frames 53 / 52) are flung; each bursts into smoke + SE 0x64 (MoldPart)
				for c in [[4, -float(dir)], [5, float(dir)]]:
					var p := MoldPart.cap(self, c[0], c[1], part_flip)
					if p != null:
						parts.append(p)
				sub = 1
			else:
				if _tick() > DEATH_HOLD:
					spr.pause()
					fade += FADE_STEP * dt * 60.0
				if 255.0 - fade <= 0.0:
					state = S_GONE
					visible = false
					removed = true
				else:
					modulate.a = (255.0 - fade) / 255.0
	exe_terrain.gravity_on = true   # Think 0x8232eed4: +0x11d = 1
	if exe_terrain.in_air:   # Think tail: airborne (0x82240348) -> vel.y += 5 per frame, on top of the base fall
		vel.y += GRAVITY_STEP * dt * 60.0

# 0x82330b90 (listing + vmx128 overlay 0x82330bc0..0x82330d78): floor within 5 px below (x + dir * 15, y) (0x8224e7c0(p, 5)) and the line test
# 0x8224eaf8 from (x, y - 25) (0x821f9310) along (dir, 0) over 15 px (f1 = 0x821c4528) clear.
const WALL_Y := -25.0
func _walkable() -> bool:
	var p := position + Vector2(EDGE_AHEAD * walk_dir, 0.0)
	if floor_below.is_valid() and not floor_below.call(p, EDGE_DEPTH):
		return false
	return _walk_ray_clear(position + Vector2(0, WALL_Y), walk_dir * EDGE_AHEAD)

func _start_threads() -> void:
	if threads_on:
		return
	threads_on = true
	for i in 4:
		var p := MoldPart.thread(self, i, part_flip)
		if p != null:
			parts.append(p)

func _spores() -> void:   # vt+0x6c 0x8232ebd0: burst 0x824dac28 at pos + (10 dir, -30), type 2; damage = owner ATK (0x82533878 returns +0xa8 for an enemy owner)
	var at := position + Vector2(SPORE_AT.x * facing, SPORE_AT.y)
	var burst := CharlottePoisonSpores.make_burst(facing, atk, at - Vector2(CharlottePoisonSpores.OFFSET.x * facing, CharlottePoisonSpores.OFFSET.y), SPORE_TYPE, EnemyMoldSpore)
	for s in burst:
		s.atk = atk
		CharlotteBound.tag(s, self)   # BS-C2: Poison Spores 1876
		if is_solid.is_valid():
			s.is_solid = is_solid
		if spawn_shot.is_valid():
			spawn_shot.call(s)
		elif get_parent():
			get_parent().add_child(s)

# vt+0x84 damaged 0x8232f958 (listing, CONFIRMED): a hit in state 1 (dormant) -> 2 (rise); in state 3 (stand) -> 4 (walk), timer +0xf4e4 = 0.
func _on_hit_alive() -> void:
	if state == S_WAIT:
		state = S_RISE
	if state == S_STAND:
		state = S_WALK
		t = 0.0

func _on_death() -> void:   # OnDeath 0x8232f9a0: rewards, state 8, sub 0, t = 0
	state = S_DEAD
	sub = 0
	t = 0.0
	vel.x = 0.0

func _reset() -> void:
	modulate.a = 1.0
	fade = 0.0
	for p in parts:   # a reset enemy is a fresh object (ctor 0x8232e5c8 zeroes the part records)
		if is_instance_valid(p):
			p.queue_free()
	parts.clear()
	threads_on = false
	position = spawn_pos
	_init_state()
