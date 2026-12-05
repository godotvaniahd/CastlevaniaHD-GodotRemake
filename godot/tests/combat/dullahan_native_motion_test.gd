# Independent Xbox instruction fixtures: region endpoints from 0x82307780;
# integer translation from 0x823cef60; old-anchor pinning from 0x823d0e48.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	var m := EnemyDullahan.new()
	m.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(m)
	m.position = Vector2(100, 200)
	m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")))
	m._ensure_init()
	var motion := m.motion
	for face in [-1, 1]:
		m.facing = face
		m.position = Vector2(100, 200)
		motion.origin = m.position
		var pose = m.jp.sk.poses[m.jp.from_pose]
		var anchor := int(pose.anchor)
		var saved := m.jp.joint_pos(anchor)
		# The actual binary oracle supplies contact y=280 and joint16 y=-50.
		m.jp.wy[anchor] = 280.0 - 200.0 - float(pose.anchorY)
		m.jp.wy[16] = -50.0
		th.check("native turn endpoints facing %s" % face, m._turn_rect() == Rect2(64 if face < 0 else 84, 152, 52, 128), str(m._turn_rect()))
		th.check("native pre-touch endpoints facing %s" % face, m._bounds() == Rect2(76 if face < 0 else 88, 138, 36, 142), str(m._bounds()))
		m.jp._solve()
		motion.reference = Vector2i(100, 200)
		motion.origin = Vector2(100, 200)
		motion.translate(Vector2(0.9, -0.9))
		motion.translate(Vector2(0.9, -0.9))
		th.check("translation truncates each delta, facing %s" % face, motion.reference == Vector2i(100, 200) and motion.origin.distance_to(Vector2(101.8, 198.2)) < 0.0001)
		m._init_state()
		var anim := m.jp.anim
		m._play(m.A_FWD, false)
		th.check("body request is queued until after head logic", m.jp.anim == anim and motion.pending_anim == m.A_FWD)
		motion.apply_request()
		motion.reference = Vector2i(100, 280)
		var old_pose = m.jp.sk.poses[m.jp.from_pose]
		var old_anchor := int(old_pose.anchor)
		var old_ay := float(old_pose.anchorY)
		motion.tick(1.0 / 60.0)
		var contact := motion.origin + m.jp.joint_pos(old_anchor) + Vector2(0, old_ay)
		th.check("tick pins the old planted joint, facing %s" % face, contact.distance_to(Vector2(100, 280)) < 0.001, str(contact))
		th.check("skeleton is ticked inline, not by a second physics callback", not m.jp.is_physics_processing() and not m.jp.ground_anchor)
	m._pplay(m.head, m.P_FLY, false)
	var total := 0.0
	for step in m._opd_anims[m.P_FLY].steps: total += float(step.dur)
	m._ptick(m.head, total / OpdLoader.TICK_RATE)
	th.check("head clock clamps at authored ticks minus one", m.head.done and m.head.t == total - 1.0)
	m.state = m.S_WAIT; m.hstate = m.H_ROAM; m.touched = true; m.atk = 100.0
	m.head_pos = Vector2(10000, 10000)
	var body: Rect2 = m._body_rects()[0]
	th.check("body contact carries native strong-knock flags", m.contact_damage(body, 0, 0, 1000) > 0.0 and m.contact_flags() == 0x40020019)
	var head_box: Rect2 = m._head_rect()[0]
	th.check("head contact retains its separate native flags", m.contact_damage(head_box, 0, 0, 1000) > 0.0 and m.contact_flags() == 0x40000009)
	m.touched = false; m.sword = true
	var sword_box: Rect2 = m.sword_shapes()[0].bounds()
	th.check("sword contact carries native attack flags", m.contact_damage(sword_box, 0, 0, 1000) > 0.0 and m.contact_flags() == 0x40020081)
	m.free()
	th.finish()
