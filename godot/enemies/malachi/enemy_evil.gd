# Malachi ("evil") per docs/enemies/evil.md (vtable 0x821e3408, ctor 0x822dccc0, Init 0x822dcee8, Think 0x822dd1a0, state entry 0x822dd280,
# states 0x822dd9f0 (pick) / 0x822dd730 (hover-descend) / 0x822ddcc8 (aim) / 0x822dddb0 (cast) / 0x822ddf88 (death), OnDeath = shared 0x822e98a0).
# A tall cloaked figure (body box 39 x 77, pivot (78, 71) = the body centre) that leaps and hovers, aims at the player and casts: a magic circle
# (EvilScythe, CEffect_EvilMagicCircle) + a weapon shot 0x824c85c0 (MalachiShot, the Nightmare ball); on death it darkens and crumbles into 240 cells.
# States 0..4 by +0xf3a4; the pick 0x822dd9f0 chooses approach / aim / cast by the player distance (32 / 70 / 144 / 336).
class_name EnemyMalachi extends EnemyBase

const S_IDLE := 0
const S_HOVER := 1
const S_AIM := 2
const S_CAST := 3
const S_DEATH := 4

const NEAR := 32.0                       # 0x821bf808: within -> approach
const AIM_DIST := 70.0                   # 0x821c4510
const MID_DIST := 144.0                  # 0x821d47e0
const SIGHT := 480.0                     # 0x821035e8
const FAR_DIST := 336.0                  # 0x821d19c8
const SE_HOVER := 0x91                   # hover puff sound, every 0.2 s
const SE_AIM := 0x98                     # aim wind-up sound, every 10 s
const SE_CAST := 0x95                    # cast sound
const DEATH_FADE := 1.333                # 0x828f6638 (alpha = timer / 1.333 x 255)

var next := -1                           # +0xf3a8
var sub := -1                            # +0xf3ac
var cur_anim := 0                        # +0xf3b4
var timer := 0.0                         # +0xf3dc / +0xf3e0 / +0xf3e8 (reused)
var puff_t := 0.0                        # +0xf3e8 hover puff timer
var aim_se := 0.0                        # +0xf3e8 aim sound timer
var seen := false                        # +0xf3b0
var ty_pos := Vector2.ZERO               # +0xf3b8 target point
var scythe: EvilScythe = null
var spawn_shot: Callable = Callable()
var on_se: Callable = Callable()
var leap_sign := -1.0                    # +0xf3c8.x: ctor -1 (the art faces left); negated by every pick turn and wall bounce, normalised again by the state 1 entry

const PIVOT := Vector2(78, 71)           # p_evil body frames (EVIL_xx px / py)
const LEAP_SPEED := 90.0                # +0xf3d8 (0x821dab1c)
const LEAP_UP := -3.0                    # 0x821bd5b0
const HEAD_PROBE := Vector2(0, -36)      # Init 0x822dcee8: (0, box top + 1); body box 39 x 77 at (58, 34), pivot (78, 71) -> top -37
const FOOT_PROBE := Vector2(0, 39)       # (0, box bottom - 1), bottom 40
const BOUNCE_ADD := 0.75                 # 0x82103380
const WALL_INSET := 6.0                  # 0x821bd5bc

func _init() -> void:
	art_dir = -1
	origin_shift = -PIVOT   # canvas-origin OPD: the frame pivot (78, 71) is the exe part 0 point = the position (every shot / effect offset is from it)
	exe_terrain = EnemyTerrain.new()   # BT-4: the base terrain step (EnemyBase._terrain_frame); the exe point is the body centre = the position

func _se(id: int) -> void:
	if on_se.is_valid():
		on_se.call(id, position)
	else:
		SePlayer.play(id, position)

# Init 0x822dcee8: start the anim, face the player, register the head (inline) and floor (0x82243ac0) probes; +0x11d stays 1.
func _init_state() -> void:
	exe_terrain.clear()
	exe_terrain.gravity_on = true
	exe_terrain.add_head(HEAD_PROBE)
	exe_terrain.add_foot(FOOT_PROBE)
	state = S_IDLE
	next = -1
	sub = -1
	timer = 1.0
	cur_anim = 1
	play(1, true)
	_face_target()

func _exit_tree() -> void:
	_free_scythe()

func _free_scythe() -> void:
	if scythe != null and is_instance_valid(scythe):
		scythe.free_now()
	scythe = null

# OnDeath = shared 0x822e98a0: clear ailments, next = 4.
func _on_death() -> void:
	if next == -1:
		next = S_DEATH

func _reset() -> void:
	_free_scythe()
	state = S_IDLE
	next = -1
	sub = -1
	timer = 1.0
	modulate.a = 1.0
	spr.modulate = Color.WHITE
	spr.visible = true
	if _cells != null:
		_cells.queue_free()
		_cells = null
	_cell_pos.clear()
	_ash.clear()
	_ash_made = 0
	_puff_t = 0.0
	cur_anim = 1
	play(1, true)
	_first = true

# The entry's anim start (tail of 0x822dd280): 0x8225cec0 runs only when the current anim (+0xf3b4) differs, with the loop flag of the state.
# Every state that waits for the anim to end (aim, cast sub 4, hover sub 3) starts a ONE-SHOT here: the exe tests the part's running flag
# (+0x49, set by 0x8225cec0, cleared when a one-shot ends), so a looping idle anim 1 left running would never finish (EV-cast).
func _entry_anim(a: int, loop: bool) -> void:
	if cur_anim == a:
		return
	cur_anim = a
	play(a, loop)

func _play_now(a: int, loop: bool) -> void:   # the in-state 0x8225cec0 calls (restart flag 1): always start, remember the anim
	cur_anim = a
	play(a, loop)

func _enter(s: int) -> void:
	match s:
		S_IDLE:
			timer = 1.0
			_entry_anim(1, true)   # looped
		S_HOVER:   # entry 0x822dd280: anim 5 (no loop), v = unit(sign, -3) x 90, hover timer frand(0, 0.7) + 1.5, puff timer 0.2, gravity on
			sub = 0
			_entry_anim(5, false)
			vel = Vector2(leap_sign, LEAP_UP).normalized() * LEAP_SPEED
			leap_sign = 1.0 if vel.x >= 0.0 else -1.0
			timer = rng.randf_range(0.0, 0.7) + 1.5
			puff_t = 0.2
			exe_terrain.gravity_on = true
		S_AIM:
			aim_se = 0.0
			_entry_anim(0, false)   # 0x822dd280 falls to uVar17 = 0, loop 0
		S_CAST:
			sub = 4
			_entry_anim(2, false)   # uVar17 = 2, loop 0: sub 4 waits for THIS one-shot to end
			_face_target()
			_make_scythe()
		S_DEATH:
			sub = 8
			_entry_anim(2, false)   # the state 4 branch: uVar17 = 2, loop 0
			_puff_t = 0.0
			timer = DEATH_FADE
			vel = Vector2.ZERO
			_free_scythe()
	next = -1
	state = s

# The exe direction (sprite flip clear = left) is the side the Malachi visibly faces: `facing` -1 = left (EnemyBase mirrors the left-facing art when facing = 1).
func _make_scythe() -> void:   # the magic circle 0x822decc0, 32 px toward the facing
	var s := EvilScythe.make(position, facing < 0, sf, spr.material)
	scythe = s
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent() != null:
		get_parent().add_child(s)

# 0x822dd060: the weapon shot 0x824c85c0 (the Nightmare ball) at part 0 + (24 toward the facing, 0); the ctor adds 32 more.
func _shoot() -> void:
	var s := MalachiShot.launch(position, facing < 0, atk)
	s.is_solid = is_solid
	CharlotteBound.tag(s, self)   # BS-C2: Nightmare 1861
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent() != null:
		get_parent().add_child(s)

# ---- Think 0x822dd1a0
func _think(dt: float) -> void:
	if next != -1:
		_enter(next)
		if removed:
			return
	match state:
		S_IDLE: _idle(dt)
		S_HOVER: _hover(dt)
		S_AIM: _aim(dt)
		S_CAST: _cast(dt)
		S_DEATH: _dying(dt)

func _sees(p: Vector2) -> bool:   # 0x822de6d0: every px of the straight line to the player has tile byte 0 (0x823c31d8), and the player is nearer than 480 px
	var d := position.distance_to(p)
	if d >= SIGHT:   # the answer is no whatever the line says; the walk over it is one tile test per px of the way to a far player
		return false
	if hit != null and d > 0.0:
		var u := (p - position) / d
		var at := position
		var n := 0.0
		while n < d:
			at += u
			if hit.tile_px(int(at.x), int(at.y)) != 0:
				return false
			n += 1.0
	return true

# ---- 0 idle / pick 0x822dd9f0: refresh the target + seen, face the player, pick the next state by distance.
func _idle(dt: float) -> void:
	timer -= dt
	if timer >= 0.0:
		return
	timer = 1.0
	ty_pos = _tp()
	seen = _sees(ty_pos)
	if not seen:   # no turn, no choice: the next look comes 1 s later
		return
	var was := facing
	_face_target()
	if facing != was:
		leap_sign = -leap_sign   # each turn of the pick negates +0xf3c8
	var d := position.distance_to(ty_pos)
	if next != -1:
		return
	if d < NEAR:
		next = S_HOVER
	elif d < AIM_DIST:
		next = S_AIM
	else:   # r = rand(lo, hi - 1): leap when r > 0 (20 / 26.7 / 45 %)
		var lo := -15 if int(d) < 144 else -10
		var hi := 5 if int(d) < 336 else 10
		next = S_HOVER if rng.randi_range(lo, hi - 1) > 0 else S_CAST

# ---- 1 leap / hover 0x822dd730 (EV-1 / EV-1b): the wall probe every update, rise (sub 0) to the apex, hover with gravity off (sub 1), fall (sub 2), land (sub 3).
func _wall_bounce() -> void:   # 0x822dea40: frame box edge on the leap side at top + 6 / bottom - 6
	var bs := boxes()
	if hit == null or bs.is_empty():
		return
	var r: Rect2 = bs[0]
	var x := int(r.end.x if leap_sign >= 0.0 else r.position.x)
	if hit.solid(x, int(r.position.y + WALL_INSET)) or hit.solid(x, int(r.end.y - WALL_INSET)):
		leap_sign = -leap_sign
		vel.x = -vel.x
		timer += BOUNCE_ADD

func _hover(dt: float) -> void:
	_wall_bounce()
	match sub:
		0:
			if vel.y >= 0.0:   # apex: anim 4 loop, gravity off
				_play_now(4, true)
				exe_terrain.gravity_on = false
				sub = 1
		1:
			puff_t -= dt
			if puff_t < 0.0:
				_se(SE_HOVER)
				puff_t = 0.2
			timer -= dt
			if timer < 0.0:
				exe_terrain.gravity_on = true
				sub = 2
		2:
			if not exe_terrain.in_air:   # 0x82240348(this, 1, 0) false: on the ground
				_play_now(6, false)
				vel = Vector2.ZERO
				sub = 3
		3:
			if anim_finished() and next == -1:
				next = S_IDLE

# ---- 2 aim 0x822ddcc8: wind-up (anim 0), the aim sound every 10 s, then idle.
func _aim(dt: float) -> void:
	aim_se -= dt
	if aim_se < 0.0:
		_se(SE_AIM)
		aim_se = 10.0
	if anim_finished() and next == -1:
		next = S_IDLE

# ---- 3 cast 0x822dddb0: wind-up (anim 3) 0.5 s, then release the scythe (anim 2), then idle.
func _cast(dt: float) -> void:
	match sub:
		4:
			if anim_finished():
				_play_now(3, true)   # looped: the hands keep moving until the release
				timer = 0.5
				sub = 5
		5:
			timer -= dt
			if timer < 0.0:
				_se(SE_CAST)
				_shoot()   # +0xf408 -> the Aux spawns the weapon shot 0x824c85c0
				timer = 2.0
				sub = 6
		6:
			timer -= dt
			if timer < 0.0:
				if scythe != null and is_instance_valid(scythe):
					scythe.release()
					scythe = null
				cur_anim = 2
				play_back(2)   # mode 2: he lowers the arm
				sub = 7
		7:
			if anim_finished() and next == -1:
				next = S_IDLE

# ---- 4 death 0x822ddf88 (read 2026-11-08, constants from the PE). Sub 8: the body darkens (colour (c, c, c, 255), c = int(255 x timer / 1.3333), NOT an
# alpha fade: the colour word is (-int(-255 f) x 0x01010100 + 0xff), as Lerajie's sub 6) for 1.3333 s -> sub 9: the body is no longer drawn (the draw slot
# 0x822de4a0 draws only the cells) and up to 240 cell records are made, 2..4 an update (the clock +0xf3e0 starts at 1.0 and is never reset, so every update):
# record {offset 0, offset velocity -frand(50, 150), angle 0, alpha 1, spin frand(-pi, pi), fade -frand(0.5, 1), done}; update offset += v dt, angle += spin dt,
# alpha += fade dt (< 0 -> 0, done). Record i = cell i of the body frame cut 10 x 24 (0x823d4ef8, args 10 / 0x18), drawn rotated by its angle, shrunk by its
# alpha, moved by its offset (INFERRED sign: < 0 = up, as Lerajie); the cells' colour is the last part colour (0, 0, 0, 255). When 240 records were already
# done at the start of a visit (the count only sees records finished in an earlier update) -> sub 10: next = 5 = removed one update later.
# Subs 8 and 9: a p_com00 spark (anim 0) every 0.02 s (+0xf3ec > 0.02, then reset): position part 0 + (+-6 by the facing side + frand(-24, 24),
# -24 + frand(-40, 64)), velocity (0, -5), acceleration (0, -frand(100, 400)).
const ASH_MAX := 240
const ASH_COLS := 10
const ASH_ROWS := 24
const PUFF_PERIOD := 0.02          # 0x821c2cb4
var _ash: Array = []               # +0xf3f4 list
var _ash_made := 0                 # +0xf400
var _puff_t := 0.0                 # +0xf3ec
var _cells: Node2D = null
var _cell_pos: Array = []

func _dying(dt: float) -> void:
	if sub == 8:
		timer -= dt
		if timer < 0.0:
			timer = 0.0
			sub = 9
			scatter_clock = 1.0
		var c := float(int(clampf(timer / DEATH_FADE, 0.0, 1.0) * 255.0)) / 255.0
		spr.modulate = Color(c, c, c, 1.0)
	elif sub == 9:
		if _ash_made < ASH_MAX:
			scatter_clock += dt
			if scatter_clock > 0.1:
				var n := mini(rng.randi_range(2, 4), ASH_MAX - _ash_made)
				for i in n:
					_ash.append({"off": 0.0, "v": -rng.randf_range(50.0, 150.0), "ang": 0.0, "a": 1.0, "spin": rng.randf_range(-PI, PI), "fade": -rng.randf_range(0.5, 1.0), "done": false})
					_ash_made += 1
		if _cells == null:
			_make_cells()
		spr.visible = false
		var done := 0
		for i in _ash.size():
			var r: Dictionary = _ash[i]
			if not r.done:
				r.off += r.v * dt
				r.ang += r.spin * dt
				r.a += r.fade * dt
				if r.a < 0.0:
					r.a = 0.0
					r.done = true
			else:
				done += 1
			var cell: Sprite2D = _cells.get_child(i)
			cell.visible = not r.done
			cell.position = _cell_pos[i] + Vector2(0.0, r.off)
			cell.rotation = r.ang
			cell.scale = Vector2.ONE * r.a
			if done == ASH_MAX:
				sub = 10
				spr.visible = false
				break
	elif sub == 10 and next == -1:
		removed = true     # next = 5
		visible = false
		return
	if sub == 8 or sub == 9:
		_puff_t += dt
		if _puff_t > PUFF_PERIOD:
			_puff_t = 0.0
			_smoke_puff()

var scatter_clock := 0.0          # +0xf3e0

func _smoke_puff() -> void:
	var par := get_parent()
	if par == null:
		return
	var at := position + Vector2(6.0 * float(facing) + rng.randf_range(-24.0, 24.0), -24.0 + rng.randf_range(-40.0, 64.0))
	var f := FxSprite.spark(par, 0, at)
	if f != null:
		f.vel = Vector2(0.0, -5.0)
		f.accel = Vector2(0.0, -rng.randf_range(100.0, 400.0))

# The current body frame cut into 10 x 24 cells (same placement as the body sprite, mirrored with it).
func _make_cells() -> void:
	_cells = Node2D.new()
	add_child(_cells)
	var tex := sf.get_frame_texture(spr.animation, spr.frame)
	if tex == null:
		return
	var w := tex.get_width()
	var h := tex.get_height()
	for r in ASH_ROWS:
		var y0 := (r * h) / ASH_ROWS
		var y1 := ((r + 1) * h) / ASH_ROWS
		for c in ASH_COLS:
			var x0 := (c * w) / ASH_COLS
			var x1 := ((c + 1) * w) / ASH_COLS
			var s := Sprite2D.new()
			s.texture = tex
			s.region_enabled = true
			s.region_rect = Rect2(x0, y0, maxi(x1 - x0, 1), maxi(y1 - y0, 1))
			s.material = spr.material
			s.centered = true
			s.flip_h = spr.flip_h
			s.modulate = Color(0, 0, 0, 1)
			var cx := (float(x0) + float(x1)) * 0.5
			var cy := (float(y0) + float(y1)) * 0.5
			var p := spr.position + Vector2(float(w) - cx if spr.flip_h else cx, cy)
			s.visible = false
			s.position = p
			_cell_pos.append(p)
			_cells.add_child(s)

func hurt_boxes() -> Array:
	return [] if state >= S_DEATH else super.hurt_boxes()

func contact_boxes() -> Array:
	return [] if state >= S_DEATH else super.contact_boxes()
