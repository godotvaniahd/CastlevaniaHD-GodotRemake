# Headless test: godot --headless --path godot --script res://tests/survival/survival_item_net_test.gd
# Survival fix list 5 (docs/gimmicks/survivalItem.md "Online receive"; roadmap M5/28): a food taken on one console is removed on the other, and both consoles
# start the respawn timer p2 (stub partner: two NetSessions over localhost ENet in one SceneTree, like tests/net/kill_credit_test.gd).
extends SceneTree
var th := TestHarness.new(self)
var port := 24880

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H"), th.net_node("C")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 2, "hard": false, "survival": true}, port)
	t[1].char_id = 1   # Soma on both (Alucard Mist errors on a gimmick EndBox in this arena: other account's file, see report)
	t[1].join_lobby("127.0.0.1", port)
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
		l.objs.begin_stage()   # headless: no intro camera / host START here, the gimmick stage-start hook fires at once
		ld.append(l)
	th.check("Survival arena on both consoles", ld.all(func(l): return l.objs.data.spawns.size() == 6))
	# the first Meat Strip spawner (p1 = 0: out at once, p2 = 30 s)
	var idx := -1
	for k in ld[0].objs.nodes_by_index:
		var g = ld[0].objs.nodes_by_index[k]
		if g is GimmickSurvivalItem and g.first_delay <= 0.0 and g.respawn == 30.0:
			idx = int(k)
			break
	th.check("a p1 <= 0 / p2 = 30 spawner found", idx >= 0)
	var a: GimmickSurvivalItem = ld[0].objs.nodes_by_index[idx]
	var b: GimmickSurvivalItem = ld[1].objs.nodes_by_index[idx]
	await th.wait_until(func(): return a.pickup != null and b.pickup != null)
	th.check("the food is out on both consoles", a.pickup != null and b.pickup != null)
	th.check("pickups only reachable by the console's own player (local_only_of)", a.pickup.local_only_of == ld[0].objs and b.pickup.local_only_of == ld[1].objs)
	# the client takes it
	var pk: Pickup = b.pickup
	pk.collected.emit(pk, ld[1].players[1])
	pk.free()
	th.check("taker: no item out, take counted, respawn timer p2", b.pickup == null and b.taken == 1 and b.period == 30.0 and b.timer == 0.0)
	th.check("the take reached the host: its copy is gone", await th.wait_for(func(): return a.pickup == null, 120))
	th.check("host: counted as a remote take, respawn timer p2 started", a.remote_taken == 1 and a.taken == 0 and a.period == 30.0 and a.timer < 1.0)
	await th.wait_seconds(0.3)
	th.check("the taker's echo did nothing more (still one take, no double removal)", b.taken == 1 and b.remote_taken == 0)
	# both respawn p2 s later (step the spawners)
	for i in int(29.0 * 60.0):
		a._physics_process(1.0 / 60.0)
		b._physics_process(1.0 / 60.0)
	th.check("no respawn before 30 s on either console", a.pickup == null and b.pickup == null)
	for i in int(2.0 * 60.0):
		a._physics_process(1.0 / 60.0)
		b._physics_process(1.0 / 60.0)
	th.check("both consoles respawn the food after p2", a.pickup != null and b.pickup != null and a.spawned == 2 and b.spawned == 2)
	# the host takes it
	var pa: Pickup = a.pickup
	pa.collected.emit(pa, ld[0].players[0])
	pa.free()
	th.check("host take reaches the client", await th.wait_for(func(): return b.pickup == null and b.remote_taken == 1, 120))
	for n in t:
		n.shutdown()
	th.finish()
