# Tool: godot --headless --fixed-fps 60 --path godot --script res://tests/tools/armour_measure.gd -- <char 1..11>
# Every armour and accessory the character may wear is put on alone, through the inventory as the Grimoire does it, in a real stage; the change of the live player's
# DEF, HP, MP, stats, resistances and effect is compared with the raw guardset row (docs/EQUIPMENT_EFFECTS.md 1 and 3). Only differences are printed.
extends SceneTree

func _live(p: Player) -> Dictionary:
	var at: Node = p.attack
	return {"DEF": p.equip_def, "CON": p.con_bonus, "MND": p.mnd_bonus, "LCK": p.lck_bonus, "HP": p.max_hp, "MP": p.max_mp,
		"STR": float(at.strength) if at != null and "strength" in at else 0.0, "elem": p.elem_resist(), "ail": p.ailments.resist_bonus.duplicate(), "stat": p.equip_stat.duplicate()}

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var ch := int(OS.get_cmdline_user_args()[0])
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	SaveData.sel_char = ch
	l.build(host, "00_00", [{"char": ch, "color": 0}], 0, false)
	var p: Player = l.objs.players[0]
	var sv := SaveData.current()
	for i in SaveData.ITEM_COUNT:
		if ItemDef.of(i) != null: sv.set_count(i, 9)
	sv.init_all_characters()
	DebugInventory.model = DebugInventoryModel.for_save(sv, ch)
	host.add_child(DebugInventory.create(p.soul.soul_slots() if p.soul != null else {}, p))
	for i in 60: await physics_frame
	for k in 15: DebugInventory.model.unequip_slot(k)
	DebugInventory.resync()
	await physics_frame
	var base := _live(p)
	var n := 0
	var bad := 0
	for id in SaveData.ITEM_COUNT:
		var d := ItemDef.of(id)
		if d == null or d.kind != ItemDef.KIND_GUARD: continue
		for slot in range(2, 8):
			if DebugInventory.model.slot_refusal(id, slot) != "": continue
			for k in range(2, 8): DebugInventory.model.unequip_slot(k)
			if not DebugInventory.model.equip_slot(id, slot): continue
			DebugInventory.resync()
			await physics_frame
			n += 1
			var now := _live(p)
			var r := d.row
			var want := {"DEF": r.o3c, "STR": r.o2e, "CON": r.o32, "MND": r.o34, "LCK": r.o36, "HP": r.o38, "MP": r.o3a}
			var t := int(r.o0e)
			var v := int(r.o2c)
			var five: bool = t in [0x18, 0x19]
			for k: String in want:
				var got: float = float(now[k]) - float(base[k])
				if absf(got - float(want[k])) > 0.01 and not (five and k in ["STR", "CON", "MND", "LCK"]):
					bad += 1
					print("BAD %d %s slot %d %s: %s, row %s" % [id, d.item_name, slot, k, got, want[k]])
			var cols := ["o14", "o16", "o18", "o1a", "o1c", "o1e", "o20", "o22"]
			for i in 8:
				if int(now.elem[i]) - int(base.elem[i]) != int(r[cols[i]]): bad += 1; print("BAD %d %s element %d: %d, row %d" % [id, d.item_name, i, int(now.elem[i]) - int(base.elem[i]), int(r[cols[i]])])
			for i in 3:
				var w := int(r[["o26", "o24", "o28"][i]])
				if int(now.ail[i]) - int(base.ail[i]) != w: bad += 1; print("BAD %d %s ailment %d: %d, row %d" % [id, d.item_name, i, int(now.ail[i]) - int(base.ail[i]), w])
			if t > 0 and not five:
				var w := 1 if t in [0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x12] else v
				if int(now.stat.get(t, 0)) - int(base.stat.get(t, 0)) != w: bad += 1; print("BAD %d %s effect %d: %s, row %d" % [id, d.item_name, t, now.stat.get(t), v])
			break
	print("ARMOUR char %d: %d items, %d differences" % [ch, n, bad])
	quit()
