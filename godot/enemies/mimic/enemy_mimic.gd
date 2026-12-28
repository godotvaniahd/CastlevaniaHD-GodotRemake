# Mimic ("mimi00") per docs/enemies/mimi00.md (vtable 0x821e4748, Init 0x82335978, Think 0x82335ab0 (listing read 2026-11-07: the u16 switch is a bdzf
# chain at 0x82335b90), OnDeath 0x823364a0, message vt+0x40 0x82336590, helpers 0x823365c0 path / 0x823368b0 wake box / 0x82336a30 face).
# Never placed by name: a treasureBox of type 6 spawns it at its own point (0x823a87a0 -> 0x8224c478("mimi00", chest x, floor y, p1 != 0), handle
# +0x160) and sends it message 0x209 (open) when a player opens the chest (update 0x823a8f78 at 0x823a94d0..0x823a958c); the chest hides once the
# Mimic's state is not 0 (state 9). HP 50, ATK 20, body box 26 x 24 on the walk frames only (anim 0 / 1 have no box: hidden and revealing = harmless).
class_name EnemyMimic extends EnemyBase

const S_HIDDEN := 0      # body hidden, waits for message 0x209 (+0xf3b0)
const S_REVEAL := 1      # shows the body, anim 1 (looped: its first wrap ends the reveal)
const S_REVEALING := 2   # waits for the wrap, then charge (target in the wake box) or hop
const S_HOP := 3         # anim 2: vx += facing 120 dt (|vx| <= 60), each hop end re-decides; blocked path -> brake
const S_PICK := 4        # after a brake: at the anim end face; target within 400 px -> charge, else hop
const S_CHARGE := 5      # anim 3 looped: vx += facing 300 dt (|vx| <= 250) while the target is ahead; behind by >= 40 or blocked -> brake
const S_BRAKE := 6       # vx -= facing 400 dt until it reverses: v = 0, anim 2, -> 4
const S_DEATH := 7       # anim 4 once, alpha 1 - t / (anim 4 length), hidden at the anim end
const S_GONE := 8

const GRAVITY := 300.0          # 0x821d9470: vel.y += 300 dt while airborne (0x82240348(this, -1, 0)), after the state function
const HOP_ACC := 120.0          # 0x821f8eb0
const HOP_MAX := 60.0           # 0x821ec8d8 (-60) / 0x821c3000 (60)
const CHARGE_ACC := 300.0       # 0x821f8d70
const CHARGE_MAX := 250.0       # 0x821db648 (-250) / 0x821c4440 (250)
const BRAKE := 400.0            # 0x821f8ea0
const BEHIND := 40.0            # 0x821d8f34: charge gives up when the target is behind by >= 40 px
const NEAR := 400.0             # 0x821eb7e0: state 4 charges when the target is closer than 400 px
const WAKE_BOX := Vector2(200, 150)   # 0x823368b0: target point within +-200 x +-150 of the body point (0x821f8c40 / 0x821f8fd0), edges inclusive
const STOP_K := 1.0 / 800.0     # 0x823365c0: stop distance vx^2 / 800 (0x821f8fc0 = 800, = v^2 / (2 x 400))
const PROBE_EXTRA := 16.0       # 0x821bdd38
const PROBE_UP := 8.0           # 0x821f8e40: the wall ray starts 8 px above the body point
const CREAK_FRAME := 18         # Think prologue: OPD frame 0x12 shown -> SE 0xcd once per showing (+0xf3b1)
const SE_CREAK := 0xcd
const SE_DIE := 0xce

var woke := false        # +0xf3b0 (message 0x209)
var creaked := false     # +0xf3b1
var t := 0.0             # +0xf3ac
var die_len := 1.0       # +0xf3a8 = length of anim 4 (FUN_823d3460(sprite, 4))
var _wrapped := false    # part +0x4a == 0: the anim reached its end / wrapped on the last advance

func _init() -> void:
	art_dir = -1
	exe_terrain = EnemyTerrain.new()   # BT-2: the base terrain step (EnemyBase._terrain_frame); the exe point is the feet

# Init 0x82335978: part vt+0xc0(0), the first-frame drop 0x82243b08(this, 0x12) (frame 18's box, bottom 0 = the feet), part flip from +0x78
# (>= 0 -> flip 2 = facing right), part 0 hidden, anim 0 looped. The facing comes from the chest's p1 (0x8224c478 flag: p1 != 0 -> right).
func _init_state() -> void:
	register_frame_box(18)   # 0x82243b08(this, 0x12)
	state = S_HIDDEN   # +0xf3b0 (woke) is the ctor's: Init does not clear it
	creaked = false
	t = 0.0
	vel = Vector2.ZERO
	modulate.a = 1.0
	spr.visible = false
	play(0, true)
	if not spr.animation_looped.is_connected(_on_wrap):
		spr.animation_looped.connect(_on_wrap)
		spr.animation_finished.connect(_on_wrap)

func _on_wrap() -> void:
	_wrapped = true

# vt+0x40 0x82336590: message 0x209 (a player opened the chest) sets +0xf3b0 once.
func wake() -> void:
	woke = true

func _reset() -> void:
	woke = false
	_init_state()

# 0x8225cec0(anim, loop, force): same looped anim already playing -> nothing.
func _anim(a: int, loop: bool, force := false) -> void:
	var n := "a%03d" % a
	if not force and spr.animation == n and spr.is_playing():
		return
	sf.set_animation_loop(n, loop)
	spr.speed_scale = 1.0
	spr.stop()
	spr.play(n)
	_wrapped = false
	_place_sprite()

func _in_wake_box() -> bool:   # 0x823368b0
	var d := _tp() - position
	return absf(d.x) <= WAKE_BOX.x and absf(d.y) <= WAKE_BOX.y

func _face() -> void:   # 0x82336a30: target right of the body point -> right (flip 2), else left
	facing = 1 if position.x < _tp().x else -1
	_place_sprite()

# 0x823365c0: L = vx^2 / 800 + 16; blocked when the wall ray 0x8224eaf8 from the body point - (0, 8) along the facing over L hits, or the 5 px
# ray down 0x8224e7c0(q, 5, 1) at q = body point + (facing L, 0) finds no floor. True = the way is clear.
func _path_clear() -> bool:
	if hit == null:
		return true
	var l := vel.x * vel.x * STOP_K + PROBE_EXTRA
	var a := position - Vector2(0, PROBE_UP)
	if hit.ray_hit(a, a + Vector2(facing * l, 0), 3):
		return false
	var q := position + Vector2(facing * l, 0)
	return hit.ray_hit(q, q + Vector2(0, 5), 1)

func _think(dt: float) -> void:
	# prologue: the creak SE 0xcd when OPD frame 18 is shown (once per showing; reveal and every hop)
	var fr := _opd_frame()
	if fr == CREAK_FRAME:
		if not creaked:
			SePlayer.play(SE_CREAK, position)
			creaked = true
	else:
		creaked = false
	var wrapped := _wrapped
	_wrapped = false
	match state:
		S_HIDDEN:
			if woke:
				spr.visible = true
				state = S_REVEAL
		S_REVEAL:
			_anim(1, true)
			state = S_REVEALING
		S_REVEALING:
			if wrapped:
				_face()
				if _in_wake_box():
					_anim(3, true)
					state = S_CHARGE
				else:
					_anim(2, true)
					state = S_HOP
		S_HOP:
			vel = Vector2(clampf(vel.x + facing * HOP_ACC * dt, -HOP_MAX, HOP_MAX), 0.0)
			if wrapped:
				vel = Vector2.ZERO
				_face()
				if _in_wake_box():
					_anim(3, true)
					state = S_CHARGE
				else:
					_anim(2, false, true)
			if not _path_clear():   # 0x82335df8, also when it has just decided to charge
				_anim(2, true, true)
				state = S_BRAKE
		S_PICK:
			if wrapped:
				_face()
				if _path_clear():
					if (_tp() - position).length() < NEAR:
						_anim(3, true)
						state = S_CHARGE
					else:
						_anim(2, false)
						state = S_HOP
		S_CHARGE:
			var dx := _tp().x - position.x
			var accel := true
			if _path_clear() and dx * facing < 0.0:
				accel = false
				if absf(dx) >= BEHIND:
					state = S_BRAKE
			if accel:
				vel = Vector2(clampf(vel.x + facing * CHARGE_ACC * dt, -CHARGE_MAX, CHARGE_MAX), 0.0)
			if not _path_clear():
				state = S_BRAKE
		S_BRAKE:
			vel = Vector2(vel.x - facing * BRAKE * dt, 0.0)
			if vel.x * facing < 0.0:
				vel = Vector2.ZERO
				_anim(2, true)
				state = S_PICK
		S_DEATH:
			t += dt
			var c := 1.0 - clampf(t / die_len, 0.0, 1.0)
			modulate.a = float(int(c * 255.0)) / 255.0   # colour (255, 255, 255, int(c x 255)) via vt+0x8c
			if wrapped:
				spr.visible = false
				modulate.a = 0.0
				state = S_GONE
				removed = true
				visible = false
				return
		S_GONE:
			return
	if exe_terrain.in_air:   # 0x82240348(this, -1, 0): airborne (+0x126); on top of the base fall
		vel.y += GRAVITY * dt

func _opd_frame() -> int:   # 0x823d4098: the OPD frame id the part shows
	var st: Dictionary = sf.get_meta("steps") if sf.has_meta("steps") else {}
	if st.has(spr.animation):
		var ids: Array = st[spr.animation]
		return int(ids[spr.frame]) if spr.frame < ids.size() else -1
	return -1

# OnDeath 0x823364a0 (base rewards first): unless already in 7 / 8: air time 0, v = 0, anim 4 (once, forced), +0xf3a8 = anim 4 length, SE 0xce, state 7, t = 0.
func _on_death() -> void:
	if state >= S_DEATH:
		return
	vel = Vector2.ZERO
	_anim(4, false, true)
	die_len = maxf(_anim_len(4), 0.0001)
	SePlayer.play(SE_DIE, position)
	state = S_DEATH
	t = 0.0

func _anim_len(a: int) -> float:
	var n := "a%03d" % a
	if not sf.has_animation(n):
		return 1.0
	var total := 0.0
	for i in sf.get_frame_count(n):
		total += sf.get_frame_duration(n, i)
	var fps := sf.get_animation_speed(n)
	return maxf(total - 1.0, 0.0) / fps if fps > 0.0 else 1.0   # 0x823d3330 / 0x823d3460

func hurt_boxes() -> Array:
	return [] if state >= S_DEATH or not spr.visible else super.hurt_boxes()

func contact_boxes() -> Array:
	return [] if state >= S_DEATH or not spr.visible else super.contact_boxes()
