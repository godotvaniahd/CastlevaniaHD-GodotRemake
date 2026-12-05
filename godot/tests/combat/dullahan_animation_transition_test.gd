# Xbox TU2 body-state requests set JNT +0x78 = 0 (retain pose), whereas
# initial load 0x823014c0 sets it to 1 (snap). Exercise the caller, not only JntPlayer.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	var m := EnemyDullahan.new()
	m.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(m)
	m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")))
	m._ensure_init()
	var p := m.jp
	for anim in [m.A_FWD, m.A_BACK, m.A_PRE_TURN, m.A_PRE_TURN_B, m.A_POST_TURN, m.A_LUNGE, m.A_LUNGE_UP, m.A_JUMP, m.A_STUCK, m.A_PULL, m.A_THROW, m.A_HA_IN, m.A_HA_IN_B, m.A_HA_LOOP, m.A_HA_OUT, m.A_IDLE, m.A_IDLE_B, m.A_DEATH]:
		p.play(m.A_FWD, true)
		p.tick(float(p.sk.anims[m.A_FWD].steps[0].dur) * 0.4 / 60.0)
		var old_a := p.cur_a.duplicate()
		var old_l := p.cur_l.duplicate()
		m._play(anim, anim in [m.A_STUCK, m.A_HA_LOOP, m.A_IDLE, m.A_IDLE_B])
		m.motion.apply_request()
		th.check("body transition %d retains all joint angles and lengths" % anim, p.cur_a == old_a and p.prev_a == old_a and p.cur_l == old_l and p.prev_l == old_l)
		var duration := float(p.sk.anims[anim].steps[0].dur)
		var target: Array = p.sk.poses[p.to_pose].joints
		p.tick(duration * 0.25 / 60.0)
		var t := 0.25
		match int(p.sk.anims[anim].steps[0].ease):
			1: t = sin(t * PI / 2.0)
			2: t = 1.0 - sin(t * PI / 2.0 + PI / 2.0)
			3: t = (1.0 - sin(t * PI + PI / 2.0)) * 0.5
		var correct := true
		for j in target.size():
			var da := wrapi(int(target[j].angle) - old_a[j], -32768, 32768)
			correct = correct and p.cur_a[j] == int(old_a[j] + da * t)
			correct = correct and p.cur_l[j] == int(old_l[j] + (int(target[j].len) - old_l[j]) * t)
		th.check("body transition %d interpolates from the previous pose" % anim, correct)
	m._init_state()
	var initial: Array = p.sk.poses[p.from_pose].joints
	var snapped := true
	for j in initial.size():
		snapped = snapped and p.cur_a[j] == int(initial[j].angle) and p.cur_l[j] == int(initial[j].len)
	th.check("initial load still snaps to authored load pose", snapped)
	m.free()
	th.finish()
