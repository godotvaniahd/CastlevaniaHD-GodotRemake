# Headless test: godot --headless --path godot --script res://tests/characters/maria_test.gd   (--fixed-fps 60 for sprite timing)
# Roadmap M2/17: Maria (docs/MARIA.md): registry, lobby row, kit parts, data (anim map, body rect, start gear, beast table), the Doves cast on X (pose by posture, pushed at the
# Enter, no Y hand), the beast / Hymn casts (cost, damage, pose, Hymn refused in the air) and RB Xuan Wu (hold, release, flag window).
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player
var atk: MariaAttack
var spells: MariaSpells
var rb: MariaXuanWu
var save: SaveData

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = ItemCatalog.default_json_dir()
	# --- registry, def, lobby
	th.check_eq("registry has Maria (9)", CharacterRegistry.has(9), true)
	var kit := CharacterRegistry.kit(9)
	th.check_eq("kit: MariaKit, char 9", [kit is MariaKit, kit.char_id], [true, 9])
	var def: CharacterDef = kit.player_def()
	th.check_eq("def: key, stats STR 5 INT 6 CON 2 MND 6 LCK 8", [def.key, def.str_stat, def.int_stat, def.con, def.mnd, def.lck], ["Maria", 5.0, 6.0, 2.0, 6.0, 8.0])
	th.check_eq("def: body rect -4,-32,4,-1 / crouch -4,-15,4,-1, slot bits 0x4ffc", [def.body_box, def.low_box, def.slot_bits], [Rect2(-4, -32, 8, 31), Rect2(-4, -15, 8, 14), 0x4ffc])
	th.check_eq("anim map: Doves 0x49/0x4a/0x4b -> OPD 29/30/31", [0x49, 0x4a, 0x4b].map(func(i): return def.opd_of(i)), [29, 30, 31])
	th.check_eq("anim map: beasts 0xef/0xf0 -> OPD 19, Hymn 0xde -> 37, RB 0xd9 -> 33, 0xea/0xeb -> 32", [0xef, 0xf0, 0xde, 0xd9, 0xea, 0xeb].map(func(i): return def.opd_of(i)), [19, 19, 37, 33, 32, 32])
	th.check_eq("start gear: Doves, Casual Clothes, Hymn / Zhu Que / Qing Long / Bai Hu, RB Xuan Wu", ItemCatalog.START_EQUIPMENT.get("Maria", {}),
		{0: 128, 3: 747, 8: 2215, 9: 2212, 10: 2211, 11: 2213, 12: 2214})
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	lob._enter(SoloLobby.Mode.CHARS)
	var row := -1
	for i in SoloLobby.CHARACTERS.size():
		if SoloLobby.CHARACTERS[i].id == 9:
			row = i
	th.check_eq("lobby: Maria row present, playable and enabled", [row >= 0, row >= 0 and lob.list.is_enabled(row)], [true, true])
	lob.queue_free()
	# --- beast table (beast4set)
	var ids := [2211, 2212, 2213, 2214, 2215]
	th.check_eq("beast rows: cost o24 10 / 10 / 10 / 0 / 10", ids.map(func(i): return MariaSpells.cost_of(i)), [10.0, 10.0, 10.0, 0.0, 10.0])
	th.check_eq("beast rows: ATK o1c/o1e 10/80, 11/88, 9/72, 0/0, 8/64", ids.map(func(i): var r := MariaSpells.beast(i); return [int(r.o1c), int(r.o1e)]), [[10, 80], [11, 88], [9, 72], [0, 0], [8, 64]])
	th.check_eq("beast rows: re-hit o28 30 / 24 / 20 / 10 / 1 frames", ids.map(func(i): return int(MariaSpells.beast(i).o28)), [30, 24, 20, 10, 1])
	# --- the kit on a Player standing on a floor
	var world := Node2D.new()
	root.add_child(world)
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.def = def
	p.hit = h
	p.use_script = true
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(480, FLOOR)
	world.add_child(p)
	save = SaveData.new()
	kit.build(p, null, save)
	await physics_frame
	await physics_frame
	atk = p.attack as MariaAttack
	spells = p.soul as MariaSpells
	rb = p.skill as MariaXuanWu
	spells.world = world
	th.check_eq("kit parts: MariaAttack, MariaSpells, MariaXuanWu", [atk != null, spells != null, rb != null], [true, true, true])
	th.check_eq("HUD portrait: g_face08 (character id - 1)", p.face_id, 8)
	th.check_eq("start weapon Doves: row 77, ATK 1..38, no weapon sprite", [atk.weapon_row, atk.atk_min, atk.atk_max, atk.weapon_dir], [77, 1.0, 38.0, ""])
	th.check_eq("beast slots: B Hymn, Up Zhu Que, Side Qing Long, Down Bai Hu", spells.spells, [2215, 2212, 2211, 2213])
	# --- Doves on X
	p.mp = 100.0
	atk.cooldowns = [0.0, 0.0]
	th.check_eq("X cast accepted, no MP, pose OPD 29 (stand), Doves pushed at the Enter", [atk.request(0), p.mp, spells.cast_opd, spells.shots.size()], [true, 100.0, 29, 1])
	var dv: MariaShot = spells.shots[0]
	th.check_eq("Doves object: MariaDoves, anim wpa5, harmful, 16 x 16 box", [dv is MariaDoves, dv.part, dv.harmful, dv.world_box().size], [true, "wpa5", true, Vector2(16, 16)])
	th.check_eq("Doves damage = w + (w/64 + 0.25) x STR 5 (w = 1)", snappedf(dv.power, 0.001), snappedf(1.0 + (1.0 / 64.0 + 0.25) * 5.0, 0.001))
	th.check_eq("Doves re-hit 20 frames", snappedf(float(spells.shots[0].get_meta("rehit_time")), 0.0001), snappedf(20.0 / 59.94, 0.0001))
	th.check_eq("X refused while the cast runs", atk.request(0), false)
	_doves_path(dv)
	_clear_shots()
	await _settle()
	th.check_eq("Y press does nothing (hand 2 is disabled)", atk.request(1), false)
	p.script_in = Vector3(0, 0, 1)
	for i in 4:
		await physics_frame
	atk.cooldowns = [0.0, 0.0]
	th.check_eq("crouch Doves: pose OPD 30", [atk.request(0), spells.cast_opd], [true, 30])
	th.check_eq("crouch Doves start sunk by 16 px (ctor 0x82588a88)", spells.shots.back().sink, 16.0)
	_clear_shots()
	p.script_in = Vector3.ZERO
	await _settle()
	# --- beast casts
	p.mp = 100.0
	var d1 := 10.0
	th.check_eq("Qing Long level 1 damage: 10 + (10/64 + 0.25) x INT 6", snappedf(spells.spell_damage(2211), 0.001), snappedf(d1 + (d1 / 64.0 + 0.25) * 6.0, 0.001))
	save.set_count(2213, 1)
	save.add_use_points(9, 2213, 99999)   # level 9 by the use counter (SPL-1)
	var d9 := 9.0 + (72.0 - 9.0) * 0.125 * 8.0
	th.check_eq("Bai Hu level 9 damage: type 8", snappedf(spells.spell_damage(2213), 0.001), snappedf(d9 + (d9 / 64.0 + 0.25) * 6.0, 0.001))
	th.check_eq("Side+B Qing Long: 10 MP, pose OPD 19, pushed at the Enter", [spells.request(MariaSpells.SLOT_SIDE), p.mp, spells.cast_opd, spells.shots.size()], [true, 90.0, 19, 1])
	th.check_eq("Qing Long re-hit o28 (30 frames)", snappedf(MariaSpells.rehit_of(2211), 0.0001), snappedf(30.0 / 59.94, 0.0001))
	_qing_long(spells.shots[0])
	_clear_shots()
	await _settle()
	p.mp = 100.0
	th.check_eq("B Hymn: 10 MP, pose OPD 37, state length 4.727 s", [spells.request(MariaSpells.SLOT_B), p.mp, spells.cast_opd, MariaSpells.HYMN_SECONDS], [true, 90.0, 37, 4.727])
	_hymn(spells.shots[0])
	_clear_shots()
	await _settle()
	p.mp = 5.0
	th.check_eq("beast cast refused with MP 5 < 10", spells.request(MariaSpells.SLOT_UP), false)
	p.mp = 100.0
	p.on_ground = false
	th.check_eq("Hymn cannot be cast in the air (no MP paid)", [spells.request(MariaSpells.SLOT_B), p.mp], [false, 100.0])
	th.check_eq("air Zhu Que accepted, air pose OPD 19, two birds", [spells.request(MariaSpells.SLOT_UP), spells.cast_air, spells.cast_opd, spells.shots.size()], [true, true, 19, 2])
	_zhu_que(spells.shots)
	_bai_hu()
	var ax := 8.0
	th.check_eq("Zhu Que damage = Axe record (o0a 8 / o0c 64) + INT 6, re-hit 25 f", [snappedf(spells.spell_damage(2212), 0.001), snappedf(MariaSpells.rehit_of(2212), 0.0001)], [snappedf(ax + (ax / 64.0 + 0.25) * 6.0, 0.001), snappedf(25.0 / 59.94, 0.0001)])
	_clear_shots()
	p.on_ground = true
	await _settle()
	# --- RB Xuan Wu
	p.mp = 100.0
	rb.script_press = true
	rb.script_held = true
	await physics_frame
	th.check_eq("RB stand: active, no MP, pose OPD 33, flag window on", [rb.active, p.mp, rb.pose(), rb.invulnerable()], [true, 100.0, "a033", true])
	for i in 40:
		await physics_frame
	th.check_eq("RB stand: flag window over after 0.5 s, still active", [rb.invulnerable(), rb.active], [false, true])
	rb.script_held = false
	for i in 60:
		await physics_frame
	th.check_eq("RB stand ends with its anim, not with the release alone", rb.active, false)
	p.script_in = Vector3(0, 0, 1)
	for i in 4:
		await physics_frame
	rb.script_press = true
	rb.script_held = true
	await physics_frame
	th.check_eq("RB crouch: pose OPD 32, held", [rb.active, rb.pose()], [true, "a032"])
	for i in 90:
		await physics_frame
	th.check_eq("RB crouch stays while RB is held", rb.active, true)
	rb.script_held = false
	await physics_frame
	await physics_frame
	th.check_eq("RB crouch ends on release", rb.active, false)
	p.script_in = Vector3.ZERO
	th.finish()

## Doves: 0.4 s out (72 px forward, 24 up), 0.4 s back (8 px ahead, anchor height), removed at 0.8 s; anim 1 in the second phase.
func _doves_path(d: MariaDoves) -> void:
	var anchor := d._anchor()
	for i in 24:
		d.step(1.0 / 60.0)
	th.check_eq("Doves 0.4 s: about 72 px ahead, 24 px up (frame steps)", [absf(d.offset.x - 72.0) < 5.0, absf(d.offset.y + 24.0) < 3.0], [true, true])
	th.check_eq("Doves 24 updates: still phase 0 (0x82588f40 tests the clock from before the update)", d.state, 0)
	d.step(1.0 / 60.0)
	th.check_eq("Doves phase 1: second anim, speed 0 forward", [d.state, d.v.x <= 0.0], [1, true])
	for i in 24:
		d.step(1.0 / 60.0)
	th.check_eq("Doves 0.8 s: back near 8 px ahead, anchor height", [absf(d.offset.x - 8.0) < 8.0, absf(d.offset.y) < 4.0, d.dead], [true, true, false])
	var extra := 0
	while not d.dead and extra < 5:
		d.step(1.0 / 60.0)
		extra += 1
	th.check_eq("Doves removed at 0.8 s", d.dead, true)
	th.check_eq("Doves anchored to the caster (feet - 24)", d.position.y <= anchor.y + 20.0, true)

func _qing_long(q: MariaQingLong) -> void:
	th.check_eq("Qing Long: spawn 20 ahead / 48 up of the cast point, radius 200 at type 0", [q is MariaQingLong, q.radius, q.part], [true, 200.0, "mws00"])
	th.check_eq("Qing Long start velocity (100 dir, R) straight down", [snappedf(q.vel.x, 0.1), snappedf(q.vel.y, 0.1)], [100.0, 200.0])
	for i in 11:
		q.step(1.0 / 60.0)
	th.check_eq("Qing Long after 1/6 s: state 1, horizontal at R + 100", [q.state, snappedf(q.vel.x, 0.1), snappedf(q.vel.y, 0.1)], [1, 300.0, 0.0])
	for i in 50:
		q.step(1.0 / 60.0)
	th.check_eq("Qing Long: lifetime 1.0 s then the fade", q.state >= 2, true)
	for i in 14:
		q.step(1.0 / 60.0)
	th.check_eq("Qing Long removed after the 0.2 s fade", q.dead, true)

func _bai_hu() -> void:
	var b := MariaBaiHu.new()
	b.setup_bai_hu(1, 2, 5.0, Vector2(100, 400))
	b.is_solid = func(pt: Vector2) -> bool: return pt.y >= 480.0
	b.tile_type = func(pt: Vector2) -> int: return 3 if pt.y >= 480.0 else 0
	root.add_child(b)
	th.check_eq("Bai Hu: speed 15 x type + 120 = 150, start (150, -50), 16 ahead / 8 up", [b.speed, b.vel, b.position], [150.0, Vector2(150, -50), Vector2(116, 392)])
	for i in 40:
		b.step(1.0 / 60.0)
	th.check_eq("Bai Hu lands and runs on the floor (BH-G2: state 1, object point on the floor y 480, no landing snap)", [b.state, snappedf(b.position.y, 4.0), b.vel.x], [1, 480.0, 150.0])
	b.stop_and_fade()   # walls end the run through the ground probe (maria_fix_test BH-G2)
	for i in 2:
		b.step(1.0 / 60.0)
	th.check_eq("Bai Hu fade: hit flag off", [b.state >= 2, b.harmful], [true, false])
	for i in 20:
		b.step(1.0 / 60.0)
	th.check_eq("Bai Hu removed", b.dead, true)

func _zhu_que(birds: Array) -> void:
	var l: MariaZhuQue = birds[0]
	var r: MariaZhuQue = birds[1]
	th.check_eq("Zhu Que's cry SE_PL_SUZAKU, once per cast (0x8254a6d0)", SePlayer.played.count(SePlayer.cue(0x1ed)), 1)
	th.check_eq("Zhu Que birds: flag 1 starts left at 300, flag 0 right", [l.flag, snappedf(l.vel.x, 0.1), r.flag, snappedf(r.vel.x, 0.1)], [1, -300.0, 0, 300.0])
	var top := 0.0
	for i in 37:
		l.step(1.0 / 60.0)
		top = minf(top, l.position.y - l.cast_y)
	th.check_eq("Zhu Que bird loops up (rises > 60 px) and reaches state 1 at 0.61 s", [top < -60.0, l.state], [true, 1])
	l.on_hit(null)
	th.check_eq("Zhu Que bird pierces an enemy hit", [l.harmful, l.dead], [true, false])
	l._on_solid()
	th.check_eq("Zhu Que bird stops and fades on a solid object", [l.harmful, l.state, l.vel], [false, 3, Vector2.ZERO])
	_zhu_que_measured()

## The maria_zhu2 log (MARIA.md 3c): cast point (359.279, 2335.5); 81 ticks in (life 1.35 s) the flag 1 bird was at (578.6, 2341.7) with v = (253.46, -99.8); it ends at
## (+253, -425.5), the hit flag goes off at 100 px above the cast height (state 3) and the bird is gone about 2.1 s after the cast.
func _zhu_que_measured() -> void:
	var cast := Vector2(359.279, 2335.5)
	var g := MariaZhuQue.new()
	g.setup_bird(1, 0, 5.0, cast)
	root.add_child(g)
	for i in 81:
		g.step(1.0 / 60.0)
	th.check_eq("Zhu Que measured: tick 81 position within 10 px of the log (219.3, +6.2)", [absf(g.position.x - cast.x - 219.28) < 10.0, absf(g.position.y - cast.y - 6.16) < 10.0], [true, true])
	th.check_eq("Zhu Que measured: tick 81 velocity (253.4, about -100, state 2)", [snappedf(g.vel.x, 1.0), absf(g.vel.y + 99.8) < 26.0, g.state], [253.0, true, 2])
	for i in 40:
		g.step(1.0 / 60.0)
	th.check_eq("Zhu Que measured: state 3, hit flag off, velocity kept (253.4, -425.5)", [g.state >= 3, g.harmful, snappedf(g.vel.x, 1.0), absf(g.vel.y + 425.5) < 15.0], [true, false, 253.0, true])
	for i in 12:
		g.step(1.0 / 60.0)
	th.check_eq("Zhu Que measured: gone about 2.1 s after the cast", g.dead, true)
	var m := MariaZhuQue.new()
	m.setup_bird(0, 0, 5.0, cast)
	root.add_child(m)
	for i in 81:
		m.step(1.0 / 60.0)
	th.check_eq("Zhu Que flag 0 mirrors it (-219.3 px at tick 81, vx -253)", [absf(m.position.x - cast.x + 219.28) < 10.0, snappedf(m.vel.x, 1.0)], [true, -253.0])

func _hymn(m: MariaHymn) -> void:
	th.check_eq("Hymn: no hit box on the main object", m.hit_rects(), [])
	m.step(1.0 / 60.0)
	th.check_eq("Hymn: first note on the first update", m.count, 1)
	for i in 22:
		m.step(1.0 / 60.0)
	th.check_eq("Hymn: second note after 0.358 s", m.count, 2)
	for i in 200:
		m.step(1.0 / 60.0)
	th.check_eq("Hymn: seven notes by 3.1 s", m.count, 7)
	var note: MariaHymnNote = null
	for s in spells.shots:
		if s is MariaHymnNote:
			note = s
	th.check_eq("Hymn note: es00 frame, drifts 60 px/s, ends on an enemy hit", [note != null and note.part == "es00", note != null and note.vel.x == 60.0 * note.dir], [true, true])
	if note != null:
		note.on_hit(null)
		th.check_eq("Hymn note fades on a hit (hit flag off, speed 0)", [note.harmful, note.vel], [false, Vector2.ZERO])
		for i in 31:
			note.step(1.0 / 60.0)
		th.check_eq("Hymn note removed after the 0.5 s fade", note.dead, true)
	_hymn_note_measured()

## The maria_hymn3 log (MARIA.md 3c): a note is at (x0 - 60 t, y0 + wave) with angle = pi t and speed = 30 + 5 t; it stops on a wall tile, then alpha -2 / s and scale +0.5 / s.
func _hymn_note_measured() -> void:
	var n := MariaHymnNote.new()
	n.setup_note(-1, 0, 5.0, Vector2(770.9, 2319.4), 8, null)
	n.tile_type = func(pt: Vector2) -> int: return 1 if pt.x < 272.0 else 0   # wall columns left of x 272
	root.add_child(n)
	var ticks := 0
	while ticks < 107:
		n.step(1.0 / 60.0)
		ticks += 1
	# maria_hymn3 obj 41385380: life 1.788 s at (663.6, 2319.2), v (-60, -24.1)
	th.check_eq("Hymn note measured: tick 107 at (663.6, 2319.2) +-3 px, vy -24 +-3", [absf(n.position.x - 663.6) < 3.0, absf(n.position.y - 2319.2) < 3.0, absf(n.vel.y + 24.1) < 3.0], [true, true, true])
	while not n.fading and ticks < 600:
		n.step(1.0 / 60.0)
		ticks += 1
	th.check_eq("Hymn note measured: stops 6.65 px inside the wall probe, at x 278.6 (8.2 s of life)", [n.fading, absf(n.position.x - 278.65) < 1.5, absf(n.life - 8.2) < 0.1], [true, true, true])
	for i in 12:
		n.step(1.0 / 60.0)
	th.check_eq("Hymn note measured: after 12 ticks alpha 0.6 and scale 1.1", [absf(n.alpha - 0.6) < 0.03, absf(n.scale.x - 1.1) < 0.02], [true, true])
	for i in 20:
		n.step(1.0 / 60.0)
	th.check_eq("Hymn note measured: removed 0.5 s after the stop", n.dead, true)

func _clear_shots() -> void:
	spells.cancel()
	for s in spells.shots:
		s.queue_free()
	spells.shots = []

func _settle() -> void:
	if atk != null:
		atk.cancel()
	if spells != null:
		spells.cancel()
	var k := 0
	while not p.on_ground and k < 300:
		await physics_frame
		k += 1
	for i in 5:
		await physics_frame
	p.land = 0
	await physics_frame

