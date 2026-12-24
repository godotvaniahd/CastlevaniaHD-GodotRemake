# Headless test: godot --headless --path godot --script res://tests/enemies/gurkha_master_test.gd   (docs/enemies/troop.md, roadmap M4/03)
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/troop"
const FLOOR := 304.0   # a tile row: the base collision reads the StageHit map

func _world() -> StageHit:
	var h := StageHit.new()
	h.w = 1000
	h.h = (int(FLOOR) >> 4) + 8
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		for ty in range(int(FLOOR) >> 4, h.h):
			h.data[(ty * h.w + tx) * 2 + 1] = 3
	return h

func _make(target: Node2D, x: float, f: int) -> EnemyGurkhaMaster:
	var e := EnemyGurkhaMaster.new()
	e.position = Vector2(x, FLOOR)
	e.facing = f
	e.hit = _world()
	e.is_solid = func(q: Vector2) -> bool: return q.y >= FLOOR
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	return e

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(2000, FLOOR)
	root.add_child(target)
	var e := _make(target, 1000, 1)
	await physics_frame
	await physics_frame
	th.check("HP from row 31 (38)", e.max_hp >= 38.0, str(e.max_hp))
	# 0x82367268, no player near (+0xf3c1 = 0): one thin hurt column (root x +- 8, joint 2 - 12 px down to the ground contact), nothing that hurts the player
	var col: Array = e.hurt_boxes()
	th.check("far: only a 16 px hurt column", col.size() == 1 and e.contact_boxes().is_empty() and is_equal_approx(col[0].size.x, 16.0) and absf(col[0].end.y - e.position.y) <= 1.0 and absf(col[0].position.y - (e.position.y + e.jp.joint_pos(2).y - 12.0)) < 0.5, str(col))
	target.position = Vector2(1000, FLOOR)
	await physics_frame
	await physics_frame
	th.check("a player inside the broad rect switches the records on", e.near)
	# 0x82367268: even records one update, odd the next (+0xf40c ^= 1): 11 hurt (type 3) + 2 attack (type 1) over two updates
	var h0 := e.hurt_boxes().size()
	var c0 := e.contact_boxes().size()
	await physics_frame
	var h1 := e.hurt_boxes().size()
	var c1 := e.contact_boxes().size()
	th.check("pts8 parity: 6 / 5 hurt, 7 / 6 contact on alternate updates", h0 + h1 == 11 and c0 + c1 == 13 and absi(h0 - h1) == 1,
		"%d %d %d %d" % [h0, h1, c0, c1])
	target.position = Vector2(2000, FLOOR)
	await physics_frame
	await physics_frame
	th.check("he leaves: off again (recomputed, no latch)", not e.near and e.hurt_boxes().size() == 1)
	# Init is a stub, no first-frame drop: the set.dat point is kept (base collision only stands / falls)
	th.check("no spawn drop: the base collision settles it 1..2 px into the floor row", e.position.y - FLOOR > -0.5 and e.position.y - FLOOR < 2.5, str(e.position.y))
	# a state's entry (anim, velocity) runs on its first update (0x82364788 sets the entry flag only)
	var ent := _make(target, 7000, -1)
	await physics_frame
	await physics_frame
	ent._enter(EnemyGurkhaMaster.S_SLASH)
	th.check("entry waits for the next update", ent.jp.anim == EnemyGurkhaMaster.A_IDLE and ent._entry)
	await physics_frame
	th.check("entry: anim 2, velocity (facing, 0)", ent.jp.anim == EnemyGurkhaMaster.A_SLASH and ent.vel == Vector2(-1, 0), str(ent.vel))
	# wake: distance from the self point (position + (0, -40), vt+0x6c 0x82364338) to the player's body middle; a hit wakes too (vt+0x84)
	var wk := _make(target, 9000, -1)
	await physics_frame
	target.position = wk.position + Vector2(0, -40.0 - 245.0)   # 245 px above the self point, 285 above the feet
	for i in 140: await physics_frame
	th.check("wake measured from the self point (245 px above it)", wk.awake)
	target.position = Vector2(2000, FLOOR)
	var hw := _make(target, 11000, -1)
	await physics_frame
	hw._on_hit_alive()
	th.check("a hit wakes him (vt+0x84 sets +0xf3c0)", hw.awake)
	# anchor switch: an update whose pose anchor differs from the last one takes no root motion (Think, +0xf3bc)
	var an := _make(target, 13000, -1)
	await physics_frame
	var ax := an.position.x
	an._anchor_prev = 99
	an.jp._root_dx = 5.0
	an._root_move()
	th.check("anchor switch: the root motion of that update is dropped", an.position.x == ax and an.jp._root_dx == 0.0)
	for i in 200: await physics_frame
	th.check("far player: idle, not awake", e.state == EnemyGurkhaMaster.S_IDLE and not e.awake)
	# within 250 px but beyond 128 ahead: walks forward (or throws when the path is blocked)
	target.position = e.position + Vector2(200, 0)
	var x0 := e.position.x
	var walked := false
	for i in 400:
		await physics_frame
		if e.state == EnemyGurkhaMaster.S_FWD: walked = true
		target.position = e.position + Vector2(200, 0)
	th.check("awake at 200 px: walks toward the player", e.awake and walked and e.position.x > x0 + 10.0, str(e.position.x - x0))
	th.check("feet on the floor", e.position.y - FLOOR > -0.5 and e.position.y - FLOOR < 2.5, str(e.position.y))
	th.check("walking: velocity (facing, 0)", e.vel == Vector2(1, 0) or e.state != EnemyGurkhaMaster.S_FWD, str(e.vel))
	# close: every pick appears (slash, both throws, back / forward walk)
	var seen := {}
	var max_out := 0.0
	var up_min := 0.0
	for i in 6000:
		await physics_frame
		target.position = e.position + Vector2(90, 0)
		seen[e.state] = true
		if e.hand_away and e.state == EnemyGurkhaMaster.S_THROW:
			max_out = maxf(max_out, (e.hand_pos.x - e.hand_start.x))
		if e.hand_away and e.state == EnemyGurkhaMaster.S_THROW_UP:
			up_min = minf(up_min, e.hand_pos.y - e.hand_start.y)
		if seen.has(EnemyGurkhaMaster.S_SLASH) and seen.has(EnemyGurkhaMaster.S_THROW) and seen.has(EnemyGurkhaMaster.S_THROW_UP) \
				and seen.has(EnemyGurkhaMaster.S_BACK) and max_out > 0.0 and up_min < 0.0 and not e.hand_away and e.state == EnemyGurkhaMaster.S_IDLE:
			break
	th.check("close player: slash, both throws, back walk", seen.has(EnemyGurkhaMaster.S_SLASH) and seen.has(EnemyGurkhaMaster.S_THROW)
		and seen.has(EnemyGurkhaMaster.S_THROW_UP) and seen.has(EnemyGurkhaMaster.S_BACK), str(seen.keys()))
	th.check("boomerang hand goes ~125 px out (v0 500, T 1 s)", max_out > 110.0 and max_out < 135.0, str(max_out))
	th.check("upward hand rises ~40 px (v0 300, T 0.533 s)", up_min < -30.0 and up_min > -50.0, str(up_min))
	th.check("hand re-attached after the throws", not e.hand_away and not e.jp.detached.has(EnemyGurkhaMaster.HAND))
	th.check("sounds 0xcb / 0xcc", e.sounds.has(0xcb) and e.sounds.has(0xcc), str(e.sounds.slice(0, 20)))
	# player behind: turns
	target.position = e.position + Vector2(-90, 0)
	var turned := false
	for i in 400:
		await physics_frame
		target.position = e.position + Vector2(-90, 0)
		if e.facing == -1: turned = true; break
	th.check("player behind: turns to face", turned)
	# wall in the boomerang's path: it bounces back early
	var w := _make(target, 3000, 1)
	w.hit = _world()
	for ty in range(0, int(FLOOR) >> 4):
		w.hit.data[(ty * w.hit.w + 191) * 2 + 1] = 3   # a wall column at x 3056..3071
	w.is_solid = w.hit.point
	w.awake = true
	await physics_frame
	w._enter(EnemyGurkhaMaster.S_THROW)
	var w_max := 0.0
	for i in 200:
		await physics_frame
		if w.hand_away: w_max = maxf(w_max, w.hand_pos.x - w.hand_start.x)
		if w.state == EnemyGurkhaMaster.S_IDLE: break
	th.check("wall: hand bounces before 125 px", w_max > 0.0 and w_max < 60.0, str(w_max))
	# path probe 0x82366fa8: 64 px ahead, 10 px up must be free, the tile 12 px lower (not 20) must be floor
	var pr := _make(target, 5000, 1)
	await physics_frame
	pr.hit = null   # the path probe reads the callable when there is no map
	pr.is_solid = func(q: Vector2) -> bool: return q.y >= FLOOR and q.y < FLOOR + 6.0   # thin floor: the +12 probe (y 302) hits it, +20 (310) would not
	th.check("path probe: floor 12 px below the probe row passes", pr._path_ok(1) and pr._path_ok(-1))
	pr.is_solid = func(q: Vector2) -> bool: return q.y >= FLOOR and q.x < 5064.0   # pit ahead
	th.check("path probe: pit ahead blocks", not pr._path_ok(1) and pr._path_ok(-1))
	# spin: field -= spin x facing x dt for the boomerang / dead hand (0x82365880 fnmsubs), += for the hand-up throw (0x823651a8 fmadds);
	# drawn mirrored when facing right -> the boomerang turns one way for both facings, the hand-up throw the other way
	var sp := _make(target, 6000, -1)
	await physics_frame
	sp.hand_spin = 1.0
	var res := []
	for f in [-1, 1]:
		sp.facing = f
		for sg in [-1.0, 1.0]:
			sp.hand_field = 1.0
			sp.hand_angle = -1.0 if sp.jp.flip else 1.0
			var a0 := sp.hand_angle
			sp._fly_hand(0.1, sg)
			res.append(sp.hand_angle - a0)
	th.check("spin: boomerang +, hand-up - (drawn), both facings", res[0] > 0.09 and res[2] > 0.09 and res[1] < -0.09 and res[3] < -0.09, str(res))
	sp.facing = -1
	sp.hand_field = TAU - 0.05
	sp.hand_spin = 1.0
	var wrapped := sp._fly_hand(0.1, -1.0)
	th.check("boomerang facing left: the field wraps past 2 pi = one turn (SE 0xcb)", wrapped and sp.hand_field < 0.1, str(sp.hand_field))
	# death: anim 6, SE 0x55, pieces fall and fade, removed
	e.kill()
	var gone := false
	for i in 600:
		await physics_frame
		if e.removed: gone = true; break
	th.check("death: SE 0x55, pieces land (0xab), removed", gone and e.sounds.has(0x55) and e.sounds.has(0xab), str(e.sounds.slice(-6)))
	# a hand away at death falls from the killing hit on (0x823661e0 needs +0x1d2, set by the hit itself 0x82246df0), sparks on the floor and fades; no boxes at all
	var dh := _make(target, 15000, 1)
	dh.awake = true
	await physics_frame
	dh._enter(EnemyGurkhaMaster.S_THROW)
	for i in 120:
		await physics_frame
		if dh.hand_away and dh.hand_pos.x - dh.hand_start.x > 40.0: break
	# the clash turns the hand only on its way out (0x82366ca8: v.x x facing > 0)
	var gr := Rect2(dh.hand_pos - Vector2(60, 60), Vector2(120, 120))
	var out_v := dh.hand_v
	dh.on_guarded(gr)
	var back_v := dh.hand_v
	dh.on_guarded(gr)
	th.check("guard clash: turned once, not again on the way back", out_v.x * dh.facing > 0.0 and back_v == -out_v and dh.hand_v == back_v, "%s %s %s" % [out_v, back_v, dh.hand_v])
	dh.kill()
	await physics_frame
	await physics_frame
	var hp0 := dh.hand_pos
	var fell := false
	var boxes_after := 0
	for i in 900:
		await physics_frame
		if dh.state < EnemyGurkhaMaster.S_GONE and dh.hand_pos.y > hp0.y + 1.0: fell = true
		boxes_after += dh.contact_boxes().size() + dh.hurt_boxes().size()
		if dh.removed: break
	th.check("dead hand: falls while the body is still dying, no boxes from the killing hit on", fell and boxes_after == 0 and dh.removed,
		"%s %d %s" % [fell, boxes_after, dh.removed])
	# effects free themselves: 5 s after the end nothing of theirs is left
	for i in 300: await physics_frame
	var left := 0
	for n in root.get_children():
		if n is FxSprite or n is HitSpark: left += 1
	th.check("effects free themselves (pieces, smoke, sparks)", left == 0 and dh._pieces.is_empty() and e._pieces.is_empty(), str(left))
	th.finish()
