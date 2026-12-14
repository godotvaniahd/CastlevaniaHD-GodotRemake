# Headless test: godot --headless --path godot --script res://tests/gimmicks/chest_test.gd   (docs/roadmap/M1/24)
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	GameInput.setup()
	th.check("interact action exists", InputMap.has_action("interact"))
	# item tables: base rows (kind -> count), installed DLC rows after them (ItemCatalog)
	var counts := {3: 135, 4: 231, 5: 12, 6: 53, 7: 5, 12: 11, 13: 62}
	var bundled := true
	for k in counts:
		bundled = bundled and ItemCatalog.base_count(k) == counts[k]
	th.check("base item tables present", bundled)
	_dlc_rows()

	# every chapter-1 stage: pair categories must be mapped (cat 8-11 not yet mapped), groups must hit records
	var mapped_cats := [0, 1, 2, 3, 4, 5, 6, 7, 12, 13, 14]
	var unmapped := 0
	var group_miss := 0
	var n_all := 0
	for sid in ["00_00", "00_01", "00_02", "00_05", "00_07", "00_08"]:
		for o in StageObjects.load_data(sid).get("objects", []):
			if o.name != "treasureBox" or int(o.mode) != 0:
				continue
			n_all += 1
			for pr in o.fields.pairs:
				var cat := (int(pr[0]) >> 16) & 0xffff
				if cat not in mapped_cats:
					unmapped += 1
			for g in [int(o.fields.p2), int(o.fields.p3)]:
				if g < 0:
					continue
				var hits := 0
				for t in GimmickChest.GROUP_TABLES:
					for r in ItemCatalog.table(t[0]):
						if int(r.get(t[1], -1)) == g and int(r.get(t[2], 0)) != 0:
							hits += 1
				if hits == 0:
					group_miss += 1
					print("  group ", g, " has no records in stage ", sid)
	th.check("chest pairs use mapped categories (ch1 has no cat 8-11)", unmapped == 0, str(unmapped))
	th.check("every chest group value matches records", group_miss == 0, str(group_miss))
	th.check("ch1 chests counted (6 stages, normal mode)", n_all > 17, str(n_all))

	var so := StageObjects.new()
	so.data = StageObjects.load_data("00_00")
	root.add_child(so)
	var chests := []
	for o in so.data.get("objects", []):
		if o.name == "treasureBox" and int(o.mode) == 0:
			chests.append(GimmickChest.add_to(so, o))
	var by_type := {}
	for c in chests:
		by_type[c.type] = by_type.get(c.type, 0) + 1
	th.check("17 treasureBox in stage00", chests.size() == 17, str(chests.size()))
	# palette: 0 brown small (type 0) 3 + red-brown big (type 2) 4 = 7 brown; type 3 blue 5; type 1 green 2; type 5 purple 2; type 4 gold 1
	th.check("type counts 3/2/4/5/1/2", by_type == {0: 3, 1: 2, 2: 4, 3: 5, 4: 1, 5: 2}, str(by_type))
	th.check("palette table", GimmickChest.PALETTE == [0, 0, 1, 2, 3, 4, 0])

	# solo pool for every stage00_00 chest: never empty, never only the fallback (empty-pool) item
	var fallback_only := 0
	for c in chests:
		var entries: Array = c.pool(1)[0]
		var only_fallback: bool = entries.size() == 1 and entries[0][0] == GimmickChest.FALLBACK_ITEM
		if only_fallback or entries.is_empty():
			fallback_only += 1
			print("  pool empty/fallback at ", c.position, " type ", c.type)
	th.check("every stage00_00 chest has a real pool", fallback_only == 0, str(fallback_only))

	var c0: GimmickChest = _first(chests, 0)
	var pl: Array = c0.pool(1)
	th.check("type 0 weighted entry = 100 gold x2500", pl[1] == 1 and pl[0][0] == [4, 2500], str(pl[0][0]))
	var money := 0
	for i in 4000:
		if c0.roll(1, 0, 0, 0) == 4: money += 1
	th.check("type 0 money ~25%", absf(money / 4000.0 - 0.25) < 0.03, str(money / 4000.0))
	var c2: GimmickChest = _first(chests, 2)
	var all500 := true
	for i in 200:
		all500 = all500 and c2.roll(1, 300, 0, 0) == 5
	th.check("type 2 always 500 gold", all500)
	th.check("Summon Spirit (1852) Alucard only", GimmickChest.allowed(1852, 2) and not GimmickChest.allowed(1852, 1))
	var c3: GimmickChest = _first(chests, 3)
	var grp: Array = c3.pool(1)[0]
	th.check("blue solo pool = set group 10 only", c3.pool(1)[1] == 0 and grp.size() > 0, str(grp.size()))

	# open: range, first opener only, boss signal, co-op blue = Water of Life
	var p := Node2D.new()
	root.add_child(p)
	p.position = c3.position + Vector2(100, 0)
	th.check("out of range: no open", not c3.try_open(p))
	p.position = c3.position + Vector2(10, -1)
	c3.coop = true
	th.check("open in range", c3.try_open(p))
	th.check("co-op blue gives Water of Life", c3.item == GimmickChest.WATER_OF_LIFE, str(c3.item))
	th.check("second open refused", not c3.try_open(p))
	var c4: GimmickChest = _first(chests, 4)
	var got := [false]
	c4.boss_chest_opened.connect(func(_c): got[0] = true)
	th.check("boss chest starts hidden in the air (state 2)", c4.state == GimmickChest.S_HIDDEN and c4.dormant and not c4.try_open(p, 1))
	c4.set_dormant(false)
	p.position = c4.position + Vector2(0, -1)
	c4.try_open(p, 1)
	th.check("boss chest signal", got[0])
	var zok := true
	for c in chests:
		zok = zok and c.z_index == DrawOrder.layer_depth(3, 14934.464 if c.type == 4 else 5131.072) and c.z_index < DrawOrder.PLAYER
	th.check("chest z: depth 5131.072 (type 4: 14934.464) = behind the players", zok)
	# fix 16: the prompt gate 0x82449450 (Player.exe_can_act): skeleton / weapon art (busy skill) / petrified get no prompt and RT does not open; hurt and mid swing do
	var c5: GimmickChest = _first(chests, 0)
	var rp := Player.new()
	root.add_child(rp)
	rp.set_physics_process(false)
	rp.position = c5.position + Vector2(0, -1)
	th.check("gate: a plain player in the area reaches the chest", c5.reaches(rp) and rp.exe_can_act())
	rp.set_meta("skeleton", true)
	th.check("gate: a skeleton gets no prompt, RT does not open", not c5.reaches(rp) and not c5.try_open(rp) and not c5.opened)
	rp.remove_meta("skeleton")
	var sk := BusySkill.new()
	rp.skill = sk
	th.check("gate: a player in a weapon art / RB hold (busy skill) gets no prompt", not c5.reaches(rp) and not c5.try_open(rp))
	rp.skill = null
	if rp.ailments == null:
		rp.ailments = PlayerAilments.new()
	rp.ailments.has[PlayerAilments.STONE] = true
	th.check("gate: a petrified player gets no prompt", not c5.reaches(rp) and not c5.try_open(rp))
	rp.ailments.has[PlayerAilments.STONE] = false
	rp.hurt_t = 0.3
	th.check("gate: a player in a hurt state still gets the prompt", c5.reaches(rp))
	rp.hurt_t = 0.0
	rp.held_by = rp
	th.check("gate: a grabbed player gets no prompt", not c5.reaches(rp))
	rp.held_by = null
	th.check("gate: back to normal reaches again and RT opens", c5.reaches(rp) and c5.try_open(rp))
	th.finish()

# Installed DLC rows (0x8246d6a8 count) are in the group pools, in table order, and pass the character check of 0x823c98b0.
func _dlc_rows() -> void:
	var dlc := []   # [item id, kind, row] of every installed DLC row that a group pool can hold
	for t in GimmickChest.GROUP_TABLES:
		var recs := ItemCatalog.table(t[0])
		for i in range(ItemCatalog.base_count(t[0]), recs.size()):
			if int(recs[i].get(t[1], -1)) >= 0 and int(recs[i].get(t[2], 0)) != 0:
				dlc.append([GimmickChest.BASE[t[0]] + i, t, recs[i]])
	th.check("DLC rows with a set group are installed", not dlc.is_empty())
	if dlc.is_empty():
		return
	var id: int = dlc[0][0]
	var t: Array = dlc[0][1]
	var kind := 0
	for k in range(1, 12):
		if kind == 0 and GimmickChest.allowed(id, k):
			kind = k
	th.check("a DLC row passes the character check", kind > 0, str(id))
	var c := GimmickChest.new()
	c.p2 = int(dlc[0][2][t[1]])
	var pooled: Array = c.pool(kind)[0].map(func(e): return e[0]).filter(func(i): return GimmickChest.category(i) == t[0])
	th.check("group pool holds the DLC row", pooled.has(id), str(id))
	var sorted := pooled.duplicate()
	sorted.sort()
	th.check("base rows before DLC rows (table order)", pooled == sorted)
	c.p2 = -1
	c.pairs = [[(t[0] << 16) | (id - GimmickChest.BASE[t[0]]), 100]]
	th.check("a weighted DLC pair is in the pool", c.pool(kind)[0] == [[id, 1000]] and c.pool(kind)[1] == 1)
	c.free()


class BusySkill extends CharacterSkill:
	func busy() -> bool:
		return true


func _first(a: Array, t: int) -> GimmickChest:
	for c in a:
		if c.type == t: return c
	return null
