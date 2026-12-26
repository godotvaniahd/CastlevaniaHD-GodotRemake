# The player's sprite inside the painting (warpFrame part +0xf8): the exe draws the body frame with its OPD pivot on the path point (+0x150 / +0x154) and turns it about that point,
# for the taken-over frame and for the warp pose (DLL vt+0x268) alike. Alucard, Maria and Richter have frames with an own pivot.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	_run.call_deferred()

func _run() -> void:
	await th.setup()
	for id: int in [CharacterRegistry.SOMA, CharacterRegistry.ALUCARD, CharacterRegistry.MARIA, CharacterRegistry.RICHTER]:
		for f: int in [1, -1]:
			var w := Node2D.new()
			root.add_child(w)
			var kit := CharacterRegistry.kit(id)
			var p := Player.new()
			p.def = kit.player_def()
			p.hit = TestHarness.flat_floor(304)
			p.use_script = true
			p.position = Vector2(400, 304)
			w.add_child(p)
			p.facing = f
			await physics_frame
			await physics_frame
			var g := GimmickWarpFrame.new()
			g.so = w
			g.user = p
			g._make_copy()
			var n := "character %d facing %d: " % [id, f]
			var a: AnimatedSprite2D = p.spr
			var org: Vector2 = p.def.sprite_origin
			th.check(n + "the body hangs on its pivot", g._copy_spr != null and g._copy_spr.position.is_equal_approx(a.position - org), "%s body %s" % [g._copy_spr.position, a.position])
			var idx: int = p.def.warp_frame(false)
			g._show_frame(idx)
			var fr: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p.def.sprite_dir + "/object.json")).frames[idx]
			var left := float(fr.ox) - float(fr.get("px", 0))
			var want := Vector2(left if f > 0 else -(left + float(fr.w)), float(fr.oy) - float(fr.get("py", 0)))
			th.check(n + "warp pose %d on its pivot" % idx, g._copy_spr.position.is_equal_approx(want), "%s, not %s" % [g._copy_spr.position, want])
			g.free()
			w.free()
	th.finish()
