# Puppet Master (`puppet`, boss of 00_01; vtable 0x821e29e0, factory 0x822accc0; docs/enemies/puppet.md). Built from the exe notes:
# four 3-joint IK limbs (CCD, 0x822b9180), the state machine 0..9 (Think 0x822adee8), the chooser 0x822af728, entrance 4, doll summon 6,
# death 8, boxes 0x822ae730, draw 0x822ae4f0.
# BUILT (re-read 2026-11-05, docs/enemies/puppet.md "Re-read 2026-11-05"): limbs (ONE CCD sweep per update, 0x822b9180) + idle follower (0x822b60c8), hand sway,
# draw, entrance (camera space), the chooser with the persistent roll +0xf670, state 5 crawl, state 6 doll summon (live doll counter), state 7 Puppet Switch,
# doll class (puppet_doll.gd), hit / death / shatter (state 8), sounds, chest via StageObjects.boss.
# 2026-11-13 / 14 (closing passes): the entrance starts on +0x117 (his first frame at camera zoom 1.0), the room check only starts the fight
# (boss cue); death music stop + FINISH voice. OPEN (docs/enemies/puppet.md "Re-read 2026-11-14"): the online-only paths (read, M5), the runtime
# frame of +0x116 against the stage intro (live read).
class_name EnemyPuppet extends EnemyBase
# Local part ranks 2..30 represent small native depth differences, not jumps
# across the draw bands.
const PART_DEPTH_MAX := 30
# Init 0x822ace58: vt+0xb0(5) on every part = render layer 5: he hangs in front of the players. The ranks 2..30 on top of this z end below DrawOrder.DEBRIS.
const LAYER_Z := DrawOrder.FRONT + 8 - PART_DEPTH_MAX

signal boss_fight_started   # driver 0x822ad018, fight start (+0xf664 0 -> 1): 0x82599f08(0) = boss cue (BgmPlayer.boss_start); 0x82224210(5, 0) = online presence
signal boss_music_stop      # death sub 0: sound manager [0x8291d9d0]+0x24 = 1 (BgmPlayer.stop_music: the boss music fades out)
signal player_voice(cue)    # death sub 0: the killer (+0xfc34) says FINISH1 / 2 (0x82453960, 0x10 | inverted random bit 8), as Gergoth / Menace

const S_IDLE := 0
const S_WAIT := 3         # one-step sway wait, rdy for the chooser
const S_ENTER := 4
const S_CRAWL := 5
const S_DOLLS := 6
const S_SWITCH := 7
const S_DEATH := 8
const S_WIN := 9          # every player dead: the win laugh (0x822b5188)
const D2R := 0.01745329

# Limb build table (0x829038f4 + set * 0x80 + limb * 0x20): [offx, offy, len01, ang0, len12, ang1, min1, max1] (degrees; limits in rad)
const SET1 := [
	[20.0, -32.0, 64.0, 30.0, 52.0, -60.0, -2.0944, 0.0],
	[-20.0, -32.0, 64.0, 150.0, 52.0, -120.0, 0.0, 2.0944],
	[20.0, 8.0, 64.0, 10.0, 52.0, -100.0, -2.0944, 0.0],
	[-20.0, 8.0, 64.0, 170.0, 52.0, -80.0, 0.0, 2.0944]]
const LIM0 := [[-PI, 0.0], [0.0, PI], [-PI, 0.0], [0.0, PI]]   # state 6 entry resets the limits (0x822b65e0)
const RATE := PI            # IK step rate (rad/s x dt per sweep)
const MAX_SWEEPS := 120     # 0x822b6738: round(2 pi / (rate x dt)) at 60 fps

const FR_ARM := 7
const FR_FORE := 8
const FR_HAND := 42
const FR_EYE := 61
const FR_NULL := 64
const FR_HEAD_BURST := 39
const HAND_ANIM := 4

var awake_fight := false      # +0xf664
var armed := false            # +0xf665
var atk_t := 0.0              # +0xf668
var atk_iv := 0.0             # +0xf66c
var rdy := false            # +0xf3b8
var dying := false            # +0xf3c5
var sub := 0                  # +0xf3ac
var t := 0.0                  # +0xf3c0
var dolls := 0                # +0xf67c: LIVE state-6 dolls (0x822b7ec8 prunes the handle list +0xf684 every update outside state 6)
var pick := -1                # +0xf670: the rolled state (6 / 7), retried every frame until it starts
var _s6_dolls: Array = []     # the handle list +0xf684 (state 6 dolls only; the crawl dolls are not registered)
var _prev_pos := Vector2.ZERO
var sw_ph := [0.0, 0.0, 0.0, 0.0]    # +0xf42c + i x 4: hand sway phase
var sw_amp := [0.0, 0.0, 0.0, 0.0]   # +0xf43c + i x 4: hand sway amplitude
var follow_from := 0
var limbs: Array = []         # [{pos:[3], ang:[2], len:[2], amin, amax, want, from, to, et, edur, wait}]
var eye_l: Sprite2D = null
var eye_r: Sprite2D = null
var cloth: Sprite2D = null
var arms: Array = []          # per limb: [upper Sprite2D, fore Sprite2D, hand AnimatedSprite2D]
var parts_hidden := false
var strings := false          # pass 1 (entrance): strings drawn
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()
var on_shake: Callable = Callable()   # test hook (duration, amp, nMin, nMax); default: the viewport's PlayerCamera
var maiden_points: Array = [] # [{pos, flag, node}] anchors (the stage's ironMaiden gimmicks, wired by StageObjects)
var _dolls: Array = []
var _shards: Array = []       # {n: Sprite2D, v, delay, landed}
var _burst: Array = []
var _dst_y := 0.0
var low_hp := false           # +0xf594: HP / max <= 0.75
var s5_done := false          # +0xf595
var has_target := false       # +0xf6fc valid
var maiden_pos := Vector2.ZERO   # +0xf700 (pushed 80 px toward the body)
var maiden_cur := -1          # index of the current anchor in maiden_points
var hold := [false, false, false, false]   # limbs driven by the crawl, not by the idle follower
var anchor := -1              # +0xf5d8
var reach_i := -1             # +0xf5dc
var reach_ph := 0             # +0xf658, the reach runs beside the body (0x822b2198)
var grab := Vector2.ZERO      # +0xf5a8, moves with the body
var plant := Vector2.ZERO     # +0xf5b0, the planted hand
var body_from := Vector2.ZERO
var body_to := Vector2.ZERO
var crawl_dir := Vector2.ZERO   # +0xf5b8 (start vector, 0 until the first crawl)
var sw_limb := -1             # +0xf694
var sw_count := 0             # +0xf710
var weak_n := 0               # +0xf6bc
var weak_broken := false      # +0xf6e4
var decision := -1            # +0xf6e6 (-1 open, 0 success, 1 fail)
var sw_t := 0.0               # +0xf3bc
var reply := 0                # +0xf6a8/9: 0 none, 1 caught (0x212), 2 failed (0x213)
var doll_v := 0.0             # +0xf6b8
var fall_pt := Vector2.ZERO   # +0xf6b0
var doll_pt := Vector2.ZERO   # +0xf708 / +0xf70c
var doll_spr: Sprite2D = null # part 14
var maiden_request: Callable = Callable()   # (boss, maiden index, target) -> the ironMaiden gimmick takes the player (not built: no reply = fail after 1.5 s)
var hit_part := -1
var hand_ang := [0.0, 0.0, 0.0, 0.0]   # +0xf41c + i x 4: 0 from the ctor; eased to the reach direction by the crawl (record +0xf608 + i x 0x14)
var hand_rec := [0.0, 0.0, 0.0, 1.0]     # from, to, t, duration of the reaching limb's hand record
var hand_loop := [true, true, true, true]   # anim object +0x1c of limb part 1 + i: anim 4 loops from the entrance (0x822b033c) until a call plays it once
var sw_rep := [0, 0, 0, 0]               # +0xf698 + i: anim 4 replays of the free hands in state 7 sub 1 (limit 3, DAT_821be748)
var sparkle: PuppetFx = null
const FLIP_LIM := [[0.0, PI], [-PI, 0.0], [0.0, PI], [-PI, 0.0]]
var flip: Array = [0.0, 0.0, 0.0, 0.0, 0.0]
var drop_t := 0.0             # +0xf718
var mouth := 0                # +0xf720: phase of the crawl's doll drop

func _init() -> void:
	art_dir = 1
	boss = true
	target_ui_offset = Vector2(0.0, -5000.0)   # ctor 0x822aca54 (0x821f98e0): the Target label sits far above the screen until the entrance ends

func _se(cue: String) -> void:
	SePlayer.play_cue(cue, position)

func _frame_sprite(frame: int, z: int) -> Sprite2D:
	var f = sf.get_meta("frames")[frame]
	var s := Sprite2D.new()
	s.texture = OpdLoader.held("%s/%s" % [asset_dir, f.png])
	s.material = spr.material
	s.centered = false
	s.offset = Vector2(f.ox, f.oy)
	s.z_index = z
	add_child(s)
	return s

var _lmb := PuppetLimbs.new(self)   # M10 P4: puppet_limbs.gd
func _aim(s: Node2D, from: Vector2, to: Vector2, mirror: bool) -> void:
	_lmb._aim(s, from, to, mirror)
func _build_limbs() -> void:
	_lmb._build_limbs()
func _draw_limbs() -> void:
	_lmb._draw_limbs()
func _fk(i: int) -> void:
	_lmb._fk(i)
func _follow(i: int, dt: float) -> void:
	_lmb._follow(i, dt)
func _limbs_update(dt: float, from_i := 0) -> void:
	_lmb._limbs_update(dt, from_i)
func _make_parts() -> void:
	_lmb._make_parts()
func _reset_limits() -> void:
	_lmb._reset_limits()
func _solve(i: int, dt: float) -> void:
	_lmb._solve(i, dt)
func _sweep(i: int, dt: float) -> bool:
	return _lmb._sweep(i, dt)

static func _dirv(a: float) -> Vector2:   # rot(-a) x (1, 0)
	return Vector2(cos(a), -sin(a))

static func _wrap(x: float) -> float:   # x - trunc(x / 2pi) x 2pi (0x822b9180, 0x822b8eb0)
	return x - float(int(x / TAU)) * TAU

# Joint angles are RELATIVE (CONFIRMED 2026-11-10): the build table 0x829038f4 gives absolute directions (ctor 0x822b52a8 places each joint with
# R(-angle) x (1, 0) from the axis), and adding a joint (0x822b8eb0) stores the previous joint's angle as the signed angle from the segment before it
# (joint 0: from the axis (1, 0)). The forward pass (0x822b9180 / 0x822b98d0) carries the direction: dir_k = R(-a_k) dir_(k-1). The joint-1 limits
# (elbow bend side) apply to the relative angle; every table pose lies inside them only this way.
static func _set_angles(r: Array) -> Array:
	var a0: float = r[3] * D2R
	return [a0, _rel(a0, r[5] * D2R)]

static func _rel(a0: float, a1_abs: float) -> float:   # signed angle (0x825c0d50) from dir(a0) to dir(a1_abs), in [-pi, pi]
	var d := fposmod(a1_abs - a0 + PI, TAU) - PI
	return d


# 0x822b7798 -> line 0x82473db8: vertex 0 (the hand) bytes ff ff ee + alpha x 0.784, vertex 1 (the top) 5e 5e 5e + alpha x 0.502; the colour word
# is R, G, B, A (listing: the fourth byte is the one scaled by the pass-1 alpha +0xf3f8, which is 255 while the strings show).
const STRING_COLS := [Color(1.0, 1.0, 0.933333, 0.784314), Color(0.368627, 0.368627, 0.368627, 0.501961)]   # Color8(ff, ff, ee, 200), Color8(5e, 5e, 5e, 128)

func _draw() -> void:
	if not strings:
		return
	for i in 4:
		var p: Vector2 = limbs[i].pos[2] - position
		draw_polyline_colors(PackedVector2Array([p, Vector2(p.x, -position.y / maxf(scale.y, 0.01))]), PackedColorArray(STRING_COLS), 1.0)   # up to world y 0

# ---- lifecycle
func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	z_index = LAYER_Z
	_dst_y = position.y
	_build_limbs()
	_make_parts()
	atk_iv = 0.0   # ctor 0x822ac0b8: +0xf66c = 0, the first roll comes at once
	_draw_limbs()

func camera_focus() -> Array:   # vt+0x7c 0x822ae708: the set.dat point (+0xf3cc / +0xf3d0) and the 8.5 s entrance hold
	return [spawn_pos if spawn_pos != Vector2.ZERO else position, 8.5]

func _init_state() -> void:   # Init 0x822ace58
	state = S_IDLE
	play(0, true)
	facing = 1
	visible = false   # Init hides the parts (vt+0x20(0)); Draw shows nothing until pass 1 (+0xf3d8, entrance sub 0) or pass 0 (+0xf3c8)

func _exit_tree() -> void:
	for d in _dolls:
		if is_instance_valid(d):
			d.cancel.call_deferred()   # the parent takes no new child (the fire) inside this call
	_dolls.clear()

func _awake_check() -> bool:   # driver 0x822ad018: a player in the boss's room starts the fight
	if target == null:
		return false
	if room_at.is_valid():
		return room_at.call(position) == room_at.call(target.position)
	return position.distance_to(target.position) < 400.0

func _on_death() -> void:   # death request vt+0x58 0x822af140
	if state != S_DEATH and not dying:
		dying = true
		rdy = true

func _on_hit_alive() -> void:
	if not awake_fight:
		_fight_start()   # +0xf3c9 (hit before the fight) takes the same driver path

func _fight_start() -> void:   # driver 0x822ad018: once, boss cue 0x82599f08(0) + 0x82224210(5, 0), +0xf664 = 1 (online: message type 3)
	awake_fight = true
	boss_fight_started.emit()

func _enter(s: int) -> void:
	if state == S_IDLE and s != S_IDLE:
		visible = true   # leaving state 0: pass 1 (entrance sub 0) or pass 0 is drawn from now on
	state = s
	sub = 0
	t = 0.0
	rdy = false

func _change(s: int) -> void:   # 0x822afbd8
	_enter(s)

func _shift_targets() -> void:   # the limb records (+0xf48c from / to) are in rope (body relative) space: they move with the body, except the planted crawl anchor
	var d := position - _prev_pos
	if d != Vector2.ZERO:
		for i in 4:
			if state == S_CRAWL and i == anchor:
				continue
			limbs[i].want += d
			limbs[i].from += d
			limbs[i].to += d
		if state == S_CRAWL:
			grab += d

func _hand_sway(dt: float) -> void:   # Think 0x822adee8 head: the hand angle +0xf41c = sin(5 x phase) x amplitude for every limb not owned by the crawl (+0xf5d8 / +0xf5dc)
	for i in 4:
		if i == anchor or i == reach_i:
			continue
		sw_ph[i] += dt
		hand_ang[i] = sin(fposmod(sw_ph[i] * 5.0, TAU)) * sw_amp[i]   # DAT_8291f9f4 = 5
		var dec := 0.1208305 * dt * (2.5 if i == sw_limb else 1.0)    # DAT_828f62c8, x DAT_821d4ac4 for the switch limb
		sw_amp[i] = maxf(sw_amp[i] - dec, 0.0)

func _think(dt: float) -> void:
	_tick_active()
	_driver()
	if not think_on:
		return   # base Tick 0x822417e0: no Think before +0x117 (nothing is drawn in state 0 either)
	_hand_sway(dt)
	_prev_pos = position
	match state:
		S_IDLE: _idle()
		S_WAIT: _wait(dt)
		S_ENTER: _enter_step(dt)
		S_DOLLS: _dolls_step(dt)
		S_CRAWL: _crawl_step(dt)
		S_SWITCH: _switch_step(dt)
		S_DEATH: _death_step(dt)
		S_WIN: _win_step()
		_: _wait(dt)
	if state != S_SWITCH:
		_hand_poll()
	for i in 4:   # a looping anim 4 wraps (+0x1c set)
		var hh: AnimatedSprite2D = arms[i][2]
		if hand_loop[i] and hh.animation == &"a004" and not hh.is_playing():
			hh.play("a004")
	_shift_targets()
	if state != S_DEATH:
		_limbs_update(dt, follow_from if state == S_DOLLS else (4 if state == S_ENTER and sub < 6 else 0))   # entrance subs 0..5 drive the hands themselves
	rotation = -body_ang if state == S_ENTER else 0.0   # +0xf3dc is counter-clockwise (0x822b6950 vt+0x64)
	_draw_limbs()
	if dolls != 0 and state != S_DOLLS:   # 0x822ad480: +0xf67c = 0x822b7ec8() = the handles still alive
		_s6_dolls = _s6_dolls.filter(func(d) -> bool: return is_instance_valid(d) and not d.dead)
		dolls = _s6_dolls.size()
	_chooser(dt)
	_prev_pos = position
	if strings or not _shards.is_empty():
		queue_redraw()
	_update_shards(dt)
	_mouth_step(dt)

# Think (vt+0x70) runs only while the enemy is active (+0x117, base Tick 0x822417e0), so the entrance does NOT wait for a player in his room.
# +0x117 comes from the Puppet's own Tick 0x822ae278 in state 0 once the camera zoom ([0x8291d9b8]+0x298) is 1.0 (|z - 1| <= 1e-5; 1.0 without
# a camera manager): the camera manager is created at zoom 1.0 in stage-flow state 2 (0x82596d38 -> 0x82597050), long before the intro, so this
# is true at once; the stage-start broadcast vt+0x54 (0x822ae1a8, stage-flow state 10) sets it too. The object manager runs every object's
# driver / Tick / Draw each frame with dt > 0 (0x825bf680, 0x825bd7d0, 0x825bd850) with no stage-intro gate (2026-11-14), so the entrance starts
# on his first initialised frame (+0x116: his sprite loads done, 0x82242798 / 0x82591728), during stage start, not after the intro.
var think_on := false         # +0x117 for this class (EnemyBase.active stays true so the Tick part below runs every frame)
var cam_zoom: Callable = Callable()   # test hook; default: the viewport's PlayerCamera `z`, no camera = 1.0

func _zoom() -> float:
	if cam_zoom.is_valid():
		return cam_zoom.call()
	var vp := get_viewport()
	var c = vp.get_camera_2d() if vp != null else null
	if c != null and "z" in c:
		return c.z
	return 1.0

func _tick_active() -> void:   # Tick 0x822ae278 head: state 0 at zoom 1.0
	if not think_on and state == S_IDLE and absf(_zoom() - 1.0) <= 1e-5:
		think_on = true

func stage_start() -> void:   # vt+0x54 0x822ae1a8 (stage-start broadcast): +0x117 in any state
	think_on = true

func _idle() -> void:   # Think state 0: straight into the entrance (state 1 does the same)
	if think_on and not dying:
		_change(S_ENTER)

# Driver 0x822ad018: while the fight has not started (+0xf664) and pass 1 is not shown (+0xf3d8, the entrance), a player in the boss's room
# starts it (boss cue, +0xf664 = 1); a hit before that does the same (+0xf3c9). The chooser rolls only with +0xf664 and +0xf665 (armed by the entrance end).
func _driver() -> void:
	if not awake_fight and state != S_ENTER and not dying and not removed and _awake_check():
		_fight_start()

# ---- state 4 entrance (0x822aff70, all subs read 2026-11-03). Pass 1 = the boss itself shown camera-relative and scaled (the exe moves +0x58 there and
# draws pass 1 only, +0xf3d8); pass 0 appears in sub 8 while a growing, fading copy of pass 1 is left behind; sub 9 snaps the body to the set point.
# FUN_82472ec0 = view height in world px; the view rect comes from `view_rect` (stage / test hook) or the viewport's canvas transform.
var view_rect: Callable = Callable()
var p1_scale := 1.0           # +0xf3f0
var p1_grow := 0.0            # +0xf3f4
var body_ang := 0.0           # +0xf3dc
var ang_v := 0.0              # +0xf3e0
var ang_a := 0.0              # +0xf3e4
var fall_a := 0.0             # +0xf3ec
var ent_t := 0.0             # +0xf3d4: running time of the entrance
var ent_vy := 0.0             # +0x80 y
var bounces := 0              # +0xf3e8
var sway: Array = []          # per limb [phase t, amplitude, phase0]
var _ghost: Node2D = null

func _view() -> Rect2:
	if view_rect.is_valid():
		return view_rect.call()
	var vp := get_viewport()
	if vp == null:
		return Rect2(position - Vector2(200, 120), Vector2(400, 240))
	var inv := vp.get_canvas_transform().affine_inverse()
	var r := vp.get_visible_rect()
	return Rect2(inv * r.position, (inv.basis_xform(r.size)).abs())

func _centre_y() -> float:
	var v := _view()
	return v.position.y + v.size.y * 0.5

var _ent := PuppetEntrance.new(self)   # M10 P4: puppet_entrance.gd
func _enter_step(dt: float) -> void:
	_ent._enter_step(dt)


func _reset_pose() -> void:
	for i in 4:
		limbs[i].amin = SET1[i][6]
		limbs[i].amax = SET1[i][7]
		limbs[i].ang = _set_angles(SET1[i])
		_fk(i)
		limbs[i].want = limbs[i].pos[2]

func _wait(_dt: float) -> void:
	rdy = true

# ---- chooser 0x822af728 (offline host). Read from the listing / decompile 2026-11-05: the roll result lives in +0xf670 and is retried EVERY frame
# while the ready flag is set (the roll itself only every +0xf66c s); a state 7 pick with no limb in reach just returns and tries again next frame.
func accepts_target() -> bool:   # vt+0x48 0x822ae6c0
	return not in_coop()

func _pick_coop() -> void:   # 0x822b5810, every chooser update with 2+ players: of the living ones (no skeletons) the one with the least HP or, 1 in 2, any
	if not in_coop():
		return
	var able := session_players().filter(func(p): return not bool(p.get("dead")) and not SkeletonForm.is_skeleton(p))
	if able.is_empty():
		return
	if rng.randi_range(0, 1) == 0:
		var least: Node2D = able[0]
		for p: Node2D in able:
			if float(p.hp) <= float(least.hp):   # equal: the later one
				least = p
		target = least
	else:
		target = able[rng.randi_range(0, able.size() - 1)]

func _all_players_dead() -> bool:
	var seen := false
	for p in touch_players if not touch_players.is_empty() else [target]:
		if p != null and is_instance_valid(p):
			seen = true
			if not ("dead" in p) or not p.dead:
				return false
	return seen

func _win_step() -> void:
	if sub == 0:
		sub = 1
		parts_hidden = false
		play(0, true)
		_se("VX_PAPET_WIN")
	rdy = dying   # nothing follows but his own death

func _chooser(dt: float) -> void:
	if not rdy:
		return
	if dying:
		_enter(S_DEATH)
		return
	if state != S_WIN and state != S_ENTER and state != S_DEATH and _all_players_dead():   # 0x8245cf08
		_enter(S_WIN)
		return
	if not low_hp and hp / max_hp <= 0.75:   # DAT_82103380, latched
		low_hp = true
	_pick_coop()
	if state == S_ENTER or state == S_DEATH or state == S_DOLLS or state == S_SWITCH or state == S_WIN:
		return
	# state 5 (crawl) once per anchor point: +0xf595 is cleared when a new point is picked and when a state 7 starts
	if low_hp and not s5_done and has_target and sw_count == 0:
		s5_done = true
		_enter(S_CRAWL)
		anchor = -1
		return
	if awake_fight and armed:
		atk_t += dt
		if atk_t >= atk_iv:
			var r := rng.randf_range(0.0, 100.0)   # 0x825c0958(0, 100)
			var thr := 40.0 if dolls == 0 else 0.0   # DAT_821d8f34 while no summoned doll is alive
			pick = S_DOLLS if r < thr else S_SWITCH
			atk_t = 0.0
			armed = false
			atk_iv = 0.5 if hard else rng.randf_range(1.0, 2.0)
			if not in_coop():   # 0x822af728: the extra second is for a single player only
				atk_iv += 1.0
	if pick == S_DOLLS:
		pick = -1
		_release_crawl()
		_enter(S_DOLLS)
		_reset_limits()
		follow_from = 0
		return
	if pick != S_SWITCH:
		return
	# state 7 pick: anchor valid and not sealed, fewer than 3 tries, doll not broken, a limb in reach (0x822b5d48); else a new anchor point
	if has_target and maiden_cur >= 0 and not _sealed(maiden_cur) and sw_count < 3 and not weak_broken:
		sw_limb = _limb_pick(maiden_points[maiden_cur].pos)
		if sw_limb < 0:
			return   # +0xf670 stays 7: tried again next frame
		pick = -1
		sw_count += 1
		s5_done = false
		_release_crawl()
		_enter(S_SWITCH)
		return
	weak_broken = false   # +0xf6e5 = 0
	_pick_maiden()
	sw_count = 0
	s5_done = false

func _release_crawl() -> void:   # leaving state 5 for 6 / 7: no limb stays planted
	for i in 4:
		hold[i] = false
	anchor = -1
	reach_i = -1
	reach_ph = 0

# ---- state 6 doll summon (0x822b2e90)
func _dolls_step(dt: float) -> void:
	match sub:
		0:
			t = 0.0
			sub = 1
		1:
			t += dt
			follow_from = mini(int(t * 2.5), 3)
			if t >= 1.6:
				_se("VX_PAPET_ETC1")
				parts_hidden = true
				play(3, false)
				sub = 2
		2:
			if anim_finished():
				sub = 3
				t = 0.0
		3:
			t += dt
			if t >= 0.45:   # DAT_821c2ce8
				t = 0.0
				_spawn_doll(12.0, Vector2.INF, true)
				dolls += 1   # +0xf67c++
				if dolls > 4:
					play_back(3)
					sub = 4
					t = 0.0
		4:
			if anim_finished():
				sub = 5
				t = 0.0
		5:
			parts_hidden = false
			play(0, true)
			armed = true
			atk_t = 0.0
			rdy = true
			follow_from = 0
			_enter(S_WAIT)
			rdy = true

# The crawl's doll drop 0x822b1e40, at the end of every Think: only the first phase (1.5 s) needs the crawl, a started one runs to its end in any state. The mouth opens (anim 3), 1 doll (Hard 2)
# falls out 24 px below the head with 4 s of life, 0.5 s later the mouth closes (anim 3 backwards). Built 2026-12-28; before, a doll came every 1.5 s without the mouth.
func _mouth_step(dt: float) -> void:
	if killed:   # +0x1d2
		mouth = 0
		drop_t = 0.0
		return
	match mouth:
		0:
			if drop_t >= 1.5:
				mouth = 1
				drop_t = 0.0
			else:
				drop_t = drop_t + dt if state == S_CRAWL else 0.0
		1:
			parts_hidden = true
			play(3, false)
			mouth = 2
		2:
			if anim_finished():
				for k in (2 if hard else 1):
					_spawn_doll(4.0, position + Vector2(0, 24))
				drop_t = 0.0
				mouth = 3
		3:
			if drop_t >= 0.5:
				play_back(3)
				drop_t = 0.0
				mouth = 4
			else:
				drop_t += dt
		4:
			if anim_finished():
				play(0, true)
				parts_hidden = false
				mouth = 0

func _spawn_doll(life: float, at := Vector2.INF, track := false) -> void:
	var d := PuppetDoll.make(asset_dir, position + Vector2(0, 24) if at == Vector2.INF else at, target, atk, life)
	if track:
		_s6_dolls.append(d)   # FUN_824b96f8(+0xf684, doll + 4): only the state 6 dolls are registered
	d.owner_gone = func() -> bool: return removed or not is_instance_valid(self)
	_dolls.append(d)
	if spawn_shot.is_valid():
		spawn_shot.call(d)
	elif get_parent() != null:
		get_parent().add_child(d)

var _dth := PuppetDeath.new(self)   # M10 P4: puppet_death.gd
func _death_step(dt: float) -> void:
	_dth._death_step(dt)
func _pieces(frame: int, holder: Node2D, spin_lo: float, spin_hi: float, bounce: float, v_len: float, grav: float, delay_max: float, sgn: float) -> void:
	_dth._pieces(frame, holder, spin_lo, spin_hi, bounce, v_len, grav, delay_max, sgn)
func _set_frame(s: Sprite2D, frame: int) -> void:
	_dth._set_frame(s, frame)
func _shatter() -> void:
	_dth._shatter()
func _smoke(at: Vector2) -> void:
	_dth._smoke(at)
func _update_shards(dt: float) -> void:
	_dth._update_shards(dt)

var _pieces_active := false

var burst_on := false

var _crawl := PuppetCrawl.new(self)   # M10 P4: puppet_crawl.gd
func _crawl_step(dt: float) -> void:
	_crawl._crawl_step(dt)
func _limb_pick(p: Vector2) -> int:
	return _crawl._limb_pick(p)
func _pick_maiden() -> void:
	_crawl._pick_maiden()


func weak_active() -> bool:   # 0x822ae730: undecided switch and the limb part plays anim 6 / 7
	return state == S_SWITCH and sw_limb >= 0 and decision == -1 and (sub == 1 or sub == 2) and arms[sw_limb][2].animation in [&"a006", &"a007"]

func _weak_quad() -> HitQuad:   # 0x822ae730: the frame box's four corners rotated by the hand angle -> region class 0x821e1948 (kind 3)
	var h: AnimatedSprite2D = arms[sw_limb][2]
	var bs := HitCheck.frame_boxes(sf, h.animation, h.frame)
	if bs.is_empty():
		return null
	var b = bs[0]
	var pts := PackedVector2Array()
	for c in [Vector2(b.x, b.y), Vector2(b.x + b.w, b.y), Vector2(b.x + b.w, b.y + b.h), Vector2(b.x, b.y + b.h)]:
		pts.append(position + h.position + (c * h.scale).rotated(h.rotation))
	return HitQuad.new(pts)

func _weak_rect() -> Rect2:
	var q := _weak_quad()
	return q.bounds() if q != null else Rect2()

func hurt_shapes() -> Array:   # the exact regions: head rect + the turned doll quad
	var out: Array = boxes().slice(0, 1) if state != S_DEATH and state != S_IDLE else []   # state 0: Init hid the parts (vt+0x20(0)), no box
	if weak_active():
		var q := _weak_quad()
		if q != null:
			out.append(q)
	return out

func hurt_boxes() -> Array:   # body box first, then the doll's weak box while it is live
	var out: Array = boxes().slice(0, 1) if state != S_DEATH and state != S_IDLE else []   # state 0: Init hid the parts (vt+0x20(0)), no box
	if weak_active():
		var r := _weak_rect()
		if r.size != Vector2.ZERO:
			out.append(r)
	return out

func contact_flags() -> int:   # 0x822ae730: body box 0x40020009 (0x20000 = strong hit, resolver 0x8244c6f8)
	return 0x40020009

func contact_boxes() -> Array:   # the weak box is flagged 0x40000008: no contact damage
	return hurt_boxes().slice(0, 1)

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:   # 0x822aeea8
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if hit_part == 1 and weak_active():
		hit_part = -1
		if weak_n > 0:
			weak_n -= 1
			HitSpark.on_object(self, hit_at if hit_at.is_finite() else _weak_rect().get_center(), flags)
			hit_at = Vector2.INF
			if weak_n <= 0:
				weak_broken = true
		return 0.0
	hit_part = -1
	return super.receive_hit(power, flags, dragon_helm, berserker)

func _puff(at: Vector2) -> void:   # 0x822b7aa8 (emitter 0x82228780: radius 8, 0.1 s, 3 objects)
	if get_parent() != null:
		PuppetFx.puff(get_parent(), at)

func _forget_maiden() -> void:
	if hp / max_hp > 0.75:
		has_target = false
		maiden_pos = Vector2.ZERO

func maiden_message(code: int) -> void:   # 0x212 caught / 0x213 failed (ironMaiden -> boss)
	reply = code

var _sw := PuppetSwitch.new(self)   # M10 P4: puppet_switch.gd
func _switch_step(dt: float) -> void:
	_sw._switch_step(dt)

# Camera shake 0x82598c40 (CAMERA.md "Screen shake"): the class's only two calls are the entrance ones (0x822b03f0 / 0x822b0a78); the crawl has none.
func _shake(d: float, amp: Vector2, n0: int, n1: int) -> void:
	if on_shake.is_valid():
		on_shake.call(d, amp, n0, n1)
		return
	var c := get_viewport().get_camera_2d() if is_inside_tree() else null
	if c is PlayerCamera:
		c.shake(d, amp, n0, n1)

func _hand_idle() -> void:   # 0x822b3218 fail / caught paths: limb part anim 4 once (0x8225cec0(0, part, 4, 0, 1, 0))
	if sw_limb >= 0:
		_hand4(sw_limb, false)

# Limb part 1 + i plays anim 4 (0x8225cec0(start, part, 4, loop, 1, p6)): restarted from `start` seconds (the first argument is the
# start time, 0x823d1f10 copies it into the anim time; p6 = 2 would start at the end, 0 / 1 make no difference). loop = anim object +0x1c.
func _hand4(i: int, loop: bool, start := 0.0) -> void:
	var h: AnimatedSprite2D = arms[i][2]
	hand_loop[i] = loop
	h.play("a004")
	h.set_frame_and_progress(0, 0.0)   # every start of anim 4 has the force flag (0x8225cec0 r6 = 1); play() alone does not rewind a running one
	if start > 0.0:
		var a := &"a004"
		var spd := sf.get_animation_speed(a)
		var acc := 0.0
		for f in sf.get_frame_count(a):
			var d := sf.get_frame_duration(a, f) / spd
			if acc + d > start:
				h.set_frame_and_progress(f, (start - acc) / d)
				return
			acc += d
		h.set_frame_and_progress(sf.get_frame_count(a) - 1, 0.999)

func _hand4_len() -> float:   # 0x823d3460(anim object, 4): length of anim 4 in seconds
	var a := &"a004"
	var spd := sf.get_animation_speed(a)
	var acc := 0.0
	for f in sf.get_frame_count(a):
		acc += sf.get_frame_duration(a, f) / spd
	return acc

func _hand4_time(i: int) -> float:   # anim time +0x68 of limb part 1 + i
	var h: AnimatedSprite2D = arms[i][2]
	var a := h.animation
	var spd := sf.get_animation_speed(a)
	var acc := 0.0
	for f in h.frame:
		acc += sf.get_frame_duration(a, f) / spd
	return acc + h.frame_progress * sf.get_frame_duration(a, h.frame) / spd

# 0x822b6798 (after every state function except 7): a limb part whose current anim is not 4 gets anim 4 once from 0; one that already
# plays (or has finished) anim 4 is left alone, so after a one-shot play the hand holds the last frame.
func _hand_poll() -> void:
	for i in 4:
		if arms[i][2].animation != &"a004":
			_hand4(i, false)

func _sealed(i: int) -> bool:   # +0xf5 of the maiden: a PushBox on top
	var m: Dictionary = maiden_points[i]
	if m.has("node") and is_instance_valid(m.node):
		return m.node.sealed
	return m.get("sealed", false)

## The switch doll is a rotated hand-frame box. Reuse the limb renderer
## so drawing and hit detection use exactly the same hand transform.
func net_extra() -> Array:
	var poses: Array = []
	for i in arms.size():
		poses.append([limbs[i].pos.duplicate(), hand_ang[i], net_part(arms[i][2]), arms[i][3].visible])
	return [sub, sw_limb, decision, rotation, parts_hidden, dying, poses, doll_spr.visible, doll_spr.position]

func net_apply_extra(a: Array) -> void:
	sub = int(a[0])
	sw_limb = int(a[1])
	decision = int(a[2])
	rotation = float(a[3])
	parts_hidden = bool(a[4])
	dying = bool(a[5])
	for i in arms.size():
		var pose: Array = a[6][i]
		limbs[i].pos = pose[0]
		hand_ang[i] = float(pose[1])
		net_apply_part(arms[i][2], pose[2])
		arms[i][3].visible = bool(pose[3])
	doll_spr.visible = bool(a[7])
	doll_spr.position = a[8]
	_draw_limbs()
