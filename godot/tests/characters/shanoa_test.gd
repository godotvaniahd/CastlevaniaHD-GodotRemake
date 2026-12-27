# Headless test: godot --headless --path godot --script res://tests/characters/shanoa_test.gd
# Roadmap M2/09: Shanoa (docs/SHANOA.md): registry, lobby row, kit parts, data (anim map, body rect, start gear, glyph table), the Confodere swings of both
# hands (anims, offsets, hit box), the glyph casts (cost, level, damage, push, counter), and Magnes (latch radius, spring + stick offset, 80 px break, launch).
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player
var atk: ShanoaAttack
var glyphs: ShanoaGlyphs
var mag: ShanoaMagnes
var save: SaveData

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	# --- registry, def, lobby
	th.check_eq("registry has Shanoa (6)", CharacterRegistry.has(6), true)
	var kit := CharacterRegistry.kit(6)
	th.check_eq("kit: ShanoaKit, char 6", [kit is ShanoaKit, kit.char_id], [true, 6])
	var def: CharacterDef = kit.player_def()
	th.check_eq("def: key, stats STR 5 INT 6 CON 5 MND 6 LCK 3", [def.key, def.str_stat, def.int_stat, def.con, def.mnd, def.lck], ["Shanoa", 5.0, 6.0, 5.0, 6.0, 3.0])
	th.check_eq("def: body rect -4,-43,4,-1 / crouch -4,-16,4,-1, slot bits 0x4fff", [def.body_box, def.low_box, def.slot_bits], [Rect2(-4, -43, 8, 42), Rect2(-4, -16, 8, 15), 0x4fff])
	th.check_eq("anim map: rapier X 0x6d/0x6e/0x6f -> OPD 92/94/96, recoveries 0x71/0x72 -> 93/95",
		[0x6d, 0x6e, 0x6f, 0x71, 0x72].map(func(i): return def.opd_of(i)), [92, 94, 96, 93, 95])
	th.check_eq("anim map: rapier Y 0x73/0x74/0x75 -> 97/99/101, recoveries 0x77/0x78 -> 98/100, Magnes 0xfa -> 91, cast 0x49/0x4b -> 38/42",
		[0x73, 0x74, 0x75, 0x77, 0x78, 0xfa, 0x49, 0x4b].map(func(i): return def.opd_of(i)), [97, 99, 101, 98, 100, 91, 38, 42])
	th.check_eq("start gear: Confodere x2, Casual Clothes, Ignis on B, Magnes on RB", ItemCatalog.START_EQUIPMENT.get("Shanoa", {}), {0: 66, 1: 66, 3: 747, 8: 2061, 12: 2065})
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	lob._enter(SoloLobby.Mode.CHARS)
	var row := -1
	for i in SoloLobby.CHARACTERS.size():
		if SoloLobby.CHARACTERS[i].id == 6:
			row = i
	th.check_eq("lobby: Shanoa row present and enabled", row >= 0 and lob.list.is_enabled(row), true)
	lob.queue_free()
	# --- glyph table (glyphset.dat, laid out like darkmagicset)
	th.check_eq("glyph rows: Ignis/Grando/Fulgur/Nitesco cost o24 15, Magnes 0", [2061, 2062, 2063, 2064, 2065].map(func(i): return ShanoaGlyphs.cost_of(i)), [15.0, 15.0, 15.0, 15.0, 0.0])
	th.check_eq("glyph rows: ATK o1c/o1e 6/48, 12/96, 5/40, 8/48; re-hit o28 1, 1, 6, 30 frames",
		[[6, 48], [12, 96], [5, 40], [8, 48]], [2061, 2062, 2063, 2064].map(func(i): var r := ItemCatalog.row(i); return [int(r.o1c), int(r.o1e)]))
	th.check_eq("glyph rows: re-hit frames", [2061, 2062, 2063, 2064].map(func(i): return int(ItemCatalog.row(i).o28)), [1, 1, 6, 30])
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
	atk = p.attack as ShanoaAttack
	glyphs = p.soul as ShanoaGlyphs
	mag = p.skill as ShanoaMagnes
	glyphs.world = world   # the live game passes the StageObjects node
	th.check_eq("kit parts: ShanoaAttack, ShanoaGlyphs, ShanoaMagnes", [atk != null, glyphs != null, mag != null], [true, true, true])
	th.check_eq("HUD portrait: g_face05 (character id - 1)", p.face_id, 5)
	th.check_eq("start weapon Confodere: row 15, rapier rap0b, ATK 2..40", [atk.weapon_row, atk.weapon_dir, atk.atk_min, atk.atk_max], [15, "res://assets/fx/weapon/wp/rap0b", 2.0, 40.0])
	th.check_eq("glyph slots: Ignis on B", glyphs.glyphs, [2061, 0, 0, 0])
	# --- Confodere X swing: stand
	atk.cooldowns = [0.0, 0.0]
	th.check_eq("X swing accepted", atk.request(0), true)
	th.check_eq("stand X: body OPD 92, recovery 93, offset 0", [atk.body_ids[0], atk.recovery_ids[0], atk.weapon_offset()], [92, 93, Vector2.ZERO])
	var hit_box := false
	for i in 30:
		for b in atk.boxes():
			hit_box = true
		await physics_frame
	th.check_eq("rapier thrust has hit boxes", hit_box, true)
	atk.cancel()
	await _settle()
	# Y hand rapier: offset (-11, 2), body OPD 97
	atk.set_hands(ItemDef.of(66), ItemDef.of(66))
	atk.cooldowns = [0.0, 0.0]
	th.check_eq("Y swing accepted", atk.request(1), true)
	th.check_eq("stand Y: body OPD 97, recovery 98, offset (-11, 2)", [atk.body_ids[0], atk.recovery_ids[0], atk.weapon_offset()], [97, 98, Vector2(-11, 2)])
	atk.cancel()
	await _settle()
	# crouch X: OPD 94, y offset 16
	p.script_in = Vector3(0, 0, 1)
	for i in 4:
		await physics_frame
	atk.cooldowns = [0.0, 0.0]
	atk.request(0)
	th.check_eq("crouch X: body OPD 94, recovery 95, offset (0, 16)", [atk.body_ids[1], atk.recovery_ids[1], atk.weapon_offset()], [94, 95, Vector2(0, 16)])
	atk.cancel()
	p.script_in = Vector3.ZERO
	await _settle()
	# ATK growth with the glyph levels: Confodere ATK 2..40, mastery 0 with no glyph owned
	th.check_eq("mastery 0 without owned glyphs", atk.mastery(), 0.0)
	# --- glyph cast: Ignis on B
	p.mp = 100.0
	th.check_eq("level 1 Ignis damage: 6 + (6/64 + 0.25) x INT 6", snappedf(glyphs.glyph_damage(2061), 0.001), snappedf(6.0 + (6.0 / 64.0 + 0.25) * 6.0, 0.001))
	glyphs.script_level = 9
	th.check_eq("level 9 Ignis damage: 48 + (48/64 + 0.25) x 6", snappedf(glyphs.glyph_damage(2061), 0.001), snappedf(48.0 + (48.0 / 64.0 + 0.25) * 6.0, 0.001))
	glyphs.script_level = -1
	th.check_eq("B cast accepted, 15 MP paid, pose OPD 38", [glyphs.request(ShanoaGlyphs.SLOT_B), p.mp, glyphs.cast_opd], [true, 85.0, 38])
	th.check_eq("shot pushed at the Enter: three Ignis fireballs with the glyph damage", [glyphs.shots.size(), snappedf((glyphs.shots[0] as ShanoaGlyphShot).power, 0.001)] if glyphs.shots.size() > 0 else [0, 0.0], [3, snappedf(glyphs.glyph_damage(2061), 0.001)])
	th.check_eq("re-hit key from o28 (1 frame)", snappedf(ShanoaGlyphs.rehit_of(2061), 0.0001), snappedf(1.0 / 59.94, 0.0001))
	var before := save.glyph_counter(6, 2061)
	glyphs._on_shot_hit(glyphs.shots[0], null)
	th.check_eq("a hit adds one use-counter point", save.glyph_counter(6, 2061), before + 1)
	th.check_eq("level thresholds: counter 16 -> level 2 once owned", _lvl_after(16), 2)
	p.mp = 5.0
	glyphs.cast_t = 99.0
	glyphs._end()
	th.check_eq("B cast refused with MP 5 < 15", glyphs.request(ShanoaGlyphs.SLOT_B), false)
	p.mp = 100.0
	await _settle()
	# Verify every spawned object, including the post-builder target bit on Grando.
	for sample: Array in [[2061, 0x80000102, 100.0], [2062, 0x8002020a, 100.0],
			[2063, 0x80000402, 50.0], [2064, 0x80000902, 150.0],
			[2066, 0x80000042, 100.0], [2067, 0x80023442, 200.0], [2068, 0x80000802, 100.0]]:
		glyphs.cast_pending = {"id": sample[0], "slot": 0}
		var spawned: Array = glyphs._push()
		th.check_eq("glyph contact %d spawned" % sample[0], spawned.size() > 0, true)
		for shot: Node2D in spawned:
			th.check_eq("glyph contact %d" % sample[0],
					[shot.get_meta("hit_flags", 0), shot.get_meta("knock_speed", 0.0)], sample.slice(1))
			glyphs.shots.erase(shot)
			shot.queue_free()
	# --- DLC glyphs on the B slot: Globus 2 balls, Acerbatus 1, Luminatio 2; flags from the builder, MP o24
	th.check_eq("DLC glyph rows: cost o24 12 / 20 / 15, re-hit o28 12 / 20 / 20 frames", [[2066, 2067, 2068].map(func(i): return ShanoaGlyphs.cost_of(i)), [2066, 2067, 2068].map(func(i): return int(ItemCatalog.row(i).o28))], [[12.0, 20.0, 15.0], [12, 20, 20]])
	for spec in [[2066, 2, 0x80000042, 12.0], [2067, 1, 0x80023442, 20.0], [2068, 2, 0x80000802, 15.0]]:
		glyphs.glyphs[0] = spec[0]
		glyphs.cast_t = 99.0
		glyphs._end()
		glyphs.shots.clear()
		p.mp = 100.0
		th.check_eq("DLC cast %d accepted, MP o24 paid" % spec[0], [glyphs.request(ShanoaGlyphs.SLOT_B), p.mp], [true, 100.0 - spec[3]])
		var dl := glyphs.shots.filter(func(x): return x is ShanoaDlcShot)
		th.check_eq("DLC cast %d pushes %d object(s) with flags %x, power and re-hit key" % [spec[0], spec[1], spec[2]], [dl.size(), dl[0].get_meta("hit_flags"), snappedf(dl[0].power, 0.001) == snappedf(glyphs.glyph_damage(spec[0]), 0.001)] if dl.size() > 0 else [0], [spec[1], spec[2], true] if dl.size() > 0 else [spec[1]])
		for x in glyphs.shots:
			x.queue_free()
		glyphs.shots.clear()
	glyphs.glyphs[0] = 2061
	glyphs.cast_t = 99.0
	glyphs._end()
	p.mp = 100.0
	await _settle()
	await _shot_tests(world)
	await _weapon_tests(world)
	# --- Magnes
	th.check_eq("SH-P1-1 Magnes ring has 32 segments (exe N = 32 for r <= 128)", ShanoaMagnes.MagnesRing.SEGMENTS, 32)
	var hook := GimmickMagnetHook.new()
	hook.points = [Vector2(480, FLOOR - 70)]   # body centre is 21.5 px above the feet: 48.5 px away
	hook.add_to_group("magnet_hooks")
	world.add_child(hook)
	th.check_eq("RB glyph slot holds Magnes at the start", mag.ready_slot(), true)
	mag.script_rb = false
	await physics_frame
	th.check_eq("RB up: no latch", mag.phase, ShanoaMagnes.Phase.NONE)
	# MG-E1: the search ring while RB is held and she can act (here no hook in reach)
	hook.points = [Vector2(480, FLOOR - 400)]
	mag.script_rb = true
	for i in 3:
		await physics_frame
	var rg: ShanoaMagnes.MagnesRing = mag.ring
	th.check_eq("MG-E1 RB held: the search ring exists at the body centre", [rg != null, rg != null and rg.global_position.distance_to(p.body_rect().get_center()) < 0.5], [true, true])
	for i in 10:
		await physics_frame
	th.check_eq("MG-E1 radius 60 after 0.15 s, f = 1 (alpha 127 outside / 15 inside)", [rg.r, rg.f, rg.alpha_out, rg.alpha_in], [60.0, 1.0, 127.0, 15.0])
	mag.script_rb = false
	for i in 3:
		await physics_frame
	th.check_eq("MG-E1 RB up: f falls 8 /s while the radius keeps growing past 60", [rg.f < 1.0, rg.r > 60.0], [true, true])
	for i in 12:
		await physics_frame
	th.check_eq("MG-E1 the ring is freed when f reaches 0", is_instance_valid(rg), false)
	hook.points = [Vector2(480, FLOOR - 70)]
	mag.script_rb = true
	await physics_frame
	th.check_eq("RB with a hook within 64 px: latch (state 0x25), anim 0xfa OPD 91", [mag.phase, String(p.spr.animation)], [ShanoaMagnes.Phase.PULL, "a091"])
	for i in 90:
		await physics_frame
	var c := p.body_rect().get_center()
	th.check_eq("spring: hovers on the hook with no stick (centre within 3 px)", c.distance_to(hook.points[0]) < 3.0, true)
	th.check_eq("no gravity while latched", p.position.y < FLOOR - 40.0, true)
	var lk0: ShanoaMagnes.MagnesLink = mag.link
	th.check_eq("MG-E2 the link field exists while latched: ring 65 px, field lines shown, hook 0..10 px away so the two sprites are hidden", [lk0 != null, lk0.size, lk0.p0.visible, lk0.p1.visible, snappedf(lk0.p0.modulate.a * 255.0, 0.1), lk0.inner], [true, 65.0, true, false, 12.0, 0.75])
	mag.script_right = true
	for i in 120:
		await physics_frame
	c = p.body_rect().get_center()
	th.check_eq("right held: offset 384 / spring 6 = 64 px right of the hook (%s)" % (c.x - hook.points[0].x), [absf(c.x - hook.points[0].x - 64.0) < 3.0, mag.phase], [true, ShanoaMagnes.Phase.PULL])
	# analog branch: stick (-0.5, 0) = magnitude 0.5 -> offset 192 px/s -> 32 px left of the hook; below 0.1 it is ignored (digital path)
	mag.script_right = false
	mag.script_stick = Vector2(-0.5, 0.0)
	for i in 120:
		await physics_frame
	c = p.body_rect().get_center()
	th.check_eq("analog stick 0.5 left: offset 0.5 x 384 / spring 6 = 32 px left of the hook (%s)" % (c.x - hook.points[0].x), [absf(c.x - hook.points[0].x + 32.0) < 3.0, mag.phase], [true, ShanoaMagnes.Phase.PULL])
	mag.script_stick = Vector2(0.05, 0.0)
	for i in 120:
		await physics_frame
	c = p.body_rect().get_center()
	th.check_eq("analog stick below 0.1 is ignored: back on the hook", c.distance_to(hook.points[0]) < 3.0, true)
	mag.script_stick = Vector2.ZERO
	mag.script_right = true
	for i in 120:
		await physics_frame
	# release RB while 64 px right of the hook: launch toward it, vx = -64 x 90 x 0.09375 = -540, ax = -0.5 vx
	mag.script_right = false
	mag.script_rb = false
	await physics_frame
	await physics_frame
	th.check_eq("MG-E2 leaving 0x25: the link goes off (state 2), parts hidden", [mag.link == null, lk0.state, lk0.p0.visible], [true, 2, false])
	th.check_eq("release RB: flight toward the hook (vx about -540, brake ax = -0.5 vx)", [mag.phase, absf(mag.vx + 540.0) < 40.0, mag.ax > 0.0], [ShanoaMagnes.Phase.FLIGHT, true, true])
	mag.script_jump = true
	await physics_frame
	th.check_eq("flight: first jump = in-place double jump", [mag.dj_used, mag.vy < -190.0], [true, true])
	var n := 0
	while mag.phase == ShanoaMagnes.Phase.FLIGHT and n < 400:
		await physics_frame
		n += 1
	th.check_eq("flight ends on the floor", [mag.phase, p.on_ground], [ShanoaMagnes.Phase.NONE, true])
	await _settle()
	p.fx = 480.0; p.position.x = 480.0
	# break-off: a hook 79 px away latches only within 64; once latched, pushing past 80 px lets go
	hook.points = [Vector2(480, FLOOR - 100)]   # 78.5 px from the centre: no latch (> 64)
	mag.script_rb = true
	await physics_frame
	th.check_eq("hook 78 px away: no latch (> 64 px)", mag.phase, ShanoaMagnes.Phase.NONE)
	hook.points = [Vector2(480, FLOOR - 70)]
	await physics_frame
	th.check_eq("hook back within 64 px: latch", mag.phase, ShanoaMagnes.Phase.PULL)
	p.fy -= 150.0   # something shoves her 150 px up (the latch was made on the floor): d^2 > 6400 on the next frame
	p.position.y = p.fy
	await physics_frame
	await physics_frame
	th.check_eq("hook beyond 80 px: let go into the fall", [mag.phase, int(p.air)], [ShanoaMagnes.Phase.NONE, int(Player.Air.FALL)])
	mag.script_rb = false
	hook.queue_free()
	# MG-E2 geometry in isolation: hook 40 px right of the body centre, then 70 px (> 65: every part hidden)
	var lk := ShanoaMagnes.MagnesLink.new()
	lk.ctrl = mag
	mag.add_child(lk)
	await physics_frame
	var bc := p.body_rect().get_center()
	mag.mag = bc + Vector2(40, 0)
	lk._step()
	var tail: Vector2 = lk.bolts[3].position + Vector2.from_angle(lk.bolts[3].rotation) * lk.bolts[3].scale.x * 30.0
	th.check_eq("MG-E2 hook 40 px away: field, both sprites and four lightning pieces shown; the chain ends at the hook; part 1 / 2 at 70 / 78 px", [lk.p0.visible, lk.p1.visible, lk.p2.visible, lk.bolts.all(func(b): return b.visible), tail.distance_to(Vector2(40, 0)) < 0.01, snappedf(lk.p1.position.length(), 0.01), snappedf(lk.p2.position.length(), 0.01), snappedf(lk.p2.scale.x, 0.001)], [true, true, true, true, true, 70.0, 78.0, snappedf(40.0 / 65.0, 0.001)])
	th.check_eq("MG-E2 the lightning frame is 3..5 and rotated along its piece, rotation of part 0 = angle + pi / 2", [lk.bolts.all(func(b): return ["003.png", "004.png", "005.png"].has(b.texture.resource_path.get_file())), snappedf(lk.p0.rotation, 0.001)], [true, snappedf(PI * 0.5, 0.001)])
	mag.mag = bc + Vector2(70, 0)
	lk._step()
	th.check_eq("MG-E2 hook 70 px away: every part hidden, ring ratio 0.97", [lk.p0.visible, lk.p1.visible, lk.p2.visible, lk.bolts.any(func(b): return b.visible), lk.inner], [false, false, false, false, 0.97])
	lk.release()
	for i in 12:
		lk._step()
	th.check_eq("MG-E2 released: still alive after 12 updates", is_instance_valid(lk) and not lk.is_queued_for_deletion(), true)
	lk._step()
	th.check_eq("MG-E2 freed after 13 updates (alpha 127 - 20 k)", lk.is_queued_for_deletion(), true)
	var lk2 := ShanoaMagnes.MagnesLink.new()
	lk2.ctrl = mag
	mag.add_child(lk2)
	var rg2 := ShanoaMagnes.MagnesRing.new()
	rg2.ctrl = mag
	mag.add_child(rg2)
	await physics_frame
	p.queue_free()
	await physics_frame
	await physics_frame
	th.check_eq("MG-E1 / E2 the ring and the link field are freed with Shanoa", [is_instance_valid(lk2), is_instance_valid(rg2)], [false, false])
	th.finish()

# The four glyph objects in isolation (SHANOA.md 3a): timelines, boxes, hit responses.
func _shot_tests(world: Node2D) -> void:
	var tick := 1.0 / 60.0
	# Ignis: fan -45 / 0 / +45 from (30 dir, -10), 0.2 s muzzle wait, speed 400 falling 900 /s^2, boxes only while the fade counter <= 127.5
	var ig := []
	for i in 3:
		var g := ShanoaGlyphShot.new()
		g.setup_glyph(2061, 1, 10.0, Vector2(100, 200), 3, i, 0)
		world.add_child(g)
		ig.append(g)
	th.check_eq("Ignis start: (130, 190), headings up-right / right / down-right", [ig[0].position, snappedf(ig[0].heading.y, 0.001), ig[1].heading, snappedf(ig[2].heading.y, 0.001)], [Vector2(130, 190), -0.707, Vector2(1, 0), 0.707])
	for k in 12:
		ig[1]._physics_process(tick)
	th.check_eq("Ignis waits 0.2 s at the muzzle: no box, no movement", [ig[1].hit_rects().size(), ig[1].position], [0, Vector2(130, 190)])
	for k in 5:
		ig[1]._physics_process(tick)
	th.check_eq("Ignis in flight after 0.2 s: three boxes (15 x 12) once the sprites show", [ig[1].state, ig[1].position.x > 130.0], [2, true])
	for k in 3:
		ig[1]._physics_process(tick)
	th.check_eq("Ignis box 15 x 12 per sprite", ig[1].hit_rects().size() > 0 and (ig[1].hit_rects()[0] as Rect2).size == Vector2(15, 12), true)
	for k in 40:
		ig[1]._physics_process(tick)
	th.check_eq("Ignis speed falls 400 -> 0 (stops about 89 px out)", [ig[1].speed, absf(ig[1].position.x - 130.0 - 89.0) < 6.0], [0.0, true])
	ig[1].on_hit(null)
	th.check_eq("Ignis hit: state 3, boxes off", [ig[1].state, ig[1].hit_rects().size()], [3, 0])
	for g in ig:
		g.queue_free()
	# Grando: lance grows 34 ticks, flies horizontally 60 + 5 /frame up to 400, box 53 x 16, first hit ends it
	var gr := ShanoaGlyphShot.new()
	gr.setup_glyph(2062, -1, 10.0, Vector2(300, 200), 1, 0, 0)
	world.add_child(gr)
	for k in 33:
		gr._physics_process(tick)
	th.check_eq("Grando still growing before 34 ticks (no hit)", [gr.state, gr.hit_rects().size()], [1, 0])
	for k in 4:
		gr._physics_process(tick)
	th.check_eq("Grando flies after the 34 tick anim, box 53 x 16 facing left", [gr.state, gr.hit_rects().size(), (gr.hit_rects()[0] as Rect2).size if gr.hit_rects().size() > 0 else Vector2.ZERO], [2, 1, Vector2(53, 16)])
	for k in 120:
		gr._physics_process(tick)
	th.check_eq("Grando speed capped at 400", gr.speed, 400.0)
	gr.on_hit(null)
	th.check_eq("Grando hit: state 3, boxes off", [gr.state, gr.hit_rects().size()], [3, 0])
	gr.queue_free()
	# Fulgur: bolt appears after 0.1 s, boxes while alpha > 127.5 (0.16 s), pierces
	var fu := ShanoaGlyphShot.new()
	fu.setup_glyph(2063, 1, 10.0, Vector2(100, 200), 1, 0, 0)
	world.add_child(fu)
	th.check_eq("Fulgur bolt: polyline reaches 472 px ahead with no wall / enemy", [fu.pts.size() >= 4, snappedf(fu.target_pt.x, 1.0)], [true, 130.0 + 472.0])
	for k in 5:
		fu._physics_process(tick)
	th.check_eq("Fulgur: no box before 0.1 s", fu.hit_rects().size(), 0)
	for k in 3:
		fu._physics_process(tick)
	th.check_eq("Fulgur: boxes along the bolt in state 2", [fu.state, fu.hit_rects().size() > 20], [2, true])
	fu.on_hit(null)
	th.check_eq("Fulgur pierces (no after-hit response)", fu.hit_rects().size() > 0, true)
	for k in 12:
		fu._physics_process(tick)
	th.check_eq("Fulgur: boxes stop once alpha <= 127.5", fu.hit_rects().size(), 0)
	fu.queue_free()
	# Nitesco: beam length 60 + 7.5 type, box height ramps 0 -> 16, pierces, ends after 1 s + fade
	var ni := ShanoaGlyphShot.new()
	ni.setup_glyph(2064, 1, 10.0, Vector2(100, 200), 1, 0, 0)
	world.add_child(ni)
	ni._physics_process(tick)
	for k in 5:
		ni._physics_process(tick)
	th.check_eq("NI-G1 Nitesco: the box exists on every update of state 1 (no ramp gate)", ni.hit_rects().size(), 1)
	for k in 30:
		ni._physics_process(tick)
	var br: Array = ni.hit_rects()
	th.check_eq("Nitesco: box 16 px high, starts 8 px behind the cast point (NI-B1), 78 px long for type 0", [br.size(), snappedf((br[0] as Rect2).size.y, 0.1), absf((br[0] as Rect2).size.x - 78.0) < 2.0] if br.size() > 0 else [0], [1, 16.0, true])
	ni.on_hit(null)
	th.check_eq("Nitesco pierces", ni.hit_rects().size(), 1)
	for k in 90:
		ni._physics_process(tick)
	th.check_eq("Nitesco over after 1 s hold + fade", ni.dead, true)

class PneumaTarget extends Node2D:
	var removed: bool = false
	var hp: float = 1.0
	var received: float = 0.0

	func hurt_boxes() -> Array:
		return [Rect2(position - Vector2.ONE, Vector2(2, 2))]

	func receive_hit(amount: float, _flags: int) -> float:
		received = amount
		return amount

# Lapiste / Pneuma cast objects (SHANOA.md 3b): swing push, timelines, boxes, after-hit, merge.
func _weapon_tests(world: Node2D) -> void:
	var tick := 1.0 / 60.0
	var lap := ItemDef.of(133 + 51)
	var pn := ItemDef.of(134 + 51)
	th.check_eq("items: global 184 / 185 are weaponset rows 0x85 / 0x86", [lap.local_index(), pn.local_index()], [0x85, 0x86])
	atk.set_hands(lap, pn)
	atk.cooldowns = [0.0, 0.0]
	th.check_eq("Lapiste X swing accepted, body anim 0x49 (OPD 38)", [atk.request(0), atk.body_ids[0]], [true, 38])
	th.check_eq("swing pushes one Lapiste object with the weapon ATK", [atk.weapon_shots.size(), (atk.weapon_shots[0] as ShanoaWeaponShot).row, snappedf((atk.weapon_shots[0] as ShanoaWeaponShot).power, 0.001)], [1, 0x85, snappedf(atk.power(), 0.001)])
	var lap_shot: ShanoaWeaponShot = atk.weapon_shots[0]
	var stood: Vector2 = lap_shot.follow.call()
	var body: Vector2 = p.target_point()
	var was_low: bool = p.crouching
	p.crouching = true   # postures 7 / 8 / 10 / 0x13 / 0x18 / 0x1b: 0x8253ac24..0x8253ac84 takes 0x82448998
	th.check_eq("Lapiste follows the body centre standing, the feet point low", [stood, lap_shot.follow.call()], [body, p.beam_feet_point()])
	p.crouching = was_low
	atk.cancel()
	for s in atk.weapon_shots:
		s.queue_free()
	atk.weapon_shots.clear()
	await _settle()
	atk.cooldowns = [0.0, 0.0]
	var test_stage := StageObjects.new()
	atk.stage = test_stage
	th.check_eq("Pneuma Y swing accepted, body anim 0x5b (OPD of the table)", [atk.request(1), atk.body_ids[0] == p.def.opd_of(0x5b)], [true, true])
	th.check_eq("Pneuma pushed with hand flag 1", [atk.weapon_shots.size(), (atk.weapon_shots[0] as ShanoaWeaponShot).hand], [1, 1])
	var pushed: ShanoaWeaponShot = atk.weapon_shots[0]
	pushed.state = 2
	pushed.t = 0.12
	atk._slash_hits()
	var found: Node = test_stage.player_attacks.first_overlap(p, pushed.hit_rects()[0])
	th.check_eq("Weapon pass registers Pneuma under the caster on this stage", [found == pushed, pushed.caster == p, pushed.player_attacks == test_stage.player_attacks], [true, true, true])
	var base_power: float = pushed.power
	pushed.merged = true
	pushed.base_bright = 2.0
	atk._slash_hits()
	var target := PneumaTarget.new()
	target.position = pushed.position
	test_stage.static_enemies.append(target)
	atk._slash_hits()
	th.check_near("Pneuma delivers merged power once across repeated hit passes", target.received, base_power * 1.2, 0.0001)
	target.free()
	atk.stage = null
	test_stage.free()
	atk.cancel()
	for s in atk.weapon_shots:
		s.queue_free()
	atk.weapon_shots.clear()
	await _settle()
	# Lapiste: alpha +1500 /s, box live from alpha 127 (0.085 s) to the fall back through 127 (0.3 s + 0.183 s), gone after 0.3 s + 0.364 s
	var la := ShanoaWeaponShot.new()
	la.setup_shot(0x85, 1, 0, 10.0, Vector2(100, 200))
	world.add_child(la)
	la._physics_process(tick)
	th.check_eq("Lapiste frame 11 facing right, state 1", [la.state, la.spr.texture.resource_path.ends_with("011.png")], [1, true])
	for k in 3:
		la._physics_process(tick)
	th.check_eq("Lapiste: no box before alpha 127", la.hit_rects().size(), 0)
	for k in 3:
		la._physics_process(tick)
	var lr: Array = la.hit_rects()
	th.check_eq("Lapiste: box 68 x 26 live after 0.085 s", [lr.size(), (lr[0] as Rect2).size] if lr.size() > 0 else [0], [1, Vector2(68, 26)])
	la.on_hit(null)
	th.check_eq("Lapiste pierces", la.hit_rects().size(), 1)
	for k in 11:
		la._physics_process(tick)
	th.check_eq("Lapiste: still live at 0.3 s hold", la.hit_rects().size(), 1)
	for k in 12:
		la._physics_process(tick)
	th.check_eq("Lapiste: box off after the fall passes alpha 127 (about 0.48 s)", la.hit_rects().size(), 0)
	for k in 30:
		la._physics_process(tick)
	th.check_eq("Lapiste: removed (about 0.66 s)", la.dead, true)
	# Pneuma in the open: flies 250 px/s along (dir, 0.5), box from 0.1 s, state 4 after 0.8 s, gone at t > 1.0 more
	var pa := ShanoaWeaponShot.new()
	pa.setup_shot(0x86, 1, 0, 10.0, Vector2(100, 100))
	world.add_child(pa)
	pa._physics_process(tick)
	th.check_eq("Pneuma starts in flight state 1", pa.state, 1)
	for k in 5:
		pa._physics_process(tick)
	th.check_eq("Pneuma: no box before 0.1 s", pa.hit_rects().size(), 0)
	for k in 3:
		pa._physics_process(tick)
	th.check_eq("Pneuma: box 20 x 50 (PN-B1: x +-10 s, y -50 s .. 0) from 0.1 s", [pa.hit_rects().size(), (pa.hit_rects()[0] as Rect2).size] if pa.hit_rects().size() > 0 else [0], [1, Vector2(20, 50)])
	th.check_eq("Pneuma moves 250 px/s along (1, 0.5)", [absf(pa.position.x - 100.0 - 250.0 * 8.0 * tick) < 4.0, absf(pa.position.y - 100.0 - 125.0 * 8.0 * tick) < 4.0], [true, true])
	for k in 60:
		pa._physics_process(tick)
	th.check_eq("Pneuma: 0.8 s of flight ends in state 4, no box", [pa.state, pa.hit_rects().size()], [4, 0])
	for k in 70:
		pa._physics_process(tick)
	th.check_eq("Pneuma: removed after the state 4 timer", pa.dead, true)
	# first hit ends the flight; merged ends on the third
	var pb := ShanoaWeaponShot.new()
	pb.setup_shot(0x86, -1, 1, 10.0, Vector2(300, 100))
	world.add_child(pb)
	for k in 10:
		pb._physics_process(tick)
	pb.on_hit(null)
	pb._physics_process(tick)
	th.check_eq("Pneuma: first hit stops it (state 3, vel 0), moves left when facing left", [pb.state, pb.vel, pb.position.x < 300.0], [3, Vector2.ZERO, true])
	pb.queue_free()
	var pc := ShanoaWeaponShot.new()
	pc.setup_shot(0x86, 1, 0, 10.0, Vector2(400, 100))
	var pd := ShanoaWeaponShot.new()
	pd.setup_shot(0x86, 1, 1, 10.0, Vector2(410, 100))
	world.add_child(pc)
	world.add_child(pd)
	_pneuma_merge(pc, pd)
	pc.on_hit(null)
	pc.on_hit(null)
	th.check_eq("merged Pneuma survives two hits", pc.ended, false)
	pc.on_hit(null)
	th.check_eq("merged Pneuma ends on the third hit", pc.ended, true)
	pc.queue_free()
	pd.queue_free()
	# Pneuma on the floor: slides at min(2000 t^2, 250) then brakes after 0.64 s and ends at t = 1.0
	var pe := ShanoaWeaponShot.new()
	pe.setup_shot(0x86, 1, 0, 10.0, Vector2(100, 100))
	pe.is_solid = func(q: Vector2) -> bool: return q.y >= 130.0
	world.add_child(pe)
	for k in 20:
		pe._physics_process(tick)
	th.check_eq("Pneuma lands: slide state 2, origin rides 2 px below the surface (probe (0, +5) + d + 2)", [pe.state, pe.position.y], [2, 132.0])
	for k in 40:
		pe._physics_process(tick)
	th.check_eq("Pneuma slide: braking after 0.64 s", [pe.braking, pe.speed < 250.0], [true, true])
	for k in 20:
		pe._physics_process(tick)
	th.check_eq("Pneuma slide ends at t > 1.0 (state 3 then 4)", pe.state >= 3, true)
	pe.queue_free()
	# flight -> floor contact only when the origin itself enters the floor (0x823c2d80 at pos)
	var pf := ShanoaWeaponShot.new()
	pf.setup_shot(0x86, 1, 0, 10.0, Vector2(100, 100))
	pf.is_solid = func(q: Vector2) -> bool: return q.y >= 120.0
	world.add_child(pf)
	for k in 8:   # origin at about 116.7: the old +15 bottom probe would have landed already
		pf._physics_process(tick)
	th.check_eq("Pneuma: still flying with the origin 3 px above the floor", pf.state, 1)
	for k in 3:
		pf._physics_process(tick)
	th.check_eq("Pneuma: lands once the origin is in the floor", [pf.state, pf.position.y], [2, 122.0])
	pf.queue_free()
	# slide wall probe: (+10, -15) only, not mirrored by dir
	var wall_r := func(q: Vector2) -> bool: return q.y >= 130.0 or q.x >= 160.0
	var pg := ShanoaWeaponShot.new()
	pg.setup_shot(0x86, 1, 0, 10.0, Vector2(100, 120))
	pg.is_solid = wall_r
	world.add_child(pg)
	for k in 30:
		pg._physics_process(tick)
	th.check_eq("Pneuma facing right stops at a wall 10 px ahead of its origin", [pg.state >= 3, pg.position.x < 155.0], [true, true])
	pg.queue_free()
	var ph := ShanoaWeaponShot.new()
	ph.setup_shot(0x86, -1, 0, 10.0, Vector2(200, 120))
	ph.is_solid = func(q: Vector2) -> bool: return q.y >= 130.0 or q.x <= 170.0
	ph.set_feet(Vector2(200, 127))   # PN-P1: a ground cast from the owner feet
	world.add_child(ph)
	for k in 20:
		ph._physics_process(tick)
	th.check_eq("Pneuma facing left: a mirrored probe would be in the wall, the slide goes on (0x823c2468 never ends it)", [ph.state, ph.position.x < 180.0], [2, true])
	ph.queue_free()
	# Lapiste follow offset (0x8253abc0): (-10 dir, -12 when facing flag == hand flag, else -7); frame 11 in the same case
	var lo := []
	for c in [[1, 0], [1, 1], [-1, 0], [-1, 1]]:
		var lx := ShanoaWeaponShot.new()
		lx.setup_shot(0x85, c[0], c[1], 10.0, Vector2.ZERO)
		world.add_child(lx)
		lo.append([lx.lapiste_offset(), lx.spr.texture.resource_path.get_file()])
		lx.queue_free()
	th.check_eq("Lapiste offsets / frames: X right, Y right, X left, Y left", lo, [[Vector2(-10, -12), "011.png"], [Vector2(-10, -7), "012.png"], [Vector2(10, -7), "012.png"], [Vector2(10, -12), "011.png"]])

## Register both shapes together, as the weapon hit pass does before either shot moves.
func _register_pair(a: ShanoaWeaponShot, b: ShanoaWeaponShot, blocker: Node = null) -> void:
	var attacks := HitCheck.PlayerAttacks.new()
	a.player_attacks = attacks
	b.player_attacks = attacks
	var regions: Array = a.hit_rects()
	attacks.register(a, regions)
	if blocker != null:
		attacks.register(blocker, regions)
	attacks.register(b, b.hit_rects())

func _pneuma_merge(a: ShanoaWeaponShot, b: ShanoaWeaponShot) -> void:
	a.caster = p
	b.caster = p
	a.state = 2
	b.state = 1
	a.t = 0.14
	b.t = 0.09
	_register_pair(a, b)
	a._merge_check()
	th.check_eq("Pneuma ignores a partner without a live region", a.merged, false)
	b.t = 0.1
	b.position = a.position + Vector2(21, 0)
	_register_pair(a, b)
	a._merge_check()
	th.check_eq("Pneuma boxes miss at 21 px across", a.merged, false)
	b.position = a.position + Vector2(0, 50)
	_register_pair(a, b, p)
	a._merge_check()
	th.check_eq("An intervening player attack stops the merge query", a.merged, false)
	_register_pair(a, b)
	b.caster = p.get_parent() as Node2D
	a._merge_check()
	th.check_eq("Another player's Pneuma cannot merge", a.merged, false)
	b.caster = p
	b.hand = a.hand
	a._merge_check()
	th.check_eq("Same-hand Pneumas cannot merge", a.merged, false)
	b.hand = 1
	a.t = 0.15
	a._merge_check()
	th.check_eq("Pneuma merge window excludes 0.15 s", a.merged, false)
	a.t = 0.14
	b.position.x += 100.0
	a.is_solid = func(q: Vector2) -> bool: return q.y >= 98.0
	a._physics_process(1.0 / 60.0)
	th.check_eq("Pneuma merge uses the cached vertical edge and pre-step timer, only boosts the sliding caller", [a.merged, b.merged, a.base_bright, snappedf(a.hit_power(), 0.001)], [true, false, 2.0, 12.0])
	b._merge_check()
	th.check_eq("Flying Pneuma cannot initiate a merge", b.merged, false)
	b.state = 2
	b.t = 0.15
	b._merge_check()
	th.check_eq("A merged partner bypasses the time limit", [b.merged, b.base_bright], [true, 2.0])

func _lvl_after(points: int) -> int:
	var s := SaveData.new()
	s.acquire(2061, 1)
	s.add_glyph_points(6, 2061, points)
	return s.glyph_level(6, 2061)

func _settle() -> void:
	if atk != null:
		atk.cancel()
	var k := 0
	while not p.on_ground and k < 300:
		await physics_frame
		k += 1
	for i in 5:
		await physics_frame
	p.land = 0
	await physics_frame

