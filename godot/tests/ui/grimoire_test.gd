# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/ui/grimoire_test.gd
# Grimoire (M3/05): equipping changes the stats (current -> after), per-slot rules and character mask, Martial Arts row, Item slot count and
# LT use, Damage Dealt, Time Left, "B saves only if equipment changed and outside a stage", fountain open / reopen with menu mode.
extends SceneTree
var th := TestHarness.new(self)

# floats / vectors compared to 0.02 (the exe values are 2/3 of integers)
func _eq(name: String, got, want) -> void:
	th.check_eq(name, _q(got), _q(want))

func _q(v):
	if v is float:
		return snappedf(v, 0.05)
	if v is Vector2:
		return Vector2(snappedf(v.x, 0.05), snappedf(v.y, 0.05))
	if v is Array:
		return v.map(_q)
	return v

func _id(kind: int, name: String) -> int:
	var t := ItemCatalog.table(kind)
	for i in t.size():
		if t[i].name == name:
			return ItemCatalog.THRESHOLDS[kind - 1] + i
	return -1

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	var long_sword := _id(3, "Long Sword")
	var glasses := _id(4, "Glasses")
	var pendant := _id(4, "Pendant")
	var cape := _id(4, "Cape")
	var potion := _id(13, "Potion")
	var high_potion := _id(13, "High Potion")
	var axe := _id(3, "Axe")
	var alu_sword := _id(3, "Alucard Sword")
	_eq("ids found", [long_sword, glasses, pendant, cape, potion, high_potion, axe, alu_sword].all(func(i): return i > 0), true)
	var s := SaveData.new_game()
	var st := GrimoireStats.compute(s, 1)
	# capture MENU_REFERENCE #9: Axe + Tailcoat = ATK 9, DEF 3, 5 x 5, HP 303, MP 100
	_eq("stats Axe + Tailcoat", [st.ATK, st.DEF, st.STR, st.CON, st.INT, st.MND, st.LCK, st.HP, st.MP], [9, 3, 5, 5, 5, 5, 5, 303, 100])
	# equipment changes the stats
	for id in [long_sword, glasses, pendant, cape, potion, alu_sword]:
		s.acquire(id, 1)
	var m := DebugInventoryModel.for_save(s)
	_eq("slots: X Axe, Y Axe", [m.word(0), m.word(1)], [axe, axe])
	_eq("Long Sword in X: ATK 6 (capture: 9 -> 6), Y = Bare Knuckles (two-hander replaced, 0x822248a8)", m.equip_slot(long_sword, 0) and GrimoireStats.compute(s, 1).ATK == 6 and m.word(1) == DebugInventoryModel.BARE_KNUCKLES, true)
	var after := GrimoireStats.compute(s, 1, {2: glasses})
	_eq("Glasses preview raises DEF, save untouched", [after.DEF > GrimoireStats.compute(s, 1).DEF, m.word(2)], [true, 0])
	_eq("Glasses to Head", m.equip_slot(glasses, 2), true)
	_eq("DEF follows the equipped Glasses", GrimoireStats.compute(s, 1).DEF, after.DEF)
	# per-slot and character rules
	_eq("Glasses refused in Chest", m.equip_slot(glasses, 3), false)
	_eq("Pendant refused in Head, ok in Accessory 2", [m.equip_slot(pendant, 2), m.equip_slot(pendant, 7)], [false, true])
	_eq("one Pendant cannot fill both accessory slots", m.equip_slot(pendant, 6), false)
	_eq("Cape goes to Back (slot 4), not Legs (slot 5)", [m.equip_slot(cape, 5), m.equip_slot(cape, 4)], [false, true])
	_eq("Alucard Sword is not Soma's (equip mask)", m.equip_slot(alu_sword, 1), false)
	_eq("Alucard Sword not offered to Soma", alu_sword in m.candidates(0), false)
	_eq("Alucard can equip it", ItemDef.of(alu_sword).can_equip(2), true)
	_eq("owned Long Sword is offered for X and Y", [long_sword in m.candidates(0), long_sword in m.candidates(1)], [true, true])
	_eq("unequip Y of an empty hand (Bare Knuckles) does nothing", m.unequip_slot(1), false)
	_eq("unequip Head", [m.unequip_slot(2), m.word(2)], [true, 0])
	# souls: 4 bullet + RB + enchant (wrong-type refusal)
	var skel := _id(6, "Skeleton")
	_eq("Skeleton on B (word 8)", m.word(8), skel)
	var bat := _id(6, "Bat")
	s.acquire(bat, 1)
	var m2 := DebugInventoryModel.for_save(s)
	_eq("Bat (guardian) refused on a bullet slot, ok on RB", [m2.equip_slot(bat, 9), m2.equip_slot(bat, 12), m2.word(12)], [false, true, bat])
	_eq("one Skeleton: refused on Up+B while it is on B (owned 1 - worn 1, 0x823e8500)", [m2.available(skel), m2.equip_slot(skel, 9), m2.word(8), m2.word(9)], [0, false, skel, 0])
	_eq("taken off B, it goes on Up+B", [m2.unequip_slot(8), m2.equip_slot(skel, 9), m2.word(8), m2.word(9)], [true, true, 0, skel])
	s.acquire(skel, 1)
	_eq("two Skeletons (level 2) fit two buttons", [m2.equip_slot(skel, 8), m2.word(8), m2.word(9), m2.available(skel)], [true, skel, skel, 0])
	s.acquire(skel, -1)
	m2.unequip_slot(8)
	# Martial Arts row: disabled unless owned and equippable (never for Soma)
	var arts := range(Grimoire.MARTIAL_FIRST, Grimoire.MARTIAL_LAST + 1)
	var any_art := -1
	for id in arts:
		if ItemDef.of(id) != null and ItemDef.of(id).can_equip(3):
			any_art = id
			break
	_eq("a martial art for Jonathan exists in the data", any_art > 0, true)
	_eq("Soma owns nothing equippable", Grimoire.martial_arts(s, 1).is_empty(), true)
	s.acquire(any_art, 1)
	_eq("owned art stays unusable by Soma, usable by Jonathan", [Grimoire.martial_arts(s, 1).is_empty(), Grimoire.martial_arts(s, 3).size()], [true, 1])
	# Item slot: one kind + count, count clamped, LT uses one
	var s2 := SaveData.new_game()
	s2.acquire(potion, 3)
	var m3 := DebugInventoryModel.for_save(s2)
	_eq("Potion to Item slot: full owned count", [m3.equip_slot(potion, 14), m3.use_count()], [true, 3])
	m3.set_use_count(2)
	_eq("carried count 2 survives a later equip change", [m3.equip_slot(_id(4, "Glasses"), 2), m3.use_count()], [false, 2])
	_eq("a different item replaces the Item slot (one kind)", [m3.equip_slot(high_potion, 14), m3.word(14)], [false, potion])
	s2.acquire(high_potion, 1)
	_eq("High Potion replaces it, count = owned", [m3.equip_slot(high_potion, 14), m3.word(14), m3.use_count()], [true, high_potion, 1])
	m3.equip_slot(potion, 14)
	m3.set_use_count(2)
	var stub := GDScript.new()
	stub.source_code = "extends Node2D\nvar hp := 100.0\nvar max_hp := 300.0\nvar mp := 10.0\nvar max_mp := 100.0\nvar dead := false\nvar equip_stat := {}\n"
	stub.reload()
	var pl: Node2D = stub.new()
	root.add_child(pl)
	_eq("LT uses one: HP +25, count 2 -> 1, inventory 3 -> 2", [UseItem.use(pl, s2, 1), pl.hp, s2.use_count(1), s2.count(potion)], [true, 125.0, 1, 2])
	_eq("last use empties the slot", [UseItem.use(pl, s2, 1), s2.equip(1, 14), s2.use_count(1), s2.count(potion)], [true, 0, 0, 1])
	_eq("empty slot: LT does nothing", UseItem.use(pl, s2, 1), false)
	# Damage Dealt: every hit's number, per character
	var s3 := SaveData.new_game()
	s3.add_damage(1, 40)
	s3.add_damage(1, 2)
	_eq("Damage Dealt sums hits", s3.damage_dealt(1), 42)
	_eq("Time Left format", [Grimoire.format_left(1800.0), Grimoire.format_left(65.25)], ["30:00.00", " 1:05.25"])
	# 0x823e5050: (level - 1 + progress inside the level) / 8, level 9 full
	_eq("EXP bar fill: 0 / 8 of 16 / level 2 start / level 9", [Grimoire.level_progress(0), Grimoire.level_progress(8), Grimoire.level_progress(16), Grimoire.level_progress(99999)], [0.0, 0.0625, 0.125, 1.0])
	var s4 := SaveData.new_game()
	var kn: int = ItemCatalog.THRESHOLDS[4] + 2   # subweapon local 2
	s4.set_subweapon_counter(1, kn, 40)
	_eq("use_counter: subweapon same word as subweapon_counter; glyph kind 9 local 2 shares it", [s4.use_counter(1, kn), s4.use_counter(1, ItemCatalog.THRESHOLDS[8] + 2)], [40, 40])
	_eq("EXP bar fill halfway through level 3 (64..256)", Grimoire.level_progress(160), 2.5 / 8.0)
	# the screen
	await _screen_tests()
	th.finish()

func _screen_tests() -> void:
	var tmp := "user://grimoire_test.rchd"
	SaveData.path = tmp
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	SaveData.set_current(SaveData.new_game())
	SaveData._booted = true
	SaveData.save_exists = true   # skip "Create save data now?" (SaveMessage)
	var s := SaveData.current()
	var ls := _id(3, "Long Sword")
	s.acquire(ls, 1)
	var g := Grimoire.create(s, false)
	root.add_child(g)
	await process_frame
	_eq("top list: 10 entries", g.list.rows.size(), 10)
	_eq("Martial Arts greyed for Soma, cursor skips it", [g.list.rows[2].enabled, g.list.is_enabled(2)], [false, false])
	_eq("lobby: Time Left --:--.--", g.time_left_text(), "--:--.--")
	g.list.handle("menu_cancel")   # B without a change: no save
	_eq("B unchanged: nothing saved", [g.last_saved, FileAccess.file_exists(tmp)], [false, false])
	g = Grimoire.create(s, false)
	root.add_child(g)
	await process_frame
	g.list.confirmed.emit(0)   # Offensive Gear
	_eq("Offensive Gear slots", g.list.rows.map(func(r): return r.slot), [0, 1, 12, 13, 8, 9, 10, 11])
	# widget table 0x823f3bd0 (1080p x 2/3): rows pitch 64 -> 42.67, the B group 10 -> 6.67 lower; icons at x 544, y = text y - 35
	_eq("Offensive rows: pitch and B-group gap", [snappedf(g.list.row_h, 0.01), snappedf(g.list.row_y(4) - g.list.row_y(3), 0.01)], [42.67, 49.33])
	_eq("Offensive row icon 0 / 4 at (544, 240) / (544, 512) x 2/3", [Vector2i(g.slot_icons_l[0].position * 3), Vector2i(g.slot_icons_l[4].position * 3)], [Vector2i(1088, 480), Vector2i(1088, 1024)])
	_eq("Offensive page art = frame 7 at (480, 488) x 2/3", [g.gear_frame.visible, Vector2i((g.gear_frame.position * 3).round())], [true, Vector2i(960, 976)])
	# MN-equipment-pages-9: per-widget tracking, one widget per group (the shared rule: menu_tracking_test)
	_eq("spacing groups: -100 and -50 = -1 font px", [snappedf(MenuWidgetTable.track_px(-100, 24.0), 0.001), snappedf(MenuWidgetTable.track_px(-50, 24.0), 0.001)], [-1.0, -1.0])
	_eq("gear rows draw with spacing -1 x text scale 1.0", snappedf(g.list.tracking, 0.001), -1.0)
	g._enter(Grimoire.Mode.DEFENSIVE)
	_eq("Defensive: frame 61 (icons in the art), rows pitch 72 x 2/3, own icons hidden", [g.gear_frame.visible, snappedf(g.list.row_h, 0.01), g.slot_icons_l.any(func(ic): return ic.visible)], [true, 48.0, false])
	g._enter(Grimoire.Mode.OFFENSIVE)
	var es := 0
	for i in ItemCatalog.table(6).size():
		var sid: int = ItemCatalog.THRESHOLDS[5] + i
		var sd := ItemDef.of(sid)
		if es == 0 and sd != null and sd.is_enchant_soul() and sd.can_equip(1):
			es = sid
	s.acquire(es, 1)
	var sg := Grimoire.create(s, false)
	root.add_child(sg)
	await process_frame
	sg.list.confirmed.emit(0)
	_eq("Soma keeps the Enchant row (character 1 only, 0x823f3010)", sg.list.rows[3].enabled, true)
	sg.queue_free()
	var jg := Grimoire.create(s, false, Callable(), 3)
	root.add_child(jg)
	await process_frame
	jg.list.confirmed.emit(0)
	_eq("Jonathan: Enchant row skipped, no Enchant icon / tab", [jg.list.rows[3].enabled, jg.slot_icons_l[3].visible, jg.tab_slots().has(13)], [false, false, false])
	_eq("Jonathan: cursor starts on B, slots 0 1 12 13 off, rows keep their text colour", [jg.list.index, jg.list.rows[0].enabled, jg.list.rows[0].dcolor == Grimoire.INK, jg.tab_slots().has(0), jg.tab_slots().has(12)], [4, false, true, false, false])
	for c in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]:
		var want: int = 0x7fff if c == 1 else (0x4fff if c == 2 or c == 6 else 0x4ffc)
		var cg := Grimoire.create(s, false, Callable(), c)
		root.add_child(cg)
		await process_frame
		var en: Array = []
		for sl in range(15):
			en.append(cg.slot_enabled(sl))
		var exp: Array = []
		for sl in range(15):
			exp.append((want >> sl) & 1 == 1)
		_eq("char %d slot-enable bits %x" % [c, want], [en, cg.tab_slots().size()], [exp, exp.count(true)])
		cg.queue_free()
	jg.queue_free()
	g.open_slot(0)
	_eq("MN-equipment-pages-8: list pair at (1000, 186.67) / (1000, 565.33) bobbing, box marker (514.67, 494) static down", [g.pk_up.position, g.pk_down.position, g.pk_box.position, g.pk_box.animated, g.pk_up.animated, g.pk_box.kind], [Vector2(1000, 186.67), Vector2(1000, 565.33), Vector2(514.67, 494), false, true, MenuMarker.DOWN])
	g._move_rows(10)
	_eq("RT pulses the down marker only", [g.pk_down.pulse_t > 0.0, g.pk_up.pulse_t > 0.0], [true, false])
	g.open_slot(0)
	var ids: Array = g.list.rows.map(func(r): return r.value)
	_eq("X list holds Axe and Long Sword", [ls in ids, _id(3, "Axe") in ids], [true, true])
	# sort modes (0x823eb2e0 / 0x823e0788): X tab offers Alphabetical, By Strength, By Value, then By Type per weapon type present (Soma)
	var modes: Array = g.sort_modes(ids)
	_eq("X tab sort modes start Alphabetical / Strength / Value + By Type", [modes.slice(0, 3), modes.size() > 3, g.sort_label()], [[0, 1, 2], true, "Alphabetical"])
	g._on_button("menu_x")   # chooser: the list shows the sort names, current green
	_eq("X opens the sort chooser", [g.choosing, g.list.rows[0].text, g.list.rows[0].get("color"), g.list.rows[3].text], [true, "Alphabetical", Grimoire.GREEN, "Type: " + Grimoire.sort_name(modes[3])])
	g.list.confirmed.emit(1)
	var atk: Array = g.list.rows.map(func(r): return ItemDef.of(r.value).weapon_attack())
	var desc := atk.duplicate()
	desc.sort()
	desc.reverse()
	_eq("By Strength: ATK descending, kept in the save for this slot", [g.sort_label(), atk, s.sort_choice(1, 0)], ["By Strength", desc, 1])
	g._on_button("menu_x")
	g._on_back()
	_eq("B leaves the chooser, sort kept", [g.choosing, g.sort_label()], [false, "By Strength"])
	g._on_button("menu_x")
	g.list.confirmed.emit(3)
	_eq("By Type: cursor on the first weapon of that type", [g.sort_label(), ItemDef.of(g.current_slot_id()).weapon_type()], ["By Type", Grimoire.TYPE_OF_MODE[g.sort_mode]])
	g.open_slot(0)
	_eq("reopening the slot restores its saved sort", g.sort_mode, modes[3])
	g.pick_slot = 6
	_eq("Accessory tab: no By Strength, no By Type", g.sort_modes([]), [0, 2])
	g.pick_slot = 0
	g.sort_mode = 0
	s.set_sort_choice(1, 0, 0)
	g._pick_rows()
	ids = g.list.rows.map(func(r): return r.value)
	g.list.index = ids.find(ls)
	g._on_moved(g.list.index)
	var save_r := SaveData.new_game()
	var cape_id: int = range(SaveData.ITEM_COUNT).filter(func(i: int) -> bool: return ItemDef.of(i) != null and ItemDef.of(i).item_name == "Cape")[0]
	_eq("resistance totals stand beside their icons: Cape = fire and ice", GrimoireStats.resist_totals(save_r, 1, {5: cape_id, 4: 0, 3: 0}), [0, 5, 0, 0, 0, 5, 0, 0, 0, 0, 0])
	var by_col := {}
	for i in SaveData.ITEM_COUNT:   # every armour: the page total equals the resistance the damage formula uses, element by element
		var gd := ItemDef.of(i)
		if gd != null and gd.kind == ItemDef.KIND_GUARD:
			var tot := GrimoireStats.resist_totals(save_r, 1, {2: i, 3: 0, 4: 0, 5: 0, 6: 0, 7: 0})
			var el := gd.guard_elem_resist()   # slash, strike, pierce, fire, ice, thunder, light, dark
			if [tot[4], tot[0], tot[8], tot[1], tot[5], tot[9], tot[6], tot[10]] != el: by_col[i] = [tot, el]
	_eq("page totals = the resistances the game fights with, for every armour", by_col, {})
	_eq("Bare Knuckles never stand in the list (0x823eac40)", g._pick_ids().has(172), false)
	var eqr: Array = g.list.rows.filter(func(r: Dictionary) -> bool: return r.has("color"))
	_eq("the equipped row is pure green, also over the red cursor copy (0x823ea968)", eqr.size() <= 1 and eqr.all(func(r: Dictionary) -> bool: return r.color == Color(0, 1, 0) and r.over), true)
	_eq("list quantity is ×available for every kind", g.list.rows[0].qty.begins_with("×"), true)
	_eq("grid with no armour change keeps the current totals", g._resist_sum(g._words_for(0, ls)), g._resist_sum())
	_eq("stats preview: ATK 9 -> 6 for the Long Sword", [GrimoireStats.compute(s, 1).ATK, GrimoireStats.compute(s, 1, g._words_for(0, ls)).ATK], [9, 6])
	_eq("A equips the Long Sword", [g.equip_current(), s.equip(1, 0)], [true, ls])
	g._on_back()
	g._on_back()
	_eq("back to the top list", g.mode, Grimoire.Mode.TOP)
	await g.close()   # SaveMessage: 1.0 s "Saving…" gauge, then the write
	_eq("B after a change saves (outside a stage)", [g.last_saved, FileAccess.file_exists(tmp)], [true, true])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	# in a stage: no save, Time Left shown
	var s4 := SaveData.new_game()
	s4.acquire(ls, 1)
	var gs := Grimoire.create(s4, true, func() -> float: return 123.45)
	root.add_child(gs)
	await process_frame
	_eq("stage: Time Left", gs.time_left_text(), " 2:03.45")
	gs.model.equip_slot(ls, 0)
	var fired := [false, false]
	gs.closed.connect(func(c: bool): fired[0] = true; fired[1] = c)
	gs.close()
	_eq("stage close: changed reported, nothing written", [fired, FileAccess.file_exists(tmp)], [[true, true], false])
	# ---- MN-grimoire-top-1..4 (exe values, docs/menus/grimoire-top.md)
	_eq("Time Left 700 s = 11:40.00, clamp at 6000 s = 99:59.99, 0 = ' 0:00.00'", [Grimoire.format_left(700.0), Grimoire.format_left(6000.0), Grimoire.format_left(0.0)], ["11:40.00", "99:59.99", " 0:00.00"])
	_eq("Gold / Kills `% 8d` clamped, Play Time `%3d:%02d:%02d` clamped", [Grimoire.fmt8(1234), Grimoire.fmt8(123456789), Grimoire.fmt_play(3661), Grimoire.fmt_play(9999999)], ["    1234", "99999999", "  1:01:01", "999:59:59"])
	_eq("HP / MP `% 4d/% 4d`", Grimoire.fmt_hpmp(35, 300), "  35/ 300")
	var tg := Grimoire.create(SaveData.new_game(), false)
	root.add_child(tg)
	await process_frame
	var cur := GrimoireStats.compute(tg.save, 1)
	var wn := tg.top_widget(cur, "name")
	_eq("name widget (341.33, 160), mlscv 38 px (style 0, x 1.0)", [snappedf(wn.x, 0.01), snappedf(wn.y, 0.01), wn.style, snappedf(wn.sx, 0.001)], [341.33, 160.0, 0, 1.0])
	var w0 := tg.top_widget(cur, "s0")
	var wv := tg.top_widget(cur, "sv0")
	_eq("stat 0 label (1040, 177.33) left, value right edge 1151.33", [snappedf(w0.x, 0.01), snappedf(w0.y, 0.01), snappedf(wv.x, 0.01), wv.align], [1040.0, 177.33, 1151.33, 2])
	var g0 := tg.top_widget(cur, "g0")
	var g10 := tg.top_widget(cur, "g7")
	_eq("grid total 0 right edge 914.67 bottom 369.33; cell 7 (row 2, column 4) edge 1202.67 bottom 401.33", [snappedf(g0.x, 0.01), snappedf(g0.y, 0.01), snappedf(g10.x, 0.01), snappedf(g10.y, 0.01)], [914.67, 369.33, 1202.67, 401.33])
	var hv := tg.top_widget(cur, "hp_v")
	_eq("HP value left at x 1096, bottom 568; Gold label bottom 205.33", [snappedf(hv.x, 0.01), snappedf(hv.y, 0.01), hv.align, snappedf(tg.top_widget(cur, "l0").y, 0.01)], [1096.0, 568.0, 0, 205.33])
	_eq("list rows: x 362.67, first bottom 365.33, pitch 29.33, red copy (-0.67, -0.67)", [snappedf(tg.list.position.x + tg.list.text_x, 0.01), snappedf(tg.list.position.y + tg.list.row_h * 0.5 + tg.list.font_size * 0.35, 0.01), tg.list.row_h, tg.list.red_offset], [362.67, 365.33, 29.33, Vector2(-0.67, -0.67)])
	_eq("pen at (346.67, bottom - 8.67)", [snappedf(tg.list.position.x + tg.list.pen_x, 0.01), snappedf(tg.list.position.y + tg.list.row_h * 0.5 + tg.list.pen_dy, 0.01)], [346.67, 356.67])
	_eq("portrait (821.33, 165.33) 213.33 x 160", [tg.face.position, tg.face.size], [Vector2(821.33, 165.33), Vector2(213.33, 160)])
	_eq("frames 0 / 1 at (334, 330.67) 370 x 312.67 / (820, 473.33) 386 x 59.33", [tg.top_frames[0].position, snappedf(tg.top_frames[0].size.x, 0.01), snappedf(tg.top_frames[0].size.y, 0.01), tg.top_frames[1].position, snappedf(tg.top_frames[1].size.x, 0.01), snappedf(tg.top_frames[1].size.y, 0.01)], [Vector2(334, 330.67), 370.0, 312.67, Vector2(820, 473.33), 386.0, 59.33])
	_eq("grid icon 0 / 10 at (832, 341.33) / (1120, 373.33), 32 x 32; 11 icons", [tg.top_grid[0].position, tg.top_grid[10].position, tg.top_grid[0].size, tg.top_grid.size()], [Vector2(832, 341.33), Vector2(1120, 373.33), Vector2(32, 32), 11])
	tg.mode = Grimoire.Mode.PICK
	_eq("list page grid icon 0 / 10 = ui_guid00 frames 15 / 22, 32 x 32, over the frame 60 cells (330.67, 330.67) / (618.67, 362.67)", [tg._grid_pos(0), tg._grid_pos(10), tg.grid_icons[0].size, tg.grid_icons[0].texture == tg.top_grid[0].texture, tg.grid_icons[10].texture == tg.top_grid[10].texture], [Vector2(330.67, 330.67), Vector2(618.67, 362.67), Vector2(32, 32), true, true])
	tg.mode = Grimoire.Mode.TOP
	_eq("glyph cells A (400, 651.33) / B (560, 651.33) 32 px, legend drawn with the widgets", [Grimoire.GLYPH_A_AT, Grimoire.GLYPH_B_AT, Grimoire.GLYPH_PX, tg.legend], [Vector2(400, 651.33), Vector2(560, 651.33), 32.0, []])
	var okw := tg.top_widget(cur, "ok")
	_eq("OK / Back labels (436, 676) / (596, 676) mlscv 25.33", [snappedf(okw.x, 0.01), snappedf(okw.y, 0.01), snappedf(okw.sx * 38.0, 0.01), snappedf(tg.top_widget(cur, "back").x, 0.01)], [436.0, 676.0, 25.33, 596.0])
	_eq("all 10 rows have a hint", Grimoire.TOP_PAGES.all(func(r): return r.hint != ""), true)
	tg._on_moved(6)
	_eq("hint of row 6", tg.hint_label.text, "Change sound settings.")
	_eq("Martial Arts row grey (96, 96, 96) for Soma", tg.list.rows[2].dcolor, Color8(96, 96, 96))
	# status colour / current HP in a stage
	var ail := PlayerAilments.new()
	var pst := GDScript.new()
	pst.source_code = "extends Node2D
var hp := 35.0
var max_hp := 300.0
var mp := 20.0
var max_mp := 100.0
"
	pst.reload()
	ail.player = pst.new()
	PlayerAilments.local = ail
	var tst := Grimoire.create(SaveData.new_game(), true, func() -> float: return 10.0)
	root.add_child(tst)
	await process_frame
	var cs := GrimoireStats.compute(tst.save, 1)
	_eq("stage: HP / MP current / max of the live player", [tst.top_widget(cs, "hp_v").text, tst.top_widget(cs, "mp_v").text], ["  35/ 300", "  20/ 100"])
	# PS3-grimoire-top-1: floor, not round
	ail.player.hp = 349.6
	ail.player.max_hp = 400.4
	ail.player.mp = 0.9
	_eq("HP / MP floored: 349.6 / 400.4 -> 349 / 400, mp 0.9 -> 0", tst.hp_mp(cs), [349, 400, 0, 100])
	ail.player.hp = 35.0
	ail.player.max_hp = 300.0
	ail.player.mp = 20.0
	_eq("Time Left below 0 = dashes (PS3-grimoire-top-2)", [Grimoire.format_left(-1.0), Grimoire.format_left(0.0), Grimoire.format_left(6000.0)], ["--:--.--", " 0:00.00", "99:59.99"])
	_eq("status GOOD = blue (0, 72, 160)",tst.top_widget(cs, "status_text").col, Color8(0, 72, 160))
	ail.has[PlayerAilments.POISON] = true
	_eq("POISONED = purple (65, 0, 126)", [tst.top_widget(cs, "status_text").text, tst.top_widget(cs, "status_text").col], ["POISONED", Color8(65, 0, 126)])
	PlayerAilments.local = null
	_eq("stage: B plays no kind 6; lobby: B plays kind 6", [tst.list.cancel_page_se, tg.list.cancel_page_se], [false, true])
	# trial: rows 2..4 refused with kind 3 and a popup, no page
	Grimoire.trial = true
	var tt := Grimoire.create(SaveData.new_game(), false)
	root.add_child(tt)
	await process_frame
	_eq("trial: rows 3 / 4 grey red copies, rows 2..4 refuse", [tt.list.rows[3].red, tt.list.rows[4].red, tt.list.rows[2].has("refuse"), tt.list.rows[4].refuse, tt.list.rows[5].has("refuse")], [Color8(128, 128, 128), Color8(128, 128, 128), true, true, false])
	tt.list.index = 3
	MenuList.record = true
	MenuList.recorded.clear()
	tt.list.confirm()
	await process_frame
	var popups := tt.get_children().filter(func(c): return c is MenuPopup)
	_eq("trial A on row 3: SE kind 3, popup text, no page", [MenuList.recorded, popups.size(), popups[0].message if popups.size() > 0 else "", tt.compendium], [[3], 1, "Not available in the trial.", null])
	Grimoire.trial = false
	# A on row 0: SE 4 now, page after the pen check with kind 6
	var ta := Grimoire.create(SaveData.new_game(), false)
	root.add_child(ta)
	await process_frame
	MenuList.recorded.clear()
	ta.list.confirm()
	_eq("A on row 0: kind 4 at once, still the top page during the pen check", [4 in MenuList.recorded, 6 in MenuList.recorded, ta.mode], [true, false, Grimoire.Mode.TOP])
	for i in 40:
		await process_frame
	_eq("after the pen check: kind 6, Offensive Gear", [6 in MenuList.recorded, ta.mode], [true, Grimoire.Mode.OFFENSIVE])
	MenuList.record = false
	# save rule: only the sort choice changed -> B saves
	SaveData.set_current(SaveData.new_game())
	var ss := SaveData.current()
	var gsort := Grimoire.create(ss, false)
	root.add_child(gsort)
	await process_frame
	ss.set_sort_choice(1, 0, 2)
	await gsort.close()
	_eq("sort choice only: B saves (31 values compared)", gsort.last_saved, true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	# ---- MN-equipment-pages-1, -3..-6 (exe values, docs/menus/equipment-pages.md)
	var potion := _id(13, "Potion")
	var se := SaveData.new_game()
	se.acquire(potion, 3)
	se.acquire(ls, 1)
	var ge := Grimoire.create(se, false)
	root.add_child(ge)
	await process_frame
	ge._enter(Grimoire.Mode.OFFENSIVE)
	_eq("Offensive: B row icon y 512 (not row y - 35), X icon y 240, x 544 (x 2/3)", [ge.slot_icons_l[4].position, ge.slot_icons_l[0].position], [Vector2(544, 512) * Grimoire.S, Vector2(544, 240) * Grimoire.S])
	_eq("Offensive: frame 3 at (821.33, 416) 42.67 x 224; 8 right icons only", [ge.gear_right.visible, ge.gear_right.position, ge.gear_right.size, ge.slot_icons_r.filter(func(r): return r.visible).size()], [true, Vector2(821.33, 416), Vector2(42.67, 224), 8])
	_eq("Offensive: character art at (778.67, 96), own size x 2/3, no fade", [ge.art.position, ge.art.scale, ge.art.modulate, ge.art.visible], [Vector2(778.67, 96), Vector2(2.0 / 3.0, 2.0 / 3.0), Color.WHITE, true])
	_eq("gear pen at (350, row bottom - 11.33)", [ge.list.position.x + ge.list.pen_x, ge.list.position.y + ge.list.row_h * 0.5 + ge.list.pen_dy], [350.0, ge.list.position.y + ge.list.row_h * 0.5 + 32 * 0.35 - 11.33])
	ge._enter(Grimoire.Mode.DEFENSIVE)
	_eq("Defensive: frame 5, only the 8 offensive right icons (no 7 separate defensive icons)", [ge.gear_right.texture.resource_path.ends_with("005.png"), ge.slot_icons_r.filter(func(r): return r.visible).size()], [true, 8])
	# texts: names only (no count) on the Item slot
	ge.model.equip_slot(potion, 14)
	_eq("Item slot row shows the name only", ge.slot_text(14), "Potion")
	# info box kinds
	var gd := ItemDef.of(_id(4, "Tailcoat"))
	var ent: Array = ge.info_entries(gd.item_id if "item_id" in gd else _id(4, "Tailcoat"), 3)
	_eq("guard info box = o38 / o3a only when non-zero", ent.map(func(e): return [e.label, e.value]), ([["HP", gd._f("o38")]] if gd._f("o38") != 0 else []) + ([["MP", gd._f("o3a")]] if gd._f("o3a") != 0 else []))
	var pe: Array = ge.info_entries(potion, 14)
	var pd := ItemDef.of(potion)
	_eq("use item info box = HP%+d (type 0)", pe.map(func(e): return e.label), ["HP%+d" % pd.use_amount()] if pd.use_type() == 0 else pe.map(func(e): return e.label))
	_eq("no stat differences on the box (ATK..LCK never shown)", ge.info_entries(ls, 0).all(func(e): return e.label in ["HP", "MP"] or e.label.begins_with("MP ") or e.label.begins_with("LV.")), true)
	# MN-equipment-pages-10: number picker obeys the per-item carry cap (0x823c9b70)
	var high_potion := _id(13, "High Potion")
	var super_potion := _id(13, "Super Potion")
	var nine := -1
	for i in ItemCatalog.table(13).size():
		if int(ItemCatalog.table(13)[i].get("o0e", 0)) == 9:
			nine = ItemCatalog.THRESHOLDS[12] + i
			break
	ge.save.acquire(potion, 9)
	ge.save.acquire(high_potion, 9)
	ge.save.acquire(super_potion, 4)
	ge.save.acquire(nine, 2)
	_eq("carry cap: Potion 5, High Potion 3, Super Potion 1, Water of Life 0, a 9 item 9", [ItemDef.carry_cap(potion), ItemDef.carry_cap(high_potion), ItemDef.carry_cap(super_potion), ItemDef.carry_cap(SaveData.WATER_OF_LIFE), ItemDef.carry_cap(nine)], [5, 3, 1, 0, 9])
	_eq("picker max: 9 Potions -> 5, 9 High Potions -> 3, 4 Super Potions -> 1, Water of Life -> 1, 2 of a 9 item -> 2", [ge.picker_max(potion), ge.picker_max(high_potion), ge.picker_max(super_potion), ge.picker_max(SaveData.WATER_OF_LIFE), ge.picker_max(nine)], [5, 3, 1, 1, 2])
	# MN-equipment-pages-11: soul HP / MP line only for class 3 stat 0x29 / 0x2a
	var soul_ids := ItemCatalog.table(6).size()
	var any_line := false
	for i in soul_ids:
		any_line = any_line or ge.info_entries(ItemCatalog.THRESHOLDS[5] + i, 0).any(func(e): return e.label.begins_with("HP+") or e.label.begins_with("MP+"))
	_eq("no shipped soul shows an HP / MP line", any_line, false)
	var syn := ItemDef.new()
	syn.kind = ItemDef.KIND_SOUL
	syn.row = {"o0c": 3, "o0e": 0x29, "o22": 10, "o24": 30, "o34": 3}
	var other := ItemDef.new()
	other.kind = ItemDef.KIND_SOUL
	other.row = {"o0c": 4, "o0e": 0x29, "o34": 3}
	_eq("synthetic class 3 stat 0x29, o22 10, o24 30, cap 3 at e 2 (level 5) -> 20; other class -> none", [syn.soul_hp_mp_value(5), other.soul_hp_mp_value(5)], [20, null])
	# list page
	ge.open_slot(0)
	_eq("list: frame 60 at (320, 330.67) own size x 2/3; portrait (320, 154.67) 213.33 x 160", [ge.pick_frame.visible, ge.pick_frame.position, snappedf(ge.pick_frame.size.x, 0.01), ge.face.position, ge.face.size], [true, Vector2(320, 330.67), 410.67, Vector2(320, 154.67), Vector2(213.33, 160)])
	_eq("list: right page picture equip_R0 (black header strip) at (778.67, 96), none on the other modes", [ge.pic_r != null and ge.pic_r.texture.resource_path.ends_with("equip_R0.png"), ge.pic_r.position], [true, Vector2(778.67, 96)])
	ge.list.pen_check_hold(2.0)
	_eq("pen holds the check (a001) after an equip: 13 ticks of animation + 2.0 s", [String(ge.list.pen.animation), ge.list.pen_hold], ["a001", 2.2])
	ge.list.pen_hold = 0.01
	await th.wait_until(func(): return ge.list.pen.animation == "a000")
	_eq("pen back to idle (a000) when the 2.0 s run out", ge.list.pen.animation, "a000")
	_eq("list: LB / RB frames, no drawn boxes", [ge.lb_rb[0].visible, ge.lb_rb[0].position, ge.lb_rb[1].visible], [true, Vector2(309.33, 96), true])
	_eq("list: tab 0 current = plain frame 11, tab 1 dim frame 63 (+51); tab x 373.33 / 416; y 106.67", [ge.tab_icons[0].texture.resource_path.ends_with("011.png"), ge.tab_icons[1].texture.resource_path.ends_with("063.png"), ge.tab_icons[0].position, ge.tab_icons[1].position], [true, true, Vector2(373.33, 106.67), Vector2(416, 106.67)])
	_eq("list: bone scroll bar at (1198.67, 210), length 358; wrap on a fresh press only; tab change kind 2", [ge.list.position.x + ge.list.size.x - 18.0, ge.list.position.y + ge.list.bone_y, ge.list.bone_len, ge.list.wrap_fresh_only, ge.list.tab_se], [1198.67, 210.0, 358.0, true, 2])
	_eq("list: rows never greyed, quantity text '×%2d'", [ge.list.rows.all(func(r): return ge.list.is_enabled(ge.list.rows.find(r))), ge.list.rows[0].qty.length() >= 3 and ge.list.rows[0].qty.begins_with("×")], [true, true])
	var nrows := ge.list.rows.size()
	ge.list.index = 0
	MenuList.record = true
	MenuList.recorded.clear()
	ge._on_button("menu_rt")
	_eq("RT: the cursor moves 10 rows (clamped), kind 1", [ge.list.index, MenuList.recorded], [mini(10, nrows - 1), [1] if nrows > 1 else []])
	ge._on_button("menu_lt")
	_eq("LT: back to row 0", ge.list.index, 0)
	MenuList.recorded.clear()
	ge.list.handle("menu_rb")
	_eq("RB: tab change plays kind 2 and moves to tab 1", [MenuList.recorded, ge.pick_slot], [[2], 1])
	MenuList.record = false
	ge.open_slot(14)
	_eq("Y with an empty list row: unequip fails quietly, with an item equipped plays kind 4", ge.unequip_current(), true)
	# fountain: open sets menu mode 1, Grimoire after 0.6 s, B closes, reopen works
	var pstub := GDScript.new()
	pstub.source_code = "extends Node2D
var dead := false
func body_rect() -> Rect2:
	return Rect2(position + Vector2(-4, -40), Vector2(8, 39))
"
	pstub.reload()
	var p: Node2D = pstub.new()
	root.add_child(p)
	var f := GimmickFountain.new()
	f.players = [p]
	f.position = Vector2(500, 500)
	root.add_child(f)
	f.build()
	f.active = true
	f.use_pressed = func() -> bool: return true
	p.position = f.position + Vector2(0, -10)
	for i in 30:   # the book prompt window opens in 0.2 s, the held test press then acts
		await physics_frame
		if f.menu_open:
			break
	_eq("fountain open: mode 1, no book yet", [GameInput.menu_mode, f.grimoire], [1, null])
	f.use_pressed = func() -> bool: return false
	for i in 40:
		await physics_frame
	_eq("book after 0.6 s", f.grimoire != null, true)
	f.grimoire.list.handle("menu_cancel")
	await process_frame
	_eq("B closes: mode 0, fountain idle", [GameInput.menu_mode, f.menu_open, f.grimoire], [0, false, null])
	f.use_pressed = func() -> bool: return true
	for i in 30:
		await physics_frame
		if f.menu_open:
			break
	_eq("reopen any time", [GameInput.menu_mode, f.menu_open], [1, true])
	f.close_menu()
