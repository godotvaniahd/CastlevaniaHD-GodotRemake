extends SceneTree
var th := TestHarness.new(self)
func _make() -> EnemyDullahan:
	var m := EnemyDullahan.new()
	m.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(m)
	m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")))
	m._ensure_init()
	return m

func _init() -> void:
	SePlayer.enabled = false
	var host := _make()
	var client := _make()
	client.puppet = true
	for face in [-1, 1]:
		host.facing = face
		host._play(host.A_LUNGE, false)
		host.motion.advance(0.13)
		host._play(host.A_PRE_TURN, false)
		host.motion.advance(0.023)
		host.hstate = host.H_ROAM
		host.head_pos = Vector2(120, 160)
		host.head_angle = 0.7
		host.head_flip = face > 0
		host.head.spr.z_index = DrawOrder.FRONT - host.z_index
		host._pplay(host.head, host.P_FLY, false, 0 if face < 0 else 1)
		host._ptick(host.head, 0.12)
		host._draw_parts()
		client.apply_snapshot(JSON.parse_string(JSON.stringify(host.net_snapshot())))
		th.check("replicates retained blend pose facing %s" % face, client.jp.cur_a == host.jp.cur_a and client.jp.cur_l == host.jp.cur_l and client.jp.prev_a == host.jp.prev_a)
		th.check("replicates skeleton origin facing %s" % face, client.motion.origin == host.motion.origin and client.motion.reference == host.motion.reference)
		th.check("replicates detached head frame, angle and layer facing %s" % face, client.head.cur == host.head.cur and client.head.spr.rotation == host.head.spr.rotation and client.head.spr.z_index == host.head.spr.z_index and client.head.spr.position == host.head.spr.position)
		th.check("replicates native head hold/forward mode facing %s" % face, client.head.mode == host.head.mode)
		# a looping animation past its first step: both joint arrays are rebuilt from the skeleton file, not sent (M5/34 bandwidth)
		host.motion.request(host.A_FWD, true)
		host.motion.advance(0.0)
		for i in 600:
			host.motion.advance(1.0 / 60.0)
			var sk: Array = host.net_skeleton()
			if not sk[9] is Array and not sk[10] is Array and sk[10] == host.NET_CUR_BLEND: break
		var packed: Array = host.net_skeleton()
		th.check("a derivable pose is left out facing %s" % face, not packed[9] is Array and not packed[10] is Array and packed[10] == host.NET_CUR_BLEND, str(packed.slice(9)))
		var wire: Array = host.net_snapshot()
		client.apply_snapshot(bytes_to_var(var_to_bytes(wire)))
		th.check("the left-out pose is rebuilt exactly facing %s" % face, client.jp.cur_a == host.jp.cur_a and client.jp.cur_l == host.jp.cur_l and client.jp.prev_a == host.jp.prev_a and client.jp.prev_l == host.jp.prev_l)
		th.check("looping entry facing %s (was 356-360 B)" % face, var_to_bytes(wire).size() <= 304, str(var_to_bytes(wire).size()))
		host.touched = true
		host.sword = true
		host._body_region_phase = 1
		host.turn_spr.spr.visible = true
		host._pplay(host.turn_spr, host.P_TURN, false)
		host._ptick(host.turn_spr, 0.02, false)
		client.apply_snapshot(bytes_to_var(var_to_bytes(host.net_snapshot())))
		th.check("packed contact and turn flags facing %s" % face, client.touched and client.sword and client._body_region_phase == 1 and client.turn_spr.spr.visible and client.turn_spr.cur == host.turn_spr.cur)
		client._first = false
		client._puppet_step(1.0 / 60.0)
		host._ptick(host.turn_spr, 1.0 / 60.0, false)
		th.check("puppet advances between packets", client.head.anim == host.head.anim and client.motion.flags == host.motion.flags and is_equal_approx(client.turn_spr.t, host.turn_spr.t))
		client.apply_snapshot(wire)
		th.check("previous packet clears contact and turn flags", not client.touched and not client.sword and not client.turn_spr.spr.visible and client._body_region_phase == 0)
		host._dth._break_up()
		host.state = host.S_DEATH; host.sub = 3
		client.apply_snapshot(JSON.parse_string(JSON.stringify(host.net_snapshot())))
		th.check("replicates twenty death pieces facing %s" % face, client._pieces.size() == 20)
		var equal := true
		for i in host._pieces.size():
			equal = equal and host._pieces[i].n.position == client._pieces[i].n.position and host._pieces[i].n.rotation == client._pieces[i].n.rotation
		th.check("replicates death piece placement facing %s" % face, equal)
		host._reset(); client._reset()
		th.check("reset restores head layer and clears pieces", host.head.spr.z_index == 1 and host._pieces.is_empty() and client._pieces.is_empty())
	host.free(); client.free()
	th.finish()
