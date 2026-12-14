# Headless test: godot --headless --path godot --script res://tests/net/gimmick_relay_test.gd
# Gimmick online relays (roadmap M4/09 "Gimmick online relays (M5)"): two consoles (host + one client) on a real stage, the same synthetic gimmicks added at the same
# addresses on both. Every net half goes through StageObjects.net_send / net_recv: footBreakFloor, eraseWall, enemySwitch, PushBox, cell + cellController,
# SearchLight, balance, ironMaiden walk-in. (searchSwitch / setItem are covered by search_switch_test / set_item_test.)
extends SceneTree
var th := TestHarness.new(self)
var port := 25020
const DT := 1.0 / 60.0

class FakeDoor extends Node:
	var got: Array = []
	func message(b: bool) -> void:
		got.append(b)

func _free_all(t: Array) -> void:
	for n in t:
		n.shutdown()
		n.get_parent().queue_free()

func _reg(l: StageLoader, idx: int, n: Node) -> Node:
	l.objs.nodes_by_index[idx] = n
	if n.has_method("set_physics_process"):
		n.set_physics_process(false)
	return n

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, port)
	var c := th.net_node("C0")
	c.char_id = 2
	c.join_lobby("127.0.0.1", port)
	t.append(c)
	await th.wait_until(func(): return t[0].roster.size() == 2 and c.in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var ld: Array = []
	for n in t:
		var specs := []
		for r in n.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": 0})
		seed(n.start_seed)
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_00", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		# Keep ENet polling and the real WORLD handlers. Periodic enemy snapshots and
		# digest repairs compete with, or mask, the individual relays under test.
		n.set_physics_process(false)
		ld.append(l)
	var so0: StageObjects = ld[0].objs
	var so1: StageObjects = ld[1].objs
	th.check("online: both stages drive net_act, the host is the host", so0.online() and so1.online() and so0.is_host() and not so1.is_host())
	await _foot_break_floor(ld)
	await _erase_wall(ld)
	await _enemy_switch(ld)
	await _push_box(ld)
	await _cells(ld)
	await _search_light(ld)
	await _balance(ld)
	await _iron_maiden(ld)
	_free_all(t)
	await process_frame
	th.finish()

func _foot_break_floor(ld: Array) -> void:
	var f := []
	for k in 2:
		f.append(_reg(ld[k], 9001, GimmickFootBreakFloor.add_to(ld[k].objs, {"x": 64, "y": 64, "params": [0], "index": 9001})))
	for i in 20:   # the client's copy runs its break anim to the end (one standing player)
		f[1].advance(0.2, 1)
	th.check("footBreakFloor: the client's copy waits for the host's answer", not f[1].broken and f[1].sent)
	th.check("footBreakFloor: broken on both consoles (0x20f + kind-6 receive)", await th.wait_for(func(): return f[0].broken and f[1].broken, 120))
	var repeats: Array[int] = [0]
	f[0].broke.connect(func(_x: Variant) -> void: repeats[0] += 1)
	f[0].net_recv(1, 0)
	th.check("footBreakFloor: a second message does nothing", repeats[0] == 0)

func _erase_wall(ld: Array) -> void:
	var w := []
	for k in 2:
		w.append(_reg(ld[k], 9002, GimmickEraseWall.add_to(ld[k].objs, {"x": 64, "y": 64, "params": [0, 0], "index": 9002})))
	w[1].message()   # the attackBreakWall's 0x209 on the client console only
	w[1].update(DT, [])
	th.check("eraseWall: the client armed and sent", w[1].state == 2 and w[1].sent)
	th.check("eraseWall: the host's copy armed by the kind-6 packet (no relay back)", await th.wait_for(func(): return w[0].armed and w[0].sent, 120))
	w[0].update(DT, [])
	th.check("eraseWall: it fades on the host too", w[0].state == 2)

func _enemy_switch(ld: Array) -> void:
	var g := []
	var doors := []
	for k in 2:
		var sw: GimmickEnemySwitch = _reg(ld[k], 9003, GimmickEnemySwitch.add_to(ld[k].objs, {"x": 64, "y": 64, "params": [1], "index": 9003}))
		var d := FakeDoor.new()
		ld[k].objs.add_child(d)
		sw.children = [d]
		sw.state = 1
		g.append(sw)
		doors.append(d)
	g[0].done = true   # the host's watched enemy is gone
	g[0].step(DT)
	th.check("enemySwitch: the host opened its doors and relayed once", doors[0].got == [true] and g[0].sent)
	th.check("enemySwitch: the guest got done from the packet (kind 1)", await th.wait_for(func(): return g[1].done and g[1].sent, 120))
	g[1].step(DT)
	th.check("enemySwitch: the guest opened its doors", doors[1].got == [true])

func _push_box(ld: Array) -> void:
	var b := []
	for k in 2:
		b.append(_reg(ld[k], 9004, GimmickPushBox.add_to(ld[k].objs, {"x": 500, "y": 100, "params": [], "index": 9004})))
	b[0].position.x += 7.0   # the host's crate moves (a push); every integer position change is relayed
	b[0].update(DT, [])
	b[0].position.x += 3.0
	b[0].update(DT, [])
	await th.wait_for(func(): return b[1].net_pos == b[0].position.floor(), 300)
	b[1].update(DT, [])
	th.check("PushBox: the guest follows the host's integer position", b[1].net_pos != Vector2.INF and absf(b[1].position.y - b[0].position.floor().y) < 1.5, str(b[1].position, b[0].position, b[1].net_pos, b[0].sent_pos, b[1].so.online(), b[1].so.is_host()))

func _cells(ld: Array) -> void:
	var ct := []
	for k in 2:
		ct.append(_reg(ld[k], 9005, GimmickCellController.add_to(ld[k].objs, {"x": 600, "y": 400, "params": [0, 2, 1], "index": 9005})))
		for cell in ct[k].cells:
			cell.set_physics_process(false)
			var n := 0
			while cell.state < 3 and n < 600:
				cell.step(DT)
				n += 1
	th.check("cellController: two cells on each console", ct[0].cells.size() == 2 and ct[1].cells.size() == 2)
	var c1: GimmickCell = ct[1].cells[1]
	GimmickCell.note_attack(c1, [Rect2(c1.position.x - 40, c1.position.y - 10, 20, 20)])   # an attack from the left
	th.check("cell: the host's console does not break it for a client's hit", not ct[0].cells[1].take_hit(10.0, ld[0].players[1]) and not ct[0].cells[1].broken)
	c1.take_hit(10.0, ld[1].players[1])   # the client's local player
	th.check("cell: the attacker's console waits for the broadcast", not c1.broken)
	th.check("cell: broken on both consoles", await th.wait_for(func(): return ct[0].cells[1].broken and c1.broken, 120))
	th.check("cell: both break the same way (quantized direction x 200)", ct[0].cells[1].dir.is_equal_approx(c1.dir) and absf(c1.strength - 200.0) < 0.01 and c1.dir.x > 0.9, str(ct[0].cells[1].dir, c1.dir))
	th.check("cell: the other cell is untouched", not ct[0].cells[0].broken and not ct[1].cells[0].broken)
	var w := GimmickCellController.event_word(7, Vector2(-3, 4))
	var d := GimmickCellController.word_impulse(w)
	th.check("event word: cell index, signs, 2-bit levels (|0.6| -> 1... 0.8 -> 2), flag 0 -> x 200", (w >> 16) == 7 and d.is_equal_approx(Vector2(-1, 2).normalized() * 200.0), str(d))
	th.check("event word: a knock above 205 sets the strength flag (x 600)", (GimmickCellController.event_word(0, Vector2(500, 0)) & 1) == 1 and GimmickCellController.word_impulse(GimmickCellController.event_word(0, Vector2(500, 0))).is_equal_approx(Vector2(600, 0)))

func _search_light(ld: Array) -> void:
	var s := []
	for k in 2:
		s.append(_reg(ld[k], 9006, GimmickSearchLight.add_to(ld[k].objs, {"x": 300, "y": 100, "params": [1], "index": 9006})))
	s[1].message(true)
	th.check("SearchLight: a guest ignores the footSwitch's 0x20a", not s[1].held)
	s[0].message(true)
	s[0]._step_angle(DT)
	th.check("SearchLight: the host stepped to 1", s[0].index == 1)
	th.check("SearchLight: the guest took the host's index (0x219)", await th.wait_for(func(): return s[1].index == 1, 120))

func _balance(ld: Array) -> void:
	var b := []
	for k in 2:
		b.append(_reg(ld[k], 9007, GimmickBalance.add_to(ld[k].objs, {"x": 800, "y": 100, "params": [96, 64], "index": 9007})))
	var p1: Player = ld[1].players[1]   # the client's own player stands on the left pan on its console
	var lp: Vector2 = b[1].pan_pos(true)
	p1.on_ground = true
	p1.dead = false
	p1.fx = lp.x
	p1.fy = lp.y
	p1.position = lp
	b[1].weigh(ld[1].players)
	th.check("balance: the client sent its own contact weight (0x20e)", b[1].sent_local == 1)
	th.check("balance: the host adds the client's 0x20e weight", await th.wait_for(func(): return b[0].weigh(ld[0].players) == 1, 120))
	th.check("balance: the client follows the host's total (0x20d)", await th.wait_for(func(): b[0].weigh(ld[0].players); return b[1].host_total == 1, 120))
	p1.on_ground = false
	b[1].weigh(ld[1].players)
	th.check("balance: leaving the pan sends 0 and the host total drops", await th.wait_for(func(): return b[0].weigh(ld[0].players) == 0, 120))

func _iron_maiden(ld: Array) -> void:
	var m := []
	for k in 2:
		m.append(_reg(ld[k], 9008, GimmickIronMaiden.add_to(ld[k].objs, {"x": 900, "y": 200, "params": [0, 1], "index": 9008})))
		m[k].set_process(false)
	m[1]._walk_in(ld[1].players[1])
	th.check("ironMaiden: the client waits for the broadcast", m[1].asked and m[1].who == null)
	th.check("ironMaiden: both consoles took slot 1's player as a walk-in", await th.wait_for(func(): return m[0].who == ld[0].players[1] and m[1].who == ld[1].players[1] and m[0].pending and not m[0].boss_req, 120))
	m[0].net_recv(0, 0)   # a late second writer
	th.check("ironMaiden: first writer wins", m[0].who == ld[0].players[1])
