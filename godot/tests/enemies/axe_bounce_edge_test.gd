# The end of the axe's bounce (0x82499c30, listing 0x82499eec..0x82499fec): with ground 16 px ahead in the new direction (0x823c2d80 < 0) and none 16 px behind and 16 px lower,
# the new x speed is multiplied by -1 (f1 = [0x821030c8]): on a one-tile floor or at an edge the axe turns back. Both probes use the point of the contact, before the push-out.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for rows: int in [1, 4]:
		for dir: int in [1, -1]:
			var h := StageHit.new()
			h.w = 40; h.h = 30
			h.data.resize(h.w * h.h * 2)
			for tx in h.w:
				for r in rows: h.data[((10 + r) * h.w + tx) * 2 + 1] = 3
				for ty in range(11, h.h): h.data[(ty * h.w + tx) * 2] = 1   # another room below: only there a contact counts (ShotTilePrecheck)
			var a := EnemyAxe.new()
			a.stage_hit = h
			a.type_at = func(p: Vector2) -> int: return h.tile_px(int(p.x), int(p.y))
			a.flag191 = true
			root.add_child(a)
			a.set_physics_process(false)
			a.position = Vector2(320, 163)
			a.vel = Vector2(70.0 * dir, 200.0)
			a._contact(Vector2(320 - dir, 159))
			var want := 28.0 * dir * (-1.0 if rows == 1 else 1.0)
			th.check("floor %d tile(s) thick, thrown %s: vx %.0f" % [rows, "right" if dir > 0 else "left", want], is_equal_approx(a.vel.x, want) and is_equal_approx(a.vel.y, -80.0), str(a.vel))
			a.free()
	th.finish()
