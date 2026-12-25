# Headless test: godot --headless --path godot --script res://tests/enemies/final_guard_exe_test.gd   (docs/enemies/final.md, roadmap M4)
# Exe values of the Final Guard ("final", jnt2, 0x8230ee50 and its states): spawn (HP 20, ATK 20, JntPlayer, never turns), room wait -> entrance
# (anim 1) -> wait (anim 15, 1..2 s) -> the picked state; the picker bands (112 / 208 px, behind -> walk back / throw); the walk with footstep SE 0xa0 +
# dust; the throw (two shots at the foot + 74, ATK x 1.25); the thrust (the halberd hurts only from step 7 to 9); the guard; guard squares absorb hits;
# the death (anim 11, SE 0xa3, 26 pieces with SE 0xa7, removed) and that the pieces / smoke free themselves.
extends SceneTree
var th := TestHarness.new(self)
var shots: Array = []
const DT := 1.0 / 60.0

func _make(target: Node2D, x: float, face := 1) -> EnemyFinalGuard:
	var m := EnemyFinalGuard.new()
	m.position = Vector2(x, 200)
	m.facing = face
	m.spawn_shot = func(s) -> void:
		root.add_child(s)
		shots.append(s)
	root.add_child(m)
	m.setup("res://assets/enemies/final00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/final00/enemy.json")), target)
	m.is_solid = func(q: Vector2) -> bool: return q.y >= 200.0   # an open floor at y 200
	m._ensure_init()
	return m

const VOICE_STUB := """extends Node2D
signal sound_made(cue, pos)
var cues: Array = []
var def := {"key": "%s"}
func _ready() -> void: sound_made.connect(func(c, _p): cues.append(c))
"""

# a player stand-in that records the voice cues it is made to say
func _voice_stub(key: String) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = VOICE_STUB % key
	gs.reload()
	var p: Node2D = gs.new()
	root.add_child(p)
	return p

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _fx() -> int:
	var n := 0
	for c in root.get_children():
		if c is FxSprite: n += 1
	return n

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(400, 180)
	root.add_child(p)
	var m := _make(p, 100)
	await _frames(2)
	th.check("hp 20 / atk 20 from EnemyParam", int(m.max_hp) == 20 and int(m.atk) == 20, "%s %s" % [m.max_hp, m.atk])
	th.check("JntPlayer loaded (51 joints)", m.jp != null and m.jp.sk.joints.size() == 51)
	var entered := await _until(func(): return m.state == EnemyFinalGuard.S_ENTER, 10)
	th.check("room wait -> entrance (anim 1) with the player in its room", entered and m.jp.anim == 1)
	var waited := await _until(func(): return m.state == EnemyFinalGuard.S_WAIT, 400)
	th.check("entrance finished -> wait, 1..2 s", waited and m.wait_t >= 1.0 and m.wait_t <= 2.0, str(m.wait_t))

	# picker bands (player in front, ways clear)
	var counts := {}
	p.position = m.position + Vector2(300, -20)   # |dx| >= 208
	for i in 300:
		var s := m.pick()
		counts[s] = counts.get(s, 0) + 1
	th.check("far (>= 208): walk forward, 1 in 11 throw", counts.get(EnemyFinalGuard.S_FWD, 0) > 230 and counts.get(EnemyFinalGuard.S_THROW, 0) > 5 and counts.size() == 2, str(counts))
	counts = {}
	p.position = m.position + Vector2(60, -20)    # < 112
	for i in 600:
		var s := m.pick()
		counts[s] = counts.get(s, 0) + 1
	th.check("near (< 112): swings / throw / thrusts / guard / back, no forward walk", counts.get(EnemyFinalGuard.S_SWING, 0) > 100 and not counts.has(EnemyFinalGuard.S_FWD), str(counts))
	counts = {}
	p.position = m.position + Vector2(-150, -20)  # behind: it never turns
	for i in 300:
		var s := m.pick()
		counts[s] = counts.get(s, 0) + 1
	th.check("player behind: walk back (10 in 11) or throw", counts.get(EnemyFinalGuard.S_BACK, 0) > 230 and counts.size() == 2 and m.facing == 1, str(counts))
	var wall := m.is_solid
	m.is_solid = func(q: Vector2) -> bool: return q.y >= 200.0 or q.x > m.position.x + 90.0
	th.check("blocked(forward) by a wall 90 px ahead, back clear", m.blocked(1.0) and not m.blocked(-1.0))
	m.is_solid = func(q: Vector2) -> bool: return q.y >= 200.0 and q.x < m.position.x + 100.0
	th.check("blocked(forward) by a ledge 112 px ahead", m.blocked(1.0))
	m.is_solid = wall

	# walk forward: footsteps with dust
	p.position = m.position + Vector2(400, -20)
	m.sounds.clear()
	m._go(EnemyFinalGuard.S_FWD)
	var stepped := await _until(func(): return m.sounds.has(0xa0), 120)
	th.check("walk forward (anim 2): footstep SE 0xa0 + dust", stepped and m.jp.anim == 2 and m.dusts > 0)
	var x0 := m.position.x
	await _frames(60)
	th.check("walk moves it forward by root motion", m.position.x > x0 + 2.0, str(m.position.x - x0))

	# throw: two shots at the foot point + (74, 3), damage ATK x 1.25
	m._go(EnemyFinalGuard.S_THROW)
	var thrown := await _until(func(): return m.shots == 2, 200)
	th.check("throw (anim 9): two shots after step 7, ATK x 1.25", thrown and shots.size() == 2 and is_equal_approx(shots[0].atk, 25.0), str(m.shots))
	if thrown:
		th.check("shots start 74 px ahead of the foot", absf(shots[0].position.x - (m._foot().x + 74.0)) < 30.0, str(shots[0].position, m._foot()))
	var held := await _until(func(): return m.jp.anim == 12, 200)
	th.check("throw: anim 12 held 3 s, then anim 13", held)

	# thrust: the halberd hurts only from step 7 to step 9
	m._go(EnemyFinalGuard.S_THRUST)
	await _frames(2)
	th.check("thrust start: halberd squares are guard-only", not m.attacking and m.guard_boxes().size() >= 3)
	var hurting := await _until(func(): return m.attacking, 200)
	th.check("thrust step 7: halberd hurts (SE 0x106), in contact boxes", hurting and m.sounds.has(0x106) and m.contact_boxes().size() > 0)
	var done := await _until(func(): return not m.attacking, 200)
	th.check("thrust step 9: halberd harmless again (SE 0xa5)", done and m.sounds.has(0xa5))

	# halberd squares (listing 0x8230f540..): 24 px wide from the turned box corner + 2 (right) / -2 (left), three equal stacked thirds of the
	# box's y extent along the joint's own y axis; checked on every pose of every anim
	var geo_ok := true
	var info := ""
	var min_cos := 1.0
	for face in [1, -1]:
		m.facing = face
		m._place_sprite()
		for a in m.jp.anim_count():
			m.jp.play(a, false)
			for step in 40:
				m.jp.tick()
				var sq: Array = m._halberd(EnemyFinalGuard.HALBERD_J)
				var s: Sprite2D = m.jp.sprites[EnemyFinalGuard.HALBERD_J]
				min_cos = minf(min_cos, cos(s.rotation))
				if sq.size() != 3:
					continue
				for k in 3:
					if not is_equal_approx(sq[k].size.x, 24.0) or absf(sq[k].size.y - sq[0].size.y) > 0.01:
						geo_ok = false; info = "size %s anim %d" % [sq[k], a]
				var c0: Vector2 = sq[0].get_center()
				var c2: Vector2 = sq[2].get_center()
				var c1: Vector2 = sq[1].get_center()
				if (c0 + c2 - 2.0 * c1).length() > 0.05:
					geo_ok = false; info = "not collinear anim %d" % a
				if absf(sq[1].size.y) > 0.5 and absf((c2 - c0).normalized().cross(Vector2(-sin(s.rotation), cos(s.rotation)))) > 0.01:
					geo_ok = false; info = "not along the joint y axis anim %d %s" % [a, c2 - c0]
	m.facing = 1
	m._place_sprite()
	th.check("halberd squares: 24 wide, equal thirds along the joint y axis, both facings", geo_ok, info + " min cos %.3f" % min_cos)
	# facing shift: +2 right / -2 left on the same pose (the square's left edge = turned box corner + shift)
	m.jp.play(EnemyFinalGuard.A_IDLE, true)
	m.jp.tick()
	var sr: Array = m._halberd(EnemyFinalGuard.HALBERD_J)
	var s36: Sprite2D = m.jp.sprites[EnemyFinalGuard.HALBERD_J]
	var bx: Rect2 = m._box(EnemyFinalGuard.HALBERD_F)
	var hx0 := -bx.end.x if s36.flip_h else bx.position.x
	var hy0 := float(int((-bx.end.y if s36.flip_v else bx.position.y) + 3.0))
	var ax := hx0 * cos(s36.rotation) - hy0 * sin(s36.rotation)
	var o := m.position + m.jp.position + s36.position
	var hdy: float = sr[1].get_center().y - sr[0].get_center().y
	var hdx := -(hdy * 0.5 / cos(s36.rotation)) * sin(s36.rotation)
	var left: float = sr[0].position.x - o.x
	th.check("halberd square 0: x from the turned corner + 2 (facing right)", absf(left - (ax + 2.0 + hdx)) < 0.05, "%f vs %f" % [left, ax + 2.0 + hdx])

	# flame pillar class 0x824c99b0: grow / shrink, region, chain 16 px per 0.12 s while floor and no wall, type 2 right / type 0 left, not breakable
	var made: Array = []
	var floor_fn := func(q: Vector2) -> bool: return q.y >= 200.0
	var fs := FinalGuardShot.make(Vector2(300, 203), 2, 25.0)
	fs.is_solid = floor_fn
	fs.on_se = func(_id, _p) -> void: pass
	fs.spawn_shot = func(n) -> void: made.append(n)
	var se_ids: Array = []
	fs.on_se = func(id, _p) -> void: se_ids.append(id)
	for i in 9: fs.step(DT)   # t = 0.15
	th.check("pillar t 0.15: sx = t x 4.1667, sy = 3.5 t / 0.3, SE 0x36 at the start", absf(fs.sx - 0.625) < 0.01 and absf(fs.sy - 1.75) < 0.01 and se_ids == [0x36], "%f %f %s" % [fs.sx, fs.sy, se_ids])
	var hr: Rect2 = fs.hit_rects()[0]
	th.check("pillar region x +-7.5 sx, y up 30 sy from the point", absf(hr.size.x - 15.0 * fs.sx) < 0.01 and absf(hr.end.y - 203.0) < 0.01 and absf(hr.size.y - 30.0 * fs.sy) < 0.01, str(hr))
	th.check("pillar: next made once after 0.12 s, 16 px to the right (type 2)", made.size() == 1 and is_equal_approx(made[0].position.x, 316.0) and made[0].type == 2 and is_equal_approx(made[0].atk, 25.0), str(made.size()))
	for i in 9: fs.step(DT)   # t = 0.3
	th.check("pillar tip (frames 188..191) shown between 0.18 and 0.42 s", fs.tip.visible and fs.tip.position.y < -53.0)
	for i in 9: fs.step(DT)   # t = 0.45
	th.check("pillar t 0.45: sy shrinks 3.5 (1 - k), alpha 1 - k", absf(fs.sy - 1.75) < 0.02 and absf(fs.spr.modulate.a - 0.5) < 0.02 and not fs.tip.visible, "%f %f" % [fs.sy, fs.spr.modulate.a])
	for i in 10: fs.step(DT)
	th.check("pillar removed at 0.6 s, one next only", fs.dead and made.size() == 1)
	th.check("pillar not breakable (rule 9): flags 0x40020102 (no bit 3), no hit response", fs.flags == 0x40020102 and not fs.has_method("take_player_hit") and not fs.has_method("hurt_rect"))
	var lshot := FinalGuardShot.make(Vector2(300, 203), 0, 25.0)
	lshot.is_solid = floor_fn
	lshot.on_se = func(_id, _p) -> void: pass
	var lmade: Array = []
	lshot.spawn_shot = func(n) -> void: lmade.append(n)
	for i in 9: lshot.step(DT)
	th.check("type 0 pillar chains 16 px to the left, not flipped", lmade.size() == 1 and is_equal_approx(lmade[0].position.x, 284.0) and not lshot.spr.flip_h and fs.spr.flip_h)
	var walled := FinalGuardShot.make(Vector2(300, 203), 2, 25.0)
	walled.is_solid = func(q: Vector2) -> bool: return q.y >= 200.0 or q.x >= 310.0
	walled.on_se = func(_id, _p) -> void: pass
	var wmade: Array = []
	walled.spawn_shot = func(n) -> void: wmade.append(n)
	for i in 12: walled.step(DT)
	var ledge := FinalGuardShot.make(Vector2(300, 203), 2, 25.0)
	ledge.is_solid = func(q: Vector2) -> bool: return q.y >= 200.0 and q.x < 310.0
	ledge.on_se = func(_id, _p) -> void: pass
	var emade: Array = []
	ledge.spawn_shot = func(n) -> void: emade.append(n)
	for i in 12: ledge.step(DT)
	th.check("chain stops at a wall within 16 px and at a ledge", wmade.is_empty() and emade.is_empty())
	for n in [fs, lshot, walled, ledge] + made + lmade:
		n.free()

	# afterimage (0x823138b0 / 0x82313a50, class 0x821e1a5c): swing = the mace frame 16 from step 7 to 11, thrust = the halberd frame 4 from step 6
	# to 9 (white), throw = the mace in 0xffff00ff during anim 9; life 0.1, interval 0.02; ghosts fade out after the stop
	m._go(EnemyFinalGuard.S_SWING)
	var on7 := await _until(func(): return m.trail.shown, 300)
	th.check("swing step 7: afterimage on joint 34 (mace frame 16), white", on7 and m.jp.step == 7 and m.trail_j == 34 and m.trail.frame_tex == m.jp.frames[16].tex and m.trail.colour == Color.WHITE, str(m.jp.step))
	await _frames(4)
	th.check("afterimage: samples recorded, ghosts drawn (life 0.1, interval 0.02)", m.trail.samples.size() >= 3 and not m.trail.ghosts().is_empty() and is_equal_approx(m.trail.life, 0.1) and is_equal_approx(m.trail.interval, 0.02), str(m.trail.samples.size()))
	var off11 := await _until(func(): return not m.trail.shown, 300)
	th.check("swing step 11: afterimage stops", off11 and m.jp.step == 11, str(m.jp.step))
	await _frames(10)
	th.check("afterimage ghosts expire 0.1 s after the stop", m.trail.ghosts().is_empty())
	await _until(func(): return m.state == EnemyFinalGuard.S_WAIT, 300)
	m._go(EnemyFinalGuard.S_THRUST)
	var on6 := await _until(func(): return m.trail.shown, 300)
	th.check("thrust step 6: afterimage on joint 36 (halberd frame 4)", on6 and m.jp.step == 6 and m.trail_j == 36 and m.trail.frame_tex == m.jp.frames[4].tex, str(m.jp.step))
	var off9 := await _until(func(): return not m.trail.shown, 300)
	th.check("thrust step 9: afterimage stops", off9 and m.jp.step == 9, str(m.jp.step))
	await _until(func(): return m.state == EnemyFinalGuard.S_WAIT, 300)
	m._go(EnemyFinalGuard.S_THROW)
	await _frames(2)
	th.check("throw: afterimage on the mace in 0xffff00ff", m.trail.shown and m.trail_j == 34 and m.trail.colour == Color8(0xff, 0xff, 0, 0xff))
	await _until(func(): return m.jp.anim == EnemyFinalGuard.A_THROW_HOLD, 400)
	th.check("throw: afterimage off when anim 9 ends", not m.trail.shown)
	m.trail.colour = Color8(255, 255, 0, 0x80)
	var gc: Color = m.trail.ghost_colour(0.5)
	th.check("ghost colour: rgb kept, alpha x f (tint 0xffffff00)", is_equal_approx(gc.r, 1.0) and is_equal_approx(gc.b, 0.0) and absf(gc.a - 0x80 / 255.0 * 0.5) < 0.001, str(gc))
	# piece spin sign 0x821df6e8 (exe angle = -Godot rotation, in (-pi, pi])
	th.check("piece spin sign: +1 for rotation in (0, pi], -1 for (-pi, 0] (wrapped)",
		EnemyFinalGuard.spin_sign(0.3) == 1.0 and EnemyFinalGuard.spin_sign(-0.3) == -1.0 and EnemyFinalGuard.spin_sign(0.0) == -1.0
		and EnemyFinalGuard.spin_sign(6.0) == -1.0 and EnemyFinalGuard.spin_sign(-6.0) == 1.0 and EnemyFinalGuard.spin_sign(PI) == 1.0)
	m._go(EnemyFinalGuard.S_WAIT)

	# guard squares absorb a hit; a body hit does damage
	var hp := m.hp
	m.hit_part = 0
	m.receive_hit(10.0, 0)
	th.check("a hit on a halberd guard square does no damage", m.hp == hp, str(m.hp))

	# guard state: anim 7 -> 14 (3 s) -> 8
	m._go(EnemyFinalGuard.S_GUARD)
	var up := await _until(func(): return m.guarding and m.jp.anim == 14, 200)
	th.check("guard: anim 7 then anim 14 held", up)
	hp = m.hp
	SePlayer.played.clear()
	m.hit_part = -1
	m.receive_hit(10.0, 0)
	th.check("guard pose: a body hit does nothing but clang (+0x221)", m.hp == hp and SePlayer.played.has(SePlayer.cue(0x31)), "%s -> %s" % [hp, m.hp])

	# PS3-final-1: Shanoa voice 0x46, once, <= 50 % HP, only for Shanoa, 1 in 16
	var sh := _voice_stub("Shanoa")
	var so := _voice_stub("Soma")
	var hp_keep := m.hp
	m.hit_attacker = sh
	m.hp = m.max_hp
	for i in 400: m._on_hit_alive()
	th.check("PS3-final-1: no voice above 50 % HP", sh.cues.is_empty(), str(sh.cues))
	m.hp = m.max_hp * 0.5
	m.hit_attacker = so
	for i in 400: m._on_hit_alive()
	th.check("PS3-final-1: no voice for another character", so.cues.is_empty() and not m._shanoa_talked)
	m.hit_attacker = sh
	for i in 400: m._on_hit_alive()
	th.check("PS3-final-1: Shanoa at 50 % HP says ETC1 (0x46), once", sh.cues == ["VX_SHA_ETC1"], str(sh.cues))
	m.hp = hp_keep

	# death
	m.kill()
	await _frames(3)
	th.check("death: anim 11, no boxes", m.state == EnemyFinalGuard.S_DEATH and m.jp.anim == 11 and m.hurt_boxes().is_empty())
	var pieces := await _until(func(): return m.state == EnemyFinalGuard.S_PIECES, 300)
	th.check("death anim finished -> 26 pieces, SE 0xa3 / 0xa7", pieces and m._pieces.size() == 26 and m.sounds.has(0xa3) and m.sounds.has(0xa7), str(m._pieces.size()))
	var gone := await _until(func(): return m.removed, 900)
	th.check("pieces land, fade 0.5 s, removed", gone)
	m.queue_free()
	for i in 200: await physics_frame
	th.check("smoke / dust free themselves (owner removed)", _fx() == 0, str(_fx()))
	for s in shots:
		if is_instance_valid(s): s.queue_free()
	th.finish()
