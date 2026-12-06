# Headless test: godot --headless --path godot --script res://tests/characters/attack_spam_test.gd
# Spamming `attack` (ground, crouch, air, Axe and a sword): the weapon keeps the right stance, frame, and position
# (same stance anim, weapon step = tick, position = player origin + offset) and no stray weapon node may exist.
extends SceneTree
var th := TestHarness.new(self)
var p: Player
var a: SomaAttack

func _frame(tag: String) -> void:
	await physics_frame
	await process_frame
	var kids := 0
	for c in a.get_children():
		if c is AnimatedSprite2D:
			kids += 1
	th.check(tag + " one weapon sprite", kids == 1, str(kids))
	if not a.attacking:
		th.check(tag + " hidden when idle", not a.spr.visible)
		return
	th.check(tag + " body anim", p.cur_anim == a.body_anim() or p.cur_anim == "" or a.body_change_pending, "%s vs %s" % [p.cur_anim, a.body_anim()])   # body_change_pending: the frame an air swing landed, Player switches next frame
	var t1 := a.tick
	a.tick = maxf(a.tick - OpdLoader.TICK_RATE / 60.0, 0.0)   # _physics_process shows the frame, then advances the tick by one
	var st := a._step()
	a.tick = t1
	if st < 0:
		th.check(tag + " weapon hidden past its anim", not a.spr.visible, "tick %s" % a.tick)
		return
	th.check(tag + " weapon visible", a.spr.visible)
	th.check(tag + " frame = step", a.spr.frame == st and a.spr.animation == a.anim, "%s vs %s tick %s" % [a.spr.frame, st, a.tick])
	var o: Vector2 = a.sf.get_meta("offsets")[a.anim][st] + Vector2(0.0, a.weapon_offset_y())
	var want := Vector2(SpriteFlip.mirror_x(o.x, (a.spr.sprite_frames.get_frame_texture(a.anim, st).get_width() if a.spr.sprite_frames.get_frame_texture(a.anim, st) else 0), (p.facing < 0), 0.0), o.y)
	th.check(tag + " position", a.spr.position.is_equal_approx(want), "%s vs %s" % [a.spr.position, want])
	th.check(tag + " flip", a.spr.flip_h == (p.facing < 0))
	# Clock equality is deliberately not asserted here: a continuing air attack
	# changes to a fresh stand body clip on landing while its weapon clock runs
	# on. Uninterrupted clock alignment and the independent landing clocks are
	# covered by body_anim_lockstep_test / attack_animation_dispatch_test.

func _spam(tag: String, period: int, frames: int, down := false, air := false) -> void:
	for i in frames:
		if i % period == 0:
			if air and p.on_ground:
				p.fy -= 40.0; p.on_ground = false; p.vel.y = -200.0
			a.request()
		p.script_in = Vector3(0, 1 if down else 0, 0)
		await _frame(tag)

func _init() -> void:
	create_timer(300.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(2))
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in 30:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 200.0; p.fy = 480.0; p.on_ground = true
	root.add_child(p)
	a = SomaAttack.new()
	p.add_child(a)
	a.setup(p, SomaAttack.WEAPON_OPD, {"o1c": 8, "o1e": 8, "o24": 0}, 5.0, [])
	p.attack = a
	for i in 5:
		await physics_frame
	a.request()   # warm-up swing, unchecked: the first frames after loading are long wall-clock frames, the body anim (process time) runs ahead of the weapon tick
	for i in 90:
		await physics_frame
		await process_frame
	for w in [0, 51 + 4]:   # Axe, then a sword row
		if w != 0:
			a.set_weapon(ItemDef.of(w))
		for period in [1, 7, 20, 45, 69]:
			await _spam("w%d ground p%d" % [w, period], period, 80)
			await _spam("w%d crouch p%d" % [w, period], period, 80, true)
			await _spam("w%d air p%d" % [w, period], period, 80, false, true)
			for i in 30:
				await _frame("settle")
			if not p.on_ground:
				p.fy = 480.0; p.on_ground = true; p.vel.y = 0.0
	# B (Skeleton soul), X on the next frame: no swing until the cast ends (busy check 0x830a6520)
	a.set_weapon(ItemDef.of(0))
	p.script_in = Vector3.ZERO
	var sa := SomaSoulAttack.new()
	p.add_child(sa)
	sa.setup(p, p, [], null)
	sa.souls.bullet = [38, 0, 0, 0]
	p.soul = sa
	p.mp = 100.0
	for i in 200:   # let the last spam swing end
		if not a.attacking:
			break
		await physics_frame
	th.check("soul B accepted", sa.request(SomaSouls.SLOT_B))
	var swung := false
	var busy_frames := 0
	for i in 200:
		await physics_frame
		await process_frame
		var was_busy := sa.cast_busy()
		if was_busy:
			busy_frames += 1
			swung = swung or a.request() or a.attacking
		else:
			break
	th.check("soul cast ran", busy_frames > 1, str(busy_frames))
	th.check("no swing while the soul cast runs", not swung)
	th.check("swing accepted after the cast", not sa.cast_busy() and a.request())
	th.finish()
