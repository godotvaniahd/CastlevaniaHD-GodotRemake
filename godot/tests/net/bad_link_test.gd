# Headless test: godot --headless --path godot --script res://tests/net/bad_link_test.gd
# A real stage over a bad connection (ours, M5/36 B4). Both directions are delayed by a drifting 60 to 140 ms and lose 5 % of the unreliable messages; reliable ones arrive
# in order, late by a retransmission when lost, and the two kinds overtake each other as on ENet and WebRTC. After a lively stretch the consoles must agree.
extends SceneTree
var th := TestHarness.new(self)
const PORT := 25580
const LOSS := 0.05

## One direction of the link: takes the messages the transport delivers and hands them on late.
class Link extends RefCounted:
	const LOOSE := [NetSession.PLAYER, NetSession.VIS, NetSession.ENEMIES, NetSession.CLOCK, NetSession.GIM, NetSession.ENEMY_SE]
	var to: NetSession
	var rng := RandomNumberGenerator.new()
	var firm: Array = []        # [due, from, message], in order
	var loose: Array = []
	var firm_due := 0.0
	var delay := 0.1
	var drift_t := 0.0
	var lost := 0
	var passed := 0

	func _init(n: NetSession, seed_: int) -> void:
		to = n
		rng.seed = seed_
		n.net.packet.disconnect(n._on_packet)
		n.net.packet.connect(_take)

	func _take(from: int, m: Array) -> void:
		var now := Time.get_ticks_msec() / 1000.0
		if now >= drift_t:   # the delay drifts: messages sent together stay together
			drift_t = now + 0.1
			delay = clampf(delay + rng.randf_range(-0.03, 0.03), 0.06, 0.14)
		var late := delay + (0.03 if rng.randf() < 0.01 else 0.0)   # one in a hundred is overtaken
		var big := var_to_bytes(m).size() > NetTransport.UNRELIABLE_BUDGET
		if int(m[0]) in LOOSE and not big:
			if rng.randf() < LOSS:
				lost += 1
				return
			loose.append([now + late, from, m, passed])
		else:
			if rng.randf() < LOSS:
				late += 0.25   # sent again
			firm_due = maxf(firm_due, now + late)
			firm.append([firm_due, from, m])
		passed += 1

	func step() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		while not firm.is_empty() and firm[0][0] <= now:
			var e: Array = firm.pop_front()
			to._on_packet(e[1], e[2])
		var due := loose.filter(func(e): return e[0] <= now)
		if due.is_empty():
			return
		loose = loose.filter(func(e): return e[0] > now)
		due.sort_custom(func(a, b): return a[3] < b[3])
		var newest: int = due[-1][3]
		loose = loose.filter(func(e): return e[3] > newest)   # ordered: what is older than a delivered one is dropped
		for e: Array in due:
			to._on_packet(e[1], e[2])

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H"), th.net_node("C")]
	t[0].char_id = CharacterRegistry.SOMA
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, PORT)
	t[1].char_id = CharacterRegistry.ALUCARD
	t[1].join_lobby("127.0.0.1", PORT)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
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
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_00", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	var links := [Link.new(t[0], 3), Link.new(t[1], 4)]
	physics_frame.connect(func() -> void:
		for k in links:
			k.step())
	var hs: Array = ld[0].objs.all_enemies()
	var cs: Array = ld[1].objs.all_enemies()
	var guest: Player = ld[1].players[1]
	for p: Player in [ld[0].players[0], guest]:
		p.max_hp = 100000.0
		p.hp = p.max_hp
	await th.wait_seconds(1.0)

	# 12 seconds: the guest walks, hits enemies, presses levers and breaks candles; the host strikes others down and takes penalties
	var targets: Array = range(hs.size()).filter(func(i): return hs[i].visible and hs[i].hp > 0.0 and not hs[i].boss).slice(0, 12)
	var candles: Array = range(ld[0].objs.candles.size()).slice(0, 10)
	var levers: Array = ld[1].objs.get_children().filter(func(n): return n is LeverSwitch).slice(0, 2)
	guest.use_script = true
	for round_ in 24:
		guest.script_in = Vector3(1 if round_ % 4 < 2 else -1, 0, 0)
		var i: int = targets[round_ % targets.size()]
		if round_ % 3 == 0:
			cs[i].receive_hit(5000.0)
		elif round_ % 3 == 1:
			hs[i].receive_hit(5000.0)
		if round_ < candles.size():
			ld[round_ % 2].objs.act(ld[round_ % 2].objs.candles[candles[round_]], "hit", 1.0)
		if round_ in [5, 11] and levers.size() > round_ / 6:
			ld[1].objs.act(levers[round_ / 6], "press", 0.0)
		if round_ == 8:
			ld[0].hud.add_penalty(180.0)
		await th.wait_seconds(0.5)
	guest.script_in = Vector3.ZERO
	th.check("the link really was bad", links.all(func(k): return k.lost > 5), str(links.map(func(k): return [k.lost, k.passed])))
	for e in hs:
		e.process_mode = Node.PROCESS_MODE_DISABLED   # still enemies can be compared
	await th.wait_seconds(3.0)

	var off := range(hs.size()).filter(func(i): return hs[i].visible and not hs[i].removed and hs[i].hp > 0.0 and (hs[i].position.distance_to(cs[i].position) > 1.0 or absf(hs[i].hp - cs[i].hp) > 0.01))
	th.check("living enemies: same place and HP", off.is_empty(), str(off.map(func(i): return [i, hs[i].get_script().resource_path.get_file(), hs[i].position, cs[i].position, hs[i].hp, cs[i].hp])).left(600))
	var undead := range(hs.size()).filter(func(i): return (hs[i].removed or hs[i].hp <= 0.0) and cs[i].visible and cs[i].hp > 0.0)
	th.check("no enemy lives on for the guest alone", undead.is_empty(), str(undead))
	var killed: int = targets.filter(func(i): return hs[i].killed or hs[i].removed or hs[i].hp <= 0.0).size()
	th.check("the fight took place", killed >= 3, str(killed))
	var dh: PackedInt64Array = ld[0].objs.gimmick_digest()
	var dc: PackedInt64Array = ld[1].objs.gimmick_digest()
	var odd := range(dh.size()).filter(func(i): return dh[i] != dc[i])
	th.check("gimmicks and candles agree", odd.is_empty(), str(odd.map(func(i): return ld[0].objs.world_node(ld[0].objs.gimmick_addresses()[i]).get_script().resource_path.get_file())).left(400))
	th.check("the clock agrees, penalty included", ld[1].hud.penalty_true == 180.0 and absf(ld[0].hud.elapsed - ld[1].hud.elapsed) < 0.5, str([ld[0].hud.elapsed, ld[1].hud.elapsed, ld[1].hud.penalty_true]))
	th.check("the copies stand where their owners do", ld[0].players[1].position.distance_to(guest.position) < 2.0 and ld[1].players[0].position.distance_to(ld[0].players[0].position) < 2.0, str([ld[0].players[1].position, guest.position]))
	var live_shots: Array = ld[0].objs.shots.filter(func(x): return is_instance_valid(x.node) and x.sent).map(func(x): return x.id)
	th.check("no shot stays behind on the guest", ld[1].objs.net_shots.keys().all(func(id): return live_shots.has(id)), str([ld[1].objs.net_shots.keys(), live_shots]))
	for n in t:
		n.shutdown()
	th.finish()
