# Tool: godot --headless --fixed-fps 60 --path godot --script res://tests/tools/chaos_run.gd -- 00_00 [seconds] [char id] [seed] [hard] [gear]
# One stage, one character with random input, put to a random open spot near an enemy every 4 s, all levers pulled now and then. The run is judged by its log
# (SCRIPT ERROR / ERROR lines) and by the checks printed as BAD: an enemy with a NaN / far away position, a walker inside solid ground for 2 s, too many nodes.
# "gear": every 8 s each of the 15 equipment slots gets a random item the character may wear (weapons, armour, souls, spells, use items), put on as the Grimoire does it.
extends SceneTree

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var a := OS.get_cmdline_user_args()
	var id: String = a[0]
	var secs := float(a[1]) if a.size() > 1 else 60.0
	var ch := int(a[2]) if a.size() > 2 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(a[3]) if a.size() > 3 else 1
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	l.build(host, id, [{"char": ch, "color": 0}], 0, "hard" in a)
	var so: StageObjects = l.objs
	var hit: StageHit = so.hit
	var p: Player = so.players[0]
	var gear := "gear" in a
	var by_slot := {}   # slot -> ids the character may put there
	if gear:
		var sv := SaveData.current()
		SaveData.sel_char = ch
		for i in SaveData.ITEM_COUNT:
			if ItemDef.of(i) != null: sv.set_count(i, 9)
		DebugInventory.model = DebugInventoryModel.for_save(sv, ch)
		host.add_child(DebugInventory.create(p.soul.soul_slots(), p))
		for slot in 15:
			by_slot[slot] = range(SaveData.ITEM_COUNT).filter(func(i: int) -> bool: return ItemDef.of(i) != null and DebugInventory.model.slot_refusal(i, slot) == "")
		print("GEAR ", by_slot.values().map(func(v: Array) -> int: return v.size()))
	for i in 200: await physics_frame
	var acts := InputMap.get_actions().filter(func(n: StringName) -> bool: return not String(n).begins_with("ui_") and not String(n).begins_with("menu_"))
	var held := {}
	var stuck := {}
	var said := {}
	var nodes0 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var peak := nodes0
	var t := 0
	while t < int(secs * 60.0):
		t += 1
		if t % 6 == 0:
			for k in 2:
				var n: StringName = acts[rng.randi() % acts.size()]
				if held.has(n) or rng.randf() < 0.4:
					Input.action_release(n); held.erase(n)
				else:
					Input.action_press(n); held[n] = true
		if t % 240 == 0:
			var es := so.all_enemies().filter(func(e: Variant) -> bool: return is_instance_valid(e) and not e.removed)
			if not es.is_empty() and is_instance_valid(p):
				var e: Node2D = es[rng.randi() % es.size()]
				for tries in 30:
					var q := e.position + Vector2(rng.randf_range(-160, 160), rng.randf_range(-90, 10))
					if not hit.solid(int(q.x), int(q.y)) and not hit.solid(int(q.x), int(q.y) - 40):
						p.fx = q.x; p.fy = q.y; p.position = q.floor()
						break
			if is_instance_valid(p):
				p.hp = p.max_hp
				if gear: p.mp = p.max_mp   # spells and souls keep firing
		if gear and t % 480 == 1:
			var worn := []
			for slot in 15:
				var ids: Array = by_slot[slot]
				if not ids.is_empty():
					var pick: int = ids[rng.randi() % ids.size()]
					if DebugInventory.model.equip_slot(pick, slot): worn.append(pick)
			DebugInventory.resync()
			print("WEARS %d %s" % [t, worn])
		if t % 700 == 0:
			for c in so.get_children():
				if c is LeverSwitch and rng.randf() < 0.5: c.message()
		await physics_frame
		if t % 30 == 0:
			peak = maxf(peak, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			for e in so.all_enemies():
				if not is_instance_valid(e) or e.removed: continue
				var nm: String = e.get_script().resource_path.get_file()
				if not e.position.is_finite() or e.position.x < -400 or e.position.y < -400 or e.position.x > hit.w * 16 + 400 or e.position.y > hit.h * 16 + 400:
					if not said.has(nm): said[nm] = true; print("BAD far ", nm, " ", e.position, " state ", e.get("state"))
				if e.get("exe_terrain") != null and e.exe_terrain.registered and e.hp > 0.0:
					var tr: EnemyTerrain = e.exe_terrain   # the middle of the body: between the head and foot probes (a flyer's point is its centre), else 12 px above the feet
					var pt: Vector2 = e.position + e.exe_pt + ((tr.feet[0] + tr.heads[0]) * 0.5 if tr.n_feet > 0 and tr.n_heads > 0 else Vector2(0, -12))
					stuck[e] = stuck.get(e, 0) + 1 if hit.tile_px(int(pt.x), int(pt.y)) == 3 else 0
					if stuck[e] == 4: print("BAD in the ground ", nm, " ", e.position, " state ", e.get("state"))
	for n in held: Input.action_release(n)
	print("DONE %s char %d: %d s, enemies left %d, nodes %d -> peak %d" % [id, ch, int(secs), so.all_enemies().filter(func(e: Variant) -> bool: return is_instance_valid(e) and not e.removed).size(), nodes0, peak])
	quit()
