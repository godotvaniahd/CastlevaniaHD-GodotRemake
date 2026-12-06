# Headless test: godot --headless --path godot --script res://tests/net/leave_notice_test.gd
# A member leaves mid-stage (docs/roadmap/M5/35 MA-4, NETCODE.md 6): every other console shows "%s has left the team." over that member's copy, then hides it.
extends SceneTree
var th := TestHarness.new(self)
var port := 25130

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

func _lines(copy: Player) -> Array:
	var b := PhraseBubble.of(copy)
	return [] if b == null else b.lines.map(func(l): return l.text)

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": false, "chapter": 1}, port)
	for i in 2:
		var c := th.net_node("C%d" % i)
		c.char_id = 2 + i
		c.my_name = "Member%d" % (i + 1)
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
	var on_host: Player = lv[0].session.players[2]
	var on_client: Player = lv[1].session.players[2]
	th.check("before the leave: no notice, copy drawn", _lines(on_host).is_empty() and _lines(on_client).is_empty() and on_host.visible and on_client.visible)
	t[2].shutdown()
	var want := ["Member2 has left the team."]
	th.check("the host shows the notice over the leaver", await th.wait_for(func(): return _lines(on_host) == want, 300), str(_lines(on_host)))
	th.check("the other client shows it too, once", await th.wait_for(func(): return _lines(on_client) == want, 60), str(_lines(on_client)))
	th.check("the copy is still drawn under the notice", on_host.visible and on_client.visible)
	th.check("then hidden on both", await th.wait_for(func(): return not on_host.visible and not on_client.visible, 300))
	th.check_eq("the client counts 2 members", [lv[1].session.member_count(), lv[1].session.is_present(2), lv[1].session.is_present(1)], [2, false, true])
	th.check("the others stay drawn", lv[0].session.players[1].visible and lv[1].session.players[0].visible)
	for n in t:
		n.shutdown()
	th.finish()
