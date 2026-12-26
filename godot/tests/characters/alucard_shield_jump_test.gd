# Alucard's raised shield in a walking jump: the shield machine 0x82469598 first looks at the body anim id (player +0x38); 0x1f (the jump with a direction) forces shield anim 8
# `SH01_J_NANAME` (diagonal jump). It stays while he is in the air (DLL vt+0x28c == 2) and becomes 7 when he is not. A jump on the spot (body anim 0x1c) keeps 7.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(60.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	_run.call_deferred()

func _run() -> void:
	await th.setup()
	var it: ItemDef = null
	for id in range(40, 400):
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_type() == WeaponTypes.SHIELD:
			it = d
			break
	for walk: int in [1, -1, 0]:
		var n := "walk %d" % walk
		var w := Node2D.new()
		root.add_child(w)
		var kit := CharacterRegistry.kit(CharacterRegistry.ALUCARD)
		var p := Player.new()
		p.def = kit.player_def()
		p.hit = StageHit.new()
		p.hit.w = 80
		p.hit.h = 40
		p.hit.data.resize(80 * 40 * 2)
		for x in 80: p.hit.data[(30 * 80 + x) * 2] = 1
		for x in 80: p.hit.data[(30 * 80 + x) * 2 + 1] = 0
		p.use_script = true
		p.position = Vector2(600, 480)
		w.add_child(p)
		kit.build(p, null, SaveData.new())
		var sh: AlucardShield = null
		for c in p.get_children():
			if c is AlucardShield: sh = c
		(p.attack as AlucardAttack).set_hands(it, null)
		for i in 20: await physics_frame
		th.check(n + ": stands on the floor", p.on_ground, str(p.position))
		sh.script_hold = 0
		p.script_in = Vector3(walk, 0, 0)
		for i in 12: await physics_frame
		p.script_in = Vector3(walk, 1, 0)
		var air := {}
		var ground := {}
		var flew := false
		for i in 120:
			await physics_frame
			if not p.on_ground:
				flew = true
				air[sh.anim_index] = true
			elif flew:
				ground[sh.anim_index] = true
				if ground.size() > 0 and i > 100: break
			if i == 8: p.script_in = Vector3(walk, 0, 0)
		th.check(n + ": jumped", flew)
		th.check(n + ": shield pose in the air", air.keys() == ([8] if walk != 0 else [7]), str(air.keys()))
		th.check(n + ": not the jump pose after the landing", flew and not ground.has(8) and not ground.is_empty(), str(ground.keys()))
		w.queue_free()
		await process_frame
	th.finish()
