# Headless test: godot --headless --path godot/godot --script res://tests/net/iron_maiden_online_test.gd
# The iron maiden on two consoles (docs/gimmicks/ironMaiden.md): the walk-in is a world message and every console then runs the sequence itself. The 2 s
# gimmick state resync must not touch it: a host that is already idle (it runs ahead by the latency) would leave the client's player hidden and held.
extends SceneTree
var th := TestHarness.new(self)
var port := 25170
const X := 320
const INDEX := 900   # a set.dat object index nothing else uses: the maiden is addressable, so it is part of the gimmick digest as on a real stage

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
	var t := [th.net_node("H"), th.net_node("C")]
	t[0].char_id = 1
	t[1].char_id = 2
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, port)
	t[1].join_lobby("127.0.0.1", port)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var lv := [_level(t[0]), _level(t[1])]
	var ms: Array = []
	var o := {"index": INDEX, "x": X, "y": TestLevel.FLOOR_Y, "params": [0, 0]}
	for l in lv:
		var m := GimmickIronMaiden.add_to(l.objs, o)
		l.objs._index(o, m)
		ms.append(m)
	await th.wait_seconds(2.5)   # the first state digest has passed
	var me: Player = lv[1].session.players[1]
	var resynced: int = t[1].gim_resynced
	var hp := me.hp
	me.position = Vector2(X, TestLevel.FLOOR_Y)
	me.fx = me.position.x
	me.fy = me.position.y
	await th.wait_until(func(): return ms[1].hidden_player, 600, "the client's maiden hides its player")
	await th.wait_until(func(): return ms[0].state >= 3, 120, "the host's maiden runs the same sequence")
	ms[0]._reset()   # the host's sequence is over while the client's still holds its player (the latency window of a real session, stretched)
	await th.wait_for(func(): return me.visible and me.held_by == null and ms[1].state == 2, 600)
	th.check("the client's sequence ends: its player is out, free and shown", me.visible and me.held_by == null and not me.get("in_maiden") and ms[1].state == 2, str([ms[1].state, me.visible, me.held_by]))
	th.check("the release damage was dealt", me.hp < hp, str([hp, me.hp]))
	await th.wait_seconds(2.5)
	th.check_eq("no state resync of the maiden during or after it", t[1].gim_resynced - resynced, 0)
	for n in t:
		n.shutdown()
	th.finish()
