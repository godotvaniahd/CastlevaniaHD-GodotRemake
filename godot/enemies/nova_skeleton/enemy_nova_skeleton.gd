# Nova Skeleton ("YA_SK7"), docs/enemies/YA_SK7.md (checklist 2026-11-09). Class vtable 0x821e3998, ctor 0x822ea160, Load 0x822ea478, Init 0x822ea548, Aux 0x822ea730,
# Think 0x822ea9c0 (state `+0xf444` 0..9, read from the listing: the decompile loses its `bdz` state chain), OnDeath 0x822eb650.
# A Skeleton-sized walker (HP 36, ATK 17) that keeps 70..130 px from the player, casts the kind-3 spell glyph (0x82230150, the maze's spell object)
# and, when the glyph completes unabsorbed, fires Shanoa's Nitesco beam (0x8250c130, glyph id 3) with itself as owner. Co-op / online branches are not built.
class_name EnemyNovaSkeleton extends EnemyBase

# +0xf444 states
const S_INIT := 0     # anim 4 (A_SK7_TAIKI, the idle), -> 1
const S_WAIT := 1     # asleep: senses at each loop end of anim 4
const S_IDLE := 2     # target lost: idle, senses at each loop end of anim 4
const S_WALK := 3     # walks, decides at each loop end of the walk anim
const S_CAST := 4     # anim 1 held, waits for the glyph
const S_SHOT := 5     # anim 2 (the beam fired) until it ends, then anim 3
const S_HOP := 6      # anim 3 (A_SK7_JUMP) until it ends
const S_PAUSE := 7    # back to the walk / idle at once
const S_DIE := 8      # the frame-23 pieces fade over 2 s
const S_END := 9

const ANIM_WALK := 0
const ANIM_CAST := 1
const ANIM_SHOT := 2
const ANIM_HOP := 3
const ANIM_IDLE := 4

const PIVOT_X := 69.0              # every frame: pivot (69, 77); the body box ends at canvas y 96 = 19 px below it (the Godot position is the feet)
const PIVOT_Y := 77.0
const FEET_BELOW := 19.0
const WALK_SPEED := 60.0           # +0xf450 (ctor, 0x821c3000) x the direction +-1
const WAKE_BOX := [250.0, 250.0, 100.0, 100.0]   # 0x822ebb20(250, 250, 100, 100): left, right, up, down about the part point (0x821c4440 / 0x821c4464)
const CAST_BOX := [130.0, 130.0, 60.0, 1.0]      # 0x822ebd18: (0x821c9014, 0x821c9014, 0x821c3000, 1.0)
const CAST_TIMER := 3.5            # 0x821ca2ac: the timer must reach it before a cast is armed; state 1 loads it
const NEAR := 70.0                 # 0x822ebef0: |dx| <= 70 walks backwards, >= 130 forwards, between keeps the direction
const FAR := 130.0
const HOLD_FROM := 1.33467         # 0x821dfff8: the held cast pose restarts anim 1 at this time (80 ticks)
const GLYPH_UP := 50.0             # 0x822ea9c0 state 3: the glyph is made at the part point - (0, 50) (vector 0x821f8b40)
const SHOT_DX := 16.0              # Aux 0x822ea730: part point + (+-16, -12) (0x821bdd38, 0x821bf80c)
const SHOT_UP := 12.0
const ABSORB_R := 400.0            # 0x822ec240 (0x821eb7e0): the glyph's absorber must be within 400 px
const FADE_T := 2.0                # state 8: alpha = 1 - clamp(t x 0.5)
const GRAVITY := 400.0             # +0xf354 = 0x821eb7e0 set in OnDeath, read by the part integrator 0x82247fd0
const REST := 0.5                  # f2 of 0x82247d00
const SPIN_MIN := 6.2831855        # 0x821df6c0 / 0x821dfe6c: spin frand(2 pi, 3 pi), sign opposite to the part's vx
const SPIN_MAX := 9.424778
const SPEED_MIN := 0.5             # launch speed = hit power x frand(0.5, 1.2) (0x82103838 / 0x821c0710)
const SPEED_MAX := 1.2
const DIE_FRAME := 23              # Load: 0x82242c88(this, 0x17), frame "SKEL7_17" = 5 parts [canvas x, y, w, h]
const DIE_PARTS := [[56, 55, 16, 16], [64, 70, 16, 32], [68, 58, 16, 16], [62, 58, 16, 16], [60, 51, 16, 16]]
const SE_DEATH := 0xa8             # SE_EN_SKEL_SMALL_OUT, 0x82599310(0xa8, part point)

const BODY_RECT := [-5, -18, 3, 19]   # 0x82243b08(this, 0): box 0 of frame 0 (64, 59, 8 x 37) - pivot (69, 77), unflipped
var terrain := EnemyTerrain.new()  # probe lists / +0x125 / +0x126 / g
var grav := true                   # +0x11d (base ctor value, never written by the class)
var grounded := false              # not +0x126
var _prev_pt := Vector2.INF
var staged := false                # placed by StageObjects (first-frame exe drop there); tests drop it here
var timer := 0.0                   # +0xf454
var dir_x := 1.0                   # +0xf448: the walk direction (Load: +1 when rand(0, 100) < 50, else -1)
var armed := false                 # +0xf459: a cast is pending until the next walk loop end
var failed := false                # +0xf467: the glyph was absorbed once: it never casts again
var hit_latch := false             # +0xf460 (the damaged slot 0x822eb638)
var shot_flag := false             # +0xf494 (the Aux throws the beam)
var looped := false                # sprite +0x4a == 0: the anim wrapped (the exe tests "not looped" = +0x4a != 0)
var spawn_room := 0                # +0xe4
var glyph: EnemyMazeSpell = null   # +0xf45c
var spawn_shot: Callable = Callable()
var on_se: Callable = Callable()
var parts: Array = []              # death pieces [sprite, velocity, spin, restitution]
var _hit_power := 0.0              # +0x1cc: the attack object's +0x18 knock speed (floor 0), hit routine 0x82246df0
var _hit_dir := Vector2.ZERO       # +0x1b4: unit(attacking region +0x20 vector) or unit(victim centre - attacker centre) (0x823c7010)
var hit_from := Vector2.INF        # HitCheck.mark_attack
var hit_knock := 0.0
var hit_vec := Vector2.ZERO

func _init() -> void:
	art_dir = -1
	origin_shift = Vector2(-PIVOT_X, -(PIVOT_Y + FEET_BELOW))   # frame pivot = the exe point; the Godot position is the feet
	zone_wait_from_kill = true   # the death state never frees the object (+0x1d2 is set at the kill)

func _pivot_x() -> float:   # the sprite and the boxes mirror about the pivot (the exe point)
	return 0.0

func _pt() -> Vector2:   # part 0 point = +0x58
	return position + Vector2(0.0, -FEET_BELOW)

func _tp() -> Vector2:   # +0x60 / 0x8224f358: the target player's body centre
	if target == null or not is_instance_valid(target):
		return _pt()
	return target.target_point() if target.has_method("target_point") else target.position

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	spr.animation_looped.connect(func() -> void: looped = true)

# Load 0x822ea478 (+0xf448 = +-1 by rand(0, 100) < 50), Init 0x822ea548 (facing from the set.dat flip: set by the stage; the drop is the stage's exe drop).
func _init_state() -> void:
	if not staged:
		_snap_floor()
	terrain.g = 1.0
	terrain.register_rect(BODY_RECT[0], BODY_RECT[1], BODY_RECT[2], BODY_RECT[3])
	fall_t = 0.0
	_prev_pt = Vector2.INF
	dir_x = 1.0 if rng.randi() % 100 < 50 else -1.0
	spawn_room = hit.room_px(_pt()) if hit != null else 0
	state = S_INIT
	timer = 0.0
	armed = false
	failed = false
	hit_latch = false
	shot_flag = false
	looped = false

# Exe order (base update 0x82241300 / tick 0x822417e0): mover vt+0x74 (step capped at 8 px per 1/60 s), Think, then the resolve 0x82243ea8.
# The terrain works on the exe point (_pt(), 19 px above the feet); the step also runs in the death state (+0x125 stays set).
func _physics_process(dt: float) -> void:
	own_move = true
	var d := minf(dt, Player.DT_MAX)
	var run := not removed and not puppet and active and not petrified
	if run:
		_ensure_init()
		terrain.pos = _pt()
		terrain.vel = vel
		terrain.movable = true
		terrain.move(d)
		position = terrain.pos - Vector2(0, -FEET_BELOW)
	super(dt)
	if run and not removed:
		_terrain_step(d)

func _terrain_step(dt: float) -> void:
	if _prev_pt == Vector2.INF:
		_prev_pt = _pt()
	if hit != null and terrain.registered:
		terrain.pos = _pt()
		terrain.prev = _prev_pt
		terrain.vel = vel
		terrain.gravity_on = grav
		terrain.air_t = fall_t
		terrain.resolve(hit, dt)
		position = terrain.pos - Vector2(0, -FEET_BELOW)
		vel = terrain.vel
		fall_t = terrain.air_t
		grounded = not terrain.in_air
	_prev_pt = _pt()

# FUN_8225cec0(0, sprite, anim, loop, 0, 1): restarts only when the anim changed or has ended; a restart sets +0x4a (not looped yet).
func _play(anim: int, loop: bool) -> void:
	var n := "a%03d" % anim
	var again := not (spr.animation == StringName(n) and spr.is_playing())
	play(anim, loop)
	if again:
		looped = false

# The held cast pose: anim 1 forced to restart at 1.33467 s (80 ticks), no loop.
func _play_from(anim: int, secs: float) -> void:
	var n := "a%03d" % anim
	sf.set_animation_loop(n, false)
	spr.speed_scale = 1.0
	spr.play(n)
	var left := secs * 60.0
	var fr := 0
	var cnt := sf.get_frame_count(n)
	while fr < cnt - 1 and left >= sf.get_frame_duration(n, fr):
		left -= sf.get_frame_duration(n, fr)
		fr += 1
	spr.set_frame_and_progress(fr, clampf(left / maxf(sf.get_frame_duration(n, fr), 0.001), 0.0, 0.999))
	looped = false
	_place_sprite()

func _consume_loop() -> bool:   # the exe returns while +0x4a != 0 (the anim did not wrap this update)
	var l := looped
	looped = false
	return l

# 0x822ebb20(l, r, u, d): the target point inside the box about the part point.
func _box(b: Array) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var t := _tp()
	var p := _pt()
	return t.x >= p.x - b[0] and t.x <= p.x + b[1] and t.y >= p.y - b[2] and t.y <= p.y + b[3]

# 0x822ebd18 (offline): timer >= 3.5 and the target in the cast box.
func _can_cast() -> bool:
	return timer >= CAST_TIMER and _box(CAST_BOX)

# 0x822ebdd8: face the target (right when its x is greater); true when the facing changed.
func _face() -> bool:
	var want := 1 if _tp().x > _pt().x else -1
	if facing == want:
		return false
	facing = want
	return true

# 0x822ebef0: |dx| <= 70 walk away from the facing, >= 130 along it, between keeps the old direction (returns false).
func _keep_distance() -> bool:
	var dx := absf(_tp().x - _pt().x)
	if dx > NEAR:
		if dx < FAR:
			return false
		dir_x = float(facing)
	else:
		dir_x = -float(facing)
	return true

func _walk_vel() -> void:   # vel = (+0xf448, +0xf44c) x +0xf450
	vel = Vector2(dir_x * WALK_SPEED, 0.0)

# 0x822ea728 absorber (0x822ec240 offline): the player whose DLL vt+0x254 is set (Shanoa holding Up) within 400 px.
func _absorber() -> Node2D:
	if target == null or not is_instance_valid(target) or not target.has_method("absorbs_glyphs") or not target.absorbs_glyphs():
		return null
	return target if _tp().distance_to(_pt()) < ABSORB_R else null

# ---- Think 0x822ea9c0
func _think(dt: float) -> void:
	match state:
		S_INIT:
			_play(ANIM_IDLE, true)
			state = S_WAIT
		S_WAIT: _s_wait()
		S_IDLE: _s_idle()
		S_WALK: _s_walk(dt)
		S_CAST: _s_cast()
		S_SHOT:
			if anim_finished():
				_play(ANIM_HOP, false)
				state = S_HOP
		S_HOP:
			if anim_finished():
				state = S_PAUSE
		S_PAUSE: _s_pause(dt)
		S_DIE: _s_die(dt)
	_aux()

# state 1 (0x822eaa4c): at a loop end of the idle anim, with a target: asleep until a hit or the target in the 500 x 200 box inside the spawn room.
func _s_wait() -> void:
	if not _consume_loop() or target == null:
		return
	if not hit_latch:
		if hit != null and hit.room_px(_tp()) != spawn_room:
			return
		if not _box(WAKE_BOX):
			return
	timer = CAST_TIMER
	_wake()

func _s_idle() -> void:   # state 2 (0x822eabe8): no latch, no room test; the timer restarts from 0
	if not _consume_loop() or target == null:
		return
	if not _box(WAKE_BOX):
		return
	timer = 0.0
	_wake()

func _wake() -> void:
	_face()
	_keep_distance()
	_walk_vel()
	_play(ANIM_WALK, true)
	state = S_WALK

# state 3 (0x822eacf4)
func _s_walk(dt: float) -> void:
	timer += dt
	if not armed and _can_cast():
		armed = true
	if not _consume_loop():
		return
	if armed and not failed:   # cast: stop, anim 1, the glyph at the part point - (0, 50)
		vel = Vector2.ZERO
		fall_t = 0.0   # 0x822eae18
		_play(ANIM_CAST, false)
		_cast_glyph()
		armed = false
		shot_flag = false
		state = S_CAST
		return
	if target == null:
		_go_idle()
		return
	_face()
	if _keep_distance():
		_walk_vel()

func _go_idle() -> void:   # 0x822eaf10: vel 0, anim 4 loop, state 2
	vel = Vector2.ZERO
	fall_t = 0.0   # 0x822eaf0c
	_play(ANIM_IDLE, true)
	state = S_IDLE

# 0x822ec610: the spell object kind 3 (made at part - (0, 50), mode = the sprite mirror)
func _cast_glyph() -> void:
	var par := get_parent() if get_parent() != null else self
	var p := _pt()
	glyph = EnemyMazeSpell.spawn(par, Vector2(p.x, p.y - GLYPH_UP), 3, facing != art_dir, rng.randi())

# state 4 (0x822eafe4): holds the cast pose, follows the glyph. Done (result 4) -> the beam; taken (result 3, a Shanoa absorbed it) -> hop back, never casts again.
func _s_cast() -> void:
	if anim_finished():
		_play_from(ANIM_CAST, HOLD_FROM)
	if glyph == null or not is_instance_valid(glyph):
		state = S_PAUSE
		return
	glyph.set_target(_absorber())
	if glyph.result == 4:
		glyph.remove()
		glyph = null
		_play(ANIM_SHOT, false)
		shot_flag = true
		state = S_SHOT
	elif glyph.result == 3:
		failed = true
		glyph.remove()
		glyph = null
		_play(ANIM_HOP, false)
		state = S_HOP

# state 7 (0x822eb3d4): the cooldown field +0xf48c is 0 offline, so it leaves at once: timer 0, then idle (no target) or the walk
func _s_pause(_dt: float) -> void:
	timer = 0.0
	if target == null:
		_go_idle()
		return
	_face()
	_keep_distance()
	_walk_vel()
	_play(ANIM_WALK, true)
	state = S_WALK

# Aux 0x822ea730: when +0xf494 is set the beam (Nitesco, glyph id 3) is made at part + (+-16, -12), owner = this enemy (length 100, not followed)
func _aux() -> void:
	if not shot_flag:
		return
	shot_flag = false
	var p := _pt()
	var at := Vector2(p.x + (SHOT_DX if facing > 0 else -SHOT_DX), p.y - SHOT_UP)
	var s := EnemyGlyphShot.new()
	s.setup_glyph(ShanoaGlyphShot.NITESCO, facing, atk, at - Vector2(ShanoaGlyphShot.NITESCO_OFFSET.x * facing, ShanoaGlyphShot.NITESCO_OFFSET.y), 1, 0, 0)
	s.atk = atk
	CharlotteBound.tag(s, self, 1867)   # BS-C2: Piercing Beam (only this enemy-owned instance)
	if is_solid.is_valid():
		s.is_solid = is_solid
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	elif get_parent() != null:
		get_parent().add_child(s)

# vt+0x84 0x822eb638: a hit that does not kill sets the awake latch +0xf460
func _on_hit_alive() -> void:
	hit_latch = true

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if hit_from != Vector2.INF or hit_vec != Vector2.ZERO:   # 0x82246df0 (as enemy_skeleton.gd)
		var hb := hurt_boxes()
		var vc: Vector2 = hb[0].get_center() if not hb.is_empty() else _pt()
		_hit_dir = hit_vec.normalized() if hit_vec != Vector2.ZERO else (vc - hit_from).normalized()
		_hit_power = maxf(hit_knock, 0.0)
	elif target != null and is_instance_valid(target):   # no attacker record: the target as the attacker, knock 0
		_hit_dir = (position - target.position).normalized()
		_hit_power = 0.0
	hit_from = Vector2.INF
	hit_knock = 0.0
	hit_vec = Vector2.ZERO
	return super(power, flags, dragon_helm, berserker)

# OnDeath 0x822eb650: SE 0xa8, vel 0, body hidden, the frame-23 pieces launched by 0x82247d00, the glyph dropped, gravity 400, timer 0, state 8.
func _on_death() -> void:
	if state >= S_DIE:
		return
	vel = Vector2.ZERO
	fall_t = 0.0   # 0x822eb6a4
	if on_se.is_valid():
		on_se.call(SE_DEATH, _pt())
	else:
		SePlayer.play(SE_DEATH, _pt())
	if glyph != null and is_instance_valid(glyph):
		glyph.remove()
	glyph = null
	spr.visible = false
	timer = 0.0
	state = S_DIE
	_fling()

# 0x822eb650 loop: per piece the hit direction u (unit) is turned by k x frand(0.26, 0.52) (sign by u.x; k = 0.5 when u.y > 0 else 1), the speed is
# +0x1cc x frand(0.5, 1.2) (no zero-knock branch: a hit without knock speed leaves the pieces in place), the spin frand(2 pi, 3 pi); restitution 0.5.
func _fling() -> void:
	_clear_parts()
	if sf == null or not sf.has_meta("frames"):
		return
	var f = sf.get_meta("frames")[DIE_FRAME]
	var tex := load("%s/frames/%03d.png" % [asset_dir, DIE_FRAME]) as Texture2D
	if tex == null:
		return
	var mirror := facing != art_dir
	var u := _hit_dir
	for i in DIE_PARTS.size():
		var pdef: Array = DIE_PARTS[i]
		var s := Sprite2D.new()
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(pdef[0] - f.ox, pdef[1] - f.oy, pdef[2], pdef[3])
		s.texture = at
		s.material = spr.material
		s.centered = true
		s.flip_h = mirror
		s.top_level = true
		s.z_index = z_index
		var cx: float = pdef[0] + pdef[2] * 0.5
		if mirror:
			cx = 2.0 * PIVOT_X - cx
		s.global_position = to_global(Vector2(cx - PIVOT_X, pdef[1] + pdef[3] * 0.5 - (PIVOT_Y + FEET_BELOW)))
		add_child(s)
		var k := 0.5 if u.y > 0.0 else 1.0
		var turn := rng.randf_range(-0.52 * k, -0.26 * k) if u.x > 0.0 else rng.randf_range(0.26 * k, 0.52 * k)
		var v := u.rotated(turn) * _hit_power * rng.randf_range(SPEED_MIN, SPEED_MAX)
		var spin := rng.randf_range(SPIN_MIN, SPIN_MAX) * (1.0 if v.x > 0.0 else -1.0)   # exe spin negative when vx > 0 (0x822eba6c); exe angle = -Godot rotation
		parts.append([s, v, spin, REST])

# state 8 (0x822eb4dc): the pieces fade linearly over 2.0 s, then they are hidden (state 9: nothing more happens; the object is never freed)
func _s_die(dt: float) -> void:
	_integrate(dt)
	timer += dt
	var a := 1.0 - clampf(timer * 0.5, 0.0, 1.0)
	for p in parts:
		(p[0] as Sprite2D).modulate.a = a
	if timer >= FADE_T:
		_clear_parts()
		state = S_END
		removed = true
		visible = false

# The part integrator 0x82247fd0 (see enemy_skeleton.gd): pos += v dt; a part in the floor is pushed out along one axis, that component reflected,
# v *= restitution (stops when restitution |v| < 1), else v.y += 400 dt; angle += spin dt.
func _integrate(dt: float) -> void:
	for p in parts:
		var s: Sprite2D = p[0]
		var v: Vector2 = p[1]
		var q := s.global_position + v * dt
		if hit != null and hit.floor_ofs(int(q.x), int(q.y), false, true) != 0:
			var px := hit.edge_r(int(q.x), int(q.y), true) if v.x > 0.0 else hit.edge_l(int(q.x), int(q.y), true)
			var py := hit.floor_ofs(int(q.x), int(q.y), false, true) if v.y > 0.0 else hit.ceil_ofs(int(q.x), int(q.y), true)
			if py != 0 and (px == 0 or absi(py) <= absi(px)):
				q.y += py
				v.y = -v.y
			else:
				q.x += px
				v.x = -v.x
			if float(p[3]) * v.length() < 1.0:
				v = Vector2.ZERO
				p[2] = 0.0
			else:
				v *= float(p[3])
				p[2] *= float(p[3])
		else:
			v.y += GRAVITY * dt
		p[1] = v
		s.global_position = q
		s.rotation = wrapf(s.rotation + p[2] * dt, -PI, PI)

func _clear_parts() -> void:
	for p in parts:
		if is_instance_valid(p[0]):
			p[0].queue_free()
	parts.clear()

func _exit_tree() -> void:
	_clear_parts()

func _reset() -> void:
	_clear_parts()
	if glyph != null and is_instance_valid(glyph):
		glyph.remove()
	glyph = null
	modulate.a = 1.0
	spr.visible = true
	visible = true
	vel = Vector2.ZERO
	_first = true   # Init (state 0) runs again

func hurt_boxes() -> Array:
	return [] if state >= S_DIE else super.hurt_boxes()

func contact_boxes() -> Array:
	return [] if state >= S_DIE else super.contact_boxes()
