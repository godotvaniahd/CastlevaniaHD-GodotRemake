# Headless test: godot --headless --path godot --script res://tests/characters/charlotte_cast_circle_test.gd
# The magic circle of Charlotte's spell casts: DLL effect event 9 (pushed by the cast Enters 0x831c16a0 / 0x831c1920), host handler 0x82467840, update 0x82233280
# (docs/EFFECTS.md "Player DLL effect events").
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

func _circle(w: Node) -> Node2D:
	for c in w.get_children():
		if c.get_script() != null and String(c.get_script().resource_path).ends_with("charlotte_cast_circle.gd") and not c.is_queued_for_deletion():
			return c
	return null

func _run() -> void:
	await th.setup()
	for facing: int in [1, -1]:
		var w := Node2D.new()
		root.add_child(w)
		var kit := CharacterRegistry.kit(CharacterRegistry.CHARLOTTE)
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
		var save := SaveData.new()
		kit.build(p, null, save)
		p.facing = facing
		p.mp = 100.0
		var sp: CharlotteSpells = p.soul
		sp.spells = [1869, 1869, 1869, 1869]
		sp.world = w
		th.check("cast accepted", sp._request(0))
		await process_frame
		var c := _circle(w)
		th.check("facing %d: a magic circle on the cast" % facing, c != null)
		if c == null:
			continue
		var mid: Vector2 = p.body_rect().get_center()
		c.set_physics_process(false)
		c.t = 0.0
		c.advance(0.0)
		th.check_eq("25 px ahead of the body middle, 4 px up", c.position, mid + Vector2(25.0 * facing, -4.0))
		th.check_eq("mirrored with her", c.spr.flip_h, facing < 0)
		th.check("additive", (c.spr.material as ShaderMaterial).shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD])
		c.advance(0.1)
		th.check_near("alpha 0.5 sin at 0.1 s", c.modulate.a, 0.5 * sin(PI / 4.0), 0.001)
		p.position.x += 30.0
		c.advance(0.15)
		th.check_near("full strength 0.5 in the middle", c.modulate.a, 0.5, 0.001)
		th.check_eq("goes with her", c.position.x, p.body_rect().get_center().x + 25.0 * facing)
		c.advance(0.15)
		th.check_near("alpha 0.5 (1 - cos) at 0.4 s", c.modulate.a, 0.5 * (1.0 - cos(PI / 4.0)), 0.001)
		c.advance(0.11)
		th.check("gone after 0.5 s", c.is_queued_for_deletion())
		w.queue_free()
		await process_frame
	th.finish()
