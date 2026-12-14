# Headless test: godot --headless --path godot --script res://tests/net/dual_crush_relay_test.gd
# Dual Crush online relay (docs/roadmap/M5/35 MA-12, NETCODE.md 3 +0xa68 / +0xa70): the owner's console sends DUAL when its local fields change; every other
# console's record for that slot takes them (a client's goes through the host). Also: a console's own slot is never overwritten, a bad state is dropped.
extends SceneTree
var th := TestHarness.new(self)
var port := 25150

func _level(n: NetSession) -> TestLevel:
	var ps: Array = []
	for i in n.roster.size():
		var p := Player.new()
		p.def = CharacterRegistry.kit(int(n.roster[i][NetSession.R_CHAR])).player_def()
		ps.append(p)
	var lvl := TestLevel.new()
	n.get_parent().add_child(lvl)
	lvl.build(ps, false, n.local_slot)
	n.attach(ps, lvl.objs, lvl.session, [lvl.gold_chest, lvl.item_chest, lvl.boss_chest])
	return lvl

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": false, "chapter": 1}, port)
	for i in 2:
		var c := th.net_node("C%d" % i)
		c.char_id = 2 + i
		c.join_lobby("127.0.0.1", port)
		t.append(c)
		await th.wait_until(func(): return t[0].roster.size() == t.size() and c.in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var lv := []
	for n in t:
		lv.append(_level(n))
	await th.wait_seconds(0.3)
	var dc: Array = lv.map(func(l): return l.session.dual_crush)
	th.check("co-op Dual Crush exists on every console", dc.all(func(d): return d != null))
	for sender in [1, 0]:   # a client (through the host), then the host
		var partner: int = 0 if sender == 1 else 2
		var r: Dictionary = dc[sender].rec(sender)
		r.state = DualCrush.STANDBY
		r.partner = partner
		r.initiator = true
		r.side = 1
		r.index = 2
		dc[sender].changed.emit(sender)
		var seen: Array = [0, 1, 2].filter(func(c): return c != sender)
		th.check("slot %d STANDBY reaches the other consoles" % sender, await th.wait_for(func(): return seen.all(func(c): return int(dc[c].rec(sender).state) == DualCrush.STANDBY), 90))
		var got: Array = seen.map(func(c): return [int(dc[c].rec(sender).partner), bool(dc[c].rec(sender).initiator), int(dc[c].rec(sender).side), int(dc[c].rec(sender).index)])
		th.check_eq("partner / initiator / side / index copied", got, seen.map(func(_c): return [partner, true, 1, 2]))
		r.state = 0
		dc[sender].changed.emit(sender)
		th.check("slot %d back to 0 reaches the others" % sender, await th.wait_for(func(): return seen.all(func(c): return int(dc[c].rec(sender).state) == 0), 90))
	# a console's own record is never overwritten by a message about its slot; an unknown state is dropped
	var own: Dictionary = dc[1].rec(1)
	t[1]._dual_msg(0, [NetSession.DUAL, 1, DualCrush.MOVE, 0, false, 0, 0])
	th.check("own slot ignored", int(own.state) == 0)
	t[1]._dual_msg(0, [NetSession.DUAL, 0, 0x77, 1, false, 0, 0])
	th.check("bad state dropped", int(dc[1].rec(0).state) == 0)
	for n in t:
		n.shutdown()
	th.finish()
