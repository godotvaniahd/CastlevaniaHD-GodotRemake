# Tool: godot --headless --fixed-fps 60 --path godot --script res://tests/tools/skill_measure.gd -- <char 1..11> [first item id] [last item id] [copies]
# Every soul, spell, subweapon, glyph, spirit, beast and art of the character is used once through its button in a real stage before a row of targets (24 px apart,
# both sides). One line per item and button: first hit tick, hits, shortest time between two hits on one target, the powers, flags and knock-back the
# targets saw, MP spent and the sounds. Compare with the records (0x82533088 flags, 0x82533878 power, 0x82533c60 re-hit).
extends SceneTree

class Target extends Node2D:
	var hp := 1.0e9
	var max_hp := 1.0e9
	var removed := false
	var log: Array = []
	var clock: Callable
	var hit_knock := 0.0
	var hit_from := Vector2.ZERO
	var hit_vec := Vector2.ZERO
	func target_point() -> Vector2: return position + Vector2(0, -24)
	func hurt_boxes() -> Array: return [Rect2(position + Vector2(-10, -90), Vector2(20, 90))]
	func receive_hit(power: float, flags := 0, _h := [], _m := []) -> float:
		log.append([clock.call(), power, flags, hit_knock])
		return power

var ticks := 0

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var a := OS.get_cmdline_user_args()
	var ch := int(a[0])
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	SaveData.sel_char = ch
	l.build(host, "00_00", [{"char": ch, "color": 0}], 0, false)
	var so: StageObjects = l.objs
	var p: Player = so.players[0]
	var sv := SaveData.current()
	for i in SaveData.ITEM_COUNT:
		if ItemDef.of(i) != null: sv.set_count(i, int(a[3]) if a.size() > 3 else 1)
	sv.init_all_characters()   # as the main menu does; without it every character fires its start item only
	DebugInventory.model = DebugInventoryModel.for_save(sv, ch)
	host.add_child(DebugInventory.create(p.soul.soul_slots(), p))
	for i in 240: await physics_frame
	var home := p.position
	var foes := []
	for i in range(-6, 12):
		if i == 0: continue
		var t := Target.new()
		t.position = home + Vector2(24 * i, 0)
		t.clock = func() -> int: return ticks
		host.add_child(t)
		foes.append(t)
	for c in p.get_children():
		if "enemies" in c: c.enemies = foes
	var done := {}
	for slot in 15:
		for id in range(int(a[1]) if a.size() > 1 else 0, (int(a[2]) if a.size() > 2 else SaveData.ITEM_COUNT - 1) + 1):
			var d := ItemDef.of(id)
			if d == null or d.kind in [ItemDef.KIND_GUARD, ItemDef.KIND_USE, ItemDef.KIND_WEAPON] or done.has(id) or DebugInventory.model.slot_refusal(id, slot) != "": continue
			for k in range(8, 14): DebugInventory.model.unequip_slot(k)
			if not DebugInventory.model.equip_slot(id, slot): print("REFUSED ", id, " ", slot, " ", DebugInventory.model.refusal); continue
			DebugInventory.resync()
			done[id] = true
			for b: String in ["attack2", "soul", "guardian", "up+soul", "down+soul", "up+attack2"]:
				for e in so.all_enemies():
					if is_instance_valid(e) and not e.removed: e.position.x += 4000.0 if absf(e.position.x - home.x) < 900.0 else 0.0
				p.fx = home.x; p.fy = home.y; p.position = home; p.facing = 1
				p.hp = p.max_hp; p.mp = p.max_mp
				if d.kind in [5, 9, 10, 11]: sv.add_use_points(ch, id, -99999)   # level 1 again
				for i in 30: await physics_frame
				for t in foes: t.log.clear()
				SePlayer.played.clear()
				var mp0 := p.mp
				ticks = 0
				for k in b.split("+"): Input.action_press(k)
				var low := mp0
				for i in 200:
					await physics_frame
					ticks += 1
					low = minf(low, p.mp)
					if i == 5:
						for k in b.split("+"): Input.action_release(k)
				if slot in [12] and b == "guardian":   # a toggle: off again
					Input.action_press("guardian")
					for i in 4: await physics_frame
					Input.action_release("guardian")
				var first := 999
				var hits := 0
				var gap := 999
				var seen := {}
				for t in foes:
					var last := -999
					for h in t.log:
						first = mini(first, h[0])
						if last >= 0: gap = mini(gap, h[0] - last)
						last = h[0]
						hits += 1
						seen["%.1f/%08x/%d" % [h[1], h[2], int(h[3])]] = true
				if hits > 0 or mp0 - low > 0.5:
					print("K\t%d\t%d\t%d\t%d\t%d\t%s\t%d\t%d\t%d\t%.1f\t%s\t%s\t%.1f" % [ch, d.id, d.kind, d.local_index(), slot, b, first, hits, gap, mp0 - low, "|".join(seen.keys()), "|".join(SePlayer.played.slice(0, 4)), p.soul.int_total if "int_total" in p.soul else -1.0])
	quit()
