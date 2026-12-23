# Headless test: godot --headless --path godot --script res://tests/net/leaver_inert_test.gd
# A member that leaves a running stage takes no further part in it (docs/NETCODE.md "Leaver"; ours: the copy is hidden, so nothing may still react to it).
# Co-op, three consoles: a Dual Crush start with the leaver ends, its copy is no Dual Crush partner, no Water of Life target and stands on nothing.
# Survival, three consoles: the attacks its console recorded end on the others; those of the member that stays go on.
extends SceneTree
var th := TestHarness.new(self)
const GONE := 2

func _team(port: int, survival: bool) -> Array:
	var t := [th.net_node("H%d" % port)]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": false, "survival": true} if survival else {"max": 3, "hard": false, "chapter": 1}, port)
	for i in 2:
		var c := th.net_node("C%d_%d" % [port, i])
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
	var ld := []
	for n in t:
		var specs := []
		for r in n.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": 0})
		seed(n.start_seed)
		StageSession.play_mode = n.play_mode()
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_00", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	await th.step(30)
	return [t, ld]

func _beside(p: Player, other: Player) -> void:
	p.set_physics_process(false)
	p.position = other.position + Vector2(10, 0)
	p.fx = p.position.x
	p.fy = p.position.y

func _coop() -> void:
	var made: Array = await _team(25300, false)
	var t: Array = made[0]
	var ld: Array = made[1]
	var stay := [0, 1]
	# Slot 1 waits in READY for the leaver, whose last message said STANDBY.
	var p: Player = ld[1].players[1]
	_beside(p, ld[1].players[GONE])
	var dc: DualCrush = ld[1].session.dual_crush
	var theirs: Dictionary = ld[GONE].session.dual_crush.rec(GONE)
	theirs.merge({"state": DualCrush.STANDBY, "partner": 1}, true)
	ld[GONE].players[GONE].set_physics_process(false)
	ld[GONE].session.dual_crush.changed.emit(GONE)
	th.check("the partner's standby reaches the waiting console", await th.wait_for(func(): return dc.state_of(GONE) == DualCrush.STANDBY, 90))
	dc.rec(1).merge({"state": DualCrush.READY, "partner": GONE, "initiator": true, "req": 0}, true)
	p.set_physics_process(true)
	await th.step(30)
	th.check_eq("the start still waits for the partner", dc.state_of(1), DualCrush.READY)
	var copies: Array = stay.map(func(c): return ld[c].players[GONE])
	th.check("the copies stand on the ground", copies.all(func(q): return q.on_ground))
	t[GONE].shutdown()
	th.check("the leave is known on both consoles", await th.wait_for(func(): return stay.all(func(c): return not ld[c].session.is_present(GONE)), 300))
	th.check("the start with the leaver ends: the player is free again", await th.wait_for(func(): return dc.state_of(1) == 0, 120), str(dc.state_of(1)))
	p.set_physics_process(false)
	th.check_eq("the copies stand on nothing", copies.map(func(q): return q.on_ground), [false, false])
	# While the notice still shows, the copy is in reach.
	_beside(p, copies[1])
	p.exe_state = DualCrush.TRIGGER_STATES[0]
	p.set_meta("water_of_life", true)
	SkeletonForm.become(copies[1])
	th.check_eq("no Water of Life for the leaver", ld[1].session.coop_death.water_target(1), -1)
	SkeletonForm.revive(copies[1])
	dc.rec(1).merge({"state": 0, "contact": DualCrush.CONTACT}, true)
	p.mp = p.max_mp
	copies[1].mp = copies[1].max_mp
	var offered := dc.trigger(1, 0.1)   # the host's player may be in reach too
	th.check("the leaver is no Dual Crush partner", offered != GONE, str(offered))
	th.check("the notice ends and the copies are hidden", await th.wait_for(func(): return copies.all(func(q): return not q.visible), 300))
	th.check("the hidden copies are out of the stage", copies.all(func(q): return q.position.x < -10000.0))
	var held: Vector2 = copies[1].position
	t[1]._on_packet(1, [NetSession.PLAYER, GONE, 300.0, 300.0, String(copies[1].spr.animation), 0, 1, 50.0, 100.0, false, 10.0, 10.0, NetSession.STATUS_GROUND])
	await th.step(6)
	th.check("a late packet does not bring the copy back", copies[1].position == held and not copies[1].on_ground)
	for n in t:
		n.shutdown()

func _shot(l: StageLoader, slot: int) -> void:   # a held familiar: nothing but its owner's release ends it
	var p: Player = l.players[slot]
	AttackReplay.record_region(p, AttackReplay.Region.MAIL, [Rect2(p.position, Vector2(8, 8))], 1.0, 0, 1.0)
	var s := SomaSoulPersephone.new()
	s.position = p.target_point()
	AttackReplay.record_shot(p, s, 1, 1.0)
	l.objs.get_parent().add_child(s)

func _replays(l: StageLoader, slot: int) -> Array:
	return l.objs.get_parent().find_children("*", "Node2D", true, false).filter(func(n): return n.has_meta(AttackReplay.COPY) and not n.is_queued_for_deletion() \
		and n.get_children().any(func(v): return v is ReplayVictim and v.attacker == slot))

func _survival() -> void:
	var made: Array = await _team(25310, true)
	var t: Array = made[0]
	var ld: Array = made[1]
	_shot(ld[GONE], GONE)
	_shot(ld[1], 1)
	th.check("the host replays the attacks of both", await th.wait_for(func(): return not _replays(ld[0], GONE).is_empty() and not _replays(ld[0], 1).is_empty(), 120), str([_replays(ld[0], GONE), _replays(ld[0], 1)]))
	th.check("the other client replays the leaver's", await th.wait_for(func(): return not _replays(ld[1], GONE).is_empty(), 120))
	t[GONE].shutdown()
	th.check("the leave is known on both consoles", await th.wait_for(func(): return [0, 1].all(func(c): return not ld[c].session.is_present(GONE)), 300))
	await th.step(2)
	th.check_eq("the leaver's attacks are gone", [_replays(ld[0], GONE).size(), _replays(ld[1], GONE).size()], [0, 0])
	th.check("the other member's attack goes on", not _replays(ld[0], 1).is_empty())
	t[0].replay.apply(GONE, [[99, AttackReplay.BONE, 0, GONE, [Vector2(100, 100), 1, 0, 5.0, 1.0, 5.0]]])
	th.check("a late record of the leaver spawns nothing", _replays(ld[0], GONE).is_empty())
	for n in t:
		n.shutdown()

func _init() -> void:
	await th.setup()
	await _coop()
	await _survival()
	th.finish()
