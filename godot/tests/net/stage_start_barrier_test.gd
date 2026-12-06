# Headless test: godot --headless --path godot --script res://tests/net/stage_start_barrier_test.gd
# Stage-start barrier (docs/roadmap/M5/35 MA-7, NETCODE.md 5: 0x8247be48 / 0x8247d240): a slow loader holds everyone, GO then starts the host at once
# and the client 1000 - RTT/2 ms later; nothing sent right after GO is lost; a member who leaves is not waited for; a lost host frees a held stage.
extends SceneTree
var th := TestHarness.new(self)
var port := 25350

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
	n.start_barrier(lvl)   # as main.gd does
	return lvl

# `count` peers, started, no stage built yet
func _team(p: int, count: int) -> Array:
	var t := [th.net_node("H%d" % p)]
	t[0].char_id = 1
	t[0].host_lobby({"max": count, "hard": false, "chapter": 1}, p)
	for i in count - 1:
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
	return t

func _init() -> void:
	await th.setup()
	th.check_eq("start offset: 1000 - min(RTT, 2000) / 2 ms", [NetSession.go_delay(0), NetSession.go_delay(200), NetSession.go_delay(5000)], [1.0, 0.9, 0.0])
	# ---- the client is slow to build its stage
	var t: Array = await _team(port, 2)
	var host := _level(t[0])
	await th.wait_seconds(2.0)
	th.check("host waits: stage frozen, clock not started", t[0].stage_held() and not host.can_process() and not host.hud.timer_started and host.hud.elapsed == 0.0, str([t[0].stage_held(), host.hud.elapsed]))
	th.check("the session itself keeps running", t[0].can_process())
	var client := _level(t[1])
	th.check("client holds too", t[1].stage_held() and not client.can_process())
	th.check("GO: the host starts", await th.wait_for(func(): return not t[0].stage_held(), 60))
	var go_ms := Time.get_ticks_msec()
	th.check("host stage runs again", host.can_process() and t[0].process_mode == Node.PROCESS_MODE_INHERIT)
	# a reliable one-shot made the moment the host starts, while the client still waits out its offset
	var hp0: Player = host.players[0]
	hp0.position = host.item_chest.position + Vector2(0, -1)
	hp0.fx = hp0.position.x
	hp0.fy = hp0.position.y
	th.check("host opens a chest at once", host.item_chest.try_open(hp0) and t[1].stage_held())
	th.check("client starts", await th.wait_for(func(): return not t[1].stage_held(), 180))
	var waited := (Time.get_ticks_msec() - go_ms) / 1000.0
	th.check("client starts about 1 s after the host (LAN)", waited > 0.8 and waited < 1.35, str(waited))
	th.check("the chest event reached the client", await th.wait_for(func(): return client.item_chest.opened, 120))
	th.check("client stage runs", client.can_process())
	th.check("both clocks run", await th.wait_for(func(): return host.hud.timer_started and client.hud.timer_started, 600))
	for n in t:
		n.shutdown()
	# ---- a member leaves before it is ready: not waited for
	t = await _team(port + 1, 3)
	host = _level(t[0])
	_level(t[1])
	await th.wait_seconds(0.5)
	th.check("still waiting for the third member", t[0].stage_held())
	t[2].shutdown()
	th.check("the leaver is not waited for", await th.wait_for(func(): return not t[0].stage_held() and not t[1].stage_held(), 600))
	for n in t:
		n.shutdown()
	# ---- the host is lost while a client is held: the stage is freed for the loss screen
	t = await _team(port + 2, 2)
	client = _level(t[1])
	await th.wait_seconds(0.3)
	t[0].shutdown()
	th.check("a lost host frees the held stage", await th.wait_for(func(): return not t[1].stage_held() and client.can_process(), 900))
	t[1].shutdown()
	th.finish()
