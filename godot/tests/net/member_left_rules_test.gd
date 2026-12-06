# Headless test: godot --headless --path godot --script res://tests/net/member_left_rules_test.gd
# Present-player rules after a member leaves mid-stage (docs/roadmap/M5/35 MA-5, NETCODE.md 6): the leaver's hidden copy is no enemy target,
# new spawns scale for the smaller team (living enemies keep their stats), and "all dead" (-2) only asks the members still there.
extends SceneTree
var th := TestHarness.new(self)
var port := 25120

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

# 3 consoles in a started stage; returns [nodes, levels]
func _round(p: int) -> Array:
	var t := [th.net_node("H%d" % p)]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": false, "chapter": 1}, p)
	for i in 2:
		var c := th.net_node("C%d_%d" % [p, i])
		c.char_id = 2 + i
		c.join_lobby("127.0.0.1", p)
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
	return [t, lv]

func _init() -> void:
	await th.setup()
	var r: Array = await _round(port)
	var t: Array = r[0]
	var lv: Array = r[1]
	var s: StageSession = lv[0].session
	await th.wait_seconds(0.3)
	th.check_eq("3 members: new spawns scale for 3", s.scaling_players(), 3)
	var copy: Player = s.players[2]
	var at: Vector2 = copy.target_point()
	th.check("the third player's copy is the target next to it", s.nearest_player(at) == copy)
	t[2].shutdown()
	await th.wait_until(func(): return not copy.visible, 300)
	th.check_eq("after the leave new spawns scale for 2", s.scaling_players(), 2)
	th.check("the leaver's copy is no target", s.nearest_player(at) != copy)
	var es: Array = lv[0].objs.all_enemies()
	if not es.is_empty():
		es[0].position = at
		lv[0].objs._retarget()
		th.check("... for the per-frame retarget too", es[0].target != copy)
	th.check_eq("one leaver alone does not end the stage", s.result, 0)
	var host_me: Player = s.players[0]
	var client_me: Player = lv[1].session.players[1]
	client_me.dead = true
	await th.wait_until(func(): return s.players[1].dead, 120)
	th.check_eq("one of the two still stands", s.result, 0)
	host_me.damage.died.emit()
	th.check("both remaining down: -2 on the host", await th.wait_for(func(): return s.result == -2, 120), str(s.result))
	for n in t:
		n.shutdown()
	for c in root.get_children():
		if c.name.begins_with("H") or c.name.begins_with("C"):
			c.queue_free()
	await process_frame
	# the member who leaves was the only one standing: game over at once
	r = await _round(port + 1)
	t = r[0]
	lv = r[1]
	s = lv[0].session
	await th.wait_seconds(0.3)
	SkeletonForm.become(s.players[0], lv[0].objs, lv[0].objs)
	SkeletonForm.become(lv[1].session.players[1], lv[1].objs, lv[1].objs)
	await th.wait_until(func(): return SkeletonForm.is_skeleton(s.players[1]), 120)
	th.check_eq("two skeletons, one standing: the stage goes on", s.result, 0)
	t[2].shutdown()
	th.check("the standing player leaves: -2", await th.wait_for(func(): return s.result == -2, 300), str(s.result))
	for n in t:
		n.shutdown()
	th.finish()
