# Headless test: godot --headless --path godot --script res://tests/characters/yoko_test.gd   (--fixed-fps 60 for sprite timing)
# Roadmap M2/18: Yoko (docs/YOKO.md): registry, lobby row, kit parts, data (anim map, body rect, start gear, spirit table), the Belnades Staff swings (anims, recovery,
# hit boxes from her own frames, no Y hand) and the spirit casts (cost, damage, anim by row, push at the Enter, air allowed).
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player
var atk: YokoAttack
var spells: YokoSpells
var save: SaveData

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	# --- registry, def, lobby
	th.check_eq("registry has Yoko (8)", CharacterRegistry.has(8), true)
	var kit := CharacterRegistry.kit(8)
	th.check_eq("kit: YokoKit, char 8", [kit is YokoKit, kit.char_id], [true, 8])
	var def: CharacterDef = kit.player_def()
	th.check_eq("def: key, stats STR 4 INT 8 CON 4 MND 6 LCK 5", [def.key, def.str_stat, def.int_stat, def.con, def.mnd, def.lck], ["Yoko", 4.0, 8.0, 4.0, 6.0, 5.0])
	th.check_eq("def: body rect -4,-40,4,-1 / crouch -4,-16,4,-1, slot bits 0x4ffc", [def.body_box, def.low_box, def.slot_bits], [Rect2(-4, -40, 8, 39), Rect2(-4, -16, 8, 15), 0x4ffc])
	th.check_eq("anim map: staff 0x49/0x4a/0x4b -> OPD 14/16/18, recoveries 0x4d/0x4e -> 15/17",
		[0x49, 0x4a, 0x4b, 0x4d, 0x4e].map(func(i): return def.opd_of(i)), [14, 16, 18, 15, 17])
	th.check_eq("anim map: spirits 0xef/0xde/0xdf -> OPD 23/24/25", [0xef, 0xde, 0xdf].map(func(i): return def.opd_of(i)), [23, 24, 25])
	th.check_eq("start gear: Belnades Staff, Casual Clothes, Holy Flames / Lightning / Flames / Blue Splash", ItemCatalog.START_EQUIPMENT.get("Yoko", {}),
		{0: 164, 3: 747, 8: 2161, 9: 2163, 10: 2161, 11: 2162})
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	lob._enter(SoloLobby.Mode.CHARS)
	var row := -1
	for i in SoloLobby.CHARACTERS.size():
		if SoloLobby.CHARACTERS[i].id == 8:
			row = i
	th.check_eq("lobby: Yoko row present, playable and enabled", [row >= 0, row >= 0 and lob.list.is_enabled(row)], [true, true])
	lob.queue_free()
	# --- spirit table (spiritset)
	th.check_eq("spirit rows: cost o24 8 / 12 / 15", [2161, 2162, 2163].map(func(i): return YokoSpells.cost_of(i)), [8.0, 12.0, 15.0])
	th.check_eq("spirit rows: ATK o1c/o1e 10/80, 9/72, 8/64", [2161, 2162, 2163].map(func(i): var r := YokoSpells.spirit(i); return [int(r.o1c), int(r.o1e)]), [[10, 80], [9, 72], [8, 64]])
	th.check_eq("spirit rows: re-hit o28 10 / 1 / 14 frames", [2161, 2162, 2163].map(func(i): return int(YokoSpells.spirit(i).o28)), [10, 1, 14])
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
	atk = p.attack as YokoAttack
	spells = p.soul as YokoSpells
	spells.world = world
	th.check_eq("kit parts: YokoAttack, YokoSpells, no RB skill", [atk != null, spells != null, p.skill == null], [true, true, true])
	th.check_eq("HUD portrait: g_face07 (character id - 1)", p.face_id, 7)
	th.check_eq("start weapon Belnades Staff: row 113, ATK 1..60, no weapon sprite", [atk.weapon_row, atk.atk_min, atk.atk_max, atk.weapon_dir], [113, 1.0, 60.0, ""])
	th.check_eq("staff re-hit 28 frames", snappedf(atk.rehit_time, 0.0001), snappedf(28.0 / 59.94, 0.0001))
	th.check_eq("spirit slots: B Holy Flames, Up Lightning, Side Flames, Down Blue Splash", spells.spells, [2161, 2163, 2161, 2162])
	# --- staff swing
	atk.cooldowns = [0.0, 0.0]
	th.check_eq("X swing accepted", atk.request(0), true)
	th.check_eq("stand: body OPD 14, recovery 15", [atk.body_ids[0], atk.recovery_ids[0]], [14, 15])
	var hit_box := false
	var early_box := false
	for i in 60:
		if atk.tick < 11.0 and not atk.boxes().is_empty():
			early_box = true
		if not atk.boxes().is_empty():
			hit_box = true
		await physics_frame
	th.check_eq("the staff attack box is OPD box 1 of the swing frames, wind-up frames included (t 2: -12,-60 20x20 above the head)", [hit_box, early_box], [true, true])
	atk.cancel()
	await _settle()
	th.check_eq("Y press does nothing (hand 2 is disabled)", atk.request(1), false)
	p.script_in = Vector3(0, 0, 1)
	for i in 4:
		await physics_frame
	atk.cooldowns = [0.0, 0.0]
	atk.request(0)
	th.check_eq("crouch: body OPD 16, recovery 17", [atk.body_ids[1], atk.recovery_ids[1]], [16, 17])
	atk.cancel()
	p.script_in = Vector3.ZERO
	await _settle()
	var pw := 1.0 + (1.0 / 64.0 + 0.25) * 4.0
	th.check_eq("staff ATK = w + (w/64 + 0.25) x STR 4 (w = 1)", snappedf(atk.power(), 0.001), snappedf(pw, 0.001))
	# --- spirit casts
	p.mp = 100.0
	th.check_eq("Holy Flames level 1 damage: 10 + (10/64 + 0.25) x INT 8", snappedf(spells.spell_damage(2161), 0.001), snappedf(10.0 + (10.0 / 64.0 + 0.25) * 8.0, 0.001))
	save.set_count(2162, 1)
	save.add_use_points(8, 2162, 99999)   # level 9 by the use counter (SPL-1)
	var d9 := 9.0 + (72.0 - 9.0) * 0.125 * 8.0
	th.check_eq("Blue Splash level 9 damage: type 8", snappedf(spells.spell_damage(2162), 0.001), snappedf(d9 + (d9 / 64.0 + 0.25) * 8.0, 0.001))
	SePlayer.played.clear()
	th.check_eq("B cast accepted, 8 MP paid, pose OPD 23, pushed at the Enter", [spells.request(YokoSpells.SLOT_B), p.mp, spells.cast_opd, spells.shots.size()], [true, 92.0, 23, 1])
	th.check_eq("PS3-characters-1: Holy Flames cast voice (row 0)", SePlayer.played.count("VX_YOK_WAZA11"), 1)
	th.check_eq("Holy Flames re-hit from o28 (10 frames)", snappedf(YokoSpells.rehit_of(2161), 0.0001), snappedf(10.0 / 59.94, 0.0001))
	_clear_shots()
	await _settle()
	p.mp = 100.0
	SePlayer.played.clear()
	th.check_eq("Down+B Blue Splash: 12 MP, pose OPD 24", [spells.request(YokoSpells.SLOT_DOWN), p.mp, spells.cast_opd], [true, 88.0, 24])
	th.check_eq("PS3-characters-1: Blue Splash cast voice (row 1)", SePlayer.played.count("VX_YOK_WAZA12"), 1)
	_clear_shots()
	await _settle()
	p.mp = 100.0
	SePlayer.played.clear()
	th.check_eq("Up+B Holy Lightning: 15 MP, pose OPD 25", [spells.request(YokoSpells.SLOT_UP), p.mp, spells.cast_opd], [true, 85.0, 25])
	th.check_eq("PS3-characters-1: Holy Lightning cast voice (row 2)", SePlayer.played.count("VX_YOK_WAZA13"), 1)
	_clear_shots()
	await _settle()
	# --- spirit objects (YOKO.md 3a)
	th.check_eq("blade counts by level byte 0..8", [0, 1, 2, 3, 4, 5, 6, 7, 8].map(func(t): return YokoShot.blade_count(t)), [4, 4, 5, 5, 6, 6, 7, 7, 7])
	th.check_eq("bolt counts by level byte 0..8", [0, 1, 2, 3, 4, 5, 6, 7, 8].map(func(t): return YokoShot.bolt_count(t)), [2, 2, 3, 4, 5, 5, 5, 5, 5])
	var fl := YokoShot.new()
	fl.setup_spirit(0, 1, 10.0, Vector2(100, 100))
	root.add_child(fl)
	th.check_eq("Holy Flames starts at body centre + (0, 22), no box in the first 21 ticks", [fl.position, fl.hit_rects().size()], [Vector2(100, 122), 0])
	var owner_pos := [Vector2(100, 100)]
	fl.follow = func(): return owner_pos[0]
	owner_pos[0] = Vector2(110, 100)
	fl._flame_step(1.0 / 60.0)
	th.check_eq("Holy Flames follows the caster with a 1-tick lag (MEASURED)", fl.position, Vector2(100, 122))
	fl._flame_step(1.0 / 60.0)
	th.check_eq("... and catches up one tick later", fl.position, Vector2(110, 122))
	fl.follow = Callable()
	fl.position = Vector2(100, 122)
	fl.age = 22.0 / 60.0
	var fr: Array = fl.hit_rects()
	th.check_eq("Holy Flames tick 22 (OPD frame 8): two boxes, 40x44 at (8, -60) and the second 5 px ahead", [fr.size(), fr[0], fr[1]], [2, Rect2(108, 62, 40, 44), Rect2(113, 62, 40, 44)])
	fl.age = 45.0 / 60.0
	th.check_eq("Holy Flames last step (frame 0) has no box; the anim is 49 ticks", [fl.hit_rects().size(), fl._anim_len(fl.sf_fire)], [0, 49.0])
	fl.queue_free()
	var angs := []
	for i in 4:
		var b := YokoShot.new()
		b.setup_spirit(1, 1, 5.0, Vector2.ZERO, 4, i)
		angs.append([snappedf(rad_to_deg(b.theta), 0.1), b.rank])
	th.check_eq("Blue Splash n=4 right: angles 120 / 60 / 180 / 0, ranks 2 / 1 / 3 / 0 (flag +0x17c = 0, table forward; MEASURED yoko_blue2: 0 / 60 / 120 / 180 deg)", angs, [[120.0, 2], [60.0, 1], [180.0, 3], [0.0, 0]])
	var angl := []
	for i in 4:
		var b := YokoShot.new()
		b.setup_spirit(1, -1, 5.0, Vector2.ZERO, 4, i)
		angl.append([snappedf(rad_to_deg(b.theta), 0.1), b.rank])
	th.check_eq("Blue Splash n=4 left: same angles, ranks 1 / 2 / 0 / 3 (flag +0x17c = 1, table reversed; MEASURED yoko_blue / yoko_blue2: 180 / 120 / 60 / 0 deg)", angl, [[120.0, 1], [60.0, 2], [180.0, 0], [0.0, 3]])
	var hl := YokoShot.new()
	hl.setup_spirit(1, -1, 5.0, Vector2.ZERO, 4, 2)
	hl.follow = func() -> Vector2: return Vector2(430.38, 2331.5)
	hl.add_child(Node2D.new())
	hl.get_child(-1).name = "Axis"
	hl._ice_step(0.0)
	th.check_eq("Blue Splash left cast: anchor + 7 in x, not mirrored (MEASURED yoko_blue2: 180 deg blade at 387.38 for centre 430.38)", snappedf(hl._ring_pos().x, 0.01), 387.38)
	hl.free()
	var far := _Stub.new(Vector2(200, 0))
	var near := _Stub.new(Vector2(0, -60))
	var pk := YokoShot.new()
	pk.setup_spirit(2, 1, 5.0, Vector2.ZERO, 2, 0)
	pk.position = Vector2.ZERO
	pk.targets_fn = func(): return [far, near]
	th.check_eq("Holy Lightning picks the nearest living enemy inside 256 px (expanding-radius list 0x82533fa0)", _found(pk), near)
	far.position = Vector2(400, 0)
	near.hp = 0.0
	th.check_eq("... none when the near one is dead and the other is beyond 256 px", _found(pk), null)
	var hv := YokoShot.new()
	hv.setup_spirit(1, 1, 5.0, Vector2(698.45, 2331.5), 4, 1)
	hv.anchor += Vector2(YokoShot.ICE_DX, 0.0)
	th.check_eq("Blue Splash hover pos of the 60 deg blade (MEASURED 730.45, 2288.2 for body centre 698.45, 2331.5)", [absf(hv._ring_pos().x - 730.45) < 0.1, absf(hv._ring_pos().y - 2288.2) < 0.1], [true, true])
	hv.state = 4
	hv.vel = Vector2(100, -170)
	hv._ice_hit()
	th.check_eq("Blue Splash ceiling hit: bounce (-100, +100); horizontal right blade (-100, +100), left blade (+100, -100) (MEASURED)", [hv.vel, _bounce_blade(3), _bounce_blade(2), _bounce_blade(0)], [Vector2(-100, 100), Vector2(-100, 100), Vector2(100, -100), Vector2(100, 100)])
	var bl := YokoShot.new()
	bl.setup_spirit(1, 1, 5.0, Vector2.ZERO, 5, 0)
	th.check_eq("Blue Splash n=5 index 0 points straight up (90 deg)", snappedf(rad_to_deg(bl.theta), 0.1), 90.0)
	var bt := []
	for i in 5:
		var b2 := YokoShot.new()
		b2.setup_spirit(2, 1, 5.0, Vector2.ZERO, 5, i)
		bt.append(snappedf(rad_to_deg(b2.theta), 0.1))
	th.check_eq("Holy Lightning n=5 right: fan 0 / -30 / 30 / -60 / 60 deg", bt, [0.0, -30.0, 30.0, -60.0, 60.0])
	var sb := YokoShot.new()
	sb.setup_spirit(1, 1, 5.0, Vector2(0, 0), 4, 3)   # rank 3 blade of four facing right: angle 0 (right)
	root.add_child(sb)
	var launched := -1
	for k in 200:
		sb._physics_process(1.0 / 60.0)
		if sb.state == 4 and launched < 0:
			launched = k
	th.check_eq("Blue Splash launches together at 0.14 n + 0.1 s (about tick 40), flies right, 3 squares in flight", [absi(launched - 40) <= 3, sb.position.x > 300.0, sb.state], [true, true, 6])
	sb.queue_free()
	var tg := YokoShot.new()
	tg.setup_spirit(2, 1, 5.0, Vector2(0, 0), 2, 0)
	root.add_child(tg)
	var seen := [0, 0]
	for k in 90:
		tg._physics_process(1.0 / 60.0)
		if tg.visible and seen[0] == 0:
			seen[0] = k
		if tg.state == 2 and not tg.hit_rects().is_empty():
			seen[1] = 1
	th.check_eq("Holy Lightning bolt appears after 0.4 s (tick 24), 16 x 16 box while flying", [absi(seen[0] - 24) <= 2, seen[1]], [true, 1])
	tg.queue_free()
	# yoko_bolt2 (2026-10-29, MEASURED): facing left both bolts spawn at body centre + (-20, -12) and fly 150 / 210 deg; facing right with one enemy (fit target
	# (612, 2356)) bolt 1 (-30 deg) turns to -12.4 deg and freezes at 1.1 s, bolt 0 (+30) to -21.1 deg (log RMS of the code rule: 1.6 / 2.3 px)
	var lb := []
	for i in 2:
		var b := YokoShot.new()
		b.setup_spirit(2, -1, 5.0, Vector2(419.79, 2332.0), 2, i)
		lb.append([b.position, snappedf(fposmod(rad_to_deg(b.theta), 360.0), 0.1)])
		b.free()
	th.check_eq("Holy Lightning facing left: spawn centre + (-20, -12), angles 210 / 150 (bolt 0 / 1)", [lb[0][0].is_equal_approx(Vector2(399.79, 2320)), lb.map(func(x): return x[1])], [true, [210.0, 150.0]])
	var en := _Stub.new(Vector2(612, 2356))
	root.add_child(en)
	var heads := []
	for i in 2:
		var hb := YokoShot.new()
		hb.setup_spirit(2, 1, 5.0, Vector2(442.34, 2332.0), 2, i)
		hb.targets_fn = func(): return [en]
		root.add_child(hb)
		for k in 24 + 80:
			hb._physics_process(1.0 / 60.0)
		heads.append(snappedf(rad_to_deg(hb.theta), 0.1))
		hb.queue_free()
	th.check_eq("Holy Lightning homing replay of yoko_bolt2 cast 2: frozen headings -21.1 / -12.4 deg (+-3.5: the rule gives -18.6 / -11.8 against the fitted target)", [absf(heads[0] + 21.1) <= 3.5, absf(heads[1] + 12.4) <= 1.5], [true, true])
	en.queue_free()
	p.mp = 5.0
	th.check_eq("B cast refused with MP 5 < 8", spells.request(YokoSpells.SLOT_B), false)
	# air: all three spirits can be cast
	p.mp = 100.0
	p.on_ground = false
	th.check_eq("air cast of Holy Lightning accepted", [spells.request(YokoSpells.SLOT_UP), spells.cast_air], [true, true])
	_clear_shots()
	th.finish()

func _found(b: YokoShot) -> Node2D:
	b._search()
	return b.target

# Bounce of blade i of four (0 = 120, 2 = 180, 3 = 0 deg) flying at its real velocity.
func _bounce_blade(i: int) -> Vector2:
	var b := YokoShot.new()
	b.setup_spirit(1, 1, 5.0, Vector2.ZERO, 4, i)
	b.state = 4
	b.vel = b._ice_dir() * 900.0
	b._ice_hit()
	var v := b.vel
	b.free()
	return v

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

class _Stub extends Node2D:
	var removed := false
	var hp := 10.0
	func _init(at: Vector2) -> void:
		position = at
	func hurt_boxes() -> Array:
		return [Rect2(position - Vector2(4, 4), Vector2(8, 8))]
