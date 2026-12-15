# Headless test: godot --headless --path godot --script res://tests/characters/fuma_shots_test.gd
# Fuma attack fix list (docs/characters/fuma.md, 2026-11-16): FU-P1 / FU-S1 pulse and star end on a tile, a guard region, a body and a breakable shot;
# FU-D1 the War Drum passes tiles and bodies, ends on a guard region, level 9 = sprite 2.0 and box 28 x 28; FU-H1 / H2 the bomb probes (no push-out, burst
# next frame on a probe), guard regions; FU-H3 flags_of(1569) = 0x22100; FU-F1 pulse flags 0x80000922 (no 0x20000); FU-R1 pulse re-hit one frame;
# FU-B1 breakable shots (rule 9): pulse / star end, bomb bursts, drum / spark fly on.
extends SceneTree
var th := TestHarness.new(self)

class FCandle extends Node2D:
	var broken := false
	func hurt_rect() -> Rect2: return Rect2(position - Vector2(8, 16), Vector2(16, 32))
	func take_hit(_p: float, _by) -> void: broken = true

class Brk extends Node2D:
	var dead := false
	var got := 0
	func hurt_rect() -> Rect2:
		return Rect2(position - Vector2(10, 10), Vector2(20, 20))
	func take_player_hit(_p: float, _f: int, _from: Vector2, _k := false) -> float:
		got += 1
		return 0.0

func _grid() -> StageHit:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[(30 * h.w + tx) * 2 + 1] = 3          # floor row 30 (y 480)
	for ty in range(20, 30):
		h.data[(ty * h.w + 10) * 2 + 1] = 3          # wall column 10 (x 160)
	return h

func _wire(s: BelmontShot, h: StageHit) -> void:
	s.stage_hit = h
	s.tile_type = func(p: Vector2) -> int: return BelmontShot.contact_type(h, p)
	s.is_solid = h.point
	root.add_child(s)

func _run(s: BelmontShot, n: int) -> void:
	for i in n:
		if is_instance_valid(s) and not s.dead:
			s.step(1.0 / 60.0)

func _gone(s) -> bool:
	return not is_instance_valid(s) or s.dead

func _init() -> void:
	await physics_frame
	var h := _grid()
	# --- FU-P1: pulse ends on a wall tile at its point (the tile probe), on a guard region, on a body
	var pu := FumaPulse.new()
	pu.setup_fuma(1, 5.0, Vector2(130, 400))
	_wire(pu, h)
	_run(pu, 3)
	th.check_eq("pulse flies free before the wall", _gone(pu), false)
	_run(pu, 8)
	th.check_eq("pulse ends at the wall (x >= 160)", _gone(pu), true)
	var pg := FumaPulse.new()
	pg.setup_fuma(1, 5.0, Vector2(50, 400))
	_wire(pg, h)
	pg._on_solid()
	th.check_eq("pulse ends on a guard region", _gone(pg), true)
	var pe := FumaPulse.new()
	pe.setup_fuma(1, 5.0, Vector2(50, 400))
	_wire(pe, h)
	pe.on_hit(null)
	th.check_eq("pulse ends on a body", _gone(pe), true)
	var pl := FumaPulse.new()
	pl.setup_fuma(1, 5.0, Vector2(50, 400))
	_wire(pl, h)
	_run(pl, 27)
	th.check_eq("pulse lives 0.46 s (not yet at 27 frames)", _gone(pl), false)
	_run(pl, 5)
	th.check_eq("pulse gone after 0.46 s", _gone(pl), true)
	th.check_eq("FU-R1 pulse re-hit = 1 / 59.94 s", FumaPulse.REHIT, 1.0 / 59.94)
	# --- FU-S1: star ends on a wall tile, a guard region, a body
	var st := FumaStar.new()
	st.setup_fuma(0, 1, 1, 3.0, Vector2(140, 400), 0)
	_wire(st, h)
	_run(st, 3)
	th.check_eq("star flies free before the wall", _gone(st), false)
	_run(st, 6)
	th.check_eq("star ends at the wall", _gone(st), true)
	var sg := FumaStar.new()
	sg.setup_fuma(0, 1, 1, 3.0, Vector2(50, 400), 1)
	_wire(sg, h)
	sg._on_solid()
	th.check_eq("star ends on a guard region", _gone(sg), true)
	var sf := FumaStar.new()
	sf.setup_fuma(0, 1, -1, 3.0, Vector2(300, 400), 0)
	_wire(sf, h)
	_run(sf, 60)
	th.check_eq("star facing left ends after 1.0 s", _gone(sf), true)
	# --- FU-D1: the drum passes tiles and bodies, ends on a guard region; level 9 = scale 2.0 and the box 28 x 28 about the shot point
	var d1 := FumaDrum.new()
	d1.setup_fuma(17, 1, 1, 11.0, Vector2(140, 400))
	_wire(d1, h)
	_run(d1, 20)
	th.check_eq("drum passes the wall tile", [_gone(d1), d1.position.x > 160.0], [false, true])
	d1.on_hit(null)
	th.check_eq("drum pierces a body", _gone(d1), false)
	var b1 := d1.world_box()
	th.check_eq("drum level 1 box 14 x 14", [b1.size, d1.spr.scale], [Vector2(14, 14), Vector2.ONE])
	d1._on_solid()
	th.check_eq("drum ends on a guard region", _gone(d1), true)
	var d9 := FumaDrum.new()
	d9.setup_fuma(17, 9, 1, 88.0, Vector2(100, 400))
	_wire(d9, h)
	var b9 := d9.world_box()
	th.check_eq("drum level 9: box 28 x 28 about the shot point (-14, -14), sprite scale 2", [b9.size, b9.position - d9.position, d9.spr.scale], [Vector2(28, 28), Vector2(-14, -14), Vector2(2, 2)])
	var d9l := FumaDrum.new()
	d9l.setup_fuma(17, 9, -1, 88.0, Vector2(100, 400))
	_wire(d9l, h)
	var b9l := d9l.world_box()
	th.check_eq("drum level 9 facing left: same box size, centred about the point", [b9l.size, b9l.position + b9l.size / 2.0 - d9l.position], [Vector2(28, 28), (b9.position + b9.size / 2.0 - d9.position) * Vector2(-1, 1)])
	# --- FU-H2: bomb probes and launch clearance
	var bomb := FumaHexplosive.new()
	bomb.setup_bomb(18, 1, 1, 12.0, Vector2(100, 460))
	_wire(bomb, h)
	_run(bomb, 1)
	th.check_eq("bomb falls while the floor probe (0, 8) is free", snappedf(bomb.vel.y, 0.01), FumaHexplosive.FALL)
	_run(bomb, 40)
	th.check_eq("airborne bomb lands flush", [bomb.vel.y, bomb.position.y], [0.0, 472.0])
	for facing: int in [-1, 1]:
		var low: FumaHexplosive = FumaHexplosive.new()
		low.setup_bomb(18, 1, facing, 12.0, Vector2(90, 480 - 8.5) + FumaHexplosive.SPAWN)
		_wire(low, h)
		th.check_eq("low cast starts flush", low.position.y, bomb.position.y)
		_run(low, 6)
		th.check_eq("low cast rolls at the same height", [low.position.y, low.vel.y, low.probe_hit], [472.0, 0.0, false])
		low.queue_free()
	# wall: probe (8, 0) touches -> state 1, the burst is the NEXT update
	var made: Array = []
	var bw := FumaHexplosive.new()
	bw.setup_bomb(18, 1, 1, 12.0, Vector2(140, 400))
	_wire(bw, h)
	bw.add_shot = func(s): made.append(s); root.add_child(s)
	var seen := false
	for i in 20:
		bw.step(1.0 / 60.0)
		if bw.probe_hit and not bw.burst_done:
			seen = true
			break
	th.check_eq("wall probe sets state 1 without bursting", [seen, made.size()], [true, 0])
	bw.step(1.0 / 60.0)
	th.check_eq("burst on the next update: 3 sparks at level 1", [bw.burst_done, made.size()], [true, 3])
	# a spark passes walls, ends on a guard region
	var sp: FumaHexplosive = made[2]
	sp.position = Vector2(150, 400)
	sp.setup_spark(0.0)
	_run(sp, 10)
	th.check_eq("spark passes the wall tile", _gone(sp), false)
	sp._on_solid()
	th.check_eq("spark ends on a guard region", _gone(sp), true)
	# guard region bursts the bomb
	var made2: Array = []
	var bgd := FumaHexplosive.new()
	bgd.setup_bomb(18, 1, 1, 12.0, Vector2(50, 400))
	_wire(bgd, h)
	bgd.add_shot = func(s): made2.append(s); root.add_child(s)
	bgd._on_solid()
	th.check_eq("guard region bursts the bomb", [bgd.burst_done, made2.size()], [true, 3])
	# life end: same frame
	var made3: Array = []
	var bl := FumaHexplosive.new()
	bl.setup_bomb(18, 1, 1, 12.0, Vector2(20, 300))
	_wire(bl, h)
	bl.vel = Vector2.ZERO
	bl.add_shot = func(s): made3.append(s); root.add_child(s)
	bl.age = 0.99
	bl.step(0.02)
	th.check_eq("life end bursts in the same update", bl.burst_done, true)
	# --- FU-H3 / FU-F1 flags
	th.check_eq("FU-H3 Hexplosives flags 0x22100 (bit 3 -> 0x100, bit 9 -> 0x2000, o08 < 0 -> 0x20000)", BelmontSubweapons.flags_of(1569), 0x22100)
	th.check_eq("War Drum flags 0x840", BelmontSubweapons.flags_of(1568), 0x840)
	th.check_eq("Throwing Star flags", BelmontSubweapons.flags_of(1570), 0xa0)
	# --- FU-B1 breakable shots (rule 9): pulse / star end, bomb bursts, drum / spark fly on
	var world := Node2D.new()
	root.add_child(world)
	var host := CharacterSpells.new()
	host.world = world
	var so := StageObjects.new()
	host.stage = so
	world.add_child(host)
	var brks: Array = []
	for i in 5:
		var b := Brk.new()
		b.position = Vector2(300, 100 + 100 * i)
		world.add_child(b)
		brks.append(b)
	so.bones = brks
	await physics_frame
	var shots: Array = []
	var s_pulse := FumaPulse.new(); s_pulse.setup_fuma(1, 5.0, Vector2(298, 100))
	var s_star := FumaStar.new(); s_star.setup_fuma(0, 1, 1, 3.0, Vector2(298, 200), 0)
	var s_drum := FumaDrum.new(); s_drum.setup_fuma(17, 1, 1, 11.0, Vector2(298, 300))
	var s_bomb := FumaHexplosive.new(); s_bomb.setup_bomb(18, 1, 1, 12.0, Vector2(298, 400)); s_bomb.vel = Vector2.ZERO
	var s_spark := FumaHexplosive.new(); s_spark.setup_bomb(18, 1, 1, 12.0, Vector2(298, 500)); s_spark.setup_spark(0.0)
	for s in [s_pulse, s_star, s_drum, s_bomb, s_spark]:
		host._add_shot(s)
	await physics_frame
	await physics_frame
	th.check_eq("every breakable shot took a hit", brks.map(func(b): return b.got > 0), [true, true, true, true, true])
	th.check_eq("pulse / star end, bomb bursts", [_gone(s_pulse), _gone(s_star), _gone(s_bomb)], [true, true, true])
	th.check_eq("drum and spark fly on", [_gone(s_drum), _gone(s_spark)], [false, false])
	# --- BS-I-1 candle contact (jonathan.md): star / pulse end on the first candle they break, the bomb bursts, the drum and sparks break both
	var csp := CharacterSpells.new()
	var cmade: Array = []
	for kind in ["star", "pulse", "drum", "bomb"]:
		var cs: BelmontShot
		match kind:
			"star":
				cs = FumaStar.new(); cs.setup_fuma(0, 1, 1, 3.0, Vector2(20, 200), 0)
			"pulse":
				cs = FumaPulse.new(); cs.setup_fuma(1, 5.0, Vector2(20, 200))
			"drum":
				cs = FumaDrum.new(); cs.setup_fuma(17, 1, 1, 11.0, Vector2(20, 200))
			"bomb":
				cs = FumaHexplosive.new(); cs.setup_bomb(18, 1, 1, 12.0, Vector2(20, 200)); cs.vel = Vector2.ZERO
				cs.add_shot = func(s): cmade.append(s); root.add_child(s)
		_wire(cs, h)
		var ca := FCandle.new(); ca.position = Vector2(30, 200)
		var cb := FCandle.new(); cb.position = Vector2(70, 200)
		for i in 40:
			if _gone(cs):
				break
			cs.step(1.0 / 60.0)
			if not _gone(cs) and not cs.hit_rects().is_empty():
				csp.break_candles(cs, cs.hit_rects(), [ca, cb])
		match kind:
			"star", "pulse":
				th.check_eq("candle: %s ends on the first candle, second unbroken" % kind, [ca.broken, cb.broken, _gone(cs)], [true, false, true])
			"drum":
				th.check_eq("candle: drum breaks both and flies on", [ca.broken, cb.broken, _gone(cs)], [true, true, false])
			"bomb":
				th.check_eq("candle: bomb bursts at the first candle (3 sparks at L1)", [ca.broken, _gone(cs), cmade.size()], [true, true, 3])
	th.finish()
