# Headless test: godot --headless --path godot --script res://tests/net/host_loss_test.gd
# A co-op client loses its host (docs/roadmap/M5/35 MA-3, NETCODE.md 6 "Host-loss screen flow"): the stage fades out and the network notice follows, with no
# splash, bonuses, Results page or record. A host lost after the result: its splash and record run, then the notice instead of Results.
extends SceneTree
var th := TestHarness.new(self)
var port := 25160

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

# host + client in a started stage; returns [nodes, levels, events of the client's session]
func _round(tag: int, p: int) -> Array:
	var t := [th.net_node("H%d" % tag), th.net_node("C%d" % tag)]
	t[0].char_id = 1
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, p)
	t[1].char_id = 2
	t[1].join_lobby("127.0.0.1", p)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var lv := [_level(t[0]), _level(t[1])]
	var ev := []
	var s: StageSession = lv[1].session
	s.finished.connect(func(code): ev.append(["finished", code]))   # main.gd writes the record on this
	s.network_lost.connect(func(): ev.append(["notice"]))
	return [t, lv, ev]

# the real stage scene under SceneFlow on the client: the loss ends on the network notice page, and the stage's record of the save is untouched
func _through_the_game(p: int) -> void:
	SaveData.path = "user://test_host_loss.rchd"
	DirAccess.remove_absolute(SaveData.path)
	SaveData.boot()
	var t := [th.net_node("H3"), th.net_node("C3")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, p)
	t[1].char_id = 2
	t[1].join_lobby("127.0.0.1", p)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var flow := SceneFlow.new()
	t[1].get_parent().add_child(flow)
	await process_frame
	flow.net = t[1]
	flow.go("stage")
	await th.wait_seconds(0.5)
	var best := SaveData.current().high_score(SaveData.current().rec_index(1, false))
	t[0].net.close()
	th.check("through the game: the network notice page opens", await th.wait_for(func(): return flow.current_name == "network_error", 600), flow.current_name)
	th.check_eq("with the disbanded text (16/556)", flow.current.text if flow.current is NetworkNotice else "", NetSession.reason_text("disbanded"))
	th.check_eq("no record written", SaveData.current().high_score(SaveData.current().rec_index(1, false)), best)
	flow.queue_free()
	t[0].shutdown()   # the flow has dropped (and freed) the client session on the way to the notice
	DirAccess.remove_absolute(SaveData.path)
	SaveData.path = SaveData.DEFAULT_PATH

func _init() -> void:
	await th.setup()
	var r: Array = await _round(1, port)
	var s: StageSession = r[1][1].session
	await th.wait_until(func(): return r[1][1].hud.timer_started, 120)
	r[0][0].net.close()
	th.check("the client notices the loss", await th.wait_for(func(): return s.net_lost, 300))
	th.check("no result, no splash, the clock stands", s.result == 0 and s.splash == null and not r[1][1].hud.running)
	s.end(-2)   # the connection is gone, so this console now looks like a host: nothing may end the run
	th.check_eq("nothing ends the run afterwards", s.result, 0)
	th.check("after the fade: the notice", await th.wait_for(func(): return not r[2].is_empty(), 600))
	await th.wait_seconds(1.0)
	th.check_eq("only the notice: no record signal", r[2], [["notice"]])
	th.check("no stage-end page, no Results, no bonuses", s.stage_end_page == null and s.results == null and s.time_bonus == 0 and s.no_damage_bonus == 0)
	for n in r[0]:
		n.shutdown()
	# the host is lost while the result splash runs
	r = await _round(2, port + 1)
	s = r[1][1].session
	await th.wait_until(func(): return r[1][1].hud.timer_started, 120)
	r[1][0].session.end(1)
	await th.wait_until(func(): return s.result == 1, 120)
	r[0][0].net.close()
	th.check("lost after the result", await th.wait_for(func(): return s.net_lost, 300))
	th.check("its splash and record run, then the notice", await th.wait_for(func(): return r[2].size() == 2, 1800), str(r[2]))
	th.check_eq("record first, then the notice", r[2], [["finished", 1], ["notice"]])
	th.check("never page 0x25 or Results", s.stage_end_page == null and s.results == null)
	for n in r[0]:
		n.shutdown()
	await _through_the_game(port + 2)
	th.finish()
