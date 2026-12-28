# Headless test: godot --headless --fixed-fps 60 --path godot/godot --script res://tests/enemies/anim_backwards_test.gd
# Animations the exe starts with mode 2 (0x8225cec0 last argument: the clock starts at the end 0x823d1f10 and runs down 0x823d3330), built 2026-12-28:
# - Malachi's cast 0x822dddb0: anim 3 LOOPS while he holds the spell, and at the release anim 2 runs backwards (he lowers the arm);
# - Creature 0x823180e8: a missed grab;
# - Puppet Master 0x822b1e40, the crawl's doll drop: 1.5 s of crawl, mouth opens (anim 3), 1 / 2 dolls 24 px below the head, 0.5 s, mouth closes (anim 3 backwards), then the count starts again:
#   about one drop in 4.1 s (before: every 1.5 s without any movement); and his summon 0x822b2e90 closes the mouth the same way.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	create_timer(80.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	SePlayer.enabled = false
	var w := Node2D.new()
	root.add_child(w)
	await process_frame
	# the sprite itself
	var dir := "res://assets/enemies/evil"
	var s := StepSprite.new()
	s.sprite_frames = OpdLoader.load_object(dir)
	s.sprite_frames.set_animation_loop("a002", false)
	w.add_child(s)
	s.set_physics_process(false)
	var ends := [0]
	s.animation_finished.connect(func() -> void: ends[0] += 1)
	var loops := [0]
	s.animation_looped.connect(func() -> void: loops[0] += 1)
	s.play_from_end("a002")
	var seen := [s.frame]
	var ticks := 0
	while s.is_playing() and ticks < 200:
		s._physics_process(DT)
		ticks += 1
		if s.frame != seen[-1]: seen.append(s.frame)
	th.check_eq("frames from the last to the first", seen, range(s.sprite_frames.get_frame_count("a002") - 1, -1, -1))
	th.check_eq("lasts the clip minus one tick, one end signal", [ticks, ends[0]], [int(OpdLoader.clock_end_ticks(s.sprite_frames, "a002")), 1])
	th.check_eq("no loop signal while it runs down", loops[0], 0)
	# Malachi
	var e := EnemyMalachi.new()
	w.add_child(e)
	e.setup(dir, JsonCache.read(dir + "/enemy.json"), null)
	e.set_physics_process(false)
	e._ensure_init() if e.has_method("_ensure_init") else null
	e.state = EnemyMalachi.S_CAST
	e.sub = 4
	e.next = -1
	e.spr.stop()
	e._cast(DT)
	var frames := {}
	for i in 100:
		e.spr._physics_process(DT)
		if i > 8: frames[e.spr.frame] = true
	th.check("the hold (anim 3) keeps moving: frames %s" % [frames.keys()], e.spr.animation == &"a003" and frames.size() == 2 and e.spr.is_playing())
	e.sub = 6
	e.timer = 0.0
	e._cast(DT)
	th.check_eq("the release starts anim 2 at its last frame", [e.spr.animation, e.spr.frame], [&"a002", e.sf.get_frame_count("a002") - 1])
	for i in 6: e.spr._physics_process(DT)
	th.check("and runs down", e.spr.frame < e.sf.get_frame_count("a002") - 1 and e.spr.is_playing())
	# Puppet Master: the sequence alone (state 5 set, the rest of the Think not run)
	dir = "res://assets/enemies/boss_puppet"
	for hard in [false, true]:
		var m := EnemyPuppet.new()
		w.add_child(m)
		m.setup(dir, JsonCache.read(dir + "/enemy.json"), null, hard)
		m.set_physics_process(false)
		m.state = EnemyPuppet.S_CRAWL
		m.position = Vector2(500, 300)
		var drops: Array = []
		m.spawn_shot = func(d: Node2D) -> void: drops.append([d, m.position]); w.add_child(d); d.set_physics_process(false)
		var open := 0; var shut := 0; var at := []; var last := -1
		for i in 60 * 9:
			var n := drops.size()
			m._mouth_step(DT)
			m.spr._physics_process(DT)
			if drops.size() > n: at.append(i)
			if m.spr.animation == &"a003" and m.spr.is_playing():
				if last >= 0 and m.spr.frame > last: open += 1
				if last >= 0 and m.spr.frame < last: shut += 1
			last = m.spr.frame if m.spr.animation == &"a003" else -1
		var per := 2 if hard else 1
		th.check_eq("%s: two drops of %d in 9 s" % ["Hard" if hard else "Normal", per], [drops.size(), at.size()], [2 * per, 2])
		th.check("the first after 1.5 s + the opening (%s)" % [at], at.size() == 2 and absi(at[0] - 90 - 63) <= 4 and absi(at[1] - at[0] - 30 - 63 - 90 - 63) <= 8)
		th.check("the mouth opens and closes (%d / %d frame steps)" % [open, shut], open >= 6 and shut >= 3)
		th.check("24 px below the head", drops.all(func(d: Array) -> bool: return (d[0].position - d[1]).is_equal_approx(Vector2(0, 24))))
		m.free()
	# Creature: a missed grab ends in the first frame of anim 1 and stays there until 2.1 s (0x823180e8 at 1.05 s: the start time register still holds dt)
	dir = "res://assets/enemies/frank"
	var c := EnemyCreature.new()
	w.add_child(c)
	c.setup(dir, JsonCache.read(dir + "/enemy.json"), null)
	c.set_physics_process(false)
	c.state = EnemyCreature.S_GRAB
	c.t = 0.0
	c._grab(true)
	var reach := 0
	for i in 62:
		c.t += DT
		c._grab(false)
		c.spr._physics_process(DT)
		reach = maxi(reach, c.spr.frame)
	var later := {}
	for i in 50:
		c.t += DT
		c._grab(false)
		c.spr._physics_process(DT)
		if i > 4: later[c.spr.frame] = true
	th.check_eq("Creature: reaches out, then stands in frame 0", [reach >= 5, later.keys(), c.spr.is_playing()], [true, [0], false])
	th.finish()
