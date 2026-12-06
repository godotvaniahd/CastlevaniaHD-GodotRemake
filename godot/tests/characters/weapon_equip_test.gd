# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/weapon_equip_test.gd
# Equipped weapon drives Soma's X attack (docs/ATTACK_AND_CANDLES.md 3b): ItemDef weapon columns, SomaAttack.set_weapon reloads
# ATK / MP cost / item type / weapon OPD / body anims, back to the Axe, weapon without OPD (knuckles), the F4 menu hook.
extends SceneTree
var th := TestHarness.new(self)

# Guns / thrown rows (type 12 group): their swing OPD carries no hit boxes; the damage comes from the shot, not built yet (ATTACK_AND_CANDLES.md 3b, GAP)
const NO_BOX_ROWS := [66, 67, 68, 69, 70, 71]

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/weaponset_named.json")):
		ItemCatalog.json_dir = ProjectSettings.globalize_path("res://assets/json")   # worktree without generated assets
	create_timer(60.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(2))
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = 480.0; p.on_ground = true
	root.add_child(p)
	var a := SomaAttack.new()
	p.add_child(a)
	a.setup_default(p, null)
	p.attack = a
	await _frames(3)
	var katana := ItemDef.of(63)
	th.check("katana row", katana != null and katana.item_name == "Katana" and katana.weapon_type() == 8 and katana.weapon_attack() == 10 and katana.soma_opd() == 0x10)
	th.check("axe row OPD 8", ItemDef.of(56).soma_opd() == 8 and ItemDef.of(56).weapon_type() == 9)
	th.check("axe default: anims 54/55/56, type 9, locks", a.body_ids == [54, 55, 56] and a.item_type == 9 and a.locks_movement)
	th.check("set_weapon refuses non-weapon", not a.set_weapon(ItemDef.of(1674)) and a.atk_min == 8.0)
	th.check("equip katana", a.set_weapon(katana))
	th.check("katana ATK 10, cost 0, type 8, no lock", a.atk_min == 10.0 and a.mp_cost == 0.0 and a.item_type == 8 and not a.locks_movement)
	th.check("katana weapon OPD wp10", a.weapon_dir.ends_with("wp/wp10") and a.sf != null)
	th.check("katana body anims 62/64/63", a.body_ids == [62, 64, 63], str(a.body_ids))
	th.check("katana power = 10 + (10/64 + 0.25) * 5", absf(a.power() - (10.0 + (10.0 / 64.0 + 0.25) * 5.0)) < 0.001, str(a.power()))
	th.check("press accepted", a.request() and a.attacking)
	await _frames(2)
	th.check("player plays katana anim a062", p.cur_anim == "a062" and a.body_anim() == "a062", p.cur_anim)
	th.check("body ticks measured from anim 62", a.body_ticks > 0.0 and a.body_ticks != SomaAttack.BODY_TICKS, str(a.body_ticks))
	th.check("weapon sprite shows katana anim", a.spr.visible and a.spr.sprite_frames == a.sf and a.sf.get_animation_names()[0] == a.anim)
	a.cancel()
	# stance anims: air and crouch pick the other two ids
	a.air = true
	th.check("air anim a063", a.body_anim() == "a063")
	a.air = false
	a.crouch = true
	th.check("crouch anim a064", a.body_anim() == "a064")
	a.crouch = false
	# spear (type 18): body anims 51/52/53, no lock
	th.check("spear -> 51/52/53", a.set_weapon(ItemDef.of(51 + 132)) and a.item_type == 18 and a.body_ids == [51, 52, 53], str(a.body_ids))
	# knuckles: no weapon OPD, swing runs with the body anim, no weapon boxes
	th.check("knuckles: no OPD", a.set_weapon(ItemDef.of(51 + 59)) and a.sf == null and a.weapon_dir == "" and a.weapon_ticks() == 0.0)
	th.check("knuckles swing: no boxes, no crash", a.request() and a.boxes().is_empty())
	a.cancel()
	# back to the Axe
	a.set_default_weapon()
	th.check("default Axe restored", a.atk_min == 8.0 and a.weapon_dir == SomaAttack.WEAPON_OPD and a.body_ids == [54, 55, 56] and a.item_type == 9 and a.locks_movement and a.weapon_id == 0)
	th.check("axe swing 68 ticks", a.request() and (await _frames(2)) == null and a.body_ticks == 68.0 and a.weapon_ticks() == 59.0, str(a.body_ticks))
	# weapon flags (rec+8 -> table 0x821ca1e4, rec+0x0c != 0 -> 0x20000), landing rule from bit 0x4000
	th.check("axe flags 0x20020 (element 0 + 0x20000), roots", a.flags == 0x20020 and a.locks_movement, "%x" % a.flags)
	var muramasa := ItemDef.of(6 + 51)
	th.check("muramasa flags: element 0 + curse 0x2000 + 0x20000", muramasa.weapon_hit_flags() == 0x22020 and a.set_weapon(muramasa) and a.flags == 0x22020, "%x" % a.flags)
	th.check("katana (raw 0x4001) is cut on landing", a.set_weapon(katana) and a.flags == 0x20020 and not a.locks_movement)
	var ice := ItemDef.of(24 + 51)   # Ice Brand 0x4011: element 0 + element 4
	th.check("Ice Brand elements 0x20 + 0x200", ice.weapon_hit_flags() == 0x20220, "%x" % ice.weapon_hit_flags())
	th.check("two-handed (rec+8 bit 0x2000): axe and Great Sword yes, Muramasa 0x4201 and katana no", ItemDef.of(56).weapon_two_handed() and ItemDef.of(84 + 51).weapon_two_handed() and not muramasa.weapon_two_handed() and not katana.weapon_two_handed())
	# per-stance weapon offsets (0x830a15d8 / 0x830a1bc8 / 0x830a1ff0)
	a.set_weapon(katana)
	a.crouch = false; a.air = false
	th.check("stand offset 0", a.weapon_offset_y() == 0.0)
	a.crouch = true
	th.check("crouch sword offset 16", a.weapon_offset_y() == 16.0)
	a.set_default_weapon()
	th.check("crouch axe offset 8", a.weapon_offset_y() == 8.0)
	a.air = true
	th.check("air offset 0", a.weapon_offset_y() == 0.0)
	a.air = false; a.crouch = false
	# recovery anims: katana 0xa1/0xa2 -> p_soma 65/66, sword 0x7d/0x7e -> 15/17, axe none
	a.set_weapon(katana)
	th.check("katana recovery 65/66", a.recovery_ids == [65, 66], str(a.recovery_ids))
	a.set_weapon(ItemDef.of(45 + 51))   # Gladius, sword type 4
	th.check("sword recovery 15/17", a.recovery_ids == [15, 17], str(a.recovery_ids))
	a.set_default_weapon()
	th.check("axe: no recovery", a.recovery_ids == [0, 0])
	# type 0xc by DLL id (0x830a15d8 / 0x830a1bc8 / 0x830a1ff0): rows 66 / 70 -> 0xa9 group (p_soma 67/68/69, recovery 0xad/0xae -> 70/71), row 68 RPG -> 0xb5 (94/95/96)
	a.set_weapon(ItemDef.of(51 + 66))
	th.check("gun row 66: body 67/68/69, recovery 70/71", a.body_ids == [67, 68, 69] and a.recovery_ids == [70, 71], "%s %s" % [a.body_ids, a.recovery_ids])
	a.set_weapon(ItemDef.of(51 + 68))
	th.check("RPG row 68: body 94/95/96, no recovery", a.body_ids == [94, 95, 96] and a.recovery_ids == [0, 0], "%s %s" % [a.body_ids, a.recovery_ids])
	# Valmanway (row 0x11, class 4) is a no-swing weapon: Enter 0x830a15d8 pushes a cast and exits at once (no body swing, no weapon sprite), cooldown 0.2 s
	var val := ItemDef.of(51 + 0x11)
	th.check("valmanway row", val != null and val.item_name == "Valmanway" and val.weapon_type() == 4)
	p.on_ground = true
	th.check("equip valmanway: no_swing", a.set_weapon(val) and a.no_swing)
	th.check("valmanway X: accepted, no swing, no sprite, no boxes", a.request() and not a.attacking and not a.spr.visible and a.boxes().is_empty())
	th.check("valmanway cooldown refuses a second press", not a.request() and absf(a.cooldown - 0.2) < 0.001)
	await _frames(20)
	th.check("valmanway cooldown over (0.2 s) -> accepted again", a.cooldown <= 0.0 and a.request())
	a.set_weapon(ItemDef.of(45 + 51))
	th.check("a plain sword is not no_swing", not a.no_swing and a.request() and a.attacking)
	a.cancel()
	a.set_weapon(katana)
	p.on_ground = true
	a.request()
	await _frames(2)
	# Host824476b8 -> DLL vt188 ends the body state; the weapon clock
	# is independent and cannot finish a body-owned swing.
	p._body.discard_pending()
	p._seek_ticks(a.body_ticks - 1.0)
	await _frames(2)
	th.check("katana swing ran out -> recovery anim a065 is active", not a.attacking and a.recovery == "a065" and a.recovery_left > 0.0, a.recovery)
	await _frames(2)
	th.check("player plays the recovery", p.cur_anim == "a065", p.cur_anim)
	a.recovery_left = 0.0
	await _frames(2)
	th.check("recovery over -> idle", a.recovery == "" and p.cur_anim != "a065", p.cur_anim)
	# back-dash cancel and hurt give no recovery
	a.request()
	await _frames(2)
	a.cancel()
	th.check("cancel: no recovery", a.recovery == "")
	# air swing + landing: sword is cut, axe is rooted
	a.set_weapon(katana)
	p.on_ground = false; p.fy = 400.0
	th.check("air katana swing", a.request() and a.air)
	p.on_ground = true; p.fy = 480.0
	await _frames(2)
	th.check("katana air swing cut at landing", not a.attacking)
	a.set_default_weapon()
	p.on_ground = false; p.fy = 400.0
	th.check("air axe swing", a.request() and a.air)
	p.on_ground = true; p.fy = 480.0
	await _frames(2)
	th.check("axe air swing carries on after landing", a.attacking)
	a.cancel()
	# F4 menu hook
	var m := DebugInventoryModel.for_soma()
	m.add(63)
	var souls := SomaSouls.new()
	var inv := DebugInventory.create(souls, p)
	DebugInventory.model = m
	inv.model.equip(63)
	inv._apply()
	th.check("menu equip katana -> SomaAttack", a.weapon_id == 63 and a.atk_min == 10.0 and a.body_ids == [62, 64, 63])
	inv.model.unequip(63)
	inv._apply()
	th.check("menu unequip -> Axe", a.weapon_id == 0 and a.atk_min == 8.0)
	DebugInventory.model = null
	inv.free() # create() returns an unparented CanvasLayer in this fixture.
	# Every weapon row: Soma-equippable (o36 bit 0) => one OPD that exists and loads a sprite; the others are refused by the F4 menu model
	# (Alucard Sword: mask 2 = charId 2, no byte at rec+0x50, so no sprite: it was equippable by mistake).
	var rows: int = ItemCatalog.table(3).size()
	var bad := []
	var refused_ok := true
	var m2 := DebugInventoryModel.for_soma()
	for i in rows:
		var d := ItemDef.of(51 + i)
		if d == null or d.kind != ItemDef.KIND_WEAPON:
			continue
		m2.add(d.id)
		if d.can_equip(1):
			if d.soma_opd() < 0:
				bad.append("%d %s (no OPD byte)" % [i, d.item_name])
			elif not a.set_weapon(d) or a.sf == null:
				bad.append("%d %s (no sprite)" % [i, d.item_name])
			else:
				var nb := 0
				for st in a.sf.get_frame_count(a.anim):
					nb += HitCheck.frame_boxes(a.sf, a.anim, st).size()
				if nb == 0 and not (i in NO_BOX_ROWS):
					bad.append("%d %s (no hit boxes)" % [i, d.item_name])
		elif m2.equip(d.id):
			refused_ok = false
			bad.append("%d %s equippable by menu but not Soma's" % [i, d.item_name])
	th.check("every Soma-equippable weapon loads a sprite, others refused", bad.is_empty(), str(bad))
	var alu := ItemDef.of(51 + 16)
	th.check("Alucard Sword: not Soma's, menu refuses", alu.item_name == "Alucard Sword" and not alu.can_equip(1) and alu.soma_opd() == -1 and not m2.equip(alu.id))
	for node in root.get_children(): node.queue_free()
	await process_frame
	await process_frame
	th.finish()
