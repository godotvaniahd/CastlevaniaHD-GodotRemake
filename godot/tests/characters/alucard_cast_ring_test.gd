# The circle of Alucard's Hellfire / Dark Inferno: his cast state's Update 0x83011ec0 pushes effect event 4 (PLAYER::EFFECT::Circle) together with the fire at 1/3 s, tap or hold.
# Host 0x82466388: a pale yellow ring (FF FF AA) of radius 8 at the body-rect middle + (8 behind, 1 up), layer 3 in front; 0x824662a8: radius 8 + 56 u, alpha 1 - u with u = t / 0.5.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(60.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	_run.call_deferred()

func _ring(w: Node) -> Node2D:
	for c in w.get_children():
		if c.get_script() != null and String(c.get_script().resource_path).ends_with("alucard_cast_ring.gd") and not c.is_queued_for_deletion():
			return c
	return null

func _run() -> void:
	await th.setup()
	for held: int in [0, 1]:
		for f: int in [1, -1]:
			var n := "%s, facing %d" % ["hold" if held else "tap", f]
			var w := Node2D.new()
			root.add_child(w)
			var kit := CharacterRegistry.kit(CharacterRegistry.ALUCARD)
			var p := Player.new()
			p.def = kit.player_def()
			p.hit = StageHit.new()
			p.hit.w = 60
			p.hit.h = 40
			p.hit.data.resize(60 * 40 * 2)
			p.use_script = true
			p.position = Vector2(400, 300)
			w.add_child(p)
			p.set_physics_process(false)
			kit.build(p, null, SaveData.new())
			p.facing = f
			p.mp = 100.0
			var sp: AlucardSpells = p.soul
			sp.spells = [1853, 1853, 1853, 1853]
			sp.world = w
			sp.script_b = held
			p.on_ground = true
			th.check(n + ": cast accepted", sp._request(0))
			sp._cast_step(0.3)
			th.check(n + ": no ring before the fire", _ring(w) == null)
			sp._cast_step(0.05)
			var r = _ring(w)
			th.check(n + ": a ring with the fire", r != null)
			if r != null:
				r.set_physics_process(false)
				var at: Vector2 = r.position
				th.check(n + ": 8 px behind and 1 above the body middle", at.is_equal_approx(p.body_rect().get_center() + Vector2(-8 * f, -1)), str(at))
				th.check(n + ": radius 8, solid, pale yellow", r.radius() == 8.0 and r.colour().is_equal_approx(Color8(255, 255, 170)))
				p.position.x += 50
				r.advance(0.25)
				th.check(n + ": half way 36 px, half gone, stays where it began", is_equal_approx(r.radius(), 36.0) and absf(r.colour().a - 0.5) < 0.01 and r.position == at)
				r.advance(0.26)
				th.check(n + ": over after 0.5 s", r.is_queued_for_deletion())
			w.queue_free()
			await process_frame
	th.finish()
