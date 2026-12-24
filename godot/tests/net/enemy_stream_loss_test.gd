# Headless test: godot --headless --path godot --script res://tests/net/enemy_stream_loss_test.gd
# The enemy stream when packets are lost (ours, docs/NETCODE.md "Unreliable packet budget"): an enemy that dies or stops changes once. If the message with that
# change is lost, the guest must not wait for the 2 s refresh. The guest's session is cut off from its transport and handed the messages, minus the lost ones.
extends SceneTree
var th := TestHarness.new(self)
const PORT := 25570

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
	var hs: Array = ld[0].objs.all_enemies()
	for e in hs:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var guest: Player = ld[0].players[1]
	var lose := {"i": -1, "n": 0, "sent": 0}   # the next n ENEMIES messages that hold enemy i are lost
	var net: NetTransport = t[1].net
	net.packet.disconnect(t[1]._on_packet)
	net.packet.connect(func(from: int, m: Array) -> void:
		if int(m[0]) == NetSession.ENEMIES and m[1].any(func(en): return int(en[0]) == lose.i):
			lose.sent += 1
			if lose.n > 0:
				lose.n -= 1
				return
		t[1]._on_packet(from, m))
	var picks: Array = range(hs.size()).filter(func(i): return hs[i].visible and hs[i].hp > 0.0 and hs[i].get_script().get_global_name() in [&"EnemyZombie", &"EnemySkeleton", &"EnemyFleaman", &"EnemyMerman", &"EnemyBat"]).slice(0, 2)
	th.check("two plain enemies", picks.size() == 2, str(picks))
	for i: int in picks:
		hs[i].position = guest.position + Vector2(200, -20)
	await th.wait_seconds(0.5)

	# It stops: one change, its message lost
	var i: int = picks[0]
	var puppet: EnemyBase = ld[1].objs.all_enemies()[i]
	t[0]._enemy_refresh_t = 0.0
	lose.merge({"i": i, "n": 1, "sent": 0}, true)
	hs[i].position += Vector2(30, 0)
	th.check("a lost last step arrives with the next message", await th.wait_for(func(): return puppet.position.distance_to(hs[i].position) < 1.0, 24), str([puppet.position, hs[i].position]))
	await th.wait_seconds(0.4)
	th.check_eq("... which is the only repeat of a still enemy", lose.sent, 2)
	# It dies: the same
	i = picks[1]
	puppet = ld[1].objs.all_enemies()[i]
	t[0]._enemy_refresh_t = 0.0
	lose.merge({"i": i, "n": 1, "sent": 0}, true)
	hs[i].kill()
	th.check("a lost death arrives with the next message", await th.wait_for(func(): return puppet.killed, 24))
	for n in t:
		n.shutdown()
	th.finish()
