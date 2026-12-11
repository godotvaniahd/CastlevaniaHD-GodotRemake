# Headless test: godot --headless --path godot/godot --script res://tests/enemies/harpy_speed_test.gd   (docs/enemies/harpy.md PS3-harpy-1)
# Wing anim speed = |v| x 0.01 each frame in patrol / hover sub 1 (skipped at v = 0), 1.0 on patrol -> hover and hover -> attack, kept across play().
extends SceneTree
var th := TestHarness.new(self)

func _make(target: Node2D) -> EnemyHarpy:
	var m := EnemyHarpy.new()
	m.position = Vector2(400, 300)
	m.facing = -1
	root.add_child(m)
	m.spawn_shot = func(s) -> void: root.add_child(s)
	m.setup("res://assets/enemies/harpy", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/harpy/enemy.json")), target)
	return m

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(5000, 300)   # far: never seen
	root.add_child(target)
	var m := _make(target)
	await physics_frame
	await physics_frame
	th.check("patrol", m.state == EnemyHarpy.S_PATROL, str(m.state))
	m.vel = Vector2(60, 80)   # |v| 100 before the frame's flap physics; patrol reads it after _fly
	m._patrol(0.0)
	th.check_near("patrol: speed = |v| x 0.01", m.spr.speed_scale, m.vel.length() * 0.01, 0.0001)
	var kept := m.spr.speed_scale
	m.vel = Vector2.ZERO
	m._wing_speed()
	th.check_near("v = 0 (skipped): old speed kept", m.spr.speed_scale, kept, 0.0001)
	m.play(1, true)
	m.play(0, true)
	th.check_near("speed persists across play()", m.spr.speed_scale, kept, 0.0001)
	# hover sub 1: reads the speed before _fly
	m.state = EnemyHarpy.S_HOVER
	m.sub = 1
	m.vel = Vector2(30, 40)
	m._hover(0.0)
	th.check_near("hover: |v| 50 -> 0.5", m.spr.speed_scale, 0.5, 0.0001)
	# patrol -> hover (sees the player) sets 1.0
	m.state = EnemyHarpy.S_PATROL
	m.sub = 1
	m.vel = Vector2(30, 40)
	target.position = m.position + Vector2(10, 0)
	m._patrol(0.0)
	th.check("patrol sees the player: hover", m.state == EnemyHarpy.S_HOVER and m.sub == 0)
	th.check_near("patrol -> hover: 1.0", m.spr.speed_scale, 1.0, 0.0001)
	# hover -> attack: 1.0
	var hit_attack := false
	for s in 400:
		m.state = EnemyHarpy.S_HOVER
		m.sub = 1
		m.spr.speed_scale = 0.7
		m.vel = Vector2(1, 0)   # |v| 0.01 -> 0.7 is overwritten; the roll then resets
		m.rng.seed = s
		m._wrapped = true
		m._hover(0.0)
		if m.state != EnemyHarpy.S_HOVER:
			hit_attack = true
			match m.state:   # the attack state's first frame (sub 0)
				EnemyHarpy.S_KICK: m._kick(0.0)
				EnemyHarpy.S_KNIFE: m._knife(0.0)
				EnemyHarpy.S_FEATHER: m._feather(0.0)
			th.check_near("hover -> attack (state %d): 1.0" % m.state, m.spr.speed_scale, 1.0, 0.0001)
			break
	th.check("an attack roll was reached", hit_attack)
	th.finish()
