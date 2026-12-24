# Headless test: godot --headless --path godot --script res://tests/items/ch1_loot_audit_test.gd
# Chapter 1 (stage 00_00) loot audit for solo Soma (char kind 1): every treasureBox roll, the boss chest, the searchSwitch spot and the setItem pickups.
# Prints a table (chest, type, colour, every possible item with name / category / odds) and checks that each item is a real, named item that
# Soma may get, is given into the save (souls raise the soul level), has a pickup notice text and a pickup icon.
extends SceneTree
var th := TestHarness.new(self)
const KIND := 1
const COLOURS := ["brown", "green", "red-brown", "blue", "gold", "purple", "small brown"]   # palette per type, chest_test.gd comment
const ROLLS := 20000

class Stub extends Node2D:
	var save := SaveData.new_game()
	var gold := 0
	var mp := 0.0
	var max_mp := 100.0
	var mp_recovery := 0.0

func _init() -> void:
	GameInput.setup()
	var data := StageObjects.load_data("00_00")
	var boxes := []
	for o in data.get("objects", []):
		if o.name == "treasureBox" and int(o.mode) == 0:
			boxes.append(o)
	th.check("17 treasureBox in 00_00", boxes.size() == 17, str(boxes.size()))
	var seen := {}   # item id -> first chest label
	var bad := 0
	for o in boxes:
		var c := GimmickChest.new()
		var f: Dictionary = o.fields
		c.type = int(f.type)
		c.p2 = int(f.p2)
		c.p3 = int(f.p3)
		c.pairs = f.pairs
		c.rng.seed = 1234 + int(o.index)
		var pl: Array = c.pool(KIND)
		var entries: Array = pl[0]
		var weighted: int = pl[1]
		var counts := {}
		for i in ROLLS:
			var id := c.roll(KIND, 0, 0, 0)
			counts[id] = counts.get(id, 0) + 1
		print("chest #%d type %d (%s) at (%d, %d) p2=%d p3=%d: %d weighted + %d group items" % [int(o.index), c.type, COLOURS[c.type], int(o.x), int(o.y), c.p2, c.p3, weighted, entries.size() - weighted])
		var in_pool := true
		for id in counts:
			in_pool = in_pool and entries.any(func(e): return e[0] == id)
		th.check("#%d every roll result is in its pool" % int(o.index), in_pool)
		th.check("#%d pool not empty and not only the 2000G fallback" % int(o.index), entries.size() > 0 and not (entries.size() == 1 and entries[0][0] == GimmickChest.FALLBACK_ITEM))
		var solo_blue_ok: bool = c.type != GimmickChest.BLUE or weighted == 0   # blue solo = group p2 only (no set.dat pairs)
		th.check("#%d blue chest rolls group p2 only" % int(o.index), solo_blue_ok)
		var shown := 0
		for e in entries:
			var id: int = e[0]
			var label := _describe(id)
			var odds := "%.1f%%" % (100.0 * counts.get(id, 0) / ROLLS)
			if shown < 14 or e[1] > 0:   # group pools can hold 100+ items: show the weighted ones and the first group items
				print("    %-5d cat %-2d w=%-5d seen %-6s %s" % [id, GimmickChest.category(id), e[1], odds, label])
			shown += 1
			if not seen.has(id):
				seen[id] = int(o.index)
			if not _item_ok(id):
				bad += 1
		if shown > 14:
			print("    ... %d items in total" % entries.size())
	th.check("every possible chest item is real, named, allowed, given, announced and iconned", bad == 0, "bad=%d of %d distinct" % [bad, seen.size()])

	# boss chest (#96): pair 0x60001 = soul item 1652
	var boss: Dictionary = boxes.filter(func(o): return int(o.fields.type) == GimmickChest.BOSS)[0]
	var bc := GimmickChest.new()
	bc.type = GimmickChest.BOSS
	bc.p2 = int(boss.fields.p2)
	bc.p3 = int(boss.fields.p3)
	bc.pairs = boss.fields.pairs
	var bp: Array = bc.pool(KIND)[0]
	var soul_entry: Array = bp.filter(func(e): return e[0] == 1652 and e[1] > 0)
	th.check("boss chest holds soul 1652 (Gergoth) at weight 80 x 10", soul_entry.size() == 1 and soul_entry[0][1] == 800, str(soul_entry))
	var d := ItemDef.of(1652)
	print("boss chest pair 0x60001 -> item 1652 = ", d.item_name if d else "?", " kind ", d.kind if d else -1)
	th.check("1652 is the soul Gergoth", d != null and d.kind == ItemDef.KIND_SOUL and d.item_name == "Gergoth")

	# souls: a soul item raises the soul level like a kill drop (SomaSouls.absorb)
	var souls_seen := 0
	for id in seen:
		if GimmickChest.category(id) != 6:
			continue
		souls_seen += 1
		var st := Stub.new()
		var ss := SomaSouls.new()
		ss.save = st.save
		var sid := int(ItemCatalog.row(id).id)
		th.check("soul %d (%s) item_id round trip" % [id, ItemDef.of(id).item_name], SomaSouls.item_id(sid) == id)
		var l0 := ss.level_of(sid)
		GimmickChest.new()._give(st, id)
		th.check("soul %d chest gift raises level 0 -> 1" % id, l0 == 0 and ss.level_of(sid) == 1, str(ss.level_of(sid)))
		st.free()
	print("souls in chests: ", souls_seen)

	# the stage objects: search switch and setItem
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var p := Player.new()
	p.hit = hit
	p.position = Vector2(400, 400)
	root.add_child(p)
	p.set_physics_process(false)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", [p])
	var sw: GimmickSearchSwitch = null
	for m in so.movers:
		if m is GimmickSearchSwitch:
			sw = m
	th.check("searchSwitch found", sw != null)
	if sw != null:
		th.check("searchSwitch gives special 7323 at (384, 1256)", sw.item == 7323 and sw.item_pos == Vector2(384, 1256), "%d %s" % [sw.item, sw.item_pos])
		var sd := ItemDef.of(sw.item)
		print("searchSwitch item ", sw.item, " = ", sd.item_name if sd else "?", " (kind ", sd.kind if sd else -1, ", ", sd.kind_name() if sd else "", ")")
		th.check("special 7323 is Bell (LOOT-1)", sd != null and sd.item_name == "Bell")
		th.check("special 7323 passes the item checks", _item_ok(7323, false))
		var before := so.pickups.size()
		p.position = sw.position + p.position - p.body_rect().get_center()   # body centre on the spot
		sw.update(0.016, [p])
		th.check("stepping on the spot spawns one persistent pickup", sw.done and so.pickups.size() == before + 1)
		var pk: Pickup = so.pickups[so.pickups.size() - 1]
		th.check("pickup is 7323 at the spot, never expires", pk.id == 7323 and pk.persistent and pk.position == Vector2(384, 1256))
		var st2 := Stub.new()
		p.set("save", st2.save)
		pk.players = [p]
		pk.position = Vector2(384, 1256)
		for i in 240:
			if not is_instance_valid(pk) or pk.done:
				break
			pk._physics_process(0.016)
			if not pk.done and pk._state == 4:
				p.position = pk.position
		th.check("Soma can collect it: seen, not stored (LOOT-3)", p.save.seen(7323) and p.save.count(7323) == 0 and not p.save.owned_once(7323), str(p.save.item_byte(7323)))
		st2.free()
	var set_items := 0
	var set_bad := 0
	for o in data.get("objects", []):
		if o.name != "setItem":
			continue
		for e in GimmickSetItem.entries(o.params):
			set_items += 1
			print("setItem #%d at (%d, %d): %s" % [int(o.index), e[0], e[1], _describe(e[2])])
			if e[2] == 0 or not _item_ok(e[2], false):
				set_bad += 1
	th.check("5 setItem pickups, all real items Soma can take", set_items == 5 and set_bad == 0, "%d bad %d" % [set_items, set_bad])
	var placed := so.pickups.filter(func(x): return x.persistent and x.id >= 2321 and x.id < 7321)
	th.check("setItem pickups are placed in the stage", placed.size() >= 4, str(placed.size()))
	th.finish()


func _describe(id: int) -> String:
	if Pickup.GOLD.has(id):
		return "%dG (money)" % Pickup.GOLD[id]
	if Pickup.HEART_MP.has(id):
		return "heart %d MP" % Pickup.HEART_MP[id]
	var d := ItemDef.of(id)
	return "%s [%s]" % [d.item_name if d else "<NO DEF>", d.kind_name() if d else "?"]


# One item through every stage of the pick-up path. gold/heart ids have their own pickup look and notice.
func _item_ok(id: int, roll_item := true) -> bool:
	var ok := true
	var cat := GimmickChest.category(id)
	var money := Pickup.GOLD.has(id)
	var heart := Pickup.HEART_MP.has(id)
	if not money and not heart:
		var d := ItemDef.of(id)
		if d == null or d.item_name == "":
			print("  BAD ", id, ": no named ItemDef")
			ok = false
		if PhraseBubble.item_text(id) == "":
			print("  BAD ", id, ": no pickup notice text")
			ok = false
		if not GimmickChest.allowed(id, KIND):
			print("  BAD ", id, ": Soma may not get it")
			ok = false
		if Pickup.ICON_FIELD.has(cat) and ResourceLoader.exists("res://assets/gimmicks/icon/icon00_item.png") and Pickup.icon_texture(id) == null:
			print("  BAD ", id, ": no pickup icon")
			ok = false
		if SaveData.cap(id) < 1:
			print("  BAD ", id, ": save cap 0, acquire would drop it")
			ok = false
	elif money and PhraseBubble.item_text(id) != "%dG" % Pickup.GOLD[id]:
		ok = false
	# delivery
	var st := Stub.new()
	var c := GimmickChest.new()
	c._give(st, id)
	if money:
		ok = ok and st.gold == Pickup.GOLD[id]
	elif not heart:
		var got: bool = st.save.count(id) == 1
		if not got:
			print("  BAD ", id, ": not in the save after _give")
		ok = ok and got
	st.free()
	c.free()
	return ok
