# Headless test: godot --headless --path godot --script res://tests/net/gimmick_digest_test.gd
# Gimmick state digest (roadmap M5/29): 3 peers on 00_01. A lever and a candle are diverged on a client (no message), the host's 2 s digest
# differs for those two addresses, the client asks for them and gets the host's primitive vars back. Also: pause-menu Exit online
# (host aborts for everyone with -3, a client just leaves) and the Hard flag reaching StageObjects.
extends SceneTree
var th := TestHarness.new(self)
var port := 24970

func _start(hard: bool) -> Array:   # -> [sessions, loaders]
	port += 1
	var t := [th.net_node("H")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": hard, "chapter": 2}, port)
	for i in 2:
		var c := th.net_node("C%d" % i)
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
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_01", specs, n.local_slot, hard)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	return [t, ld]

func _free_all(t: Array) -> void:
	for n in t:
		n.shutdown()
		n.get_parent().queue_free()
	await process_frame
	await process_frame

func _init() -> void:
	await th.setup()
	# ---- digest
	var r := await _start(true)
	var t: Array = r[0]
	var ld: Array = r[1]
	th.check("Hard flag reaches StageObjects on every console", ld.all(func(l): return l.objs.hard))
	t[0].net.measure_packets = true
	var o0: StageObjects = ld[0].objs
	var o1: StageObjects = ld[1].objs
	th.check("the cached variable names are the ones Godot lists", o0.gimmick_addresses().all(func(id):
		var n: Node = o0.world_node(id)
		return Array(StageObjects.script_vars(n)) == n.get_property_list().filter(func(p): return int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE).map(func(p): return String(p.name))))
	th.check("same address list on every console", o0.gimmick_addresses() == o1.gimmick_addresses() and o0.gimmick_addresses() == ld[2].objs.gimmick_addresses())
	th.check("equal consoles have an equal digest", o0.gimmick_digest() == o1.gimmick_digest())
	# Only reliable chest events can assign an opener and enqueue local rewards.
	# A generic repair of the opened flag would bypass both steps.
	var guest_chests: Array = t[1].chests
	th.check("chests stay outside generic resync", not guest_chests.is_empty() and guest_chests.all(
		func(c: GimmickChest) -> bool: return o1.world_id(c).is_empty()))
	var lever_idx := -1
	for k in o0.nodes_by_index:
		if o0.nodes_by_index[k] is LeverSwitch:
			lever_idx = int(k)
			break
	var candle_idx := -1
	for i in o0.candles.size():
		if o0.candles[i] is StageObjects.Candle:
			candle_idx = i
			break
	th.check("the stage has a lever and a candle", lever_idx >= 0 and candle_idx >= 0)
	var lv: LeverSwitch = o1.nodes_by_index[lever_idx]
	var cd: StageObjects.Candle = o1.candles[candle_idx]
	var lever_host: bool = (o0.nodes_by_index[lever_idx] as LeverSwitch).current
	lv.current = not lv.current   # diverged on client 1 only, no message
	cd.broken = true
	cd.visible = false
	cd.remove_from_group("breakables")
	th.check("the diverged client's digest differs in exactly those two addresses", _diff(o0, o1) == 2, str(_diff(o0, o1)))
	var n0: int = t[1].gim_resynced
	await th.wait_for(func(): return t[1].gim_resynced >= n0 + 2, 300)   # the host sends its digest every 2 s
	th.check("the host digest resyncs the lever", lv.current == lever_host)
	th.check("the host digest resyncs the candle", not cd.broken and cd.visible and cd.is_in_group("breakables"))
	th.check("the host replaced the diverged nodes only (at most those two), the digests are equal again", t[1].gim_resynced > n0 and t[1].gim_resynced <= n0 + 2 and o0.gimmick_digest() == o1.gimmick_digest(), str(t[1].gim_resynced - n0))
	var peak: int = t[0].net.unreliable_peak.get(NetSession.GIM, 0)
	th.check("host digest fits the unreliable payload budget", peak > 0 and peak <= NetTransport.UNRELIABLE_BUDGET, str(peak))
	# ---- Exit: a client leaves, the others carry on
	var stays: bool = t[2].exit_stage()
	th.check("client Exit leaves the stage flow", not stays)
	await th.wait_seconds(0.5)
	th.check("the client's Exit did not abort the stage", ld[0].session.result == 0 and ld[1].session.result == 0)
	th.check("the host marks the client's copy gone, roster not compacted", t[0].roster.size() == 3 and t[0]._gone.size() == 1)
	# host Exit: result -3 for everyone still connected
	th.check("host Exit stays in the flow", t[0].exit_stage())
	th.check("host Exit: result -3 on the host and the remaining client", ld[0].session.result == -3 and await th.wait_for(func(): return ld[1].session.result == -3, 120))
	await _free_all(t)
	th.finish()

func _diff(a: StageObjects, b: StageObjects) -> int:
	var x := a.gimmick_digest()
	var y := b.gimmick_digest()
	var n := 0
	for i in x.size():
		if x[i] != y[i]:
			n += 1
	return n
