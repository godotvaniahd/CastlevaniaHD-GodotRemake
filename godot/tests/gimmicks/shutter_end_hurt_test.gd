# The two end boxes of a shutter (shutterV 0x823a5450, shutterH 0x823bc508) hurt a player who touches them: 0x823c4c40(0.5 s, shape, 0x30081, room 0, ..., power 10) = 10 % of his max HP,
# from any room (room 0 is in every query's list), hit type by the side the box is on, once per 0.5 s. Through PlayerDamage._physics_process on the real stage data.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	create_timer(120.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await th.setup()
	for c in [["00_00", 111, "stage00/stage00_00"], ["00_01", 20, "stage00_01/stage00_01"], ["00_02", 5, "stage00_02/stage00_02"]]:
		var hit := StageHit.load_bin("res://assets/%s_hit.bin" % c[2])
		var p := Player.new()
		p.hit = hit
		root.add_child(p)
		p.set_physics_process(false)
		var so := StageObjects.new()
		root.add_child(so)
		so.setup(hit, c[0], [p])
		so.process_mode = Node.PROCESS_MODE_DISABLED
		so.static_enemies.clear()   # only the shutter may hurt him here
		for z in so.zones: z.members.clear()
		var s = so.nodes_by_index[c[1]]
		var boxes: Array = s.ends if "ends" in s else []
		th.check("%s: the shutter has end boxes" % c[0], boxes.size() > 0)
		so.bones = so.bones.filter(func(b: Variant) -> bool: return b in boxes)
		var dmg := PlayerDamage.new()
		dmg.setup(p, so)
		p.add_child(dmg)
		dmg.set_physics_process(false)
		for e in boxes:
			for side in [-1.0, 1.0]:
				var mid: Vector2 = e.box().get_center()
				e.rehit_t = 0.0
				p.position = Vector2(int(mid.x + side * 4.0), int(mid.y + 20.0))
				p.fx = p.position.x; p.fy = p.position.y
				p.max_hp = 1000.0; p.hp = 1000.0
				p.dead = false; p.down = false; p.hurt_t = 0.0; p.knock = false; p.on_ground = true
				p.vel = Vector2.ZERO; p.facing = 1
				dmg.post_inv = 0.0; dmg.rehit_list.clear(); dmg.hit_count = 0
				dmg._physics_process(1.0 / 60.0)
				th.check("%s end box at %s, player %s: 10 %% of max HP" % [c[0], mid, "left" if side < 0.0 else "right"], absf(p.hp - 900.0) < 0.5, "hp %.1f" % p.hp)
				th.check("%s end box at %s, player %s facing right: hit from the %s" % [c[0], mid, "left" if side < 0.0 else "right", "front" if side < 0.0 else "back"], dmg.hit_type % 2 == (1 if side < 0.0 else 0), "hit type %d" % dmg.hit_type)   # 0x8244c6f8: odd = attacker in front
				p.hurt_t = 0.0; p.knock = false; dmg.post_inv = 0.0; dmg.rehit_list.clear()
				var hp0 := p.hp
				dmg._physics_process(1.0 / 60.0)
				th.check("%s: not again within 0.5 s" % c[0], p.hp == hp0)
		so.queue_free()
		p.queue_free()
		await process_frame
	th.finish()
