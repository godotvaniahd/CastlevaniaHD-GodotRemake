# The pictures of Soma's Death Scythe art: load 0x82560aa0 takes the static FRAMES 0 and 1 of p_wp67 (0x82483918), the two blade halves (not anims), and the draw 0x82561820 of the
# 0.2 s end phase eats them away: with k = 5 t the picture narrows to its middle line while a stretched streak of row k runs off, upwards on blade 0 and downwards on blade 1.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for f: int in [1, -1]:
		var o := DeathScytheArt.new()
		o.setup_art(f, func() -> Vector2: return Vector2(300, 200), Vector2(300, 200))
		root.add_child(o)
		o.set_physics_process(false)
		for i in 2:
			var part: WeaponArtPart = [o.a, o.b][i]
			th.check("facing %d: blade %d shows frame %d" % [f, i, i], part.sprite != null and part.sprite.texture != null
				and part.sprite.texture.resource_path.ends_with("wp67/frames/%03d.png" % i), str(part.sprite.texture.resource_path if part.sprite != null and part.sprite.texture != null else "none"))
		var r := Rect2(-16, -30, 64, 40)
		var m0: Array = DeathScytheArt.vanish_mesh(r, 0.25, true)
		var m1: Array = DeathScytheArt.vanish_mesh(r, 0.25, false)
		var up: PackedVector2Array = m0[0]
		var dn: PackedVector2Array = m1[0]
		th.check("narrows by an eighth on each side at k = 0.25", up[0].x == -8.0 and up[1].x == 40.0 and up[6].x == 40.0 and up[7].x == -8.0, str(up))
		th.check("blade 0: streak 10 px above the top .. 10 px below it, bottom kept", up[0].y == -40.0 and up[2].y == -20.0 and up[4].y == -20.0 and up[7].y == 10.0, str(up))
		th.check("blade 0: the streak is row 0.25", m0[1][0].y == 0.25 and m0[1][3].y == 0.25 and m0[1][4].y == 0.25 and m0[1][7].y == 1.0)
		th.check("blade 1: the same downwards", dn[0].y == -30.0 and dn[2].y == 0.0 and dn[4].y == 0.0 and dn[7].y == 20.0 and m1[1][0].y == 0.0 and m1[1][3].y == 0.75 and m1[1][7].y == 0.75, str(dn))
		th.check("only the seam fades", m0[2][0].a == 1.0 and m0[2][3].a == 0.75 and m0[2][4].a == 0.75 and m0[2][7].a == 1.0)
		for i in 19: o._physics_process(1.0 / 60.0)
		th.check("facing %d: end phase: mesh instead of the sprite, no fade of the whole" % f, o.phase == 1 and not o.a.sprite.visible and not o.b.sprite.visible and o.a.pivot.modulate.a == 1.0)
		o.free()
	th.finish()
