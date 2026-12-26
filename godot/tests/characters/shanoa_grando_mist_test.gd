# The cold mist of Shanoa's Grando: 0x824d5a30, called by the lance's update 0x824d4418 once per update while it grows (from 0.2 s on) and in every update of its flight:
# one p_com00 smoke (anim 0x21, 0x8222dd18), palette shift 5, at x + s (|0.05 vx + rand(20, 40)|), y + rand(-250, 250) / that distance - 2; life rand(0.5, 1) s, scale 0.2 -> 1,
# alpha 0x26, rising rand(0, 6) px/s.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _puffs(w: Node) -> Array:
	return w.get_children().filter(func(c): return c is FxSprite and not c.is_queued_for_deletion())

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	seed(7)
	for dir: int in [1, -1]:
		var w := Node2D.new()
		root.add_child(w)
		var g := ShanoaGlyphShot.new()
		g.setup_glyph(ShanoaGlyphShot.GRANDO, dir, 5.0, Vector2(300, 300))
		w.add_child(g)
		g.set_physics_process(false)
		var n := "facing %d: " % dir
		for i in 12: g._physics_process(DT)   # state 0, then t = 11 / 60
		th.check(n + "no mist in the first 0.2 s", _puffs(w).size() == 0, str(_puffs(w).size()))
		for i in 12: g._physics_process(DT)
		var a := _puffs(w)
		th.check(n + "then one puff per update", a.size() >= 11 and a.size() <= 12, str(a.size()))
		var ok := not a.is_empty()
		var why := ""
		for p: FxSprite in a:
			var d := (p.position.x - g.position.x) * dir
			var good := d >= 20.0 and d <= 40.0 and absf(p.position.y + 2.0 - g.position.y) <= 250.0 / d + 0.01 and p.life >= 0.5 and p.life <= 1.0 \
				and absf(p.scale.x - 0.2) < 0.001 and absf(p.grow * p.life - 0.8) < 0.001 and absf(p.alpha - 38.0 / 255.0) < 0.001 and p.vel.y <= 0.0 and p.vel.y >= -6.0
			if not good:
				ok = false
				why = "%s d %s life %s scale %s vel %s" % [p.position, d, p.life, p.scale, p.vel]
			var m := p.material as ShaderMaterial
			if m == null or m.get_shader_parameter("palette_offset") != 5 or m.get_shader_parameter("shift_all") != true:
				ok = false
				why = "palette"
		th.check(n + "place, size, life, colour", ok, why)
		var k := 0
		while g.state != 2 and k < 60:
			g._physics_process(DT)
			k += 1
		var before := _puffs(w).size()
		for i in 30: g._physics_process(DT)
		th.check(n + "one per update in the flight", _puffs(w).size() - before == 30, str(_puffs(w).size() - before))
		var last: FxSprite = _puffs(w)[-1]
		var ld := absf(last.position.x - g.position.x)
		var add := 0.05 * g.speed * dir   # vx is signed in the exe: further out to the right, closer in to the left
		th.check(n + "in flight the distance takes 0.05 vx (signed)", ld >= add + 19.9 and ld <= add + 40.1, "%s at %s" % [ld, g.speed])
		g._burst()
		before = _puffs(w).size()
		for i in 10: g._physics_process(DT)
		th.check(n + "none after the shatter", _puffs(w).size() == before)
		w.free()
	th.finish()
