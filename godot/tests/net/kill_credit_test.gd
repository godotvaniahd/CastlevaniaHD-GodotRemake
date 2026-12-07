# Headless test: godot --headless --path godot --script res://tests/net/kill_credit_test.gd
# Online kill credit and the Results player list (roadmap M5/25, docs/COOP.md "Stage clock and scores"), both [fan] values (Unity `ownATKHitted`, `SendScore` / `ReciveScore`):
# 3 peers. A kill's points and kill counters go only to the player who struck the last blow; the stage-end reports (STAGE_END) carry every member's total and the
# Results screen lists them.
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

# Assist (M5/35 MA-2): slot `first` hits, slot `last` strikes the killing blow through the real HIT / snapshot path: only `last` is credited, on all consoles.
func _assist(p: int, first: int, last: int) -> void:
	var r: Array = await _round(p)
	var t: Array = r[0]
	var lv: Array = r[1]
	await th.wait_until(func(): return lv.all(func(l): return l.zombie.visible), 600)
	for l in lv:   # hold it risen: a zombie sinks again, and a death only replays on a visible copy
		l.zombie.set_physics_process(false)
		l.zombie.set_process(false)
	var host: EnemyBase = lv[0].zombie
	host.max_hp = 100000.0
	host.hp = host.max_hp
	var pts: int = EnemyBase._s32(host.stats.get("record", {}), "o18", "o1a")
	lv[first].zombie.receive_hit(50.0, 0)
	await th.wait_until(func(): return host.hp < host.max_hp, 180)
	host.hp = 1.0
	await th.wait_until(func(): return lv[last].zombie.hp > 0.0, 180)
	lv[last].zombie.receive_hit(100000.0, 0)
	await th.wait_for(func(): return lv.all(func(l): return l.zombie.killed), 400)   # a far puppet only hears it with the 2 s refresh
	await th.wait_seconds(0.5)   # long enough for a wrong second credit to arrive
	th.check("the death reached every console (%d, %d)" % [first, last], lv.all(func(l): return l.zombie.killed), str(lv.map(func(l): return [l.zombie.killed, l.zombie.visible, l.zombie.hp])))
	var want := [0, 0, 0]
	want[last] = pts
	th.check_eq("slot %d hits, slot %d kills: only the killer is credited" % [first, last], lv.map(func(l): return l.session.kill), want)
	for n in t:
		n.shutdown()

func _init() -> void:
	await th.setup()
	var r: Array = await _round(port)
	var t: Array = r[0]
	var lv: Array = r[1]
	var z: Array = []
	for i in 3:
		z.append(lv[i].zombie)
	th.check("every console has the zone's zombie, three consoles are co-op", z.all(func(e): return e != null) and lv.all(func(l): return l.session.coop))
	# a remote player's hit reaches the host through HIT but is not the host's own hit
	z[1].receive_hit(5.0, 0)   # client 1's own attack on its puppet
	th.check("client 1's attack marks its own copy", z[1].own_hit and not z[2].own_hit)
	await th.wait_seconds(0.5)
	th.check("the host applied it but its own_hit stays false (a remote attack)", not z[0].own_hit)
	# the death replays on every console; only the attacker is credited
	var pts: int = EnemyBase._s32(z[0].stats.get("record", {}), "o18", "o1a")
	for i in 3:
		z[i].kill()
	th.check("the zombie is worth points", pts > 0, str(pts))
	th.check_eq("kill score: client 1 (hit it) gets it, host and client 2 do not", [lv[0].session.kill, lv[1].session.kill, lv[2].session.kill], [0, pts, 0])
	# the host's own hit credits the host
	var z2: EnemyBase = lv[0].zombie
	z2.removed = false
	z2.hp = z2.max_hp
	z2.receive_hit(1.0, 0)
	th.check("host's own attack marks the host's copy", z2.own_hit)
	lv[0].session._on_enemy_died(z2)
	th.check_eq("host kill score after its own hit", lv[0].session.kill, pts)
	# stage end: every console reports its total on page 0x25; every console's Results lists the others
	lv[1].session.gold = 70
	lv[2].session.item = 500
	lv[0].session.end(1)
	th.check("the result reached every console", await th.wait_for(func(): return lv.all(func(l): return l.session.result == 1), 180))
	for l in lv:   # straight to page 0x25: the splash and jingle in front of it are not under test
		l.session.set_process(false)
		l.session._open_stage_end_page()
	th.check("every console got the other two players' totals", await th.wait_for(func(): return lv.all(func(l): return l.session.results != null and l.session.other_scores.size() == 2), 900), str(lv.map(func(l): return l.session.other_scores.size())))
	th.check_eq("the Results page each console opened lists the other two", lv.map(func(l): return l.session.results.others.size() if l.session.results != null else -1), [2, 2, 2])
	var s1: StageSession = lv[1].session
	th.check_eq("client 1 sees the host's total", int(s1.other_scores[0].total), lv[0].session.total())
	th.check_eq("client 1 sees client 2's total (relayed by the host)", int(s1.other_scores[2].total), lv[2].session.total())
	th.check("names come from the roster", str(s1.other_scores[2].name).begins_with("C"), str(s1.other_scores[2]))
	var rs := ResultsScreen.create(s1)
	th.check_eq("Results lists the two other players in slot order", rs.others.map(func(o): return int(o.total)), [lv[0].session.total(), lv[2].session.total()])
	root.add_child(rs)
	await process_frame
	th.check("Results ranks all three members online (Team Ranking, MN-results-5)", rs.online and rs.members.size() == 3 and rs.text_of("Team Ranking") != "" and rs.widget("name2").size() > 0 and rs.text_of("rank0") == "1", str(rs.members))
	rs.queue_free()
	var solo := StageSession.new()
	root.add_child(solo)
	th.check("solo Results has no player list", ResultsScreen.create(solo).others.is_empty())
	solo.queue_free()
	for n in t:
		n.shutdown()
	await _assist(port + 1, 1, 2)   # client assists client
	await _assist(port + 2, 0, 1)   # host assists client
	await _assist(port + 3, 2, 0)   # client assists host
	for s in root.get_children():
		if s.name.begins_with("H") or s.name.begins_with("C"):
			s.queue_free()
	await process_frame
	th.finish()
