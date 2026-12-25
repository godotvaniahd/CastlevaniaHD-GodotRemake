# Charlotte's summoned gunmen (1862) and skeletons (1864) face where they shoot: the art of p_mg15 / p_mg14 faces left; draw 0x8257c858 / 0x8257e310 pass +0x174 to the part flip
# (vt+0x70), and 0x8257cb58 reads the same word as the side: 0 = left (s -1, not mirrored), 2 = right (s +1, mirrored).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(60.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for skel in [false, true]:
		for dir in [1, -1]:
			var shots := []
			var m: CharlotteSummon = CharlotteSummon.make_cast(skel, dir, 10.0, Vector2(200, 100), 0, func(s: Node2D) -> void: shots.append(s))[0]
			root.add_child(m)
			m.set_physics_process(false)
			var what := "%s cast to the %s" % ["skeleton" if skel else "gunman", "right" if dir > 0 else "left"]
			th.check(what + ": mirrored only to the right", m.body.spr.flip_h == (dir > 0))
			for i in 60:
				m.step(1.0 / 60.0)
				if m.state == 2: break
			th.check(what + ": the same while shooting", m.state == 2 and m.body.spr.flip_h == (dir > 0))
			th.check(what + ": the shot flies there", shots.size() == 1 and signf(shots[0].vel.x if "vel" in shots[0] else shots[0].dir) == float(dir), str(shots))
			if not skel:   # the muzzle flash lies on the bullet's side of the gunman's point
				var f: Sprite2D = m.flash.spr
				th.check(what + ": muzzle flash on the bullet's side", signf(f.offset.x + f.texture.get_width() * 0.5) == float(dir), str(f.offset))
			for s in shots: s.free()
			m.free()
	th.finish()
