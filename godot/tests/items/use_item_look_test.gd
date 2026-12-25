# suite-timeout: 90
# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/items/use_item_look_test.gd
# What using an item shows and sounds like (0x8245b100 tail, 0x8244e268, 0x8244e3c8, 0x82454070, 0x824490c8, 0x822383e8): SE 0xb7, the green / blue number, the body glow,
# the stat texts, and the potion effect of High Potion, Potion and Super Potion.
extends SceneTree
var th := TestHarness.new(self)

func _use(local: int) -> int:
	return 2321 + local

func _kids(n: Node, script_name: String) -> Array:
	return n.get_children().filter(func(c: Node) -> bool: return c.get_script() != null and c.get_script().get_global_name() == script_name and not c.is_queued_for_deletion())

func _initialize() -> void:
	GameInput.setup()
	var save := SaveData.new_game()
	SaveData.set_current(save)
	await process_frame
	var p := Player.new()
	var w := Node2D.new()
	root.add_child(w)
	w.add_child(p)
	p.position = Vector2(200, 200)
	p.set_physics_process(false)
	await process_frame
	var ch := SaveData.sel_char
	var use := func(local: int) -> bool:
		SePlayer.recent.clear()
		for c in w.get_children():
			if c != p:
				c.free()
		save.acquire(_use(local), 1)
		save.set_equip(ch, 14, _use(local))
		save.set_use_count(ch, 1)
		return UseItem.use(p, save, ch)
	var heard := func() -> bool: return SePlayer.recent.any(func(r: Array) -> bool: return r[0] == SePlayer.cue(0xb7))
	# Potion: HP +25
	p.hp = 10.0
	th.check("a Potion is used", use.call(1) and p.hp == 35.0, str(p.hp))
	th.check("Potion: use sound SE 0xb7", heard.call(), str(SePlayer.recent))
	var nums := _kids(w, "DamageNumber")
	th.check("Potion: one number over the player", nums.size() == 1, str(nums.size()))
	var fx := _kids(w, "PotionEffect")
	th.check("Potion: the potion effect at the body centre", fx.size() == 1 and fx[0].position == p.target_point(), str(fx.size()))
	var looks := _kids(p, "PlayerStatusLook")
	th.check("Potion: the body glows green", looks.size() == 1 and looks[0].get("type") == 0, str(looks.size()))
	if fx.size() == 1:
		var e = fx[0]
		for i in 12:
			e.step(1.0 / 60.0)
		th.check_near("potion effect at 0.2 s: spiral alpha 255", e.spiral.modulate.a, 1.0, 0.01)
		th.check_near("... ring alpha 170 of 255", e.ring.modulate.a, 170.0 / 255.0, 0.01)
		th.check_near("... both shrink 0.005 per update", e.ring.scale.x, 0.94, 0.0001)
		th.check_near("... the ring turned 12 x 0.02 rad clockwise", e.ring.rotation, 0.24, 0.0001)
		th.check_near("... the spiral 0.1 rad per update, 0.0004 more each", e.spiral.rotation, 12 * 0.1 + 0.0004 * 78, 0.0001)
		for i in 50:
			if is_instance_valid(e) and not e.is_queued_for_deletion():
				e.step(1.0 / 60.0)
		th.check("the potion effect is gone after 1 s", not is_instance_valid(e) or e.is_queued_for_deletion())
	# Mind Up: MP
	p.mp = 0.0
	var mp_item := -1
	var buff := -1
	for l in range(0, 0x3d):
		var d := ItemDef.of(_use(l))
		if d == null or d.kind != ItemDef.KIND_USE:
			continue
		if mp_item < 0 and d.use_type() == 1 and d.use_period() == 0:
			mp_item = l
		if buff < 0 and d.use_duration() > 0 and d.use_stat_values().count(0) == 4 and d.use_stat_values()[1] > 0:
			buff = l
	for c in _kids(p, "PlayerStatusLook"):
		c.free()
	th.check("an MP item is used", mp_item >= 0 and use.call(mp_item) and p.mp > 0.0, "%d" % mp_item)
	nums = _kids(w, "DamageNumber")
	th.check("MP item: one number, no potion effect", nums.size() == 1 and _kids(w, "PotionEffect").is_empty(), str(nums.size()))
	looks = _kids(p, "PlayerStatusLook")
	th.check("MP item: the body glows blue", looks.size() == 1 and looks[0].get("type") == 3, str(looks.size()))
	if buff >= 0:
		th.check("a food with INT is used", use.call(buff), str(buff))
		var tx := _kids(w, "GuardText")
		th.check("food: the INT text (frame 580)", tx.size() == 1 and tx[0].frame_no == 580, str(tx.map(func(g): return g.frame_no)))
		th.check("food: use sound", heard.call())
	else:
		print("no item with INT only")
	th.check_eq("text frames STR INT CON MND LCK", range(5, 10).map(func(t: int) -> int: return GuardText.frame_of(t)), [562, 580, 574, 568, 586])
	# a cure with nothing to cure: nothing happens at all
	use.call(38)
	th.check("Uncurse Potion without a curse: no sound", not heard.call())
	th.finish()
