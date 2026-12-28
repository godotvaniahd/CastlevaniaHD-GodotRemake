# Headless test: godot --headless --path godot/godot --script res://tests/combat/object_hit_effect_test.gd
# A player's hit on a shot with HP (shot base 0x82484918: Brauner's stone, Yorick's skull, Beelzebub's fly) and on an attack switch (0x823b8e88, the hammer lever of 00_02) shows the hit effect
# 0x82228d38 (mode 0, no blood): spark and hit sound at the contact point of the two shapes; slash = palette row 0xd5 + SE 0x2a, ice = its own spark and sound. Shots with HP also show the number.
# Until 2026-12-28 stone and skull had the wrong colours and no sound, fly and switch nothing at all.
extends SceneTree
var th := TestHarness.new(self)
var so: StageObjects
var p: Player

func _hit(what: String, target: Node2D, rect: Rect2, number: bool) -> void:
	for ice in [false, true]:
		var fl := 0x200 if ice else 0x20
		var before := target.get_parent().get_children()
		SePlayer.played.clear(); SePlayer.played_pos.clear(); SePlayer.recent.clear()
		if "cool" in target: target.cool = 0.0
		var box := Rect2(rect.get_center() + Vector2(1, -6), Vector2(30, 20))
		var want := HitCheck.contact_point(box, rect)
		p.attack.hit_targets([box], {}, 10.0, fl, {}, 0.5)
		var fresh := target.get_parent().get_children().filter(func(c: Node) -> bool: return not c in before)
		var sp := fresh.filter(func(c: Node) -> bool: return c is HitSpark)
		var n := "%s, %s" % [what, "ice" if ice else "slash"]
		th.check_eq(n + ": one spark", sp.map(func(c: HitSpark) -> String: return String(c.animation)), ["a014" if ice else "a063"])
		if sp.size() == 1:
			th.check_eq(n + ": palette row", sp[0].material.get_shader_parameter("palette_offset"), null if ice else 0xd5)
			th.check("%s: at the contact point %s (%s)" % [n, want, sp[0].position], sp[0].position.distance_to(want) < 0.6)
		th.check(n + ": hit sound %s in %s" % [SePlayer.hit_cue(fl if ice else 0), SePlayer.played], SePlayer.hit_cue(fl if ice else 0) in SePlayer.played)
		th.check_eq(n + ": damage number", fresh.any(func(c: Node) -> bool: return c is DamageNumber), number)

func _init() -> void:
	create_timer(80.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	l.build(host, "00_02", [{"char": 1, "color": 0}], 0, false)
	so = l.objs
	p = so.players[0]
	p.use_script = true
	for i in 5: await physics_frame
	host.process_mode = Node.PROCESS_MODE_DISABLED
	for e in so.all_enemies(): e.removed = true
	var sws := so.candles.filter(func(c: Variant) -> bool: return c is GimmickAttackSwitch)
	th.check("00_02 has attack switches", not sws.is_empty())
	so.candles.assign(sws.slice(0, 1))
	if not sws.is_empty():
		p.position = sws[0].position
		_hit("hammer switch", sws[0], sws[0].hurt_rect(), false)
	so.candles.clear()
	var at := p.position
	for k in 3:
		so.bones.clear()
		var o: Node2D
		if k == 0:
			o = BraunerStone.new()
		elif k == 1:
			o = EnemyYorickSkull.new()
		else:
			o = DllShotPsBeelFly.new()
		if "hp" in o: o.hp = 5000.0
		if "max_hp" in o: o.max_hp = 5000.0
		o.position = at
		so.add_child(o)
		if "hp" in o: o.hp = 5000.0
		if k == 0: o.boxes_on = true; o.alpha = 255.0; o.scale_v = 1.0
		if k == 2: o.box_on = true; o.state = 2
		so.bones.append(o)
		_hit(["stone", "skull", "fly"][k], o, o.shapes()[0] if o.has_method("shapes") else o.hurt_rect(), true)
	th.finish()
