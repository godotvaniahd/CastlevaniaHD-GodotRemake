# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/soul_drop_test.gd
# Soul drop (roadmap M1/61): luck in the roll (local player's LCK + Soul Eater Rings), drop kind, the flying drop object
# (0x82239560 / 0x822398d0: fade in, homing, touch, fade out, pick-up after 0.5 s) and the session spawning it on a kill.
extends SceneTree
var th := TestHarness.new(self)

class Body extends Node2D:   # stand-in player: body box 16 x 40 above the feet
	var lck := 5.0
	var lck_bonus := 0.0
	var equip_stat := {}
	var dead := false
	func body_rect() -> Rect2:
		return Rect2(position + Vector2(-8, -40), Vector2(16, 40))

func _init() -> void:
	GameInput.setup()
	# Luck: LCK = base + bonus; roll 9 of word 0x010203 drops at rate 5 only with LCK >= 5
	var b := Body.new()
	b.lck = 3.0; b.lck_bonus = 2.0
	th.check("soul LCK = base + bonus", StageSession.soul_lck(b) == 5)
	b.equip_stat = {0x0a: 2}
	th.check("Soul Eater Ring count = stat 0x0a", StageSession.soul_rings(b) == 2)
	var rec := {"o24": 0, "o26": 23, "o2c": 5}
	th.check("rate 5, LCK 0: no drop", SomaSouls.kill_drop(rec, 0x010203, 0, 0) == 0)
	th.check("rate 5, LCK 5: drops", SomaSouls.kill_drop(rec, 0x010203, 5, 0) == 38)
	# DLC soul rows (Fish Head = item 1704, index 53): the drop is the DLC key, not the row's text index (which collides with a base soul)
	if ItemCatalog.table(ItemDef.KIND_SOUL).size() > 53:
		var sid := SomaSouls.kill_drop({"o24": 0, "o26": 53, "o2c": 1000}, 0x010203, 0, 0)
		th.check("DLC soul drop: key of item 1704", sid == SomaSouls.DLC_KEY + 53 and SomaSouls.item_id(sid) == 1704, str(sid))
	else:
		th.check("DLC soul rows installed", false, "no soulset_dlc_named.json")
	# Kinds (0x8246ec70): bullet 0, guardian (RB) 1, enchant 2
	var kinds := {}
	for r in SomaSouls.table():
		kinds[SomaSouls.drop_kind(int(r.id))] = true
	th.check("Skeleton soul 38 is kind 0 (bullet)", SomaSouls.drop_kind(38) == 0)
	th.check("enchant soul 60 is kind 2", SomaSouls.drop_kind(60) == 2)
	th.check("all three kinds exist in the soul table", kinds.has(0) and kinds.has(1) and kinds.has(2), str(kinds.keys()))

	# Flight: drop 160 px left of and 40 px above the player
	var world := Node2D.new()
	root.add_child(world)
	var p := Body.new()
	p.position = Vector2(400, 300)
	world.add_child(p)
	var got := []
	var d := SoulDrop.spawn(world, Vector2(240, 260), 38, p, func(sid, who): got.append([sid, who]))
	await physics_frame
	# the parts (0x82239da0, 0x8223a600, 0x8223b5b0): body = frame 0x1fe, six additive copies of anim 0x20; palette row = table 0x821de128 as a shift of every pixel
	await physics_frame
	var fx: Array = world.get_children().filter(func(c): return c is SoulDrop.SoulFx)
	th.check("spawn burst: 6 additive copies of anim 0x20", fx.size() == 6 and fx.all(func(o): return o.animation == &"a032" and (o.material as ShaderMaterial).shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD]), str(fx.size()))
	th.check("body = p_com00 frame 510 in the kind's own row", d._orb.texture.resource_path.ends_with("510.png") and d._orb.material.get_shader_parameter("shift_all") == true and d._orb.material.get_shader_parameter("palette_offset") == 0)
	th.check("drop is drawn in render layer 5", d.z_index == DrawOrder.FRONT)
	var ticks := 0
	var touch_tick := -1
	var max_alpha := 0.0
	var trail_n := 0
	var pulled := 0
	var ring := false
	while ticks < 600 and got.is_empty():
		await physics_frame
		ticks += 1
		if is_instance_valid(d) and d.state < 2: max_alpha = maxf(max_alpha, d.alpha)
		if is_instance_valid(d) and d._trail != null and is_instance_valid(d._trail) and d.state == 1:
			trail_n = d._trail.copies.filter(func(c): return c.visible).size()
		pulled = maxi(pulled, world.get_children().filter(func(c): return c is SoulDrop.SoulFx and c.pull.is_valid()).size())
		ring = ring or world.get_children().any(func(c): return c is SoulDrop.SoulRing)
		if touch_tick < 0 and is_instance_valid(d) and d.state >= 2:
			touch_tick = ticks
	th.check("fades in to 192/255 (states 0-1)", absf(max_alpha - 192.0 / 255.0) < 0.01, "%.3f" % max_alpha)
	th.check("reaches the player", touch_tick > 0 and touch_tick < 240, "touch at tick %d" % touch_tick)
	th.check("pick-up sqrt(0.24) x 0.6 + 0.3 + 0.5 = 1.094 s after the touch (0x821e0148 is a double)", not got.is_empty() and absi((ticks - touch_tick) - 66) <= 2, "%d ticks" % (ticks - touch_tick))
	th.check("callback gets the soul and the player", not got.is_empty() and got[0][0] == 38 and got[0][1] == p)
	await physics_frame
	th.check("drop removed", not is_instance_valid(d))
	th.check("trail of 24 copies, sparkles pulled into the player, closing ring", trail_n == 24 and pulled >= 5 and ring, "%d %d %s" % [trail_n, pulled, ring])
	for i in 90: await physics_frame
	th.check("no effect of the drop is left", world.get_children().filter(func(c): return c is SoulDrop.SoulFx or c is SoulDrop.DropTrail or c is SoulDrop.SoulRing).is_empty())

	# Homing 0x82239eb0: first away from the player (+-45 deg) at 450 px/s, then dir turns by angle(dir -> dir (1 - k) + to k) x dt / T, k = 0.5, T = 0.4 s; from 600 px/s on
	# k = 0.5 .. 1 over 3 s, T = 0.05 s
	var away := true
	for i in 40:
		var q := SoulDrop.new()
		q.position = Vector2(240, 260)
		q.player = p
		world.add_child(q)
		q.set_physics_process(false)
		q._home(1.0 / 60.0)
		var to := (p.body_rect().get_center() - q.position).normalized()
		if absf(q.dir.angle_to(-to)) > deg_to_rad(45.01) or q.speed != 450.0: away = false
		q.free()
	th.check("starts away from the player within 45 deg, 450 px/s", away)
	var a1 := SoulDrop.steer(Vector2.UP, Vector2.RIGHT, 0.5, 0.4, 1.0 / 60.0)
	th.check("90 deg off, first part: 45 deg / 0.4 s = 1.875 deg per frame", absf(rad_to_deg(Vector2.UP.angle_to(a1)) - 1.875) < 0.01, str(rad_to_deg(Vector2.UP.angle_to(a1))))
	a1 = SoulDrop.steer(Vector2.UP, Vector2.LEFT, 0.5, 0.05, 1.0 / 60.0)
	th.check("90 deg off, second part: 15 deg per frame", absf(rad_to_deg(Vector2.UP.angle_to(a1)) + 15.0) < 0.01, str(rad_to_deg(Vector2.UP.angle_to(a1))))
	th.check("touch box 24 x 24 (0x8223a420)", SoulDrop.BOX == Vector2(24, 24))

	# Session: a kill with a sure drop spawns a SoulDrop (not absorbed at once); the pick-up raises the level
	var s := StageSession.new()
	world.add_child(s)
	s.players = [p]
	s.souls = SomaSouls.new()
	var e := Node2D.new()
	e.position = Vector2(300, 300)
	world.add_child(e)
	var before: int = s.souls.level_of(38)
	s.call("_drop_soul", e, {"o24": 0, "o26": 23, "o2c": 1000})
	await physics_frame
	var drops := world.get_children().filter(func(n): return n is SoulDrop)
	th.check("kill spawns a soul drop", drops.size() == 1)
	th.check("not absorbed at the kill", s.souls.level_of(38) == before)
	for i in 400: await physics_frame
	th.check("absorbed after the flight: level + 1", s.souls.level_of(38) == before + 1, "%d -> %d" % [before, s.souls.level_of(38)])
	p.dead = true
	s.call("_drop_soul", e, {"o24": 0, "o26": 23, "o2c": 1000})
	await physics_frame
	th.check("dead local player: no drop", world.get_children().filter(func(n): return n is SoulDrop).is_empty())
	th.finish()
