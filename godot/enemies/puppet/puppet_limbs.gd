class_name PuppetLimbs extends RefCounted
# Split out of EnemyPuppet (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: EnemyPuppet

func _init(p_g: EnemyPuppet) -> void:
	own = p_g

# ---- limbs (0x822b8eb0 / 0x822b52a8)
func _build_limbs() -> void:
	own.limbs.clear()
	for i in 4:
		var r: Array = own.SET1[i]
		var l := {"off": Vector2(r[0], r[1]), "len": [r[2], r[4]], "ang": own._set_angles(r), "amin": r[6], "amax": r[7],
			"want": Vector2.ZERO, "from": Vector2.ZERO, "to": Vector2.ZERO, "et": 1.0, "edur": 1.0, "wait": 0.0, "pos": [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]}
		own.limbs.append(l)
		_fk(i)
		l.want = l.pos[2]
		l.from = l.want
		l.to = l.want

func _fk(i: int) -> void:
	var l: Dictionary = own.limbs[i]
	l.pos[0] = own.position + l.off
	l.pos[1] = l.pos[0] + own._dirv(l.ang[0]) * l.len[0]
	l.pos[2] = l.pos[1] + own._dirv(l.ang[0] + l.ang[1]) * l.len[1]   # relative joint-1 angle (0x822b9180 forward pass)

# One CCD sweep (0x822b9180(dt, rope), decompile + listing read 2026-11-10): joints n-2 .. 0 (joint 1, then joint 0; joint 0's limits are (-pi, pi)).
# A joint on or past a limit (a <= min or a >= max) is pushed one step back inside (+step from min, -step from max) without a test. Otherwise the two
# candidates a -/+ step (a candidate outside the limits becomes the limit itself) rotate the end point about the joint, and the one whose end vector has
# the larger dot product with the joint-to-target vector is taken only if it beats the current one (equal length vectors: = the nearer end); else the
# joint stays. Only the end point moves during the sweep; the joints are placed forward afterwards. Returns true when the end is within 0.5 px.
func _sweep(i: int, dt: float) -> bool:
	var l: Dictionary = own.limbs[i]
	var tp: Vector2 = l.want
	if (l.pos[2] - tp).length() < 0.5:
		return true
	var step: float = own.RATE * dt   # step = rate (+0x18, pi) x dt per sweep (listing 0x822b920c)
	var end: Vector2 = l.pos[2]
	for k in [1, 0]:
		var mn: float = l.amin if k == 1 else -PI
		var mx: float = l.amax if k == 1 else PI
		var a: float = l.ang[k]
		var j: Vector2 = l.pos[k]
		var v := end - j
		var d := 0.0
		if not (mn < a) or mx <= a:
			d = step if not (mn < a) else -step
		else:
			var am := own._wrap(a - step)
			var dm: float = (mn - a) if (am < mn or mx < am) else -step
			var ap := own._wrap(a + step)
			var dp: float = (mx - a) if (ap < mn or mx < ap) else step
			var t := tp - j
			var s0 := v.dot(t)
			var s1 := v.rotated(-dm).dot(t)
			var s2 := v.rotated(-dp).dot(t)
			if s1 <= s2:
				if s0 < s2:
					d = dp
			elif s0 < s1:
				d = dm
		if d != 0.0:
			end = j + v.rotated(-d)
			l.ang[k] = own._wrap(a + d)
	_fk(i)
	return (l.pos[2] - tp).length() < 0.5

func _solve(i: int, dt: float) -> void:
	_fk(i)
	for n in own.MAX_SWEEPS:
		if _sweep(i, dt):
			break

# Idle follower 0x822b60c8: ease to the wanted point; when done wait, then pick a new one beside joint 0.
func _follow(i: int, dt: float) -> void:
	var l: Dictionary = own.limbs[i]
	if l.et < l.edur:
		l.et = minf(l.et + dt, l.edur)
		l.want = l.from.lerp(l.to, l.et / l.edur)
		return
	l.wait -= dt
	if l.wait > 0.0:
		return
	var j0: Vector2 = l.pos[0]
	var even := i % 2 == 0
	var dx := 104.0 if own.state == own.S_DEATH else 20.0   # 0x822b6348 (death) uses 104 / 104 / 40 / 0.2..0.4 s, 0x822b60c8 20 / 70 / 0 / 0.3..0.8 s
	var reach := 104.0 if own.state == own.S_DEATH else 70.0
	var x0 := j0.x + (dx if even else -dx)
	var x1 := x0 + (reach if even else -reach)
	var y0 := j0.y - 40.0 if own.state == own.S_DEATH else j0.y
	l.from = l.want
	l.to = Vector2(own.rng.randf_range(minf(x0, x1), maxf(x0, x1)), own.rng.randf_range(y0, y0 + reach))
	l.et = 0.0
	l.edur = own.rng.randf_range(0.2, 0.4) if own.state == own.S_DEATH else own.rng.randf_range(0.3, 0.8)
	l.wait = 0.0 if own.state == own.S_DEATH else own.rng.randf_range(0.1, 0.4)

# Think 0x822adee8 runs ONE CCD sweep per rope per update (step pi x dt per joint) while the ropes are on (+0xf3c6); only three call sites loop the solver
# to completion (0x822b6738: the crawl's anchor limb in sub 2 and the reaching limb in its phase 2, and the death state), the entrance sets joints directly (0x822b97d0).
func _nudge(i: int) -> void:   # 0x822b6678: joint 1 -> +10 deg when its angle is > 0, else -10 deg (DAT_821dfcf4 / f8), if inside its limits (0x822b98d0)
	var l: Dictionary = own.limbs[i]
	var a: float = 0.1745329 if l.ang[1] > 0.0 else -0.1745329
	if a >= l.amin and a <= l.amax:
		l.ang[1] = a
		_fk(i)

func _limbs_update(dt: float, from_i := 0) -> void:
	for i in 4:
		if i >= from_i and not own.hold[i]:
			_follow(i, dt)
		if own.state == own.S_CRAWL and own.reach_ph == 1 and not (i == own.anchor and own.sub == 2):
			continue   # +0xf3c6 = 0 during the elbow flip: no rope is stepped
		if own.state == own.S_DEATH or own.state == own.S_ENTER and own.sub >= 4 and own.sub <= 5 or own.state == own.S_CRAWL and (i == own.anchor and own.sub == 2 or i == own.reach_i and own.reach_ph == 2):
			if own.state != own.S_ENTER:
				_nudge(i)
			_solve(i, dt)
		else:
			_fk(i)
			_sweep(i, dt)

func _reset_limits() -> void:   # 0x822b65e0
	for i in 4:
		own.limbs[i].amin = own.LIM0[i][0]
		own.limbs[i].amax = own.LIM0[i][1]

# ---- sprites
func _make_parts() -> void:
	for i in 4:
		var up := own._frame_sprite(own.FR_ARM, 6 + (10 if i < 2 else 0))
		var fo := own._frame_sprite(own.FR_FORE, 4 + (10 if i < 2 else 0))
		var h := StepSprite.new()
		h.sprite_frames = own.sf
		h.material = own.spr.material
		h.centered = false
		h.z_index = 2 + (10 if i < 2 else 0)
		own.add_child(h)
		own.sf.set_animation_loop("a%03d" % own.HAND_ANIM, false)   # looping is per hand (hand_loop), the exe keeps it in the part's anim object
		own.sf.set_animation_loop("a007", true)
		h.play("a%03d" % own.HAND_ANIM)
		var ch := own._frame_sprite(own.FR_HAND, 2 + (10 if i < 2 else 0))
		ch.visible = false
		own.arms.append([up, fo, h, ch])
	own.cloth = own._frame_sprite(own.FR_NULL, 26)
	own.eye_l = own._frame_sprite(own.FR_EYE, 28)
	own.eye_r = own._frame_sprite(own.FR_EYE, 28)
	own.spr.z_index = 30
	own.doll_spr = own._frame_sprite(62, 25)
	own.doll_spr.visible = false

func _aim(s: Node2D, from: Vector2, to: Vector2, mirror: bool) -> void:
	var d := to - from
	s.position = from - own.position
	s.rotation = atan2(-d.x, d.y)
	s.scale.x = -1.0 if mirror else 1.0

func _draw_limbs() -> void:
	for i in 4:
		var l: Dictionary = own.limbs[i]
		var mirror := i % 2 == 0   # mode 2 for even limbs
		_aim(own.arms[i][0], l.pos[0], l.pos[1], mirror)
		_aim(own.arms[i][1], l.pos[1], l.pos[2], mirror)
		var h: AnimatedSprite2D = own.arms[i][2]
		_aim(h, l.pos[2], l.pos[2] + Vector2.DOWN.rotated(own.hand_ang[i]), mirror)   # the hand is drawn at its own angle +0xf41c + i x 4 (0 = hanging), not along the forearm
		_aim(own.arms[i][3], l.pos[2], l.pos[2] + Vector2.DOWN.rotated(own.hand_ang[i]), mirror)
		h.rotation -= own.rotation   # 0x822b6eb8 (decompile ~l.364): the hand's angle is +0xf41c + i x 4 alone (vt+0x64), not + body angle +0xf3dc as the arms; its position does turn with the body
		own.arms[i][3].rotation -= own.rotation
		var offs: Array = own.sf.get_meta("offsets")[h.animation]
		h.offset = offs[mini(h.frame, offs.size() - 1)]
	own.cloth.position = Vector2.ZERO
	own.eye_l.position = Vector2(-16.0, -4.0)
	own.eye_r.position = Vector2(16.0, -4.0)
	var vis := not own.parts_hidden and not own.dying
	own.cloth.visible = vis
	own.eye_l.visible = vis
	own.eye_r.visible = vis
