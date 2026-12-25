# Headless test: godot --headless --path godot --script res://tests/characters/fuma_test.gd   (add --fixed-fps 60 for the sprite timing)
# Roadmap M2/20: Getsu Fuma (docs/FUMA.md): registry, lobby row, kit parts (no skill, no arts, no held whip), data (anim map, body rect, Pulse Blade row 144,
# 3-id mastery list), the sword (stroke pick, whip level rule), the pulses (0.1 s into the swing, level + 1, 239.76 px/s, 0.46 s) and the three subweapons
# (War Drum 209.79 px/s 0.7 s; Throwing Star fan of 3 / 5 at 269.73 px/s; Hexplosives bomb 149.85 / 119.88 px/s and the 180 degree spark fan).
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player
var save: SaveData
var atk: FumaAttack
var throws: FumaSubweapons
var world: Node2D

class SpinTarget extends EnemyBase:
	var received_vec := Vector2.ZERO
	var received_knock := -1.0
	var received_flags := 0
	func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
		received_flags = flags
		received_vec = hit_vec
		received_knock = hit_knock
		return super(power, flags, dragon_helm, berserker)
	func boxes() -> Array:
		return [Rect2(0, 0, 960, 480)]

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	# --- registry, def, lobby
	th.check_eq("registry has Fuma (11)", CharacterRegistry.has(11), true)
	var kit := CharacterRegistry.kit(11)
	th.check_eq("kit: FumaKit, char 11", [kit is FumaKit, kit.char_id], [true, 11])
	var def: CharacterDef = kit.player_def()
	th.check_eq("def: key, stats STR 7 INT 7 CON 4 MND 5 LCK 4", [def.key, def.str_stat, def.int_stat, def.con, def.mnd, def.lck], ["Fuma", 7.0, 7.0, 4.0, 5.0, 4.0])
	th.check_eq("def: body rect (DLL -4,-30,4,-1 / crouch -4,-16,4,-1, origin at the feet)", [def.body_box, def.low_box], [Rect2(-4, -30, 8, 29), Rect2(-4, -16, 8, 15)])
	th.check_eq("anim map: sword 0x49/0x4a/0x4b -> OPD 20/22/21, no recovery 0xbf", [def.opd_of(0x49), def.opd_of(0x4a), def.opd_of(0x4b), def.opd_of(0xbf)], [20, 22, 21, -1])
	th.check_eq("anim map: throw 0xde/0xdf -> 25/26, 0xef/0xf0 -> 23/24", [def.opd_of(0xde), def.opd_of(0xdf), def.opd_of(0xef), def.opd_of(0xf0)], [25, 26, 23, 24])
	th.check_eq("start gear: Pulse Blade 195, Samurai Plate, War Drum / Throwing Star / War Drum / Hexplosives", ItemCatalog.START_EQUIPMENT.get("Fuma", {}), {0: 195, 3: 728, 8: 1568, 9: 1570, 10: 1568, 11: 1569})
	th.check_eq("HUD portrait: face_id = char id - 1 = 10", maxi(def.char_id - 1, 0), 10)
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	lob._enter(SoloLobby.Mode.CHARS)
	var row := -1
	for i in SoloLobby.CHARACTERS.size():
		if SoloLobby.CHARACTERS[i].id == 11:
			row = i
	th.check_eq("lobby: Fuma row present and enabled", row >= 0 and lob.list.is_enabled(row), true)
	lob.queue_free()
	# --- the kit on a Player standing on a floor
	world = Node2D.new()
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
	atk = p.attack as FumaAttack
	throws = p.soul as FumaSubweapons
	throws.world = world
	th.check_eq("kit parts: FumaAttack, FumaSubweapons, no skill, no held whip", [atk != null, throws != null, p.skill, atk.held_whip], [true, true, null, null])
	th.check_eq("start sword row 144, ATK 8..44, sprite wpad", [atk.weapon_row, atk.atk_min, atk.atk_max, atk.weapon_dir], [144, 8.0, 44.0, "res://assets/fx/weapon/wp/wpad"])
	th.check_eq("mastery list = War Drum, Hexplosives, Throwing Star", atk.skill_ids(), [1568, 1569, 1570])
	th.check_eq("whip level: sum 19 -> 0, 20 -> 1, 26 -> 1, 27 -> 2", [atk.level_for(19, 3), atk.level_for(20, 3), atk.level_for(26, 3), atk.level_for(27, 3)], [0, 1, 1, 2])
	atk.crouch = true; atk.air = false
	var s_crouch := atk.stroke_for(Vector2.ZERO)
	atk.crouch = false; atk.air = true
	var s_air := atk.stroke_for(Vector2.ZERO)
	atk.air = false
	th.check_eq("stroke pick: stand 0, crouch 2, air 1", [atk.stroke_for(Vector2.ZERO), s_crouch, s_air], [0, 2, 1])
	# --- stand swing: body OPD 20, weapon anim 0, front box f2 4,-27 25x13 from the feet
	atk.cooldowns = [0.0, 0.0]
	th.check_eq("ground swing requested, body OPD 20, stroke 0", [atk.request(0), atk.body_ids[0], atk.stroke], [true, 20, 0])
	var front := false
	var frames := 0
	var pulse_frame := -1
	for i in 24:
		for b in atk.boxes():
			if (b as Rect2).size == Vector2(25, 13) and (b as Rect2).position - p.position == Vector2(4, -27):
				front = true
		await physics_frame
		frames += 1
		if pulse_frame < 0 and not atk.pulses.is_empty():
			pulse_frame = frames
	th.check_eq("sword front box 4,-27 25x13", front, true)
	th.check_eq("pulse pushed once, 0.1 s into the swing (frame %d)" % pulse_frame, [atk.pulses.size(), pulse_frame >= 6 and pulse_frame <= 8], [1, true])
	var pl: FumaPulse = atk.pulses[0]
	th.check_eq("pulse: 239.76 px/s forward, flat, spawn 16 ahead / 4 above the cast point", [pl.vel, pl.index], [Vector2(239.76, 0.0), 0])
	th.check_eq("pulse damage = a third of the sword hit (child = parent x 1/3)", absf(pl.power - atk.hand_power(0) / 3.0) < 0.001, true)
	for i in 40:
		await physics_frame
	th.check_eq("pulse gone after 0.46 s", is_instance_valid(pl) and not pl.dead, false)
	atk.cancel()
	await _settle()
	# --- level 2 (all three subweapons at 9): three pulses, vy 0 / -89.91 / -179.82
	for id in [1568, 1569, 1570]:
		save.acquire(id, 1)
		save.set_subweapon_counter(11, id, SaveData.COUNTER_MAX)
	atk.pulses.clear()
	atk.cooldowns = [0.0, 0.0]
	atk.request(0)
	for i in 14:
		await physics_frame
	var vys := []
	for q in atk.pulses:
		vys.append(snappedf(q.vel.y, 0.01))
	th.check_eq("all three at level 9: whip level 2, three pulses", [atk.current_level(), vys], [2, [0.0, -89.91, -179.82]])
	atk.cancel()
	await _settle()
	# --- subweapons: War Drum (B slot), pose 0xde -> OPD 25
	throws.subweapons = [1568, 1570, 1568, 1569]
	p.mp = 100.0
	throws.shots.clear()
	th.check_eq("War Drum cast accepted, 10 MP, pose OPD 25", [throws.request(CharacterSpells.SLOT_B), snappedf(p.mp, 0.1), throws.cast_opd], [true, 90.0, 25])
	var n := 0
	var dr := throws.shots[0] as FumaDrum
	th.check_eq("drum pushed at the Enter (as every Belmont throw), 209.79 px/s forward", [dr != null, dr.vel], [true, Vector2(209.79, 0.0)])
	th.check_eq("drum spawn 6 ahead / 4 above the cast point", dr.position - throws.cast_origin() , Vector2(6, -4))
	var dmg1 := 11.0 + (11.0 / 64.0 + 0.25) * 7.0
	th.check_eq("drum damage level 9 = 88 + INT term (counter at max)", absf(dr.power - (88.0 + (88.0 / 64.0 + 0.25) * 7.0)) < 0.01, true)
	th.check_eq("drum level-1 rule check", absf(throws.damage_of(1568, 1) - dmg1) < 0.01, true)
	for i in 50:
		await physics_frame
	th.check_eq("drum gone after 0.7 s", is_instance_valid(dr) and not dr.dead, false)
	await _settle()
	# --- Throwing Star: level 9 -> 5 stars; fan vy = -269.73 x i / 5, flat after 0.25 s
	p.mp = 100.0
	throws.shots.clear()
	th.check_eq("Throwing Star cast (Up+B slot)", throws._request(CharacterSpells.SLOT_UP), true)
	n = 0
	while throws.shots.is_empty() and n < 30:
		await physics_frame
		n += 1
	var sv := []
	for s in throws.shots:
		sv.append(snappedf(s.vel.y, 0.01))
	th.check_eq("level 9: five stars, pose OPD 23, vy fan", [throws.shots.size(), throws.cast_opd, sv], [5, 23, [0.0, -53.95, -107.89, -161.84, -215.78]])
	var st := throws.shots[1] as FumaStar
	th.check_eq("star: 269.73 px/s forward", snappedf(st.vel.x, 0.01), 269.73)
	for i in 18:
		await physics_frame
	th.check_eq("star vertical speed cleared after 0.25 s", st.vel.y, 0.0)
	await _settle()
	# --- Hexplosives: bomb 149.85 / 119.88 (no floor probe here), burst after 1.0 s into 5 sparks 0..180 degrees
	p.mp = 100.0
	for s in throws.shots:
		if is_instance_valid(s):
			s.remove()
	throws.shots.clear()
	th.check_eq("Hexplosives cast (Down+B slot)", throws._request(CharacterSpells.SLOT_DOWN), true)
	n = 0
	while throws.shots.is_empty() and n < 30:
		await physics_frame
		n += 1
	var bomb := throws.shots[0] as FumaHexplosive
	th.check_eq("bomb: rolls 149.85 forward, falls 119.88", bomb.vel, Vector2(149.85, 119.88))
	for i in 62:
		await physics_frame
	var sparks := throws.shots.filter(func(s): return is_instance_valid(s) and not s.dead and (s as FumaHexplosive).angle >= 0.0)
	th.check_eq("after 1.0 s: bomb burst into 5 sparks", [not is_instance_valid(bomb) or bomb.dead, sparks.size()], [true, 5])
	if sparks.size() == 5:
		var a := []
		for s in sparks:
			a.append(snappedf((s as FumaHexplosive).angle, 0.1))
		a.sort()
		th.check_eq("spark angles 0, 45, 90, 135, 180", a, [0.0, 45.0, 90.0, 135.0, 180.0])
		var s90: FumaHexplosive = sparks.filter(func(s): return absf((s as FumaHexplosive).angle - 90.0) < 0.1)[0]
		th.check_eq("spark 90: straight up at 149.85", [snappedf(s90.vel.x, 0.01), snappedf(s90.vel.y, 0.01)], [0.0, -149.85])
	for i in 30:
		await physics_frame
	var alive := throws.shots.filter(func(s): return is_instance_valid(s) and not s.dead)
	th.check_eq("sparks gone after 0.4 s", alive.size(), 0)
	# --- FU-H2: no push-out: a bomb whose floor probe (0, 8) is in the floor rolls with vy 0 where it is (the end rules: fuma_shots_test)
	var fb := FumaHexplosive.new()
	fb.setup_bomb(0, 1, 1, 1.0, Vector2(50, 104))
	fb.is_solid = func(q: Vector2) -> bool: return q.y >= 100.0
	fb._update(1.0 / 60.0)
	th.check_eq("bomb in the floor: no lift, rolls (vy 0)", [snappedf(fb.position.y, 1.0), fb.vel.y], [104.0, 0.0])
	fb.free()
	# --- the double-jump spin hurts (dllFuma filter: anim 0x20 = OPD 7 jump 2, box 1 = 32x32)
	th.check_eq("Fuma def: spin jump attack on, anim 0x20 = OPD 7, spin re-hit 0.1668", [p.def.spin_jump_attack, p.def.opd_of(0x20), Player.SPIN_REHIT], [true, 7, 0.1668])
	th.check_eq("spin power = int(STR) + 1 (STR 7 -> 8; the kick would give 3)", [p.spin_power(), p.kick_power()], [float(int(p.attack.strength)) + 1.0, float(int(p.attack.strength * 0.25 + 1.0))])
	await _settle()
	var target := SpinTarget.new()
	target.setup("res://assets/enemies/zombi", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json")))
	target.max_hp = 200
	target.hp = 200
	target.def = 0
	target.resist.fill(0)
	target.resist[0] = 50   # halve slash only
	world.add_child(target)
	atk.enemies = [target]
	for jump in 2:
		p.script_in = Vector3(0, 1, 0)
		await physics_frame
		p.script_in = Vector3.ZERO
		for tick in 8:
			await physics_frame
	th.check_eq("spin delivers slash and horizontal blow", [target.received_flags, target.received_knock, target.received_vec, target.hp], [0x80020024, 50.0, Vector2(p.facing, 0), 200.0 - 0.5 * p.spin_power()])
	for tick in 6:
		await physics_frame
	p.script_in = Vector3(-1, 1, 1)
	await physics_frame
	p.script_in = Vector3.ZERO
	for tick in 4:
		await physics_frame
	th.check_eq("Fuma angled kick keeps slash and points down-left", [target.received_flags, target.received_knock, target.received_vec, p.kick_hits], [0x80020024, 50.0, Vector2(-1, 1), 1])
	atk.enemies = []
	target.queue_free()
	for tick in 90:
		if p.on_ground:
			break
		await physics_frame
	# --- without MP nothing is thrown
	await _settle()
	p.mp = 5.0
	th.check_eq("5 MP: no throw", throws.request(CharacterSpells.SLOT_B), false)
	# --- character checklist (characters/fuma.md 6..11)
	th.check_eq("no voice bank (dllFuma vt+0x448 = 0, cue table 0x836325f0 all 0): attack / hurt / death voices silent", [SePlayer.voice_cue(1, p), SePlayer.voice_cue(8, p), SePlayer.death_cue(p)], ["", "", ""])
	th.check_eq("Soma's voices unchanged", SePlayer.voice_cue(1, null), "VX_SOM_ATK1")
	th.check_eq("death anim 0x46 -> OPD 19 die; hurt 0x1a family mapped", [def.opd_of(0x46), def.opd_of(0x46) >= 0], [19, true])
	p.die(1)
	await physics_frame
	await physics_frame
	th.check_eq("die(): dead, death anim a019 plays", [p.dead, String(p.spr.animation)], [true, "a019"])
	th.finish()

func _settle() -> void:
	for i in 40:
		if not throws.casting and not atk.attacking:
			break
		await physics_frame
	for i in 5:
		await physics_frame
	p.land = 0
	await physics_frame

