# Aliorumnas ("maze") per docs/enemies/maze.md. Think 0x82332338 (state +0xf470, sub +0xf494), vt+0x6c 0x82331be8, OnDeath 0x82334380.
# A floating caster: hovers, glides to a point beside the player, then either attacks in melee (an orb object) or casts one of Shanoa's
# glyphs (Ignis x 3 / Grando / Fulgur) through a spell object (EnemyMazeSpell) that a Shanoa holding Up within 400 px absorbs (then that spell is lost).
# Every body frame (0..39) has the pivot (53, 48) = the exe position (part 0, CONFIRMED: OPD px / py); the body box (47, 36, 10 x 45) is 6 px left of it
# and ends 33 px below. Godot position = the exe point (it floats: Init 0x82331670 has no floor drop); body and boxes mirror about it.
class_name EnemyAliorumnas extends EnemyBase
const PIVOT := Vector2(53, 48)
const S_INIT := 0
const S_HOVER := 1
const S_MOVE := 2
const S_MELEE := 3
const S_CAST := 4
const S_DEAD := 6
const S_GONE := 7

const BOX := Vector3(200, 50, 100)    # 0x8224eeb8(-200, -50, 200, 100) / 0x8224f0f8(200, -50, 100) (f1..f4 in the listing 0x82333c78..)
const PICK_ODDS := 80                 # each frame rand(0, 80) == 0 (0..79) starts a move
const SIDE := 100.0                   # 0x821f8f10
const GOAL_DY := 10.0                 # move target y = player y + 10 (vector 0x821f89d0, listing 0x82333b4c..)
const PROBE_DY := -30.0               # sub 0 probe point y = player y - 30 (0x821f8c30)
const SPEED_STEP := 0.05              # move speed += 0.05 per frame (0x821bfa40) ...
const SPEED_MAX := 1.5                # ... up to 1.5 (0x821c67c8): vel.x = d.x x speed
const MOVE_KY := 1.5                  # vel.y = d.y x 1.5 (vector 0x821f8b20; listing 0x823337cc..)
const ARRIVE := 10.0                  # 0x82103b00
const SETTLE := 1.0                   # the phase +0xf498 (reset at the move start) must pass 1.0 s (0x82102fdc)
const HOVER_RAMP := 30.0              # +0xf4a4 += 30 dt up to 30 (0x821bfa84)
const HOVER_R := Vector2(0.3, 1.0)    # r = frand(0.3, 1.0) every frame (0x821c1240)
const HOVER_HOME := 0.15              # pull toward the spawn point (0x821f9790)
const MELEE_SE_TICK := 20             # SE 0x3c `SE_EN_ARIORU_TAME` at tick 20 ...
const MELEE_HIT_TICK := 60            # ... orb at tick 60 (anim 3)
const MELEE_AT := Vector2(-10, -10)   # orb at the body + (dir x -10, -10) (0x821c123c, vector 0x821f8a60; listing 0x82332120..)
const SIGIL_TICK := 25                # spell object at anim tick > 25 (0x821bd494)
const SIGIL_AT := Vector2(0, 32)      # spell object 0x82334fb8 at (x, y + 32)
const ABSORB_R := 400.0               # 0x82334a50: |player body centre - part 0| < 400 (0x821eb7e0) and the player absorbs glyphs (DLL vt+0x254)
const CAST_T := 1.5                   # sub 4 lasts 1.5 s (0x821c67c8)
const CAST_AT := Vector2(0, -30)      # glyph cast point = body + (dir x 0, -30) (0x821030c4, vector 0x821f8c30; listing 0x82331c54..)
const SPELL_IDS := [ShanoaGlyphShot.IGNIS, ShanoaGlyphShot.GRANDO, ShanoaGlyphShot.FULGUR]
const SE_TAME := 0x3c
const SE_OUT := 0x3b
const FADE_STEP := 4.0                # death alpha -4 per frame (0x821c070c)

# Draw parts (Load 0x823313e0 / Init 0x82331670 / Think / tail 0x82334420, read 2026-11-09). Load makes the body anim part (hidden), the attack
# part +0x108[1] (anims 1..5, shown only in the melee / cast states), an anim part +0x108[2] playing anim 6 (frames 40..43, a dark spiky aura,
# colour 0xffffff66 = alpha 102, sprite +0x8c = 1 = additive) that stays shown, and the frame parts +0xf8 = frames 0, 2, 3, 4 (the body:
# hover = frame 0, move = frame 2 then frame 3 after 0.5 s) + frames 0, 2, 3, 4 again (the echo copies 4..7) + 5 + 40 (never shown).
# The aura and the echo copies sit at depth base - 65.536 (0x828f6d38), behind the body.
const BODY_FRAMES := [0, 2, 3, 4]     # frame parts 0..3 (and their echo copies 4..7)
const AURA_ANIM := 6
const AURA_ALPHA := 102.0             # 0xffffff66
const AURA_FADE := 0.4                # death: aura alpha = 102 - 0.4 c (0x821c06c4), c += 4 per frame
const AURA_PIVOT := Vector2(47, 47)   # frames 40..43 pivot
const ECHO_A0 := 204.0                # 0x821c2098: echo alpha = 204 - +0xf4b0
const ECHO_STEP_HOVER := 4.0          # 0x821c070c: +0xf4b0 += 4 per frame while frame part 0 shows
const ECHO_STEP_MOVE := 8.0           # 0x821c0328: += 8 while frame part 1 / 2 / 3 shows
const MOVE_FRAME_T := 0.5             # move sub 1: frame 2 -> frame 3 once the phase passes 0.5 s (0x82103838; listing 0x8233388c)
const ATTACK_PART_LOOP := 91.0        # anim 0 length in ticks: the attack part's loop end (+0x4a) the hover faces on (INFERRED after the first attack)

var sub := 0
var home := Vector2.ZERO
var phase := 0.0                      # +0xf498
var speed := 0.0                      # +0xf4a4: hover ramp (0..30) and move speed (0..1.5)
var goal := Vector2.ZERO              # +0xf47c
var spells := [true, true, true]      # +0xf4b6 / b7 / b8 (ctor 1)
var param := 0x111                    # set.dat param (vt+0x4c 0x82331350); 0x111 = the ctor flags when no set.dat entry
var spell := -1                       # +0xf4bc
var count := 0                        # +0xf49c
var tame_done := false                # +0xf4b5
var hit_done := false
var t := 0.0
var alpha := 255.0
var spawn_shot: Callable = Callable()
var players_fn: Callable = Callable() # Fulgur targets (default: the target)
var sigil: EnemyMazeSpell = null      # +0xf4d4 spell object
var aura: AnimatedSprite2D            # +0x108[2]
var echo: AnimatedSprite2D            # frame parts 4..7 (one shown at a time)
var body_part := 0                    # which frame part 0..3 shows (-1: the attack part shows instead)
var echo_at := Vector2.ZERO           # +0xf48c
var echo_f := 0.0                     # +0xf4b0
var echo_on := false                  # +0xf4b4
var death_c := 0.0                    # +0xf4ac
var _ap_tick := 0.0

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	aura = StepSprite.new()
	aura.sprite_frames = sf
	aura.material = OpdLoader.make_material(dir, OpdLoader.BLEND_ADD)
	aura.centered = false
	aura.z_index = -1
	aura.modulate.a = AURA_ALPHA / 255.0
	add_child(aura)
	move_child(aura, 0)
	aura.frame_changed.connect(_place_aura)   # with the step: placed in the own process it would show each new picture at the old one's offset
	sf.set_animation_loop("a%03d" % AURA_ANIM, true)
	aura.play("a%03d" % AURA_ANIM)
	echo = StepSprite.new()
	echo.sprite_frames = sf
	echo.material = spr.material
	echo.centered = false
	echo.z_index = -1
	echo.visible = false
	add_child(echo)
	for f in BODY_FRAMES:
		ensure_frame_anim(f)

func _show_body(part: int) -> void:   # frame part 0..3 shown (the others and the attack part hidden), -1 = the attack part
	body_part = part
	if part >= 0:
		show_frame(BODY_FRAMES[part])

# Echo capture (hover and move, every frame): when +0xf4b4 is clear, +0xf48c = part 0's position, +0xf4b0 = 0, +0xf4b4 = 1.
func _echo_capture() -> void:
	if not echo_on:
		echo_at = position
		echo_f = 0.0
		echo_on = true

# Tail 0x82334420 (end of every Think): the echo copies take the colour (255, 255, 255, 204 - +0xf4b0) at +0xf48c (alpha 0 and +0xf4b4
# cleared once it is below 1), all hidden, then the copy of the frame part that shows is shown and +0xf4b0 grows by 4 (frame part 0) or 8
# (1..3); with only the attack part showing nothing is shown and the fade waits.
func _echo_tail(f: float) -> void:
	var a := ECHO_A0 - echo_f
	if int(a) < 1:
		a = 0.0
		echo_on = false
	echo.visible = false
	if body_part < 0:
		return
	echo.modulate.a = a / 255.0
	var n := "f%03d" % BODY_FRAMES[body_part]
	if echo.animation != n:
		echo.play(n)
	_place_echo()
	echo.visible = true
	echo_f += (ECHO_STEP_HOVER if body_part == 0 else ECHO_STEP_MOVE) * f

func _place_echo() -> void:   # local offset so it stays at the captured point while the body moves (also re-placed after the base move)
	if echo == null or echo.sprite_frames == null or not sf.get_meta("offsets").has(echo.animation):
		return
	var n := echo.animation
	var o: Vector2 = sf.get_meta("offsets")[n][0]
	var mirror := facing != art_dir
	var w := echo.sprite_frames.get_frame_texture(n, 0).get_width()
	echo.flip_h = mirror
	echo.position = echo_at - position + Vector2(SpriteFlip.mirror_x(o.x + origin_shift.x, w, mirror, 0.0), o.y + origin_shift.y)

func _place_aura() -> void:
	if aura == null or aura.sprite_frames == null:
		return
	var n := aura.animation
	var o: Vector2 = sf.get_meta("offsets")[n][aura.frame] - AURA_PIVOT
	SpriteFlip.place(aura, o, facing != art_dir, 0.0)

# vt+0x4c 0x82331350 (listing 2026-10-31): param nibble 0 / 1 / 2 (bits 0-3, 4-7, 8-11) -> Ignis / Grando / Fulgur flag: 0 clears it,
# 1 sets it, any other value leaves the ctor's 1.
func apply_param() -> void:
	for i in 3:
		var n := (param >> (4 * i)) & 0xf
		if n == 0: spells[i] = false
		elif n == 1: spells[i] = true

func _init() -> void:
	origin_shift = -PIVOT

func _pivot_x() -> float:   # the exe mirrors the body about the frame pivot = the object point
	return 0.0

func _init_state() -> void:
	z_index = DrawOrder.FRONT   # Init 0x82331670: vt+0xb0(5) on every part = render layer 5, in front of the players
	apply_param()
	home = position
	phase = rng.randf_range(0.0, PI / 2.0)
	_show_body(0)   # Load / Init: the body anim part is hidden, frame part 0 (frame 0) shows
	echo_on = false
	death_c = 0.0
	_ap_tick = 0.0
	state = S_HOVER

func _in_box() -> bool:
	if target == null:
		return false
	var d := _tp() - position
	return absf(d.x) <= BOX.x and d.y >= -BOX.y and d.y <= BOX.z

func _in_front() -> bool:   # 0x8224f0f8(200, -50, 100) on the facing side
	if target == null:
		return false
	var d := _tp() - position
	return d.x * facing >= 0.0 and absf(d.x) <= BOX.x and d.y >= -BOX.y and d.y <= BOX.z

func _loop_end(f: float) -> bool:   # the attack part +0x108[1] (hidden in the hover) ended a loop of anim 0 (91 ticks) this frame
	_ap_tick += f
	if _ap_tick >= ATTACK_PART_LOOP:
		_ap_tick -= ATTACK_PART_LOOP
		return true
	return false

func _face() -> void:
	if target != null and _tp().x != position.x:
		facing = 1 if _tp().x > position.x else -1

func pick_spell() -> int:   # 0x82334698: random among the spells still enabled, -1 when none
	var on := []
	for i in 3:
		if spells[i]:
			on.append(i)
	if on.is_empty():
		return -1
	return on[rng.randi() % on.size()]

func _start(anim: int, loop := false) -> void:
	var n := "a%03d" % anim
	sf.set_animation_loop(n, loop)
	spr.stop()
	spr.play(n)

# Driver 0x82331a98 with 2+ players (0x82334d38): he notices the nearest player within +-250 x +-200 px and keeps him within +-500 x +-200.
var noticed: Node2D = null   # +0xf504
func _notice() -> void:
	if not in_coop():
		return
	var p: Node2D = noticed if is_instance_valid(noticed) else target
	var reach := 500.0 if p == noticed else 250.0
	if is_instance_valid(p):
		var d := _pt_of(p) - position
		if absf(d.x) > reach or absf(d.y) > 200.0:
			p = null
	noticed = p
	target = p

func _think(dt: float) -> void:
	_notice()
	var f := dt * 60.0
	match state:
		S_INIT:
			state = S_HOVER
		S_HOVER:   # listing 0x82333c10..0x82334348
			if speed < HOVER_RAMP:
				speed += HOVER_RAMP * dt
			if _in_front():   # probe point beyond the player along the facing (+0xf47c / +0xf480)
				goal = Vector2(_tp().x + SIDE * facing, _tp().y)
			# vel = t (r (cos phase, sin phase) + 0.15 unit(spawn - body)): a slow circle (1 rad/s) drifting home
			# (x = 0x82755460 = cos, y = 0x82755380 = sin)
			var r := rng.randf_range(HOVER_R.x, HOVER_R.y)
			var home_dir := (spawn_pos - position).normalized()
			vel = speed * (r * Vector2(cos(phase), sin(phase)) + HOVER_HOME * home_dir)
			phase += dt
			if _loop_end(f) and _in_box():   # faces the player at the end of each loop (part byte +0x4a clear; attack part in the exe)
				_face()
			if rng.randi_range(0, PICK_ODDS - 1) == 0 and _in_front():
				state = S_MOVE
				sub = 0
				spell = pick_spell()
			_echo_capture()
		S_MOVE:
			_move(dt, f)
			_echo_capture()
		S_MELEE:
			_melee()
		S_CAST:
			_cast(dt)
		S_DEAD:   # sub 1 (listing 0x82332680..): c += 4 per frame, body alpha max(255 - c, 0), aura alpha 102 - 0.4 c; at 0 -> 7, removed
			vel = Vector2.ZERO
			death_c += FADE_STEP * f
			alpha = maxf(255.0 - death_c, 0.0)
			spr.modulate.a = alpha / 255.0
			aura.modulate.a = maxf(AURA_ALPHA - AURA_FADE * death_c, 0.0) / 255.0
			if alpha <= 0.0:
				spr.visible = false
				aura.modulate.a = 0.0
				visible = false
				removed = true
				state = S_GONE
	if state != S_GONE:
		_echo_tail(f)
	_place_aura()

func _move(dt: float, f: float) -> void:   # state 2
	match sub:
		0:   # 0x823339fc: floor probe 0x823c2d80 at the probe point (goal x, goal y - 30); < 0 (inside a floor cell) -> back to hovering, >= 0 -> go
			var floor_ok := hit == null or hit.floor_ofs(int(goal.x), int(goal.y + PROBE_DY), false, true) >= 0
			if not floor_ok:
				_show_body(0)
				state = S_HOVER
				return
			_show_body(1)   # frame part 0 hidden, frame part 1 (frame 2) shown
			speed = 0.0
			phase = 0.0
			vel = Vector2.ZERO
			if target != null:   # the move goal: player x - dir x 100 (the maze's side), player y + 10
				goal = Vector2(_tp().x - SIDE * facing, _tp().y + GOAL_DY)
			sub = 1
		1:   # vel = (d.x x speed, d.y x 1.5), d = goal - body (not normalized: it slows down as it nears)
			speed = minf(speed + SPEED_STEP * f, SPEED_MAX)
			var d := goal - position
			vel = Vector2(d.x * speed, d.y * MOVE_KY)
			if phase > MOVE_FRAME_T and body_part == 1:
				_show_body(2)   # frame part 2 (frame 3); frame part 3 (frame 4) sits in a dead branch (phase <= 0.5 and > 1.0)
			phase += dt
			if d.length() < ARRIVE:
				vel = Vector2.ZERO
				sub = 2
		2:
			vel = Vector2.ZERO
			phase += dt
			if phase > SETTLE:   # counted from the move start, so a long glide attacks on arrival
				sub = 0
				state = S_MELEE if spell == -1 else S_CAST

func _melee() -> void:   # state 3
	match sub:
		0:
			vel = Vector2.ZERO
			_face()
			_show_body(-1)   # every frame part hidden, the attack part shown
			_start(1)
			tame_done = false
			hit_done = false
			sub = 1
		1:
			if not spr.is_playing():
				_start(2)
				sub = 2
		2:
			var k := _tick()
			if not tame_done and k > MELEE_SE_TICK:
				tame_done = true
				SePlayer.play(SE_TAME, position)
			if k > MELEE_HIT_TICK or not spr.is_playing():
				_start(3)
				_orb()
				sub = 3
		3:
			if not spr.is_playing():
				_show_body(0)
				sub = 0
				state = S_HOVER

func _orb() -> void:   # vt+0x6c request 1: orb 0x824ea928 + cue VX_ARIORU_ATK
	SePlayer.play_cue("VX_ARIORU_ATK", position)
	var o := EnemyMazeOrb.new()
	o.position = position + Vector2(MELEE_AT.x * facing, MELEE_AT.y)   # reference point = part 0 = the Godot position
	o.atk = atk
	_add_shot(o)

func _cast(dt: float) -> void:   # state 4
	match sub:
		0:
			vel = Vector2.ZERO
			_face()
			_show_body(-1)
			_start(4)
			phase = 0.0
			sub = 1
		1:
			# the check 0x82334790 needs a timer >= 1 that nothing advances here (it serves the online copies): with a target the state just goes on (0x823331b0), without one it is called off
			if target == null:
				_show_body(0)
				sub = 0
				state = S_HOVER
			else:
				sub = 2
		2:
			if _tick() > SIGIL_TICK or not spr.is_playing():
				t = 0.0
				if get_parent() != null:
					sigil = EnemyMazeSpell.spawn(get_parent(), position + SIGIL_AT, clampi(spell, 0, 2), facing != art_dir, rng.randi())
				sub = 3
		3:   # follows the object: result 0 waits; 3 = taken (spell lost, anim 5); 4 = done (cue, cast)
			if sigil == null or not is_instance_valid(sigil):
				sub = 4; count = 0; t = 0.0
				return
			sigil.set_target(_absorber())
			if sigil.result == 3:
				sigil.remove()
				sigil = null
				spells[clampi(spell, 0, 2)] = false
				_start(5)
				sub = 5
			elif sigil.result == 4:
				sigil.remove()
				sigil = null
				SePlayer.play_cue("VX_ARIORU_ATK", position)
				count = 0
				t = 0.0
				sub = 4
		4:
			var n := 3 if spell == 0 else 1
			if count < n:
				_glyph()
				count += 1
			t += dt
			if t > CAST_T:
				_start(5)
				sub = 5
		5:
			if not spr.is_playing():
				_show_body(0)
				sub = 0
				state = S_HOVER

# Driver 0x82331a98: while petrified (+0x220) the spell object is removed (vt+0x14), every frame before the base tick.
func _physics_process(dt: float) -> void:
	if petrified and sigil != null and is_instance_valid(sigil):
		sigil.remove()
		sigil = null
	super._physics_process(dt)
	_place_echo()

# 0x82334a50 (solo): the player when its DLL vt+0x254 (read into +0xf4c4 every frame) is set and its body centre is within 400 px.
func _absorber() -> Node2D:
	return glyph_absorber(position, sigil.target if is_instance_valid(sigil) else null, ABSORB_R)

func _glyph() -> void:   # vt+0x6c requests 2 / 3 / 4
	var id: int = SPELL_IDS[clampi(spell, 0, 2)]
	var s := EnemyGlyphShot.new()
	var at := position + CAST_AT
	s.setup_glyph(id, facing, atk, at - Vector2(ShanoaGlyphShot.OFFSET.x * facing, ShanoaGlyphShot.OFFSET.y), ShanoaGlyphShot.object_count(id), count, 0)
	s.atk = atk
	if is_solid.is_valid():
		s.is_solid = is_solid
	var me := self
	s.targets_fn = func() -> Array:
		if me.players_fn.is_valid():
			return me.players_fn.call()
		return [me.target] if me.target != null else []
	_add_shot(s)

func _add_shot(s: Node) -> void:
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent():
		get_parent().add_child(s)

func _on_death() -> void:   # OnDeath 0x82334380: spell object removed, state 6: cue + SE 0x3b
	state = S_DEAD
	vel = Vector2.ZERO
	_show_body(0)   # death sub 0: frame part 0 shown, the attack part and the other frame parts hidden, c = 0
	death_c = 0.0
	if sigil != null and is_instance_valid(sigil):
		sigil.remove()   # vt+0x14 only sets the kill flag: a running absorb and its learn still finish
	sigil = null
	SePlayer.play_cue("VX_ARIORU_OUT", position)
	SePlayer.play(SE_OUT, position)

func _reset() -> void:
	modulate.a = 1.0
	spr.modulate.a = 1.0
	spr.visible = true
	if aura != null:
		aura.modulate.a = AURA_ALPHA / 255.0
	alpha = 255.0
	spells = [true, true, true]
	sub = 0
	position = spawn_pos
	_init_state()
