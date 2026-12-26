# Tool: godot --headless --fixed-fps 60 --path godot --script res://tests/tools/art_measure.gd -- <char 1..11> [x | y]
# Every martial art of the character and every weapon art (each weapon whose row carries one, in both hands) is started with its real button command in a real stage
# before a row of targets. One line per art: first hit tick, hits, shortest time between two hits on one target, power / flags / knock-back seen, MP spent, sounds.
# Compare with martialartsset / weaponskillset (0x82451758, 0x8244a450 | 0x82533088, 0x82533878, 0x82533c60 category 4).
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
		if ItemDef.of(i) != null: sv.set_count(i, 9)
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
	var button := "attack2" if a.size() > 1 and a[1] == "y" else "attack"
	var jobs := []   # [name, table row, steps, hand item]
	for id in Grimoire.martial_arts(sv, ch):
		jobs.append(["M", id - Grimoire.MARTIAL_FIRST, MartialArtsPage.STEPS[id - Grimoire.MARTIAL_FIRST], 0])
	for id in SaveData.ITEM_COUNT:
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_WEAPON and WeaponArts.row_of(d) >= 0 and d.can_equip(ch): jobs.append(["W", WeaponArts.row_of(d), [1, 3, 8], id])
	for job in jobs:
		if job[3] != 0:
			p.attack.set_hands(ItemDef.of(job[3]), ItemDef.of(job[3]))
		for e in so.all_enemies():
			if is_instance_valid(e) and not e.removed: e.position.x += 4000.0 if absf(e.position.x - home.x) < 900.0 else 0.0
		p.fx = home.x; p.fy = home.y; p.position = home; p.facing = 1
		p.hp = p.max_hp; p.mp = p.max_mp
		for i in 90: await physics_frame
		for t in foes: t.log.clear()
		SePlayer.played.clear()
		var mp0 := p.mp
		var low := mp0
		ticks = 0
		var last_dir := ""
		for code: int in job[2]:
			var act: String = {0: "up", 1: "down", 2: "left", 3: "right", 4: button if job[0] == "W" else "attack2", 5: "guardian", 6: "jump", 7: "slide", 8: button}.get(code, "")
			if code == 9 or act == "slide" or (job[0] == "M" and code == 8): continue
			if {"up": "down", "down": "up", "left": "right", "right": "left"}.get(act, "") == last_dir and last_dir != "":   # opposite directions: neutral between
				Input.action_release(last_dir)
				await physics_frame
				last_dir = ""
			Input.action_press(act)
			for i in 2: await physics_frame
			if last_dir != "": Input.action_release(last_dir)
			last_dir = act if code < 4 else ""
			await physics_frame
			if code >= 4: Input.action_release(act)
		if last_dir != "": Input.action_release(last_dir)
		for d in ["up", "down", "left", "right"]: Input.action_release(d)
		var st := {}
		for i in 220:
			await physics_frame
			ticks += 1
			low = minf(low, p.mp)
			st[p.exe_state] = true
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
		print("A\t%d\t%s\t%d\t%d\t%s\t%d\t%d\t%d\t%.1f\t%s\t%.1f\t%.1f\t%s" % [ch, job[0], job[1], job[3], button, first, hits, gap, mp0 - low, "|".join(seen.keys()), p.attack.hand_power(0) if p.attack != null else 0.0, p.attack.hand_power(1) if p.attack != null else 0.0, "|".join(SePlayer.played.slice(0, 6))])
	quit()
