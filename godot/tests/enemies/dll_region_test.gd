# Headless test: godot --headless --path godot --script res://tests/enemies/dll_region_test.gd   (docs/enemies/DLL_Region.md, "Godot fix list (pass 2)" build 2026-11-10)
# DLL_Region on stage 00_03: stats / param, nine region records + the main region (core hittable only once shown), draw z bands, region break (debris table), HP < 50 % break,
# the idle pick (facing intact -> humans, broken -> jet / laser alternating, all broken -> weights), the six attack states with their waits and done flags, shots (rule 9), haste, room lock, death, cleanup.
extends SceneTree
const DIR := "res://assets/enemies_dlc/04/dll_region/region"
const DT := 1.0 / 60.0
const AT := Vector2(832, 2248)
var th := TestHarness.new(self)

func _step(e: Node, n: int) -> void:   # the boss and its shot nodes (the scene tree does not tick them in a --script _init)
	for i in n:
		e._physics_process(DT)
		_tick_shots(e)

func _tick_shots(e: Node) -> void:
	if not "shot_nodes" in e:
		return
	for s in e.shot_nodes:
		if is_instance_valid(s) and not s.dead:
			s._physics_process(DT)

func _boss(hit: StageHit, target: Node2D, hard := false, param := 0x25025) -> EnemyDllRegion:
	var z := EnemyDllRegion.new()
	z.position = AT
	z.param = param
	z.hit = hit
	z.is_solid = hit.point
	z.room_at = func(p: Vector2) -> int: return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_Region")}, target, hard)
	z.players = [target]
	return z

func _until_idle(z: EnemyDllRegion, max_frames: int) -> int:   # steps until the state machine is back in idle (then parks the next pick); -1 when it never gets there
	for i in max_frames:
		z._physics_process(DT)
		_tick_shots(z)
		if z.state == EnemyDllRegion.S_IDLE:
			z.idle_t = 999.0
			return i
	return -1

func _count(cls) -> int:
	var n := 0
	for c in root.get_children():
		if is_instance_of(c, cls) and not c.dead:
			n += 1
	return n

func _init() -> void:
	SePlayer.enabled = false
	var hit := StageHit.load_bin("res://assets/stage00_03/stage00_03_hit.bin")
	var p := Node2D.new()
	root.add_child(p)
	p.position = AT + Vector2(0.0, 120.0)
	var z := _boss(hit, p)
	_step(z, 2)
	th.check("stats: HP 2400, ATK 60, boss flag", absf(z.max_hp - 2400.0) < 0.5 and absf(z.atk - 60.0) < 0.5 and z.boss, "%.0f %.0f" % [z.max_hp, z.atk])
	th.check("param 0x25025: both fractions 0.25, nine pools of 600", absf(z.frac_shell - 0.25) < 0.001 and absf(z.frac_core - 0.25) < 0.001 and z.pool.size() == 9 and absf(z.pool[0] - 600.0) < 0.5 and absf(z.pool[8] - 600.0) < 0.5)
	var z2 := _boss(hit, p, false, 0)
	th.check("param 0: fractions keep 0.2", absf(z2.frac_shell - 0.2) < 0.001 and absf(z2.frac_core - 0.2) < 0.001)
	z2.queue_free()
	# frame pivot (-1, 29) of the tentacle frames 9..13 on the piece point 28 / 23 px out (0x8bf142f8): the base spans 5 px behind to 43 px beyond it and meets the tip at + 42
	th.check("tentacle bases: frame pivot on the piece point", z.p_base.all(func(b: Sprite2D) -> bool: return b.offset.y == -5.0 and b.offset.y + b.texture.get_height() == 43.0 and absf(b.offset.x + b.texture.get_width() * 0.5) <= 2.0), str(z.p_base.map(func(b): return b.offset)))
	# the host draws every piece with its own rotation + the object's (+0x98 = the spin; DLL vt+0x3cc + vt+0x1fc in 0x82255ea0 / 0x82256500): shell, core and ring turn as one body
	var sp0 := z.spin
	z.spin = 90.0
	z._place_sats()
	var out_ok := true
	for k in 8:
		var own: float = z._wobble(k)
		out_ok = out_ok and absf(angle_difference(z.p_base[k].rotation + own + PI / 2.0, z.p_base[k].position.angle())) < 0.001
	th.check("spin 90 deg: every tentacle still points away from the middle", out_ok)
	th.check("spin 90 deg: shell, twins and core turned with it", (z.p_mass + z.p_fill.values() + [z.p_core, z.p_mass_core]).all(func(q: Sprite2D) -> bool: return absf(q.rotation + PI / 2.0) < 0.001))
	z.spin = sp0
	z._place_sats()
	th.check("31 pieces + core hidden (first piece hidden at Init)", z.p_mass.size() == 8 and z.p_base.size() == 8 and z.p_tip.size() == 8 and not z.p_core.visible)
	var bs := z.hurt_boxes()
	th.check("nine record boxes (8 masses + the centre mass frame 60); the core (main region) has none while hidden", bs.size() == 9 and z._box_region.size() == 9 and not z._box_region.has(EnemyDllRegion.MAIN), str(bs.size()))
	th.check("contact = hurt boxes, flags 0x40000009 (one box rule)", z.contact_boxes().size() == 9 and z.flags == 0x40000009)
	th.check("record 0 box = box 0 of frame 78 at the boss point", bs[0] == Rect2(z.position + Vector2(z._frame_box(78).x, z._frame_box(78).y), Vector2(z._frame_box(78).w, z._frame_box(78).h)))
	# draw z bands: depth 25000 + 65.536 k -> z = 5 + k: all in front of the players (z 0) and below FRONT
	th.check("draw: centre mass (piece 1, k 17) z 22 frontmost, tentacles (k 7) 12, core + tips (k 8) 13, twin frame 86 (piece 14, k 2) z 7, mass 78 (piece 7, k 11) z 16",
		z.p_mass_core.z_index == 22 and z.p_base[0].z_index == 12 and z.p_tip[0].z_index == 13 and z.p_core.z_index == 13 and z.p_fill[86].z_index == 7 and z.p_mass[0].z_index == 16 and z.p_fill[61].z_index == 11,
		"%d %d %d %d" % [z.p_mass_core.z_index, z.p_base[0].z_index, z.p_tip[0].z_index, z.p_fill[86].z_index])
	th.check("every piece is in front of the players and shots and behind FRONT", z.p_mass.all(func(n) -> bool: return DrawOrder.effective_z(n) > DrawOrder.SHOT and DrawOrder.effective_z(n) < DrawOrder.FRONT) and DrawOrder.effective_z(z.p_tip[3]) > DrawOrder.PLAYER)
	# geometry
	th.check("satellite 0 points down at spin 0, k = 2 left, k = 4 up", z.tip_dir(0).y > 0.9 and z.tip_dir(2).x < -0.9 and z.tip_dir(4).y < -0.9, "%s %s %s" % [z.tip_dir(0), z.tip_dir(2), z.tip_dir(4)])
	th.check("tip point = (R + 60) along the aim: k = 0 at 88 below", absf(z.tip_point(0).distance_to(z.position) - 88.0) < 3.0)
	# sleeping
	var z3 := _boss(hit, p)
	p.position = Vector2(100.0, 100.0)   # another room
	_step(z3, 200)
	th.check("target elsewhere: stays idle, not awake; before the wake only the idle human spawner runs (pass 3 item 3), no jet / laser", z3.state == EnemyDllRegion.S_IDLE and z3.shots.all(func(sp) -> bool: return sp.id == 0x65) and z3.shots.size() >= 5 and not z3.awake, "%d %d" % [z3.state, z3.shots.size()])
	z3.removed = true
	z3.queue_free()
	p.position = AT + Vector2(0.0, 120.0)
	_step(z, 5)
	th.check("target in the room: awake latch", z.awake)
	# idle pick: facing region 0 (target below) intact -> state 5 humans
	z.human_t = 999.0
	z.idle_t = 0.0
	_step(z, 1)
	th.check("idle pick: the facing region is intact -> state 5 (human ring), chosen region 0", z.state == EnemyDllRegion.S_HUMANS and z.chosen == 0, "state %d chosen %d" % [z.state, z.chosen])
	var h0: int = z.shots.size()
	_step(z, 130)
	var humans: Array = z.shots.slice(h0).filter(func(s) -> bool: return s.id == 0x65)
	th.check("human ring: 2.0 s, one human every 0.6 s FROM THE CHOSEN INTACT REGION only (3-4)", humans.size() >= 3 and humans.size() <= 4, str(humans.size()))
	th.check("human spec: type 0xb, power ATK x 0.6, flags 0x40000042, ~70 px out below (region 0)", humans[0].type == 0xb and absf(humans[0].power - 36.0) < 0.01 and humans[0].flags == 0x40000042 and humans[0].pos.y > z.position.y + 30.0, str(humans[0].pos))
	var hn: DllShotRegionHuman = z.shot_nodes[z.shot_nodes.size() - 1]
	th.check("human: rule 9 BREAKABLE YES: hurt_rect, a hit with attack flags kills it", hn.has_method("hurt_rect") and hn.hurt_rect().size.x > 0.0)
	hn.take_player_hit(10.0, 0x40000009, Vector2.ZERO)
	th.check("human death state", hn.state == 2)
	_until_idle(z, 600)
	th.check("state 5 ended: idle wait 3.0 s (shell regions alive)", z.state == EnemyDllRegion.S_IDLE)
	# regions: a record hit drains only the record
	z.state = EnemyDllRegion.S_IDLE
	z.idle_t = 999.0
	var hp0: float = z.hp
	HitCheck.mark_part(z, 0)
	var d: float = z.receive_hit(100.0, 0x40000009)
	th.check("a hit on record 0: host HP untouched, only pool 0 drains, haste flag 1.5 s", d > 0.0 and absf(z.hp - hp0) < 0.001 and absf(z.pool[0] - (600.0 - d)) < 0.01 and z.pool[1] == 600.0 and absf(z.haste_t - 1.5) < 0.001, "%.1f" % d)
	# break region 0
	var nb: int = z.hurt_boxes().size()
	HitCheck.mark_part(z, 0)
	z.pool[0] = 1.0
	z.receive_hit(100.0, 0x40000009)
	th.check("pool at 0 -> dead bit", (z.regions_dead & 1) != 0 and absf(z.hp - hp0) < 0.001)
	_step(z, 2)
	th.check("region 0 breaks: broken bit, mass + twin + tentacle + tip hidden, one box fewer, SE 0x12b, two debris", (z.regions_broken & 1) != 0 and not z.p_mass[0].visible and not z.p_fill[79].visible and not z.p_base[0].visible and not z.p_tip[0].visible and z.hurt_boxes().size() == nb - 1 and z.se_log.has(0x12b) and z._decor.size() == 2, "%d" % z.hurt_boxes().size())
	th.check("debris velocities of region 0: (-30, 50) and (30, 50), z of the hidden piece", z._decor[0].v.x == -30.0 and z._decor[1].v.x == 30.0 and z._decor[0].v.y > 50.0 and z._decor[0].node.z_index == 16)
	th.check("debris table: region 2 (0x49 / 0x4a) (-100, -60) / (-100, -30) read from the listing, region 4 (50, -100) / (-50, -100)", EnemyDllRegion.DEBRIS_V[2][0] == Vector2(-100, -60) and EnemyDllRegion.DEBRIS_V[2][1] == Vector2(-100, -30) and EnemyDllRegion.DEBRIS_V[4][0] == Vector2(50, -100))
	_step(z, 150)
	th.check("debris frees itself", z._decor.is_empty())
	# pick with the facing region broken: state 4 first, then 3 alternating
	z.human_t = 999.0
	z.idle_t = 0.0
	_step(z, 1)
	th.check("facing region broken -> state 4 (single jet) first", z.state == EnemyDllRegion.S_JET and z.chosen == 0, "state %d" % z.state)
	th.check("idle pick alternates: next time state 3 (single laser)", z.toggle_b == 1)
	# single jet state timing: extend 0.4 s, 1.0 s, jets every 0.05 s for 2.0 s
	z.state = EnemyDllRegion.S_IDLE
	z.ext_mask = 0
	z.ret_mask = 0
	z.chosen = 4   # up: the free side of the arena
	z._start(EnemyDllRegion.S_JET)
	var j0: int = z.shots.size()
	_step(z, 80)
	th.check("jet state: no jet during the extension + 1.0 s (80 frames = 1.33 s)", z.shots.size() == j0)
	_step(z, 200)
	var jets: Array = z.shots.slice(j0).filter(func(s) -> bool: return s.id == 100)
	th.check("jet state: fire shots (id 100, type 0xb, ATK x 1.25, flags 0x40000102, speed 280)", jets.size() > 0 and jets[0].type == 0xb and absf(jets[0].power - 75.0) < 0.01 and jets[0].flags == 0x40000102 and absf(jets[0].vel.length() - 280.0) < 0.5, str(jets.size()))
	th.check("jet cadence 0.05 s for 2.0 s: ~40 jets", jets.size() >= 36 and jets.size() <= 42, str(jets.size()))
	th.check("no SE 0x6c: +0x4654 is set to 0, tested for < 0 and never counted down (0x8bf139d0 / 0x8bf13dc0)", not z.se_log.has(0x6c))
	var fj: DllShotRegionFire = z.shot_nodes[z.shot_nodes.size() - 1]
	th.check("fire jet: rule 9 BREAKABLE NO (no hurt_rect), has a hit box", not fj.has_method("hurt_rect") and (fj.dead or not fj.hit_rects().is_empty()))
	var fr := _until_idle(z, 600)
	th.check("jet state ended (retracted), idle again", fr >= 0 and z.ext_mask == 0 and z.ret_mask == 0, "idle after %d frames" % fr)
	# single laser: extend, 1.0 s, laser, waits for the laser's done flag, retracts, ends
	z.chosen = 4
	z._start(EnemyDllRegion.S_LASER_B)
	var l0: int = z.shots.size()
	_step(z, 80)
	th.check("laser state: no laser before the extension + 1.0 s", z.shots.size() == l0)
	_step(z, 30)
	var lz: Array = z.shots.slice(l0).filter(func(s) -> bool: return s.id == 6)
	th.check("laser spawned: id 6, type 0, power ATK x 1.25, flags 0x40000802, satellite 4", lz.size() == 1 and absf(lz[0].power - 75.0) < 0.01 and lz[0].flags == 0x40000802 and lz[0].sat == 4 and lz[0].type == 0, str(lz.size()))
	var lnode: DllShotRegionLaser = z.shot_nodes[z.shot_nodes.size() - 1]
	_step(z, 30)
	th.check("laser: no hurt_rect (rule 9 NO)", not lnode.has_method("hurt_rect"))
	fr = _until_idle(z, 900)
	th.check("the laser ended and wrote the done flag of satellite 4; the satellite retracted; idle", fr >= 0 and lnode.dead and z.laser_done[4] and z.ext_mask == 0 and z.ret_mask == 0, "idle after %d frames" % fr)
	# main region: the core is not hittable while hidden; record 8 (centre mass) breaks -> core shown
	th.check("core hidden: no main box, only the records", not z._box_region.has(EnemyDllRegion.MAIN))
	z.regions_dead |= 1 << EnemyDllRegion.CORE
	_step(z, 2)
	z.hurt_boxes()
	th.check("record 8 breaks: core piece shown, the main region (frame 0 box) registered, centre mass + twin 61 hidden", z.p_core.visible and z._box_region.has(EnemyDllRegion.MAIN) and not z.p_mass_core.visible and not z.p_fill[61].visible)
	hp0 = z.hp
	z.hurt_boxes()
	HitCheck.mark_part(z, z._box_region.find(EnemyDllRegion.MAIN))
	d = z.receive_hit(100.0, 0x40000009)
	th.check("a hit on the core (main region) = host HP", d > 0.0 and absf(z.hp - (hp0 - d)) < 0.01, "%.1f" % d)
	# HP < 50 % breaks every region
	z.hp = z.max_hp * 0.49
	_step(z, 3)
	th.check("host HP < 50 %: every region dead and broken, core visible", z.regions_dead == 0x1ff and z.regions_broken == 0x1ff and z.p_core.visible)
	th.check("only the main (core) box left", z.hurt_boxes().size() == 1 and z._box_region[0] == EnemyDllRegion.MAIN)
	# all broken: the pick with weights (HP < 50 %)
	var seen := {}
	for i in 60:
		z.state = EnemyDllRegion.S_IDLE
		z.ext_mask = 0
		z.ret_mask = 0
		z.idle_t = 0.0
		z._pick_all_broken()
		seen[z.state] = true
	th.check("all broken (HP < 50 %): weights pick state 0 / 1 / 2, weights stay in 0..10000", seen.has(0) and seen.has(1) and seen.has(2) and seen.size() <= 3 and z.w_a >= 0 and z.w_a <= 10000 and z.w_b >= 0 and z.w_b <= 10000, str(seen.keys()))
	z.hp = z.max_hp * 0.8
	var seen2 := {}
	for i in 60:
		z.state = EnemyDllRegion.S_IDLE
		z.ext_mask = 0
		z.ret_mask = 0
		z._pick_all_broken()
		seen2[z.state] = true
	th.check("all broken, normal, HP >= 50 %: only state 1 / 2 (rand(0, 30000) >= 20000 -> 2)", not seen2.has(0) and (seen2.has(1) or seen2.has(2)), str(seen2.keys()))
	z.hp = z.max_hp * 0.4
	z.state = EnemyDllRegion.S_IDLE
	z.ext_mask = 0
	z.ret_mask = 0
	# state 0 jet sweep
	z.toggle = 0
	z.spin = 0.0
	z._start(EnemyDllRegion.S_JETS)
	var s0: int = z.shots.size()
	_step(z, 50)
	th.check("state 0: the satellites extend at once (mask 0x55), no jet before 1.0 s", z.tip_frame[0] > 57 and z.tip_frame[1] == 57 and z.shots.size() == s0)
	_step(z, 30)
	th.check("after 1.0 s AND the extension the sweep starts: spin rises 30 deg/s", z.phase >= 2 and z.spin > 0.0, "ph %d spin %.1f" % [z.phase, z.spin])
	var out_n := 0
	for i in 400:
		_step(z, 1)
		if z.phase == 3:
			break
	th.check("spin passed 135 deg (+30 deg/s); jets flew on the way out", z.phase == 3 and z.spin > 135.0 - 1.0 and z.shots.size() > s0 + 100, "%d" % (z.shots.size() - s0))
	var s1: int = z.shots.size()
	_step(z, 60)
	th.check("jets also fly on the way BACK (-30 deg/s)", z.shots.size() > s1 + 20 and z.spin < 135.0, "%d spin %.1f" % [z.shots.size() - s1, z.spin])
	fr = _until_idle(z, 1200)
	th.check("state 0 ends after the retraction + 1.0 s: spin 0, toggle flipped, idle", fr >= 0 and z.spin == 0.0 and z.toggle == 1 and z.ret_mask == 0, "idle after %d spin %.1f" % [fr, z.spin])
	# state 1 ring of lasers: ends only when every laser reported done
	z.idle_t = 999.0
	z._start(EnemyDllRegion.S_RING)
	var r0: int = z.shots.size()
	_step(z, 280)
	var ring: Array = z.shots.slice(r0).filter(func(s) -> bool: return s.id == 6)
	var sats := {}
	for s in ring:
		sats[s.sat] = true
	th.check("state 1: eight lasers, one per satellite, 0.5 s apart", ring.size() == 8 and sats.size() == 8, str(ring.size()))
	th.check("state 1 does not end while a laser lives (no fixed end wait)", z.state == EnemyDllRegion.S_RING)
	fr = _until_idle(z, 1800)
	var all_done: bool = z.laser_done.all(func(b) -> bool: return b)
	th.check("state 1 ends at the last done flag (0x8bf13bc8 phase 13 tests only the extend mask)", fr >= 0 and all_done and z.ext_mask == 0, "idle after %d" % fr)
	th.check("  the last satellite is still drawing back then", z.ret_mask != 0, "%x" % z.ret_mask)
	_step(z, 60)
	th.check("  and finishes in the idle time", z.ret_mask == 0, "%x" % z.ret_mask)
	# tentacle frames 8..14, neighbours swing against each other, a step every 7 updates (Load 0x8bf11b08 +0x45a8.., spin 0x8bf13118)
	var zten := _boss(hit, p)
	_step(zten, 1)
	var flo := 99
	var fhi := 0
	var chg := []
	var last: int = zten.chain_f[0]
	th.check("tentacles: swing directions alternate", zten.chain_d == [1, -1, 1, -1, 1, -1, 1, -1], str(zten.chain_d))
	for i in 200:
		_step(zten, 1)
		flo = mini(flo, zten.chain_f.min())
		fhi = maxi(fhi, zten.chain_f.max())
		if zten.chain_f[0] != last:
			last = zten.chain_f[0]
			chg.append(i)
	th.check("tentacles: frames 8..14", flo == 8 and fhi == 14, "%d %d" % [flo, fhi])
	th.check("tentacles: one frame per 7 updates", chg.size() > 3 and chg[2] - chg[1] == 7 and chg[3] - chg[2] == 7, str(chg.slice(0, 5)))
	zten.removed = true
	zten.queue_free()
	# idle human spawner and the haste flag
	var zs := _boss(hit, p)
	_step(zs, 3)
	zs.idle_t = 999.0
	zs.human_t = 0.6
	var n0: int = zs.shots.size()
	var base_n := 0
	zs.haste_t = 0.0
	_step(zs, 600)   # 10 s at 0.6 s
	base_n = zs.shots.size() - n0
	var zq := _boss(hit, p)
	_step(zq, 3)
	zq.idle_t = 999.0
	zq.human_t = 0.3
	var n1: int = zq.shots.size()
	for i in 600:
		zq.haste_t = 1.5   # kept on
		_step(zq, 1)
	var fast_n: int = zq.shots.size() - n1
	th.check("idle human spawner only from INTACT regions (k = 0..8), faster x2 with the haste flag", base_n > 0 and fast_n > base_n, "%d vs %d" % [base_n, fast_n])
	for b in [zs, zq]:
		b.removed = true
		b.queue_free()
	# Hard
	var zh := _boss(hit, p, true)
	th.check("Hard flag", zh.hard)
	zh.queue_free()
	# room lock
	var other := Node2D.new()
	other.position = Vector2(100.0, 100.0)
	root.add_child(other)
	th.check("room lock: a hit from another room is dropped", not z.hittable_by(other) and z.hittable_by(p))
	# death
	z.idle_t = 999.0
	z.state = EnemyDllRegion.S_IDLE
	z.kill()
	_step(z, 5)
	th.check("death state, no boxes", z.state == EnemyDllRegion.S_DEATH and z.boxes().is_empty())
	th.check("death flings 16 pieces (8 bases + 8 tips) as debris, 80 px/s along each rotated +y", z._decor.size() >= 16, str(z._decor.size()))
	_step(z, 120)
	th.check("core fading, SE 0xab pushed", z.p_core.modulate.a < 0.7 and z.se_log.has(0xab), "%.2f" % z.p_core.modulate.a)
	_step(z, 90)
	th.check("removed after 3.0 s", z.removed and z.done)
	# cleanup: shots free themselves when the owner is gone
	var zc := _boss(hit, p)
	zc.awake = true
	zc.ext_mask = 0
	zc.chosen = 1
	zc._start(EnemyDllRegion.S_JET)
	zc.regions_dead = 0x1ff
	zc._break_regions()
	_step(zc, 300)
	zc._human(0)
	zc._laser(2)
	zc._jet(3)
	var alive_before := _count(DllShotRegionFire) + _count(DllShotRegionLaser)
	var humans_before := _count(DllShotRegionHuman)
	zc.removed = true
	zc.queue_free()
	for c in root.get_children():
		if c is DllShotRegionFire or c is DllShotRegionLaser or c is DllShotRegionHuman:
			for i in 120:
				if not c.dead:
					c._physics_process(DT)
	var left := _count(DllShotRegionFire) + _count(DllShotRegionLaser)
	th.check("owner removed: lasers and jets free themselves", alive_before > 0 and left == 0, "%d -> %d" % [alive_before, left])
	var walking := 0
	for c in root.get_children():
		if c is DllShotRegionHuman and not c.dead and c.state == 0 and c.harmful:
			walking += 1
	th.check("owner removed: the corpses (humans) keep walking and hurting (no owner link, CONFIRMED 2026-11-13)", humans_before > 0 and walking > 0, "%d / %d" % [walking, humans_before])
	for c in root.get_children():
		if c is DllShotRegionHuman:
			c.queue_free()
	_pass3_tests(hit, p)
	th.finish()

class FakeHit:   # a ray that always hits 100 px along the segment
	func ray_cast(a: Vector2, b: Vector2, _mode := 3, _boxes := false) -> Vector2:
		return a + (b - a).normalized() * 100.0

func _pass3_tests(hit: StageHit, p: Node2D) -> void:
	p.position = AT + Vector2(0.0, 120.0)
	# bob: velocity 5 sin(phase), phase += pi/4 rad/s -> y0 + 6.366 (1 - cos phase), period 8 s
	var zb := _boss(hit, p)
	zb.awake = true
	zb.idle_t = 999.0
	zb.human_t = 999.0
	var y0: float = zb.position.y
	var lo := y0
	var hi := y0
	for i in 480:
		_step(zb, 1)
		lo = minf(lo, zb.position.y)
		hi = maxf(hi, zb.position.y)
		if i == 239:
			th.check("bob: after 4 s (phase pi) 12.7 px below the start", absf(zb.position.y - (y0 + 12.73)) < 0.6, "%.2f" % (zb.position.y - y0))
	th.check("bob: amplitude 12.7 px, back at the start after 8 s, never above it, pieces and boxes move with the boss", absf(hi - lo - 12.73) < 0.6 and absf(zb.position.y - y0) < 0.3 and lo >= y0 - 0.01, "%.2f %.2f" % [hi - lo, zb.position.y - y0])
	# the DLL gives the satellites a rotation without the spin; the host adds the object rotation = the spin (0x82255ea0)
	zb.spin = 0.0
	zb._place_sats()
	var r0: float = zb.p_base[2].rotation
	var t0: float = zb.p_tip[2].rotation
	zb.spin = 90.0
	zb._place_sats()
	th.check("base / tip: own rotation + the spin of 90 deg", absf(angle_difference(zb.p_base[2].rotation, r0 - PI / 2.0)) < 1e-5 and absf(angle_difference(zb.p_tip[2].rotation, t0 - PI / 2.0)) < 1e-5 and zb.tip_dir(2).distance_to(Vector2(-1, 0)) > 0.5)
	zb.spin = 0.0
	# first attack: 3.0 s after the wake
	var zf := _boss(hit, p)
	_step(zf, 2)
	th.check("wake: awake", zf.awake)
	_step(zf, 160)
	th.check("first pick not before 3.0 s after the wake (2.7 s: still idle)", zf.state == EnemyDllRegion.S_IDLE, str(zf.state))
	_step(zf, 40)
	th.check("first pick after the 3.0 s wait", zf.state != EnemyDllRegion.S_IDLE)
	zf.removed = true
	# laser timeline, unblocked (no stage hit): charge, shoot 0.3125 s, fade 1/7 s, done flag
	var zl := _boss(hit, p)
	zl.awake = true
	zl.idle_t = 999.0
	zl.human_t = 999.0
	zl.regions_dead = 0x1ff
	zl._break_regions()
	zl._laser(4)
	var ln: DllShotRegionLaser = zl.shot_nodes[zl.shot_nodes.size() - 1]
	ln.stage_hit = null
	th.check("laser spawn: SE 0x127, origin = spawn point + tip offset of satellite 4 (up), aim up", zl.se_log.has(0x127) and ln.origin.distance_to(zl.position + zl.tip_offset(4)) < 0.01 and ln.aim.y < -0.9)
	var frames := 0
	var charge_end := -1
	var shoot_end := -1
	var maxw := 0.0
	var seen_frames := {}
	while not ln.dead and frames < 200:
		_step(zl, 1)
		frames += 1
		seen_frames[ln.muzzle_f] = true
		if charge_end < 0 and ln.phase == 1:
			charge_end = frames
		if shoot_end < 0 and ln.phase == 2:
			shoot_end = frames
		maxw = maxf(maxw, ln.width)
	th.check("laser muzzle frames 92..95 then state 1 after ~0.12 s", seen_frames.has(92) and seen_frames.has(95) and charge_end >= 6 and charge_end <= 9, str(charge_end))
	th.check("laser state 1 lasts 0.3125 s (width 0 -> 1 at 3.2 / s)", shoot_end - charge_end >= 17 and shoot_end - charge_end <= 21 and absf(maxw - 1.0) < 0.001, "%d" % (shoot_end - charge_end))
	th.check("laser length at the end ~ 1560 x 0.3125 + 260 / 7 = 525 px, whole life ~0.58 s, done flag of satellite 4 written", absf(ln.length - 525.0) < 25.0 and frames >= 33 and frames <= 40 and zl.laser_done[4], "%.0f %d" % [ln.length, frames])
	# damage quad
	zl._laser(4)
	ln = zl.shot_nodes[zl.shot_nodes.size() - 1]
	ln.stage_hit = null
	th.check("no damage in the charge state", ln.hit_rects().is_empty())
	for i in 12:
		_step(zl, 1)
	var rs: Array = ln.hit_rects()
	var q: HitQuad = rs[0] if rs.size() == 1 and rs[0] is HitQuad else null
	var qw := q.pts[0].distance_to(q.pts[1]) if q != null else 0.0
	var far := (q.pts[2] + q.pts[3]) * 0.5 - ln.origin if q != null else Vector2.ZERO
	th.check("damage quad in state 1: one HitQuad (vt+0x43c), band width 20 (half 10), reaches L + 36 along the aim", ln.phase == 1 and q != null and absf(qw - 20.0) < 0.01 and absf(far.length() - (ln.length + 36.0)) < 0.5 and far.normalized().dot(ln.aim) > 0.999, "%.1f %.0f %.0f" % [qw, far.length(), ln.length])
	var nrm := Vector2(-ln.aim.y, ln.aim.x)
	var mid := ln.origin + ln.aim * (ln.length * 0.5)
	var r_in := Rect2(mid + nrm * 7.0 - Vector2(1, 1), Vector2(2, 2))
	var r_out := Rect2(mid + nrm * 13.0 - Vector2(1, 1), Vector2(2, 2))
	th.check("damage quad is the turned band: a point 7 px off the axis is hit, 13 px off is not", HitCheck.first(rs, r_in) != null and HitCheck.first(rs, r_out) == null)
	var before := ln.origin
	zl.position += Vector2(0.0, 6.0)
	_step(zl, 1)
	th.check("laser base point +0x48 = the owner's LIVE position (shell 0x8248faf8 via vt+0x88): the origin follows the boss", ln.origin.distance_to(zl.position + zl.tip_offset(4)) < 0.01 and ln.origin.y - before.y > 5.0, str(ln.origin - before))
	while not ln.dead:
		_step(zl, 1)
	# blocked ray: L = hit distance - 28, no growth, SE 0xab, puffs
	zl.se_log.clear()
	zl._laser(0)
	ln = zl.shot_nodes[zl.shot_nodes.size() - 1]
	ln.stage_hit = FakeHit.new()
	var kids0: int = root.get_child_count()
	for i in 20:
		_step(zl, 1)
	th.check("blocked: L = hit distance 100 - 28 = 72, no growth, SE 0xab", absf(ln.length - 72.0) < 0.01 and zl.se_log.has(0xab), "%.1f" % ln.length)
	th.check("blocked: p_com00 puffs spawned (5 per update)", root.get_child_count() > kids0 + 20, str(root.get_child_count() - kids0))
	while not ln.dead:
		_step(zl, 1)
	th.check("a wall does not remove the laser early: it ended by its own width timeline", zl.laser_done[0])
	# the boss dies: a live laser is removed at once
	zl._laser(1)
	ln = zl.shot_nodes[zl.shot_nodes.size() - 1]
	ln.stage_hit = null
	_step(zl, 12)
	zl.kill()
	_step(zl, 2)
	th.check("boss death removes live lasers at once", ln.dead)
	th.check("death entry: +0x34 = rand mod 2 -> the local player's FINISH1 / FINISH2 voice (cue 0x10 / 0x11)", zl.finish_voice == 0x10 or zl.finish_voice == 0x11, str(zl.finish_voice))
	# death: 16 debris, boss sinks, puff + SE 0xab every 0.1 s
	th.check("death: 16 pieces plus the region break debris, SE 0xab pushed", zl._decor.size() >= 16 and zl.se_log.has(0xab))
	var yd: float = zl.position.y
	_step(zl, 120)
	th.check("death: the boss sinks (vy += 50 dt)", zl.position.y - yd > 60.0, "%.1f" % (zl.position.y - yd))
	zl.removed = true
	# fire jet: 200 px cap, hit square 7 (1 + g), then 0.2 s fade
	var zj := _boss(hit, p)
	var fj := DllShotRegionFire.make({"pos": AT, "vel": Vector2(280.0, 0.0), "power": 75.0, "flags": 0x40000102})
	root.add_child(fj)
	fj._physics_process(DT)
	var r1: Rect2 = fj.hit_rects()[0]
	th.check("fire jet: hit square 14 px at the start (7 x (1 + g))", absf(r1.size.x - 14.0 * fj.scale_f) < 0.5 and r1.size.x < 15.0, str(r1.size.x))
	for i in 20:
		fj._physics_process(DT)
	var r2: Rect2 = fj.hit_rects()[0]
	th.check("fire jet: the square grows 0.6 / s (g += 0.6 dt)", r2.size.x > r1.size.x + 2.0, "%.1f" % r2.size.x)
	for i in 30:
		fj._physics_process(DT)
	th.check("fire jet: after 200 px (0.71 s) the box is off and it fades (0.2 s), still flying (0x83811bd0)", not fj.harmful and fj.state == 1 and fj.position.x - AT.x > 220.0 and fj.position.x - AT.x < 245.0, "%.1f" % (fj.position.x - AT.x))
	for i in 15:
		fj._physics_process(DT)
	th.check("fire jet frees itself after the fade", fj.dead)
	zj.removed = true
	# human: SE 0x128 on the first landing, death fade 0.5 s with 2 puffs + SE 0x38 every 0.2 s, the first at once
	var hs: Array = []
	var hu := DllShotRegionHuman.make({"pos": AT + Vector2(0.0, 40.0), "power": 36.0, "flags": 0x40000042, "coin": 0})
	hu.is_solid = hit.point
	hu.on_se = func(id: int, _at: Vector2) -> void: hs.append(id)
	root.add_child(hu)
	for i in 240:
		hu._physics_process(DT)
		if hs.has(0x128):
			break
	th.check("human: SE 0x128 on the first landing", hs.has(0x128), str(hs))
	hs.clear()
	hu._die()
	hu._physics_process(DT)
	th.check("human death: 2 puffs + SE 0x38 at once", hu.puffs == 2 and hs == [0x38], "%d %s" % [hu.puffs, str(hs)])
	for i in 40:
		hu._physics_process(DT)
	th.check("human death: 3 puff batches over 0.5 s (0, 0.2, 0.4 s) = 6 puffs, then removed", hu.puffs == 6 and hu.dead, str(hu.puffs))
	# walls: a corpse that walks into a wall dies (0x83892120, no turn-around) and frees itself, so the count stays bounded
	var fl := func(q: Vector2) -> bool: return q.y >= 200.0 or q.x >= 300.0 or q.x <= 0.0
	var walkers: Array = []
	for i in 6:
		var w := DllShotRegionHuman.make({"pos": Vector2(100.0 + i * 30.0, 100.0), "power": 36.0, "flags": 0x40000042, "coin": i % 2})
		w.is_solid = fl
		w.on_se = func(_id: int, _at: Vector2) -> void: pass
		root.add_child(w)
		walkers.append(w)
	for i in 60 * 14:   # 14 s: 30 px/s covers the 300 px room several times over
		for w in walkers:
			if is_instance_valid(w):
				w._physics_process(DT)
				if not w.dead and w.spr.visible:   # the walk anim (its frames 104 / 108 stand still)
					w.spr.set_frame_and_progress((i / 14) % 8, 0.0)
	th.check("humans die at a wall and free themselves (no endless walking): none left alive", walkers.all(func(w) -> bool: return not is_instance_valid(w) or w.dead), "")
	# debris: 2.0 s life, full alpha to 1.0 s, linear to 0, v then a
	var zd := _boss(hit, p)
	zd.awake = true
	zd.idle_t = 999.0
	zd.human_t = 999.0
	zd.regions_dead = 1
	_step(zd, 1)
	var d0: Dictionary = zd._decor[0]
	var n0: Sprite2D = d0.node
	_step(zd, 59)
	th.check("debris: full alpha until 1.0 s", n0.modulate.a > 0.99, "%.2f" % n0.modulate.a)
	_step(zd, 30)
	th.check("debris: alpha 0.5 at 1.5 s", absf(n0.modulate.a - 0.5) < 0.05, "%.2f" % n0.modulate.a)
	_step(zd, 35)
	th.check("debris: removed at 2.0 s", zd._decor.is_empty())
	zd.removed = true
