extends SceneTree
var th := TestHarness.new(self)
class Motion extends DullahanMotion:
	var spawn_ticks: Array = []
	func tick(dt: float) -> void:
		spawn_ticks.append(dt)
		super(dt)

func _init() -> void:
	SePlayer.enabled = false
	var m := EnemyDullahan.new()
	m.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(m)
	m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")))
	var motion := Motion.new(m)
	m.motion = motion
	m._ensure_init()
	th.check("82301838 spawn has two unit-dt skeleton ticks", motion.spawn_ticks == [1.0, 1.0], str(motion.spawn_ticks))
	m.state = m.S_WAIT
	m.touched = true
	m.head.cur = -1
	var bounds := m._bounds()
	th.check("82307c20 bounds remain registered after broad touch", m.hurt_boxes().has(bounds))
	th.check("bounds are not an extra damaging body region", m.contact_boxes().size() == m._body_rects().size())
	var hp := m.hp
	m.hit_part = m.hurt_boxes().size() - 1
	th.check("bounds retain guard-only damage response", m.receive_hit(100.0, 0x80000001) == 0.0 and m.hp == hp)
	m.state = m.S_TURN
	m.turn_spr.spr.visible = true
	m.touched = false
	th.check("bounds persist in pre-touch turn", m.hurt_boxes().has(m._bounds()))
	th.check("pre-touch turn has no touch-enabled body contact", m._body_rects().is_empty() and m.contact_boxes().is_empty())
	m._random_seeded = true; m.native_seed = 0
	for word in [1, 1812433254, 1900727103]:
		th.check("826064a0 binary LCG word %s" % word, m._random_word() == word)
	var target := Node2D.new()
	target.position = Vector2(10, 0)
	m.target = target
	m.spawn_pos = Vector2.ZERO
	m.position = Vector2(100, 0)
	m.room_at = func(v: Vector2): return 1 if v.x < 50 else 2
	th.check("cached spawn room controls823087d8 notice", m._notice())
	target.position = Vector2(110, 0)
	th.check("current room does not replace cached spawn room", not m._notice())
	target.free()
	m.free()
	await process_frame
	th.finish()
