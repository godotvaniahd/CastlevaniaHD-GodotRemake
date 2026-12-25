# Headless test: godot --headless --path godot --script res://tests/characters/soul_heal_test.gd
# The sparkle of Soul Steal and Bloody Cross (class 0x821efd00, box 0x8253de08: power -1 on players) heals 1 HP on the player it touches (0x8244bf10 -> 0x8244e268).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	var p := Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	root.add_child(p)
	p.set_physics_process(false)
	p.position = Vector2(500, 500)
	p.hp = p.max_hp - 5.0
	var hp0 := p.hp
	for k in 2:
		var s := AlucardSoulParticle.new()
		s.setup(p.position + Vector2(60 - 120 * k, -20), p)
		root.add_child(s)
		var n := 0
		while is_instance_valid(s) and not s.dead and n < 600:
			await physics_frame
			n += 1
		th.check_near("sparkle %d heals 1 HP at the caster" % (k + 1), p.hp - hp0, float(k + 1), 0.001)
	p.hp = p.max_hp
	var f := AlucardSoulParticle.new()
	f.setup(p.position + Vector2(40, -20), p)
	root.add_child(f)
	for i in 300: await physics_frame
	th.check_near("never above the maximum", p.hp, p.max_hp, 0.001)
	th.finish()
