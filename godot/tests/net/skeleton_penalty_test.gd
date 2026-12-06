# Headless test: godot --headless --path godot --script res://tests/net/skeleton_penalty_test.gd
# A client's skeleton death costs the team 3:00 on the host's clock (docs/roadmap/M5/35 MA-1, NETCODE.md 4 "Stage clock").
extends SceneTree
var th := TestHarness.new(self)
var port := 25110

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
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, port)
	t[1].char_id = 2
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
	var h: Hud = lv[0].hud
	var c: Hud = lv[1].hud
	await th.wait_until(func(): return h.timer_started and c.timer_started, 120)
	var me: Player = lv[1].session.players[1]
	var copy: Player = lv[0].session.players[1]
	SkeletonForm.become(me, lv[1].objs, lv[1].objs)
	await th.wait_until(func(): return SkeletonForm.is_skeleton(copy), 120)
	th.check_eq("becoming a skeleton costs nothing", h.penalty_true, 0.0)
	me.dead = true
	th.check("client's skeleton dies: host clock +180", await th.wait_for(func(): return h.penalty_true == 180.0, 120), str(h.penalty_true))
	th.check("the client's HUD follows", await th.wait_for(func(): return c.penalty_true == 180.0, 60), str(c.penalty_true))
	await th.wait_seconds(0.5)
	th.check_eq("charged once while the copy stays dead", h.penalty_true, 180.0)
	me.dead = false
	me.down = false
	await th.wait_until(func(): return not copy.dead, 120)
	me.dead = true
	th.check("a second death costs another 3:00", await th.wait_for(func(): return h.penalty_true == 360.0, 120), str(h.penalty_true))
	th.check("... on the client too", await th.wait_for(func(): return c.penalty_true == 360.0, 60), str(c.penalty_true))
	th.check_eq("the stage goes on (the host's player is alive)", lv[0].session.result, 0)
	for n in t:
		n.shutdown()
	th.finish()
