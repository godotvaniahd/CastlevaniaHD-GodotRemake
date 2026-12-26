# Tool: godot --headless --fixed-fps 60 --path godot --script res://tests/tools/item_sweep.gd -- <char 1..11> [first slot] [last slot] [water | slope | hurt | fall]
# Every item the character may wear, in every slot that takes it, used with each action button (standing, up, down, in the air, held for a second). After each
# use the player must be able to walk again within 8 s. "water": stage 00_09 on its flooded floor; "slope": on a slope; "hurt": hit by an enemy 4 frames after the
# press; "fall": pressed while falling from 120 px. Prints BAD with item, slot and use when he cannot, and the usual script errors show up by themselves.
extends SceneTree
const BUTTONS := ["attack", "attack2", "soul", "guardian"]
var USES := ["tap", "up", "down", "air", "hold"]
var how := ""
var p: Player
var so: StageObjects
var home := Vector2.ZERO

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var a := OS.get_cmdline_user_args()
	var ch := int(a[0])
	how = a[3] if a.size() > 3 else ""
	if how != "": USES = ["tap", "down", "air"] if how == "hurt" else ["tap", "up", "down"]
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	l.build(host, "00_09" if how == "water" else "00_00", [{"char": ch, "color": 0}], 0, false)
	so = l.objs
	p = so.players[0]
	var sv := SaveData.current()
	SaveData.sel_char = ch
	for i in SaveData.ITEM_COUNT:
		if ItemDef.of(i) != null: sv.set_count(i, 9)
	sv.init_all_characters()   # as the main menu does; without it every character fires its start item only
	DebugInventory.model = DebugInventoryModel.for_save(sv, ch)
	host.add_child(DebugInventory.create(p.soul.soul_slots(), p))
	for i in 240: await physics_frame
	home = _place()
	p.fx = home.x; p.fy = home.y; p.position = home
	print("HOME ", how, " ", home, " water ", _wet(home + Vector2(0, -20)))
	var n := 0
	var bad := 0
	var start := _scalars()
	for slot in range(int(a[1]) if a.size() > 1 else 0, (int(a[2]) if a.size() > 2 else 14) + 1):
		var seen := {}
		for id in SaveData.ITEM_COUNT:
			var d := ItemDef.of(id)
			if d == null or d.kind in [ItemDef.KIND_GUARD, ItemDef.KIND_USE] or DebugInventory.model.slot_refusal(id, slot) != "" or not DebugInventory.model.equip_slot(id, slot): continue
			DebugInventory.resync()
			if seen.is_empty(): print("SLOT ", slot, " kind ", d.kind)
			seen[id] = true
			n += 1
			if l.session.hud != null: l.session.hud.elapsed = 0.0   # or the stage time runs out after 30 minutes
			for e in so.all_enemies():
				if is_instance_valid(e) and not e.removed and e.hp > 0.0: e.hp = 1.0; e.receive_hit(9999.0)
			for b in BUTTONS:
				if d.kind == ItemDef.KIND_WEAPON and b in ["soul", "guardian"]: continue
				for u in USES:
					await _use(b, u)
					var t := await _walks()
					if t < 0:
						bad += 1
						print("BAD char %d item %d slot %d %s %s: does not walk; state %d anim %s air %s at %s" % [ch, id, slot, b, u, p.exe_state, p.cur_anim,
							not p.on_ground, p.position])
						if bad == 1:
							var now := _scalars()
							print("DIFF menu mode %d, " % GameInput.menu_mode, ", ".join(now.keys().filter(func(k: String) -> bool: return str(now[k]) != str(start.get(k))).map(func(k: String) -> String: return "%s %s -> %s" % [k, start.get(k), now[k]])))
						await _reset()
	print("SWEPT char %d: %d items, %d bad" % [ch, n, bad])
	quit()

func _scalars() -> Dictionary:   # the plain values of the player and his parts
	var out := {}
	for c: Node in [p] + p.get_children():
		if c.get_script() == null: continue
		for q in c.get_property_list():
			if q.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and q.type in [TYPE_INT, TYPE_BOOL, TYPE_FLOAT, TYPE_STRING, TYPE_OBJECT, TYPE_NIL]:
				out[("" if c == p else c.get_script().resource_path.get_file().get_basename() + ".") + q.name] = c.get(q.name)
	return out

func _use(b: String, u: String) -> void:
	p.hp = p.max_hp
	p.mp = p.max_mp
	if p.position.distance_to(home) > 160.0: await _reset()
	match u:
		"up": Input.action_press("up")
		"down": Input.action_press("down")
		"air":
			Input.action_press("jump")
			for i in 12: await physics_frame
			Input.action_release("jump")
	if how == "fall":
		p.fy -= 120.0; p.position.y -= 120.0; p.on_ground = false
	for i in 3: await physics_frame
	Input.action_press(b)
	if how == "hurt":
		for i in 4: await physics_frame
		p.damage.take_hit(5.0, p.position.x + 20.0, randf() < 0.5)
	for i in (60 if u == "hold" else 3): await physics_frame
	Input.action_release(b)
	Input.action_release("up")
	Input.action_release("down")
	for i in 6: await physics_frame

func _walks() -> int:   # frames until a walk of 6 px works, -1 = not within 8 s
	var t := 0
	while t < 480:
		var dir := "right" if p.position.x < home.x else "left"
		var x0 := p.position.x
		Input.action_press(dir)
		for i in 10: await physics_frame
		Input.action_release(dir)
		t += 12
		if absf(p.position.x - x0) > 6.0 and p.on_ground: return t
		for i in 2: await physics_frame
	return -1

# The spot for the run: the start, or the first wide flooded / sloping floor.
func _place() -> Vector2:
	if how != "water" and how != "slope": return p.position
	var hit := so.hit
	var best := p.position
	for ty in range(4, hit.h - 2):
		for tx in range(8, hit.w - 8):
			var q := Vector2(tx * 16 + 8, ty * 16)
			var ok := true
			for k in range(-5, 6):
				var under := hit.tile_px(int(q.x) + 16 * k, int(q.y) + 8)
				if how == "water" and ((under & 3) != 3 or not _wet(q + Vector2(16 * k, -20))): ok = false
				for up in range(1, 6):
					if how == "water" and hit.solid(int(q.x) + 16 * k, int(q.y) - 16 * up + 8): ok = false
				if not ok: break
			if how == "water" and ok: return q
			if how == "slope" and hit.tile_px(int(q.x), int(q.y) + 8) in [129, 131] and hit.tile_px(int(q.x) + 16, int(q.y) + 8) in [161, 163]:
				var free := true
				for up in range(1, 6):
					for k in range(-3, 4):
						if hit.solid(int(q.x) + 16 * k, int(q.y) - 24 - 16 * up): free = false
				if free: return q + Vector2(0, -8)
	return best

func _wet(q: Vector2) -> bool:
	return p.in_water_at.is_valid() and p.in_water_at.call(q)

func _reset() -> void:
	for x in ["left", "right", "up", "down", "jump"] + BUTTONS: Input.action_release(x)
	for i in 30: await physics_frame
	p.fx = home.x; p.fy = home.y; p.position = home
	DebugInventory.resync()
	for i in 60: await physics_frame
