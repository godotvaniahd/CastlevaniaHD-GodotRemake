# Numeric expectations from Xbox TU2 0x823d1070 / 0x823d13f8.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	var p := JntPlayer.new()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(p)
	p.load_dir("res://assets/enemies/final00")
	p.play(2, true)
	p._physics_process(0.25 / 60.0)
	th.check_near("joint clock accepts fractional dt in the same update", p.timer, 0.25, 0.00001)
	p._physics_process(0.25 / 60.0)
	th.check_near("joint clock accumulates fractional ticks", p.timer, 0.5, 0.00001)
	var old_a := p.cur_a.duplicate()
	var old_l := p.cur_l.duplicate()
	p.play(6, false, 0, false)
	th.check("blend request retains current angles", p.cur_a == old_a and p.prev_a == old_a)
	th.check("blend request retains current lengths", p.cur_l == old_l and p.prev_l == old_l)
	var duration := float(p.sk.anims[6].steps[0].dur)
	var target: Array = p.sk.poses[p.to_pose].joints
	p.tick(duration * 0.5 / 60.0)
	var t := 0.5
	match int(p.sk.anims[6].steps[0].ease):
		1: t = sin(PI * 0.25)
		2: t = 1.0 - cos(PI * 0.25)
		3: t = 0.5
	var correct := true
	for i in target.size():
		var da := wrapi(int(target[i].angle) - old_a[i], -32768, 32768)
		correct = correct and p.cur_a[i] == int(old_a[i] + da * t)
		correct = correct and p.cur_l[i] == int(old_l[i] + (int(target[i].len) - old_l[i]) * t)
	th.check("all parts interpolate from retained pose using authored easing", correct)
	p.play(6, false)
	th.check("explicit snap still selects authored first pose", p.cur_a != old_a)
	var order: Array = p.sk.draw
	var increasing := true
	for i in range(1, order.size()):
		increasing = increasing and p.sprites[int(order[i - 1])].z_index < p.sprites[int(order[i])].z_index
	th.check("source draw-list order increases with native depth", increasing)
	th.check_eq("last listed joint remains at skeleton base depth", p.sprites[int(order.back())].z_index, 0)
	p.z_index = DrawOrder.ENEMY
	var contained := true
	for j in order:
		var z := DrawOrder.effective_z(p.sprites[int(j)])
		contained = contained and z > DrawOrder.ENEMY_LOW and z < DrawOrder.PLAYER and z < DrawOrder.SHOT
	th.check("every Final Guard part stays in its enemy depth band", contained)
	th.check("all byte-sized joint lists fit above lower enemy depth band", DrawOrder.ENEMY - 254 > DrawOrder.ENEMY_LOW)
	# blend(): every request but a load's first anim eases over (+0x78 = 0); the very first one has no pose yet and snaps
	var b := JntPlayer.new()
	b.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(b)
	b.load_dir("res://assets/enemies/troop")
	b.blend(0, true)
	var first: Array = b.sk.poses[b.from_pose].joints
	th.check("first request ever: stands in the anim's first pose", range(first.size()).all(func(i: int) -> bool: return b.cur_a[i] == int(first[i].angle)))
	for i in 7: b.tick()
	var held := b.cur_a.duplicate()
	b.blend(3, false)
	th.check("a later request keeps the pose it is in", b.cur_a == held and b.anim == 3)
	b.queue_free()
	p.queue_free(); await process_frame
	th.finish()
