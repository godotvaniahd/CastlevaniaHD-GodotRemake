# Renders Alucard's cast ring and his shield in a running jump, a struck Skeleton bone and Brauner's struck stone, both facings:
# godot --path godot --fixed-fps 60 --script res://tests/tools/order15_render.gd -- <out dir>
extends SceneTree
var out := ""

func _snap(n: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	out = OS.get_cmdline_user_args()[0]
	RenderingServer.set_default_clear_color(Color(0.3, 0.3, 0.35))
	await process_frame
	var cam := Camera2D.new()
	cam.zoom = Vector2(3, 3)
	root.add_child(cam)
	cam.make_current()
	var it: ItemDef = null
	for id in range(40, 400):
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_type() == WeaponTypes.SHIELD:
			it = d
			break
	for f: int in [1, -1]:
		var s := "r" if f > 0 else "l"
		var w := Node2D.new()
		root.add_child(w)
		var p := Player.new()
		var kit := CharacterRegistry.kit(CharacterRegistry.ALUCARD)
		p.def = kit.player_def()
		p.hit = TestHarness.flat_floor(480)
		p.use_script = true
		p.position = Vector2(700, 480)
		w.add_child(p)
		kit.build(p, null, SaveData.new())
		p.facing = f
		p.mp = 100.0
		var sh: AlucardShield = null
		for c in p.get_children():
			if c is AlucardShield: sh = c
		(p.attack as AlucardAttack).set_hands(it, null)
		for i in 20: await physics_frame
		sh.script_hold = 0
		p.script_in = Vector3(f, 0, 0)
		for i in 12: await physics_frame
		p.script_in = Vector3(f, 1, 0)
		for i in 14: await physics_frame
		cam.position = p.position + Vector2(0, -30)
		await _snap("shield_" + s)
		sh.script_hold = -1
		p.script_in = Vector3.ZERO
		for i in 90: await physics_frame
		p.facing = f
		var sp: AlucardSpells = p.soul
		sp.spells = [1853, 1853, 1853, 1853]
		sp.world = w
		sp.script_b = 0
		sp._request(0)
		for i in 32: await physics_frame
		cam.position = p.position + Vector2(0, -30)
		await _snap("ring_" + s)
		w.queue_free()
		await process_frame
		var tex := load("res://assets/enemies/ya_skl/frames/000.png") as Texture2D
		w = Node2D.new()
		root.add_child(w)
		var b := EnemyBone.new()
		b.position = Vector2(300, 300)
		w.add_child(b)
		b.set_physics_process(false)
		b.vel = Vector2(-60 * f, -40)
		b.hit_from = Vector2(300 - 30 * f, 310)
		b.hit_vec = Vector2(f, 0)
		b.struck()
		print("BONE ", s, " v ", b.vel, " tex ", tex != null)
		cam.position = Vector2(300, 300)
		b.set_physics_process(true)
		for k in 3:
			for i in 6: await physics_frame
			await _snap("bone_%s%d" % [s, k])
		w.queue_free()
		await process_frame
	quit()
