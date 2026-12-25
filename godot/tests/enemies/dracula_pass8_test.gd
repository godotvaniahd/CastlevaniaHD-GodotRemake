extends SceneTree
# Dracula RE pass 8 (docs/enemies/DRA3.md "Thor bolt (RE pass 8)"): Thor bolt records (own jitter clocks, alpha 0.7..0.9, all passes on lane 0), circling about the x axis, w rules,
# the end clock, the 5-deep trail FIFO, the cap triangle, grey levels, freed with the owner.

var th := TestHarness.new(self)

class FakeBoss extends Node2D:
	var removed := false

class RehitShot extends Node2D:
	var harmful := true
	var dead := false
	var atk := 50.0
	var flags := 0x40000402
	var player_rehit := 0.0667
	var box := Rect2()
	func hit_rects() -> Array:
		return [box]

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var boss := FakeBoss.new()
	root.add_child(boss)
	var wall := func(p: Vector2) -> bool: return p.x >= 600.0
	# ---- fixed bolt 0
	var b0 := DraculaThor.DraculaThorBolt.new()
	b0.boss = boss
	b0.fixed = true
	b0.position = Vector2(300, 400)
	b0.base = b0.position
	b0.union_pt = b0.position
	b0.is_solid = wall
	root.add_child(b0)
	th.check("records: 157, alpha in 0.7..0.9, offsets in -15..15, durations 0.03..0.06", b0.off.size() == 157 and b0.alpha.size() == 157 and b0.strips.size() == 158
		and Array(b0.alpha).all(func(a): return a >= 0.7 and a <= 0.9) and Array(b0.off).all(func(v): return absf(v) <= 15.0) and Array(b0.dur).all(func(d): return d >= 0.03 and d <= 0.06))
	th.check("fixed bolt: w 1.5, grey 0.68", b0.w == 1.5 and absf(b0.grey - 0.68) < 1e-6)
	th.check("segment alpha byte = int(127.5 a): a 0.8 -> 102", absf(DraculaThor.DraculaThorBolt.seg_alpha(0.8) * 255.0 - 102.0) < 0.01)
	# each record re-rolls on its own clock: after one step only the records whose remaining time ran out have new targets
	var to0: PackedFloat32Array = b0.to.duplicate()
	var r0: PackedFloat32Array = b0.rem.duplicate()
	b0.step(0.045)
	var moved_ok := true
	var any_new := false
	var any_same := false
	for r in 157:
		var expired: bool = r0[r] - 0.045 <= 0.0
		if expired:
			any_new = true
			moved_ok = moved_ok and absf(b0.off[r] - to0[r]) < 1e-5 and absf(b0.from[r] - to0[r]) < 1e-5
		else:
			any_same = true
			moved_ok = moved_ok and b0.to[r] == to0[r]
	th.check("own jitter clock per segment: expired -> offset = old target, new target; others keep it", moved_ok and any_new and any_same)
	b0.rem[3] = 0.04
	b0.dur[3] = 0.04
	b0.from[3] = -10.0
	b0.to[3] = 10.0
	b0.step(0.02)
	th.check("lerp from -> to by (dur - rem) / dur: half way = 0", absf(b0.off[3]) < 1e-4, str(b0.off[3]))
	th.check("fixed bolt keeps w 1.5 and its point", b0.w == 1.5 and b0.position == Vector2(300, 400))
	th.check("aim: wall 300 px away -> 9 segments + 12 px", b0.seg_n == 9 and absf(b0.partial_len() - 12.0) < 4.1 and b0.hit_wall, str(b0.seg_n, " ", b0.part))
	# ---- trail FIFO: 5 pushes (trail fields = the newest snapshot, lane 2 unchanged), then pops of the oldest
	var b := DraculaThor.DraculaThorBolt.new()
	b.boss = boss
	b.facing = 1.0
	b.base = Vector2(332, 400)
	b.position = b.base
	b.union_pt = Vector2(300, 400)
	b.angle = 0.0
	b.spin = PI
	b.is_solid = wall
	root.add_child(b)
	var lane2: PackedFloat32Array = b.trail_off.duplicate()
	var snaps: Array = []
	for i in 5:
		b.step(1.0 / 60.0)
		snaps.append({"off": b.off.duplicate(), "pos": b.position})
	th.check("first 5 updates push: trail position = the newest, lane 2 unchanged", b.fifo.size() == 5 and b.trail_pos == snaps[4].pos and b.trail_off == lane2)
	b.step(1.0 / 60.0)
	th.check("6th update pops the oldest snapshot into lane 2 and the trail fields", b.fifo.size() == 4 and b.trail_off == snaps[0].off and b.trail_pos == snaps[0].pos)
	b.step(1.0 / 60.0)
	th.check("7th update pushes again (count 4 -> 5)", b.fifo.size() == 5 and b.trail_off == snaps[0].off)
	# ---- circling: position, w walk, grey
	var v := DraculaThor.DraculaThorBolt.circle_offset(PI / 2.0)
	th.check("RotationX(pi/2) (0, 32, 0) = (0, 0, -32)", absf(v.y) < 1e-4 and absf(v.z + 32.0) < 1e-4)
	b.angle = PI / 2.0 - PI / 60.0
	b.w = 0.5
	b.step(1.0 / 60.0)
	th.check("circling: position = (base.x + facing 0.5 z', base.y + y'), w += 0.32 sin a per update, grey 1", absf(b.position.x - (332.0 - 16.0)) < 0.01 and absf(b.position.y - 400.0) < 0.01 and absf(b.w - 0.82) < 0.01 and b.grey == 1.0, str(b.position, " ", b.w))
	b.step(1.0 / 60.0)
	th.check("w clamps at 1", b.w == 1.0)
	b.angle = 3.0 * PI / 2.0
	for i in 3:
		b.step(1.0 / 60.0)
	th.check("behind (z' > 0): w falls to 0.5", b.w == 0.5)
	# ---- end clock: w -= clock per update (clock += dt): a fixed bolt at 60 Hz is out after about 0.2 s
	b0.ending = true
	var n := 0
	while b0.w > 0.0 and n < 60:
		b0.step(1.0 / 60.0)
		n += 1
	th.check("end: w -= the growing clock each update: 1.5 -> 0 in 11 updates (clamped to 1 first)", n == 11, str(n))
	th.check("region off below w 0.25", b0.region().size == Vector2.ZERO)
	# ---- the Thor object: bolt 0 fixed at the point, bolts 1..3 start at the point + (32 sign, 0)
	var thor := DraculaThor.new()
	thor.boss = boss
	thor.sgn = -1.0
	thor.position = Vector2(320, 384)
	thor.is_solid = func(p: Vector2) -> bool: return p.x <= 16.0
	root.add_child(thor)
	var t := 0.0
	while thor.bolts.is_empty() and t < 3.0:
		thor._physics_process(1.0 / 60.0)
		t += 1.0 / 60.0
	th.check("Thor: bolt 0 fixed at the point; bolts 1..3 base = point + (32 sign, 0), angles 0 / 2.0944 / 4.1888",
		thor.bolts.size() == 4 and thor.bolts[0].fixed and thor.bolts[0].base == thor.position and thor.bolts[1].base == thor.position + Vector2(-32, 0)
		and absf(thor.bolts[2].angle - 2.0944) < 1e-4 and absf(thor.bolts[3].angle - 4.1888) < 1e-4 and thor.bolts[1].union_pt == thor.position)
	# ---- arc y scales (draw 0x82363a40): core = lerp(+0x78, +0x7c, f), glow = 2 +0x78 + (+0x7c - +0x78) f
	var arc := ThunderDemonArc.new()
	th.check("arc defaults +0x78 1 / +0x7c 1.5 (core 1 + 0.5 f, glow 2 + 0.5 f)", arc.y78 == 1.0 and arc.y7c == 1.5)
	arc.free()
	# ---- victim re-hit list (filter 0x8224e4e8): the hammer's 0.0667 s entry is frozen during the hurt state and runs out after it
	var hs := DraculaThorHammer.new()
	th.check("hammer re-hit 0.0667 s goes to the victim list", absf(hs.player_rehit - 0.0667) < 1e-6)
	hs.free()
	var so := StageObjects.new()
	root.add_child(so)
	var p := Player.new()
	p.use_script = true
	p.position = Vector2(320, 480)
	root.add_child(p)
	var pd := PlayerDamage.new()
	pd.setup(p, so)
	p.hp = 300.0
	var shot := RehitShot.new()
	shot.box = Rect2(p.body_rect().position - Vector2(4, 4), p.body_rect().size + Vector2(8, 8))
	so.bones.append(shot)
	pd._physics_process(1.0 / 60.0)
	var hp1 := p.hp
	th.check("first overlap hits and lists the attacker", hp1 < 300.0 and pd.listed(shot.flags), str(hp1))
	pd._physics_process(1.0 / 60.0)
	th.check("entry clamped to 0.25 s, frozen while invincible", absf(float(pd.rehit_list[PlayerDamage.channel(shot.flags)]) - 0.25) < 1e-6)
	p.hurt_t = 0.0
	p.knock = false
	pd.post_inv = 0.0
	pd._physics_process(1.0 / 60.0)
	th.check("after the hurt state: still listed -> no hit", p.hp == hp1 and pd.listed(shot.flags))
	for i in 16:
		pd._physics_process(1.0 / 60.0)
	th.check("0.25 s later the shot hits again", p.hp < hp1, str(p.hp))
	so.bones.clear()
	p.queue_free()
	# ---- draws without errors and frees with the owner
	b.queue_redraw()
	await process_frame
	boss.removed = true
	await physics_frame
	await physics_frame
	th.check("bolts and the Thor object outlive the owner", is_instance_valid(b) and is_instance_valid(thor))
	b.ending = true   # its Thor object does this at 3 s
	for i in 420:
		await physics_frame
		if not is_instance_valid(b) and not is_instance_valid(thor): break
	th.check("  and free themselves by their own clocks", not is_instance_valid(b) and not is_instance_valid(thor))
	th.finish()
