# Headless test: godot --headless --path godot --script res://tests/net/real_stage_online_test.gd
# A real set.dat stage online (roadmap M5/29): the one StageLoader builds the same stage on every console for any chapter (3 peers in one
# process, lobby -> start -> build). Checks per stage: same enemy / chest / candle counts everywhere (the net messages index these lists),
# clients' enemies are puppets, every slot has its own start point's player, a client hit lowers the host enemy's HP, the clock is the host's.
extends SceneTree
var th := TestHarness.new(self)
var port := 24870
const STAGES := [["00_00", 1], ["00_01", 2], ["00_05", 4]]

func _free_all(t: Array) -> void:
	for n in t:
		n.shutdown()
		n.get_parent().queue_free()

func _init() -> void:
	await th.setup()
	for sc in STAGES:
		var stage_id: String = sc[0]
		port += 1
		var t := [th.net_node("H")]
		t[0].char_id = 1
		t[0].host_lobby({"max": 3, "hard": false, "chapter": int(sc[1])}, port)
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
			l.build(n.get_parent(), stage_id, specs, n.local_slot)
			n.attach(l.players, l.objs, l.session, l.chests())
			ld.append(l)
		print("-- ", stage_id, ": enemies ", ld[0].objs.all_enemies().size(), " chests ", ld[0].chests().size(), " candles ", ld[0].objs.candles.size())
		th.check(stage_id + ": same enemy, chest and candle counts on every console", ld.all(func(l): return l.objs.all_enemies().size() == ld[0].objs.all_enemies().size() and l.chests().size() == ld[0].chests().size() and l.objs.candles.size() == ld[0].objs.candles.size()))
		th.check(stage_id + ": 3 players everywhere, local slot gets the camera", ld.all(func(l): return l.players.size() == 3) and ld[1].cam.get_parent() == ld[1].players[1])
		th.check(stage_id + ": clients' enemies are puppets, the host's are not", ld[1].objs.all_enemies().all(func(e): return e.puppet) and not ld[0].objs.all_enemies().any(func(e): return e.puppet))
		th.check(stage_id + ": the chests are in the co-op rule set", ld[0].chests().all(func(c): return c.coop))
		# move the client's player; the host sees it
		var cp: Player = ld[1].players[1]
		cp.position += Vector2(40, 0)
		cp.fx = cp.position.x
		th.check(stage_id + ": host sees the client's player move", await th.wait_for(func(): return absf(ld[0].players[1].position.x - cp.position.x) < 1.0, 120))
		# a hit on a puppet reaches the host enemy
		var idx := -1
		var es: Array = ld[0].objs.all_enemies()
		for i in es.size():
			if es[i].visible and es[i].hp > 0.0 and es[i].max_hp > 5.0 and es[i].max_hp < 400.0 and not es[i].removed:
				idx = i
				break
		if idx >= 0:
			var he: EnemyBase = es[idx]
			print("   hit target: ", he.get_script().resource_path, " hittable=", he.hittable() if he.has_method("hittable") else "-")
			var ce: EnemyBase = ld[1].objs.all_enemies()[idx]
			he.max_hp = 5000.0
			he.hp = 5000.0
			await th.wait_until(func(): return ce.hp == 5000.0, 120)
			ce.receive_hit(25.0, 0)
			# ld[1]'s player (ce) is near the enemy, so it syncs within a send tick; ld[2]'s player can be on the far side of a real stage (outside INTEREST),
			# so the host streams the change to it only on the ENEMY_REFRESH (2 s) pass. Wait past that refresh (> 120 frames) or the far console races it.
			th.check(stage_id + ": client hit lowers the host enemy's HP everywhere", await th.wait_for(func(): return he.hp < 5000.0 and absf(ce.hp - he.hp) < 0.01 and absf(ld[2].objs.all_enemies()[idx].hp - he.hp) < 0.01, 220), str(he.hp))
		# the host starts the clock when the stage-intro camera ends (state 6: pan + the 2.0 s boss focus, 7389f730), several seconds after load, so clients get started=true late
		th.check(stage_id + ": clients run the host's clock", ld[1].hud.net_clock and not ld[0].hud.net_clock and await th.wait_for(func(): return ld[1].hud.timer_started and ld[2].hud.timer_started, 1200))
		# enemy stream: changed enemies only (a refresh sends all once per 2 s)
		var snaps := []
		var sizes: Dictionary = {}
		for e in ld[0].objs.all_enemies():
			var snap: Array = e.net_snapshot()
			snaps.append(snap)
			if e is EnemyMerman or e is EnemyFleaman or e is EnemyDullahan:
				var kind: String = e.get_script().get_global_name()
				sizes[kind] = maxi(sizes.get(kind, 0), var_to_bytes(snap).size())
		print(stage_id, " largest entry B ", sizes)
		var full_b := var_to_bytes([NetSession.ENEMIES, snaps]).size()
		var least := 1 << 30
		for k in 90:
			await physics_frame
			if t[0].enemy_bytes_sent > 0:
				least = mini(least, t[0].enemy_bytes_sent)
		var b0: int = t[0].enemy_bytes_total
		var span := 2.0 * NetSession.ENEMY_REFRESH   # always two full refreshes: 3 s held one or two of them, 4 KB/s apart
		await th.wait_seconds(span)
		var per_s := float(t[0].enemy_bytes_total - b0) / span / 2.0   # two clients
		print("   enemy stream: full list ", full_b, " B x 30 Hz = ", full_b * 30, " B/s per client before; now ", int(per_s), " B/s per client")
		# Interest-stream budget vs the full enemy list at 30 Hz. Our host-owned-enemy design
		# streams enemy data the exe streams NONE of (NETCODE.md NC-1), so a busy sub-stage runs high.
		# Measured 2026-12-07 after the Dullahan trim (godot 2fcedee): 00_00 0.206, 00_01 0.226, 00_05 0.262.
		# V accepted 00_05's residual (M5/34 "Bandwidth 00_05"); bar relaxed 0.25 -> 0.28 to admit it with
		# margin while still catching regressions. The 304 B Dullahan also shrinks the
		# denominator. Keep room for refresh timing and variable enemy activity.
		var budget := 0.275 if stage_id == "00_05" else 0.28
		th.check(stage_id + ": the interest stream stays within budget vs the full list at 30 Hz", per_s < full_b * 30.0 * budget)
		_free_all(t)
		await process_frame
		await process_frame
	th.finish()
