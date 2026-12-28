# Headless test: godot --headless --fixed-fps 60 --path godot/godot --script res://tests/enemies/anim_still_test.gd
# Starts of 0x8225cec0 that differ from a plain play(), built 2026-12-28 (docs/SPRITES.md "Play modes"):
# - part +0x4c = 0 right after the start = the clip stands in its first frame: Creature stand 0x823178c8, wait 0x823179e8, bolt raise 0x82318be8 (anim 0); Harpy anim 2 (0x822d3590 state 4 sub 2 -> 3)
# - restart flag r6 = 1 = from the first frame although the same clip runs: Creature walk 0x82317d20 / 0x82317e70; Skeleton Gunman steps forward 0x822e3018 (anim 3)
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _make(e: EnemyBase, n: String) -> void:
	var dir := "res://assets/enemies/" + n
	root.add_child(e)
	e.setup(dir, JsonCache.read(dir + "/enemy.json"), null)
	e.set_physics_process(false)
	e.spr.set_physics_process(false)

func _init() -> void:
	create_timer(60.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	SePlayer.enabled = false
	await process_frame
	var c := EnemyCreature.new()
	_make(c, "frank")
	for s in [EnemyCreature.S_NEXT, EnemyCreature.S_BOLT, EnemyCreature.S_FWD, EnemyCreature.S_BACK]:
		c.spr.stop()
		c.play(0, true)
		c.spr.frame = 3   # the same clip is in the middle
		c.state = s
		c.t = 0.0
		c.enter = true
		c.next_state = EnemyCreature.S_NEXT
		c._think(DT)
		var first: int = c.spr.frame
		var seen := {}
		for i in 40:
			c._think(DT)
			c.spr._physics_process(DT)
			seen[c.spr.frame] = true
		var walk: bool = s in [EnemyCreature.S_FWD, EnemyCreature.S_BACK]
		th.check("Creature state %d: from frame 0 (%d), %s (%s)" % [s, first, "moves" if walk else "stands still", seen.keys()], first == 0 and (seen.size() > 1) == walk and c.spr.animation == &"a000")
	# the cannon arm: anims 17 (out, 0x82318fe8) and 18 (shot, 0x823191b0) are started with loop 0: once through, then the last picture stays
	for k in [17, 18]:
		c._arm_play(k)
		var steps: Array = c._opd.anims[k].steps
		var shown := []
		for i in 60:
			c._arm_tick(DT)
			var png: String = c.arm.texture.resource_path.get_file()
			if shown.is_empty() or shown[-1] != png: shown.append(png)
		th.check_eq("Creature: arm anim %d once" % k, shown, steps.map(func(st: Dictionary) -> String: return String(c._opd.frames[int(st.frame)].png).get_file()))
	var h := EnemyHarpy.new()
	_make(h, "harpy")
	h.state = EnemyHarpy.S_KNIFE
	h.sub = 2
	h.t = 10.0
	h._knife(DT)
	var tilt := {}
	for i in 30:
		h._knife(DT)
		h.spr._physics_process(DT)
		tilt[h.spr.frame] = true
	th.check_eq("Harpy: anim 2 stands still while she tilts", [h.spr.animation, tilt.keys(), h.sub], [&"a002", [0], 3])
	h.play(0, true)
	var fly := {}
	for i in 60:
		h.spr._physics_process(DT)
		fly[h.spr.frame] = true
	th.check("and flaps again afterwards", h.spr.animation == &"a000" and fly.size() > 1)
	var g := EnemySkeletonGunman.new()
	_make(g, "fu_sg")
	g.spr.stop()
	g.play(3, true)
	g.spr.frame = 2
	g.sub = 7
	g.t = 100.0
	g._mode_stand(DT)
	th.check_eq("Gunman: steps forward from the first frame", [g.sub, g.spr.animation, g.spr.frame, g.spr.is_playing()], [8, &"a003", 0, true])
	th.finish()
