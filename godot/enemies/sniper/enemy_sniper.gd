# Amalaric Sniper ("amala") per docs/enemies/amala.md (vtable 0x821e3a48, Think 0x822ee1f8, 13 states). Units px, s; "frames" =
# counter advanced by dt*60. OPD anims: 0 hover, 1 release, 2 bow draw, 3 appear/death, 5 star burst.
# Hooks: spawn_shot(arrow), on_sound(id, pos). The shot gate (0x822ef658 / 0x822efb08) is one tile read at the archer's own point (not a line): no shot while that cell is non-empty.
# States 4 / 6 / 7 read 2026-11-02 (drift = direction x 25, 6 = turn, 7 = sideways dash + turn). 2026-11-07 (Opus): the cloth scarf
# (0x822f1128) + its ribbon draw (0x822f1940 / grid 0x823d46c8), the entrance arrow part + its 5 px counter, the state 4 turn entry (+0x78 =
# set.dat facing), the burst parts (body anim 4 / anim 6, wing frame 56, afterimage of anim 4) and the scarf burn of the death.
class_name EnemySniper extends EnemyBase
# Scarf ribbon (draw 0x822f1940): wing-list part 1 = OPD frame 64 (16 x 88, offset (-8, 0), pivot (0, 0)) cut into a 1 x 10 grid by
# 0x823d46c8; quad 0 stays at its grid place (x -8..8, rows 0..8.8 below node 0), quad i (1..9) spans node i-1 (texture row i) to node i
# (row i+1) at x +-8 around the nodes, with hw = (v0.x - v2.x) / 2 = -8 so its columns are swapped against quad 0. A node burnt in the
# death (byte node+0x24) zeroes its quad's colour; quad 0 is zeroed while dying. Depth = base - 65.536: behind the body.
class Ribbon extends Node2D:
	var s: EnemySniper
	var tex: Texture2D
	func _process(_dt: float) -> void:
		queue_redraw()
	func _draw() -> void:
		if s == null or tex == null or not s.cloth_on or not s.cloth_sim:
			return
		var mir := s.facing != s.art_dir
		var u0 := 1.0 if mir else 0.0   # U of grid column 0 (the flip swaps the U table 0x821d4808 + flip * 16)
		var u1 := 1.0 - u0
		var w := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
		if not s.dying:
			draw_primitive(PackedVector2Array([Vector2(-8, 0), Vector2(8, 0), Vector2(8, 8.8), Vector2(-8, 8.8)]), w,
				PackedVector2Array([Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 0.1), Vector2(u0, 0.1)]), tex)
		var n0: Vector2 = s.node_pos[0]
		var hw := -8.0
		for i in range(1, 10):
			if s.node_burnt[i]:
				continue
			var p: Vector2 = s.node_pos[i - 1] - n0
			var c: Vector2 = s.node_pos[i] - n0
			var v0 := i / 10.0
			var v1 := (i + 1) / 10.0
			draw_primitive(PackedVector2Array([Vector2(p.x - hw, p.y), Vector2(p.x + hw, p.y), Vector2(c.x + hw, c.y), Vector2(c.x - hw, c.y)]), w,
				PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]), tex)
# Every p_amala frame (except 64, the ribbon strip) has pivot (57, 72) (`px / py` in object.json) = the exe position (part 0): the art hangs from it,
# mirrored about it (checklist 2026-11-02; the old shift (-52, -82) = the hover body box centre was INFERRED and put the art 5 px left / 10 px low).
const PIVOT := Vector2(57, 72)
func _init() -> void:
	origin_shift = -PIVOT
func _pivot_x() -> float:
	return 0.0
# Body part rotation (0x82240178 tilt / death spin) turns the frame about part 0 = the pivot, as the OPD part draw places the frame at
# canvas - pivot about part 0 (0x823d34e0, axe_am.md); 2026-11-07: Godot turned it about the frame's top-left corner.
func _place_sprite() -> void:
	super._place_sprite()
	spr.position = spr.position.rotated(spr.rotation)
const S_SETUP := 0
const S_WAIT := 1
const S_ENTRANCE := 2
const S_MATERIALISE := 3
const S_DRIFT := 4
const S_APPROACH := 5
const S_AIM := 6
const S_REPOSITION := 7
const S_SHOOT := 8
const S_SPIN := 9
const S_DEATH := 11
const S_GONE := 12

func accepts_target() -> bool:   # vt+0x48 0x822ee1d0: a new player only while waiting or drifting (states 1 / 4)
	return state == S_WAIT or state == S_DRIFT
const APPROACH_SPEED := 0.6     # px/frame
const REPOSITION_SPEED := 3.5   # px/frame, *0.9 per frame
const SE_ARROW := 0x57
const SE_WING := 0x58
const SE_APPEAR := 0x59
const SE_BOW := 0x5a
const SE_FIRE_OUT := 0xab

var param := 0
var param_flag := false        # +0xf824
var spawn_shot: Callable = Callable()
var on_sound: Callable = Callable()
var sub := 0                   # +0xf7e4
var frames := 0.0              # +0xf7ec
var t := 0.0                   # seconds in state / sub-state
var speed := 0.0               # +0xf808 px/frame
var alpha := 0.0
var goal := Vector2.ZERO       # +0xf7c0
var dir := Vector2.ZERO        # +0xf7c8
var shoot_after := 1.0
var park_t := 0.0              # +0xf7f0 shot timer: counts only while parked at the approach goal
var bow_played := false        # +0xf800
var shot_fired := false        # +0xf825
var entrance_count := 0.0      # +0xf7f8
var spin_v := 0.0              # +0xf80c
var fall_y := 0.0
var anchor := Vector2.ZERO       # +0xf7a8
var turn_n := 0.0               # +0xf7f8 (turn step counter)
var turn_flag := false          # +0xf7fc: the sprite was mirrored when the turn started
var loop_pass := false          # +0x4a == 0: the body anim finished a pass this frame
var puff_t := 0.0               # +0xf7f4 death puff timer
var _sound_t := 0.0
var shots := 0                 # for tests
var burst: Array = []          # +0xf830 16 arrow handles (state 9)
var burst_centre := Vector2.ZERO   # slot x / y written in sub 1 (part position)
var ring_r: Array = []         # slot +0x10 radius counter
var ring_off: Array = []       # accumulated offset from the centre
const BURST_RING_R := 11.0     # 0x821c3484
const BURST_COUNT := 16        # loop 0x822edfec cmpwi 16
const BURST_STEP := 0.39269909 # 22.5 deg, 0x821df6e0
var arrow_spr: Node2D = null     # wing-list part 0 = OPD frame 57 (load 0x822ed248): the entrance arrow
var dat_facing := 1              # +0x78 x: set.dat facing (only the state 4 turn entry reads it; Init mirrors nothing)
var _dat_read := false
var appear_acc := 0.0            # +0xf818 (state 3 alpha term, += 0.03 per update)
var _flick := 1.0                # body colour alpha of the state 3 flicker (vt+0x8c)
# Cloth (0x822f1128): nodes at +0xf3ac + 44 i (i = 0..9), phase +0x20, burnt flag byte +0x24 (16 slots in the ctor; slot 10 is read by the death)
var cloth_on := false            # +0xf7fe (set at the end of the entrance)
var cloth_sim := false           # +0xf7ff (set at the end of state 3 / at death); off = every node sits on the previous one
var dying := false               # +0xf827 (OnDeath)
var node_pos: Array = []
var node_phase: Array = []
var node_burnt: Array = []
var ribbon: Ribbon = null
# Burst parts (driver 0x822ed590 state 9): body-list part 1 = anim 4 (0x82242600(this, 4)), body part 2 = anim 6, wing part 2 = frame 56
var burst_wings: AnimatedSprite2D = null   # body part 1, anim 4
var glow_front: Node2D = null              # body part 2, anim 6 (depth base + 65.536)
var glow_back: Node2D = null               # wing part 2, frame 56 (depth base - 65.536)
var _glow_front_spr: AnimatedSprite2D = null
var glow_acc := 0.0                        # +0xf7e8
var trail: AfterimageTrail = null          # +0xf7d8: 0x82250a78 from the body set (state 0)
const CLOTH_SEG := 9.0           # 0x821f9170
const CLOTH_FAR := 9.8           # 0x821c9b20
const CLOTH_K := 0.8333333       # 0x821df9e4
const CLOTH_PULL := 1.2          # 0x821f9180 (x speed +0xf808 when farther than 9.8)

func _ready() -> void:
	spr.animation_looped.connect(_on_loop)
	# V-OBSERVED (Xenia 2026-10-18): only the arrow shows during the entrance. Exe: wing part 0 (frame 57, 8 x 48 vertical, pivot (57, 72))
	# shown in state 2 and moved to the falling anchor (0x82271ed0), unrotated; hidden when the counter reaches 2.
	arrow_spr = ShotSprite.make("res://assets/enemies/amala", 57)
	arrow_spr.visible = false
	add_child(arrow_spr)

# Parts that need the sprite set (setup() runs after _ready): built on the first Init.
func _build_parts() -> void:
	if ribbon != null:
		return
	ribbon = Ribbon.new()
	ribbon.s = self
	ribbon.tex = OpdLoader.held("res://assets/enemies/amala/frames/064.png")
	ribbon.material = spr.material
	ribbon.z_index = -1
	add_child(ribbon)
	for i in 16:
		node_pos.append(Vector2.ZERO)
		node_phase.append(0.0)
		node_burnt.append(false)
	burst_wings = _part_spr(4)
	add_child(burst_wings)
	glow_back = Node2D.new()
	glow_back.z_index = -1
	var g56 := ShotSprite.make("res://assets/enemies/amala", 56)
	g56.position = Vector2(30 - 57 + 28, 45 - 72 + 28)   # frame 56 art (ox 30, oy 45, 56 x 56) about the pivot (57, 72)
	glow_back.add_child(g56)
	glow_back.visible = false
	add_child(glow_back)
	glow_front = Node2D.new()
	glow_front.z_index = 1
	_glow_front_spr = _part_spr(6)
	_glow_front_spr.visible = true
	glow_front.add_child(_glow_front_spr)
	glow_front.visible = false
	add_child(glow_front)
	trail = AfterimageTrail.new()
	trail.setup(sf, 4, spr.material)   # vt+0x70 = 4 in state 9 sub 1
	trail.z_index = -1   # 0x82250a78(f1 = 1.0, Think 0x822ee2d8): trail +0x04 = 1.0 is the depth the draw 0x82233de8 puts on the borrowed body sprite (+0x60) for the ghosts: behind every enemy (10000) in the body's layer
	add_child(trail)

func _part_spr(anim: int) -> AnimatedSprite2D:
	var a := StepSprite.new()
	a.sprite_frames = sf
	a.material = spr.material
	a.centered = false
	a.animation = "a%03d" % anim
	a.visible = false
	return a

func _place_part(a: AnimatedSprite2D) -> void:
	var offs: Dictionary = sf.get_meta("offsets")
	if not offs.has(a.animation) or a.frame >= offs[a.animation].size():
		return
	SpriteFlip.place(a, offs[a.animation][a.frame] + origin_shift, facing != art_dir, 0.0)

# Entrance arrow (wing part 0, frame 57): art (ox 53, oy 52, 8 x 48) about the pivot (57, 72) -> centre (0, +4) from the anchor.
func _show_arrow(a: float, at := Vector2.ZERO) -> void:
	if arrow_spr == null: return
	arrow_spr.visible = a > 0.0
	arrow_spr.modulate.a = a
	arrow_spr.rotation = 0.0
	arrow_spr.position = at + Vector2(0, 4)

# Player point the exe reads (+0x60): body-box centre (Player.target_point), not the feet. V playtest 2026-10-19: with the feet
# the 45 deg line ended at Soma's feet.
func _tp() -> Vector2:
	if target == null: return position
	return target.target_point() if target.has_method("target_point") else target.position

# vt+0xb0 = shared 0x82358150(a, b, c, d): player +0x60/+0x64 inside [part0.x - a, part0.x + c] x [part0.y - b, part0.y + d] (no facing
# mirror) AND room id 0x823c3150 at part 0 == room id at the player point. CONFIRMED (2026-10-31).
func _in_box(a: float, b: float, c: float, d: float) -> bool:
	if target == null: return false
	var tp := _tp()
	var dx := tp.x - position.x
	var dy := tp.y - position.y
	if not (dx >= -a and dx <= c and dy >= -b and dy <= d):
		return false
	return hit == null or hit.room_px(position) == hit.room_px(tp)

func _snd(id: int) -> void:
	if on_sound.is_valid(): on_sound.call(id, position)
	else: SePlayer.play(id, position)

func _go(s: int) -> void:
	state = s
	sub = 0
	frames = 0.0
	t = 0.0
	park_t = 0.0

func _init_state() -> void:
	z_index = DrawOrder.FRONT   # Init 0x822ed3f0: vt+0xb0(5) on every part = render layer 5, in front of the players
	param_flag = param != 0   # param slot 0x822ed0b0
	_build_parts()
	if not _dat_read:   # +0x78 keeps the set.dat facing; the body list starts unmirrored (Init 0x822ed3f0 sets depths only)
		_dat_read = true
		dat_facing = facing
	facing = art_dir
	alpha = 0.0
	modulate.a = 0.0
	cloth_on = false
	cloth_sim = false
	dying = false
	for i in node_pos.size():
		node_pos[i] = Vector2.ZERO
		node_phase[i] = 0.0
		node_burnt[i] = false
	_go(S_SETUP)

func streams_late_parts() -> bool:   # wings / glow layers are made when the burst starts
	return true

func _think(dt: float) -> void:
	var df := dt * 60.0
	frames += df
	t += dt
	vel = Vector2.ZERO
	match state:
		S_SETUP:
			_go(S_WAIT)
		S_WAIT:
			if param_flag or _in_box(400, 400, 400, 400):
				_go(S_ENTRANCE)
				modulate.a = 1.0
				spr.self_modulate.a = 0.0
				_show_arrow(1.0)
		S_ENTRANCE:   # 0x822ee3c4 (re-read 2026-11-07): the BODY stays at +0x58; only wing part 0 (the arrow, frame 57) moves to the anchor
			# (0x82271ed0 sets that part's offset = anchor - position): anchor = part - (0, 50) on the first frame, then += (0, 8 - 0.3 frames)
			# per update (no dt), frames read before this update's += dt x 60.
			var fr0 := frames - df
			if sub == 0:
				sub = 1
				anchor = position + Vector2(0, -50)
				appear_acc = 0.0
			speed = 2.0   # +0xf808 = 2 every frame
			anchor.y += 8.0 - 0.3 * fr0
			# +0xf7f8 += 1 on every update where |y(body part 0) - y(wing part 0)| <= 5 (0x821d8700); at 2.0 (0x821d8f38) -> state 3
			if absf(anchor.y - position.y) <= 5.0:
				entrance_count += 1.0
			modulate.a = 1.0
			spr.self_modulate.a = 0.0   # body part hidden since the load
			# arrow colour: int(frames) % 4 == 0 -> 0xffffff00 (alpha 0), else even -> 0xffffffff, odd -> unchanged (vt+0x8c = RGBA)
			var fi := int(frames)
			var aa := arrow_spr.modulate.a if arrow_spr.visible else 1.0
			if fi % 4 == 0: aa = 0.0
			elif fi % 2 == 0: aa = 1.0
			arrow_spr.visible = true
			arrow_spr.modulate.a = aa
			arrow_spr.rotation = 0.0
			arrow_spr.position = anchor - position + Vector2(0, 4)
			if entrance_count >= 2.0:
				_show_arrow(0.0)   # vt+0x20(0) on wing part 0
				entrance_count = 0.0
				_snd(SE_APPEAR)
				_go(S_MATERIALISE)
				speed = 2.0
				cloth_on = true   # +0xf7fe = 1
				play(3, true)
		S_MATERIALISE:   # 0x822ee94c: step = (0, -1) (0x821f8a50) x speed px/frame, speed 2 - 0.03/frame: it rises about 104 px while fading in
			# alpha (vt+0x54) = frames x 0.02 + +0xf818, +0xf818 += 0.03 per update while <= 1 (2026-11-07: was frames x 0.02 alone)
			var av := frames * 0.02 + appear_acc
			if av <= 1.0:
				alpha = av
				appear_acc += 0.03
			# colour flicker until frame 40: int(frames) % 4 == 0 -> alpha 0, even -> 255, odd unchanged; from 40 on opaque
			var fi3 := int(frames)
			if frames >= 40.0: _flick = 1.0   # 0x821d8f34 = 40
			elif fi3 % 4 == 0: _flick = 0.0
			elif fi3 % 2 == 0: _flick = 1.0
			modulate.a = 1.0
			spr.self_modulate.a = alpha * _flick
			speed = 2.0 if loop_pass else speed - 0.03 * df   # 0x822ee9e4: back to 2 at each pass end
			position.y -= speed * df
			if frames > 50.0 and loop_pass:   # 0x821c4524 = 50 and the body anim flag +0x4a clear: the second pass of the 35 ticks
				spr.self_modulate.a = 1.0
				play(0, true)
				_go(S_DRIFT if param_flag else S_APPROACH)
				_pick_shoot_time()
				dir = Vector2.UP   # state 3 normalises (0, -1) into +0xf7c8
				cloth_sim = true   # +0xf7ff = 1
		S_DRIFT:   # 0x822eed48 (re-read 2026-11-02): same model as the Ghost's drift, speed 25 (0x821f89c0), accel frand(0, 0.03) toward the spawn
			var ax := rng.randf_range(0.0, 0.03)
			var ay := rng.randf_range(0.0, 0.03)
			dir = (dir + Vector2(ax if position.x <= spawn_pos.x else -ax, ay if position.y <= spawn_pos.y else -ay) * df).normalized()
			vel = dir * 25.0
			var to_sp := spawn_pos - position
			if to_sp.length_squared() > 22500.0 or (hit != null and hit.room_px(position) != hit.room_px(spawn_pos)):
				vel += to_sp.normalized() * 25.0 * 0.5 * df
			# turn entry (0x822ef4a0): facing sign +0xf81c (+1 = mirrored) against the set.dat facing +0x78 on a finished pass -> state 6
			var sgn := 1 if facing != art_dir else -1
			if loop_pass and ((sgn > 0 and dat_facing < 0) or (sgn < 0 and dat_facing > 0)):
				_go(S_AIM)
			if _in_box(400, 400, 400, 400):
				param_flag = false
				_go(S_APPROACH)
				_pick_shoot_time()
		S_APPROACH:
			_retarget()
			# 0x822ef7dc..0x822ef990: speed 0.6 px/frame, scaled by dist*0.01 when the PLAYER is closer than 100 px; moves while
			# |goal - part|^2 > 1.0 (f27) and then resets the shot timer +0xf7f0 to 0; parked (within 1 px of the goal) the timer
			# counts dt. Shot: timer > frand(0.5, 2.0) rolled every frame (0x825c0958) and a clear line. So it never shoots while
			# still flying in: it first parks at (player +-100, -80), which puts the player on the 45 deg arrow line (V-OBSERVED).
			var to := goal - position
			var s := APPROACH_SPEED
			var dp := (_tp() - position).length() if target else 100.0
			if dp < 100.0:
				s *= dp * 0.01
			speed = s   # +0xf808 (the cloth pull reads it)
			if to.length_squared() > 1.0:
				vel = to.normalized() * s * 60.0
				park_t = 0.0
			else:
				park_t += dt
			if park_t > rng.randf_range(0.5, 2.0) and _tile_empty():
				_go(S_SHOOT)
				bow_played = false
				shot_fired = false
				play(2, true)
		S_AIM:   # 6 = turn around (0x822efb50): body tilt 5 deg / step for 10 steps, the sprite flips at count 10, ~0 by count 20
			if sub == 0:
				turn_flag = facing != art_dir
				turn_n = 0.0
				frames = 0.0
				sub = 1
			elif sub == 1:
				_turn_tilt(true)
				_retarget_during_turn()
				if frames >= 20.0:
					turn_n = 0.0
					sub = 2
			else:
				_go(S_DRIFT if param_flag else S_APPROACH)
				_pick_shoot_time()
		S_REPOSITION:   # 7 = sideways dash to part.x +- 100 (0x822eff50): vertical component zeroed, 3.5 px/frame, the turn tilt runs on top
			if sub == 0:
				goal = Vector2(position.x + 100.0 if goal.x < position.x else position.x - 100.0, position.y - 80.0)
				speed = REPOSITION_SPEED
				turn_flag = facing != art_dir
				turn_n = 0.0
				sub = 1
			if sub == 1:
				_turn_tilt(false)
				dir = (goal - position).normalized()
				dir.y = 0.0
				if (goal - position).length_squared() > 30.0 and frames < 60.0:
					vel = dir * speed * 60.0
				else:
					frames = 0.0
					sub = 2
			elif sub == 2:
				speed *= pow(0.9, df)
				vel = dir * speed * 60.0
				if loop_pass:   # waits for the next hover pass, then back to the approach
					play(0, true)
					_go(S_APPROACH)
					_pick_shoot_time()
		S_SHOOT:
			if sub == 0:
				if frames > 30.0 and not bow_played:
					bow_played = true
					_snd(SE_BOW)
				if frames > 52.0 and not shot_fired:
					shot_fired = true
					_fire()
				if loop_pass and shot_fired:
					play(1, true)
					sub = 1
					t = 0.0
			elif t >= 1.0:
				play(0, true)
				_go(S_APPROACH)
				_pick_shoot_time()
		S_SPIN:   # star burst (driver vt+0x6c 0x822ed590 state 9 + Think 0x822f0690), docs/enemies/amala.md "Star burst"
			if sub == 0:   # turn +-0.122 rad/frame for 5 frames
				spr.rotation += 0.122 * df * facing
				if frames >= 5.0:
					sub = 1
					frames = 0.0
			elif sub == 1:   # anim 5, spawn 16 held arrows (0x822f0fc0 x16), sub 2
				spr.rotation = 0.0
				play(5, true)
				_spawn_burst()
				sub = 2
				frames = 0.0
				# Think sub 1 (0x822f0698): body part 1 shown (0x82242718(this, 1, 1, 0), anim 4 = the second wing pair); the afterimage
				# +0xf7d8 placed at part 0 with vt+0x70 = 4 (anim 4) and started 0x82233d28(0.5, 1.0, 0.1)
				burst_wings.visible = true
				burst_wings.play("a004")
				trail.set_anim(4)
				trail.start(0.5, 1.0, 0.1)
				glow_acc = 0.0
			elif sub == 2:   # 0x822eda1c: arrow i leaves the centre when frames > 50 + i: pos += dir * r, r += 1 per frame while r < 11 (ring 55 px)
				# body part 2 (anim 6, in front) + wing part 2 (frame 56, behind): shown, colour (a, a, a, a) a = frames x 10 while < 255,
				# scale frames x 0.05 (0x821bfa40) while < 1
				glow_front.visible = true
				glow_back.visible = true
				if not _glow_front_spr.is_playing(): _glow_front_spr.play("a006")
				var gf := frames - df   # the driver reads +0xf7ec before its += dt x 60
				var ga := int(gf * 10.0)
				if ga < 255:
					_glow_colour(ga / 255.0)
				if gf * 0.05 < 1.0:
					_glow_scale(gf * 0.05)
				for i in burst.size():
					var a: EnemyArrow = burst[i]
					if is_instance_valid(a):
						if frames > 50.0 + i and ring_r[i] < BURST_RING_R:
							ring_off[i] += a.dir * ring_r[i] * df
							ring_r[i] += df
						a.position = burst_centre + ring_off[i]
						a.visible = frames > 50.0 + i
				if frames > 120.0 and loop_pass:   # sub 3 frame 0 arms them (+0x199 = 1) with dir (-sin, -cos)(i * 22.5 deg)
					for a in burst:   # handles stay in +0xf830 until the next burst or OnDeath (0x822f2490)
						if is_instance_valid(a): a.release()
					play(3, true)
					sub = 3
					frames = 0.0
					burst_wings.visible = false   # body part 1 hidden
					trail.stop()                  # +0x54 / +0x55 = 0: the ghosts live out their time
					glow_acc = 0.0                # +0xf7e8
			elif sub == 3:   # 30 frames, then anim 1
				# glow parts: colour 255 - (+0xf7e8 += frames x 16) while > 0, hidden at <= 1; scale frames x 0.2 + 1 while frames x 0.2 < 1
				var gf3 := frames - df
				glow_acc += gf3 * 16.0   # 0x821bdd38
				var gl := 255.0 - glow_acc
				if gl > 0.0:
					_glow_colour(int(gl) / 255.0)
				if gl <= 1.0:
					glow_front.visible = false
					glow_back.visible = false
				if gf3 * 0.2 < 1.0:   # 0x82103d38
					_glow_scale(gf3 * 0.2 + 1.0)
				if frames > 30.0:
					play(1, true)
					sub = 4
					frames = 0.0
			elif frames > 60.0:   # sub 4: 60 frames -> anim 0, state 5
				play(0, true)
				_go(S_APPROACH)
				_pick_shoot_time()
		S_DEATH:
			if sub == 0:   # 0x822f08d8 sub 0: cloth on, effect +0xf7d8 hidden and released, every wing part and body parts 1.. hidden, anim 3
				cloth_sim = true
				trail.hide_trail()
				burst_wings.visible = false
				glow_front.visible = false
				glow_back.visible = false
				arrow_spr.visible = false
				spr.stop()
				play(3, true)
				spr.pause()   # sprite +0x4c = 0 (0x822f0900): the first picture of anim 3 is held
				spin_v = 180.0
				sub = 1
			spr.rotation = clampf(spr.rotation - 4.5 * dt * death_side, -PI, PI)   # 0x822f0900: exe angle + 4.5 dt x side
			_sound_t += df
			if _sound_t >= 7.0:
				_sound_t -= 7.0
				_snd(SE_FIRE_OUT)
			# scarf burn (0x822f0a00): from t >= 1 s, k = (t - 1) x 15 (0x821c4528); node slot j (0..10) burns once 10 - j <= k: puff
			# 0x822f23a0(node + (0, 30) (0x821f8b50), radius 5) and its burnt byte (the draw zeroes that quad). Slot 10 lies past the 10-node
			# chain: the ctor sets it to the runtime vector 0x82931ac0 and nothing moves it, so its puff lands at that point + (0, 30) in stage
			# coordinates: the global is (0, 0) (static initialiser 0x828712a8 stores the zero splat 0x821f8ad0; CONFIRMED 2026-11-14).
			if t >= 1.0:
				var k := (t - 1.0) * 15.0
				for j in range(0, 11):
					if 10 - j <= k and not node_burnt[j]:
						node_burnt[j] = true
						_death_puff(node_pos[j] + Vector2(0, 30), 5.0)
			spin_v += 50.0 * dt
			speed = spin_v * 0.6   # +0xf808 = +0xf80c x 0.6 (0x821c5144)
			position.y += spin_v * 0.6 * dt
			puff_t += dt
			if puff_t > 0.1:   # 0x822f23a0(part x, part y + 50), radius 20, every 0.1 s
				puff_t -= 0.1
				_death_puff(Vector2(position.x, position.y + 50.0), 20.0)
			if t > 1.0:
				# vt+0x8c on body part 0 only (0xffffff00 | alpha): the scarf keeps its colour and burns away node by node instead
				alpha = (255.0 - 300.0 * (t - 1.0)) / 255.0
				spr.self_modulate.a = maxf(alpha, 0.0)
				if alpha <= 0.0:
					_go(S_GONE)
		S_GONE:
			visible = false
			removed = true
	_cloth(dt)   # common tail 0x822f0f10: cloth, then the wing sound
	_place_part(burst_wings)
	_place_part(_glow_front_spr)
	if trail.shown:
		trail.record(global_position + origin_shift, facing != art_dir, -origin_shift.x)
	_place_sprite()   # the tilt rotates about part 0
	if loop_pass and state >= S_MATERIALISE and state <= S_DEATH and state != S_SPIN:   # tail 0x822f0f10: a pass ended and no new anim was started this frame
		_snd(SE_WING)
	loop_pass = false

# Cloth 0x822f1128 (read 2026-11-07, listing + VMX overlay): runs while +0xf7fe. Node 0 = part 0, its phase += dt. For i = 1..9: d = normalize(node i -
# node i-1); with +0xf7ff clear node i = node i-1; else rest = node i-1 + d x 9, dist = |rest - node i| (0x824f19d0), n = normalize(rest - node i),
# g = 3 / (10 - i) + 0.5; dist > 9.8: step = n x +0xf808 x 1.2 (no gravity: the -g of that branch cancels the common +g), else step = n x dist x 0.8333 + (0, g).
# Phase i += dt x 10 once phase i-1 > pi/2; wave x = sin(phase i) x sign x amp (sign +1 when the body is mirrored, amp 0.1 dying or in state 9, else
# 0.3; none on node 1). Per update, no dt in the step.
func _cloth(dt: float) -> void:
	if not cloth_on:
		return
	node_pos[0] = position
	node_phase[0] += dt
	var sgn := 1.0 if facing != art_dir else -1.0
	var amp := 0.1 if (dying or state == S_SPIN) else 0.3
	for i in range(1, 10):
		if not cloth_sim:
			node_pos[i] = node_pos[i - 1]
			continue
		var prev: Vector2 = node_pos[i - 1]
		var cur: Vector2 = node_pos[i]
		var d := (cur - prev).normalized()
		var rest := prev + d * CLOTH_SEG
		var dist := cur.distance_to(rest)
		var n := (rest - cur).normalized()
		var g := 3.0 / (10 - i) + 0.5
		var step: Vector2
		if dist > CLOTH_FAR:
			step = n * speed * CLOTH_PULL
		else:
			step = n * dist * CLOTH_K + Vector2(0, g)
		if node_phase[i - 1] > PI * 0.5:
			node_phase[i] += dt * 10.0
		var off := Vector2(sin(node_phase[i]) * sgn * amp, 0.0)
		if i == 1:
			off = Vector2.ZERO
		node_pos[i] = cur + step + off

func _glow_colour(a: float) -> void:   # vt+0x8c (a, a, a, a) on body part 2 and wing part 2
	var c := Color(a, a, a, a)
	glow_front.modulate = c
	glow_back.modulate = c

func _glow_scale(sc: float) -> void:   # vt+0x50 about part 0
	glow_front.scale = Vector2(sc, sc)
	glow_back.scale = Vector2(sc, sc)

# Turn tilt shared by states 6 and 7 (0x822efce0 / 0x822f037c): counter `frames` (+0xf7ec) and step n (+0xf7f8, += 1 per call): frames <= 9 -> n x 5 deg
# (-5 deg when the sprite was mirrored), then the sprite flips and the angle is (5 n - 93) deg (negated when mirrored), no update from count 20 on.
# The sign convention of the exe rotation (0x82240178) is INFERRED = Godot's (clockwise positive).
func _turn_tilt(six: bool) -> void:
	if frames > 9.0:
		if frames < 20.0 or (six and frames <= 20.0):
			facing = art_dir if turn_flag else -art_dir
			var a := 5.0 * turn_n - 93.0
			spr.rotation = deg_to_rad(a if turn_flag else -a)   # exe: +a unmirrored, counter-clockwise (Godot = -angle)
			turn_n += 1.0
	else:
		var d := 5.0 * turn_n
		spr.rotation = deg_to_rad(d if turn_flag else -d)
		turn_n += 1.0

# Death puff 0x822f23a0(at, radius) = emitter 0x822f2048 (radius, 0.05 s, 8 flame blobs: drift (frand(-0.2, 0.2), frand(-1, -0.5)), damping
# frand(0.85, 0.95), colour 0xFFCC7F99, fade after 1.2 s, factory 0x822f1f00) + emitter 0x822f2298 (radius, 0.05 s, 5 p_com00 effects: velocity (0, -0.5),
# acceleration (0, frand(-400, -100)), factory 0x822f21a0).
func _death_puff(at: Vector2, radius: float) -> void:
	var par := get_parent()
	if par == null:
		return
	var r := rng
	FxBurst.start(par, at, radius, 0.05, 8, func(p: Vector2) -> void:
		var blob := FxBlob.spawn(par, p, Vector2(r.randf_range(-0.2, 0.2), r.randf_range(-1.0, -0.5)), Vector2(r.randf_range(0.85, 0.95), r.randf_range(0.85, 0.95)), FxBlob.COLOR, 1.2)
		if blob != null:
			blob.z_index = DrawOrder.EFFECT)   # emitter layer 5 (0x822f2048)
	FxBurst.start(par, at, radius, 0.05, 5, func(p: Vector2) -> void:
		var f := FxSprite.front(FxSprite.spark(par, 0, p))   # emitter layer 5 (0x822f2298)
		if f != null:
			f.vel = Vector2(0.0, -0.5)
			f.accel = Vector2(0.0, r.randf_range(-400.0, -100.0)))

func _tile_empty() -> bool:   # 0x822ef658: tile type 0x823c31d8 at part 0, low byte tested at 0x822efb08
	return hit == null or (hit.tile_px(int(position.x), int(position.y)) & 0xff) == 0

func _pick_shoot_time() -> void:
	shoot_after = rng.randf_range(0.5, 2.0)

# State 5 (0x822ef51c) uses facing even outside the state 6 turn boxes.
func _retarget() -> void:
	if target == null: return
	goal = _tp() + Vector2(-100 * facing, -80)
	dir = (goal - position).normalized()

# Reposition target (0x822efd2c..0x822efe80): player in box (300,300,0,300) -> (px+100, py-80), in (0,300,300,300) -> (px-100, py-80).
# From that goal the arrow spawn (goal + (-+30, 8)) sees the player at (-+70, 72): about 45.8 deg, on the fixed arrow line
# (V-OBSERVED: it floats to put the player on its 45 deg line, then shoots). The shot trigger itself is only timer + clear line.
func _retarget_during_turn() -> void:
	if target == null: return
	if _in_box(300, 300, 0, 300):
		goal = _tp() + Vector2(100, -80)
	elif _in_box(0, 300, 300, 300):
		goal = _tp() + Vector2(-100, -80)
	dir = (goal - position).normalized()

func _fire() -> void:   # vt+0x6c 0x822ee020: part pos + (+-30, 8), fixed 45 deg down-forward
	var a := EnemyArrow.new()
	a.facing = facing
	a.atk = atk
	a.position = position + Vector2(30 * facing, 8)
	# CONFIRMED (VMX128 decompile 2026-10-19): dir = (facing, 1.0) (const vector 0x821f8ab0 = 1.0, 0x822ee0c8..0x822ee134), not
	# normalized; the arrow multiplies it by 60 * 10 -> (+-600, +600) px/s, ~849 px/s. No player term: V-OBSERVED (Xenia) the bow
	# never turns; the sniper gets the player onto this line by flying to (player +-100, -80) in approach.
	a.dir = Vector2(facing, 1.0)
	a.on_sound = on_sound
	a.stage_hit = hit   # PC-O4
	shots += 1
	if spawn_shot.is_valid():
		spawn_shot.call(a)
	else:
		a.free()

# 0x822f0fc0(this, i): arrow ctor 0x82497a20 with dir (cos(a + 90 deg), -sin(a + 90 deg)) = (-sin a, -cos a), a = i * 22.5 deg (0x82755460 = cos,
# 0x82755380 = sin), +0x199 = 0 (held, not flying). i = 0 points up (y down). Driver sub 2 grows the ring (see sub == 2 above).
func _spawn_burst() -> void:
	burst.clear()
	burst_centre = position
	ring_r.clear()
	ring_off.clear()
	for i in BURST_COUNT:
		ring_r.append(0.0)
		ring_off.append(Vector2.ZERO)
	for i in BURST_COUNT:
		var a := EnemyArrow.new()
		var ang := i * BURST_STEP
		a.dir = Vector2(-sin(ang), -cos(ang))
		a.facing = 1 if a.dir.x >= 0.0 else -1
		a.held = true
		a.visible = false
		a.atk = atk
		a.position = position
		a.on_sound = on_sound
		a.stage_hit = hit   # PC-O4 (held arrows ignore tiles: the check runs in the fly state only)
		burst.append(a)
		shots += 1
		if spawn_shot.is_valid():
			spawn_shot.call(a)
		else:
			a.free()
	burst = burst.filter(func(x): return is_instance_valid(x))

func play(anim: int, loop := true, speed := -1.0) -> void:
	if spr.animation != "a%03d" % anim or not spr.is_playing():   # a start sets +0x4a again (0x8225cec0)
		loop_pass = false
	super.play(anim, loop, speed)

# A pass of the body anim ended (+0x4a == 0): in state 5 roll for spin / reposition.
func _on_loop() -> void:
	loop_pass = true
	if state == S_APPROACH:
		# state 5 head: the sprite is mirrored against the player's side (flag +0xf81c vs dx) on a finished pass -> state 6 (turn)
		if target and ((facing > 0 and _tp().x < position.x) or (facing < 0 and _tp().x > position.x)):
			_go(S_AIM)
			return
		if rng.randi_range(0, 59) == 0 and _in_box(300, 300, 300, 300):
			_go(S_SPIN)
		elif rng.randi_range(0, 14) == 0 and target and position.y - _tp().y > 96.0:
			_go(S_REPOSITION)
			play(1, true)   # 0x822ef8f0

func boxes() -> Array:   # +0x9c: no boxes before state 4
	return [] if state < S_DRIFT or state >= S_DEATH else super.boxes()

func _on_hit_alive() -> void:
	if state == S_DRIFT:
		param_flag = false
		_go(S_APPROACH)
		_pick_shoot_time()

# OnDeath 0x822f2490: every live arrow handle in +0xf830 (held or already flying) -> arrow state 3 (spun off), handles cleared, state 11.
var death_side := 1.0   # +0xf820: -1 when the velocity points left at the death (only the drift state has one), else 1

func _on_death() -> void:
	death_side = -1.0 if state == S_DRIFT and vel.x < 0.0 else 1.0
	for a in burst:
		if is_instance_valid(a): a.spin_off(rng.randf_range(-0.25, 0.25))
	burst.clear()
	dying = true   # +0xf827
	_go(S_DEATH)

# Destructor 0x822ed0e8: +0x190 += 1 on every live arrow handle (held -> state 3, flying -> harmless fade).
func _exit_tree() -> void:
	for a in burst:
		if is_instance_valid(a): a.owner_gone()
	burst.clear()

func _reset() -> void:
	spr.rotation = 0.0
	spr.self_modulate.a = 1.0
	_show_arrow(0.0)
	if ribbon != null:
		burst_wings.visible = false
		glow_front.visible = false
		glow_back.visible = false
		trail.hide_trail()
	entrance_count = 0.0
	position = spawn_pos
	_init_state()
