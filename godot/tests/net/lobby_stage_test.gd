# Headless test: godot --headless --path godot --script res://tests/net/lobby_stage_test.gd
# Lobby -> stage -> lobby (roadmap M5/23): 3 peers ready up and start, every console builds the test level with the roster in slot order and
# the same seed, a client leaves during the stage (its copy disappears on the others, slots stay), host loss triggers the network notice,
# the team returns to the lobby with the remaining members and can start again, leaving a stage player is not a lobby roster change.
extends SceneTree
var th := TestHarness.new(self)
var port := 24790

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

func _start(t: Array) -> void:   # finalize, everyone ready, host starts
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))

func _init() -> void:
	await th.setup()
	port += 1
	var t := [th.net_node("H")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": false, "chapter": 1}, port)
	for i in 2:
		var c := th.net_node("C%d" % (i + 1))
		c.char_id = 2 + i
		c.join_lobby("127.0.0.1", port)
		t.append(c)
		await th.wait_until(func(): return t[0].roster.size() == t.size() and c.in_team)
	await _start(t)
	th.check_eq("all three started with the same seed", t.all(func(x): return x.started and x.start_seed == t[0].start_seed), true)
	var lv := []
	for n in t:
		lv.append(_level(n))
	await th.wait_seconds(0.3)
	th.check_eq("every console built the level with the players in slot order", lv.all(func(l): return l.players.size() == 3), true)
	th.check_eq("copies carry the roster's characters", [lv[0].players[1].def.char_id, lv[2].players[0].def.char_id], [2, 1])
	# a client leaves during the stage: the slots stay, its copy is hidden on the others
	t[2].shutdown()
	await th.wait_until(func(): return not lv[0].players[2].visible)
	th.check_eq("host: the leaving player's copy is gone", lv[0].players[2].visible, false)
	await th.wait_until(func(): return not lv[1].players[2].visible, 120)
	th.check_eq("the other client hides it too", lv[1].players[2].visible, false)
	th.check_eq("slots stay during the stage", [t[0].roster.size(), t[1].roster.size()], [3, 3])
	# Host loss before a result leaves the guest on the network notice path.
	var guest: StageSession = lv[1].session
	var ended: Array[int] = []
	guest.ended.connect(func(code: int) -> void: ended.append(code))
	t[0].shutdown()
	th.check("host loss reaches the guest", await th.wait_for(func() -> bool: return guest.net_lost, 360))
	th.check("no stage result after host loss", ended.is_empty() and guest.result == 0 and guest.splash == null)
	t[1]._on_packet(1, [NetSession.BOSS_COMPLETE])
	th.check("late completion does not unlock a disconnected stage", not lv[1].objs.boss_flag)
	for n in t:
		n.shutdown()
	# the team returns to the lobby after the stage; a stage leaver is dropped from the roster and the rest can start again
	port += 1
	var u := [th.net_node("H2")]
	u[0].host_lobby({"max": 3, "hard": false, "chapter": 1}, port)
	for i in 2:
		var c := th.net_node("D%d" % (i + 1))
		c.join_lobby("127.0.0.1", port)
		u.append(c)
		await th.wait_until(func(): return u[0].roster.size() == u.size() and c.in_team)
	await _start(u)
	var host_level: TestLevel = _level(u[0])
	var client_level: TestLevel = _level(u[1])
	_level(u[2])
	var opener: Player = host_level.players[0]
	opener.position = host_level.gold_chest.position + Vector2.UP
	opener.fx = opener.position.x
	opener.fy = opener.position.y
	th.check("host opens before lobby return", host_level.gold_chest.try_open(opener))
	th.check("guest records its roll", await th.wait_for(func() -> bool:
		return u[1].own_loot.has(client_level.gold_chest), 120))
	u[2].shutdown()
	await th.wait_until(func(): return u[0]._gone.size() == 1)
	u[0].return_to_lobby()
	u[1].return_to_lobby()
	th.check("lobby releases old chest references", u[1].own_loot.is_empty())
	await th.wait_until(func(): return u[1].roster.size() == 2 and u[1].state == NetSession.State.FINALIZED)
	th.check_eq("back in the lobby: the leaver is gone, two remain, nobody ready", [u[0].roster.size(), u[1].roster.size(), u[0].any_ready()], [2, 2, false])
	u[0].set_ready(true)
	u[1].set_ready(true)
	await th.wait_until(func(): return u[0].all_ready())
	th.check_eq("the rest can start again", u[0].try_start(), true)
	for n in u:
		n.shutdown()
	th.finish()
