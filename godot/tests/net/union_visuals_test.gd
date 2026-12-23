# Headless test: godot --headless --path godot --script res://tests/net/union_visuals_test.gd
# The nine Dual Crush union objects on the other consoles (docs/NETCODE.md 3 "PASH": every console runs the objects a player spawns). The first client pushes
# each move through DualCrush._push. The host and the second client must run the same object at the same place, with the same drawing classes and the same
# length, without hits, and nothing of it may go through the visual stream.
extends SceneTree
var th := TestHarness.new(self)
const PORT := 25330

func _drawers(p: Player) -> Dictionary:   # script -> true: visible nodes of p's union in p's level that draw themselves
	var out := {}
	for n in p.get_parent().find_children("*", "Node2D", true, false):
		if n is Player or not n.is_visible_in_tree() or not n.has_method("_draw"):
			continue
		if (n is UnionObject and n.owner_player == p) or ("boss" in n and n.boss is Player and n.boss == p):
			out[n.get_script()] = true
	return out

func _union(p: Player) -> UnionObject:
	for n in p.get_parent().find_children("Union*", "Node2D", true, false):
		if n is UnionObject and n.owner_player == p and not n.is_queued_for_deletion():
			return n
	return null

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H"), th.net_node("C"), th.net_node("D")]
	t[0].char_id = CharacterRegistry.SOMA
	t[0].host_lobby({"max": 3, "hard": false, "chapter": 2}, PORT)
	t[1].char_id = CharacterRegistry.ALUCARD
	t[1].join_lobby("127.0.0.1", PORT)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[2].char_id = CharacterRegistry.JONATHAN
	t[2].join_lobby("127.0.0.1", PORT)
	await th.wait_until(func(): return t[0].roster.size() == 3 and t[2].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var ld := []
	for n in t:
		var specs := []
		for r in n.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": 0})
		seed(n.start_seed)
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_01", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	await th.step(20)
	var own: Player = ld[1].players[1]
	own.set_physics_process(false)
	var dc: DualCrush = ld[1].session.dual_crush
	dc.set_physics_process(false)
	var others: Array = [ld[0].players[1], ld[2].players[1]]   # the pushing player on the watching consoles
	var streamed := {"n": 0, "peak": 0}
	t[0].net.packet.connect(func(_f: int, m: Array) -> void:
		if int(m[0]) == NetSession.VIS and int(m[1]) == 1:
			streamed.n += (m[2][2] as Array).size()
			streamed.peak = maxi(streamed.peak, var_to_bytes(m).size()))
	for i in UnionTable.COUNT:
		dc.rec(1).merge({"state": DualCrush.MOVE, "partner": 0, "initiator": i % 2 == 0, "side": 0, "index": i}, true)
		streamed.n = 0
		streamed.peak = 0
		var obj: UnionObject = dc._push(1, own)
		var at := obj.position
		var want := {}
		var got := [{}, {}]
		var seen := await th.wait_for(func(): return others.all(func(p): return _union(p) != null), 60)
		th.check("union %d: both watching consoles run it" % i, seen)
		if not seen:
			continue
		var made: Array = others.map(_union)
		th.check("union %d: same class, place and side, no hits" % i, made.all(func(o): return o.get_script() == obj.get_script() and o.position == at and o.param == obj.param and o.partner != null and o.walker == null), str(made.map(func(o): return [o.position, at])))
		var frames := 0
		var ends := [-1, -1, -1]
		while frames < 720 and ends.has(-1):
			await physics_frame
			frames += 1
			if frames % 3 == 0:
				want.merge(_drawers(own))
				for k in 2:
					got[k].merge(_drawers(others[k]))
			for k in 3:
				if ends[k] < 0 and _union([own, others[0], others[1]][k]) == null:
					ends[k] = frames
		th.check("union %d: the same %d drawing classes on every console" % [i, want.size()], not want.is_empty() and got.all(func(g): return want.keys().all(func(s): return g.has(s))), str([want.size(), got.map(func(g): return g.size())]))
		th.check("union %d: it ends together" % i, not ends.has(-1) and absi(ends[1] - ends[0]) <= 12 and absi(ends[2] - ends[0]) <= 12, str(ends))
		th.check("union %d: nothing of it in the visual stream" % i, streamed.n == 0 and streamed.peak < 4000, str(streamed))   # sparks of the enemies it hits may be there
	# The owner leaves in the middle of a move
	dc.rec(1).merge({"state": DualCrush.MOVE, "partner": 0, "initiator": true, "side": 0, "index": UnionTable.HOLY_CROSS}, true)
	dc._push(1, own)
	await th.wait_until(func(): return others.all(func(p): return _union(p) != null), 60)
	t[1].shutdown()
	th.check("the owner leaves: its union ends on the others", await th.wait_for(func(): return others.all(func(p): return _union(p) == null), 120))
	for n in t:
		n.shutdown()
	th.finish()
