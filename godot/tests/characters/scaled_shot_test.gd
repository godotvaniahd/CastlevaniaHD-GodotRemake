# A part's scale works about the shot's point (sprite matrix 0x823d69e0), so a scaled shot stays centred on it and on its hit box: Fuma's drum at level 9 (2.0, vt+0x264) and the
# Wrecking Ball (1 + b / 16 and its swing, WB-D1).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(60.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for face in [1, -1]:
		for lvl in [1, 9]:
			var d := FumaDrum.new()
			d.setup_fuma(17, lvl, face, 1.0, Vector2.ZERO)
			root.add_child(d)
			_centred("Fuma's drum level %d facing %d" % [lvl, face], d)
			for i in 20: d._anim_step(1.0 / 60.0, true)
			_centred("... after some pictures", d)
			d.free()
		for lvl in [1, 5, 9]:
			var w := BelmontWreckingBall.new()
			w.setup(BelmontSubweapons.WRECKING_BALL if "WRECKING_BALL" in BelmontSubweapons else 12, lvl, face, 1.0, Vector2(300, 200))
			root.add_child(w)
			w.set_physics_process(false)
			_centred("Wrecking Ball level %d facing %d" % [lvl, face], w)
			for i in 15: w._update(1.0 / 60.0)
			if not w.dead: _centred("... during the swing (scale %.2f)" % w.spr.scale.x, w)
			w.free()
	th.finish()

func _centred(what: String, s: BelmontShot) -> void:   # these pictures are symmetric about their point
	var c: Vector2 = s.spr.position + s.spr.offset * s.spr.scale + s.spr.texture.get_size() * s.spr.scale * 0.5
	th.check(what + ": the picture is centred on its point", c.length() < 1.01, "%s, scale %s" % [c, s.spr.scale])
