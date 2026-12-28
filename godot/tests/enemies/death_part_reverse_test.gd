# Headless test: godot --headless --fixed-fps 60 --path godot/godot --script res://tests/enemies/death_part_reverse_test.gd
# Death's scythes vanish with their appear anim backwards (0x8225cec0 mode 2; 0x824f0360, 0x824ebb50 state 4): from the last picture to the first, then the part is no longer busy.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	create_timer(30.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	SePlayer.enabled = false
	await process_frame
	var sf := OpdLoader.load_object(DeathScythe.DIR)
	for anim in [DeathScythe.ANIM, DeathGroundScythe.ANIM_APPEAR]:
		var p := DeathPart.make(sf, null, 1.0, 0)
		root.add_child(p)
		p.set_physics_process(false)
		var n := "a%03d" % anim
		var last := sf.get_frame_count(n) - 1
		var ticks := int(OpdLoader.clock_end_ticks(sf, n))
		for rev in [false, true]:
			p.play_anim(anim, false, true, rev)
			var seen := [p.frame]
			var t := 0
			while p.busy and t < 400:
				p._physics_process(DT)
				t += 1
				if p.frame != seen[-1]: seen.append(p.frame)
			th.check_eq("anim %d %s: pictures" % [anim, "backwards" if rev else "forwards"], seen, range(last, -1, -1) if rev else range(last + 1))
			th.check("anim %d %s: lasts %d ticks (%d)" % [anim, "backwards" if rev else "forwards", ticks, t], absi(t - ticks) <= 1)
		p.play_anim(anim, false, true)
		for i in ticks / 2: p._physics_process(DT)
		var mid: int = p.frame
		p.play_anim(anim, false, true)
		th.check("anim %d: force starts the running clip again (%d -> %d)" % [anim, mid, p.frame], mid > 0 and p.frame == 0)
		p.free()
	th.finish()
