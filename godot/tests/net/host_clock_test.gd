# Headless test: godot --headless --path godot --script res://tests/net/host_clock_test.gd
# Host-owned stage clock, per-player scores (roadmap M5/25, docs/COOP.md "Stage clock and scores"): 3 peers. The clients' HUD clock is driven by the
# host (CLOCK 2 Hz + events), a client never starts / ends the stage itself, scores are per player, the result (clear, time up, all dead,
# abort) is decided by the host and every console ends with the same code.
extends SceneTree
var th := TestHarness.new(self)
var port := 24850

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

# 3 peers -> started stage; returns [nodes, levels]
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
	var h: Hud = lv[0].hud
	th.check_eq("clients run the host's clock (net_clock), the host its own", [lv[1].hud.net_clock, lv[2].hud.net_clock, h.net_clock], [true, true, false])
	th.check("host clock starts, clients start with its first message", await th.wait_for(func(): return h.timer_started and lv[1].hud.timer_started and lv[2].hud.timer_started, 120))
	# different frame rates: a client clock that drifted is pulled to the host's value within one send interval (0.5 s) plus a frame
	lv[1].hud.elapsed += 7.0
	lv[2].hud.elapsed -= 3.0
	await th.wait_seconds(0.7)
	th.check("clients show the host's clock within one interval", absf(lv[1].hud.elapsed - h.elapsed) < 0.6 and absf(lv[2].hud.elapsed - h.elapsed) < 0.6, "%.2f %.2f host %.2f" % [lv[1].hud.elapsed, lv[2].hud.elapsed, h.elapsed])
	var a: float = lv[1].hud.elapsed
	await th.wait_seconds(0.2)
	th.check("the client clock keeps counting between messages", lv[1].hud.elapsed > a + 0.1)
	# penalty event: sent at once, not at the next 2 Hz tick
	h.add_penalty(180.0)
	th.check("penalty reaches the clients at once", await th.wait_for(func(): return lv[1].hud.penalty_true == 180.0 and lv[2].hud.penalty_true == 180.0, 15))
	th.check("remaining time agrees (penalty counted)", absf(lv[1].hud.remaining(true) - h.remaining(true)) < 0.7)
	# the 2 Hz values are unreliable, events reliable: an older value may arrive after a newer event
	for c: int in [1, 2]:
		t[0].net.send(t[c].net.my_id(), [NetSession.CLOCK, maxf(h.elapsed - 1.0, 0.0), 0.0, false], false)
	var undone := await th.wait_for(func(): return lv[1].hud.penalty_true != 180.0 or not lv[1].hud.timer_started or lv[2].hud.penalty_true != 180.0, 12)
	th.check("an older clock value does not take the penalty back or stop the clock", not undone, str([lv[1].hud.penalty_true, lv[1].hud.timer_started]))
	# scores are per player (V 2026-11-08): a client counts its own pickup; the host's counters do not overwrite it
	var gold_id: int = Pickup.GOLD.keys()[0]
	var c1: StageSession = lv[1].session
	c1._on_pickup(gold_id)
	lv[0].session.kill = 300
	await th.wait_seconds(0.7)
	th.check("client keeps its own gold, host kills stay the host's", c1.gold > 0 and c1.kill == 0 and lv[2].session.gold == 0)
	# a client cannot end the stage; time up is the host's call
	c1.end(-1)
	c1.end(1)
	th.check_eq("a client's local end() is ignored", c1.result, 0)
	h.elapsed = Hud.TIME_LIMIT - 0.05
	th.check("time up: host ends -1, both clients end -1", await th.wait_for(func(): return lv[0].session.result == -1 and lv[1].session.result == -1 and lv[2].session.result == -1, 120), str([lv[0].session.result, lv[1].session.result, lv[2].session.result]))
	th.check("each console keeps its own score after the end", lv[1].session.gold > 0 and lv[0].session.gold == 0)
	th.check_eq("the clients' clock stopped with the result", [lv[1].hud.running, lv[2].hud.running], [false, false])
	for n in t:
		n.shutdown()
	for s in root.get_children():
		if s.name.begins_with("H") or s.name.begins_with("C"):
			s.queue_free()
	await process_frame
	# clear: host decides, final scores (time bonus, no-damage bonus) copied; abort -3
	port += 1
	r = await _round(port)
	t = r[0]
	lv = r[1]
	await th.wait_until(func(): return lv[1].hud.timer_started, 120)
	lv[0].session.kill = 100
	lv[0].session.end(1)
	th.check("clear: both clients end 1", await th.wait_for(func(): return lv[1].session.result == 1 and lv[2].session.result == 1, 120))
	th.check("each player gets its own no-damage and time bonus (clock synced by the host)", lv[1].session.no_damage_bonus == StageSession.NO_DAMAGE and lv[1].session.time_bonus > 0 and absf(lv[1].session.clear_time - lv[0].session.clear_time) < 1.0, str(lv[1].session.time_bonus))
	th.check_eq("kill score is the player's own (host counted 100 itself)", [lv[0].session.kill, lv[1].session.kill], [100, 0])
	for n in t:
		n.shutdown()
	for s in root.get_children():
		if s.name.begins_with("H") or s.name.begins_with("C"):
			s.queue_free()
	await process_frame
	port += 1
	r = await _round(port)
	t = r[0]
	lv = r[1]
	t[0].abort_stage()
	th.check("abort: host -3, every client -3", await th.wait_for(func(): return [0, 1, 2].all(func(c): return lv[c].session.result == -3), 120))
	for n in t:
		n.shutdown()
	th.finish()
