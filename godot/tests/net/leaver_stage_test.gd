# Headless test: godot --headless --path godot/godot --script res://tests/net/leaver_stage_test.gd
# One alive member leaves a running three-console stage (docs/roadmap/M5/35 MA-10 over MA-4 / MA-5, NETCODE.md 6): the notice shows and the copy is dropped on both
# remaining consoles, a zone enemy that respawns AFTER the leave takes the two-player stats (COOP.md "Enemy stat scaling": respawns read the count again), and the
# two that stay can still reach "all dead" (-2) on every console.
extends SceneTree
var th := TestHarness.new(self)
var port := 25170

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

func _stats(e: EnemyBase, members: int) -> Dictionary:
	var rec: Dictionary = e.stats.get("record", {})
	return CvDamage.enemy_stats(EnemyBase._s32(rec, "o04", "o06"), EnemyBase._s32(rec, "o0c", "o0e"), EnemyBase._s32(rec, "o10", "o12"), e.boss, members, e.stat_f, e.hard)

func _has(e: EnemyBase, s: Dictionary) -> bool:
	return is_equal_approx(e.max_hp, s.max_hp) and is_equal_approx(e.atk, s.atk) and is_equal_approx(e.base_atk, s.atk)

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 3, "hard": false, "chapter": 1}, port)
	for i in 2:
		var c := th.net_node("C%d" % i)
		c.char_id = 2 + i
		c.my_name = "Member%d" % (i + 1)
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
	var lv := [_level(t[0]), _level(t[1]), _level(t[2])]
	var host: StageSession = lv[0].session
	var client: StageSession = lv[1].session
	var z: EnemyBase = lv[0].zombie
	var zc: EnemyBase = lv[1].zombie
	await th.wait_until(func(): return z.visible and zc.visible, 600, "the zombie has risen on both")
	var three := _stats(z, 3)
	var two := _stats(z, 2)
	th.check("three and two members really differ", three.max_hp > two.max_hp and three.atk > two.atk, str([three, two]))
	th.check("before the leave: the zombie has the three-player stats on the host and the client", _has(z, three) and _has(zc, three), str([z.max_hp, z.atk, zc.max_hp, zc.atk]))
	var on_host: Player = host.players[2]
	var on_client: Player = client.players[2]
	th.check("the leaver is alive when it goes", not on_host.dead and not SkeletonForm.is_skeleton(on_host))
	t[2].shutdown()
	var want := ["Member2 has left the team."]
	var lines := func(p: Player) -> Array:
		var b := PhraseBubble.of(p)
		return [] if b == null else b.lines.map(func(l): return l.text)
	th.check("the notice shows on both remaining consoles", await th.wait_for(func(): return lines.call(on_host) == want and lines.call(on_client) == want, 300), str([lines.call(on_host), lines.call(on_client)]))
	th.check("the copy is dropped on both", await th.wait_for(func(): return not on_host.visible and not on_client.visible, 300))
	th.check_eq("both count two members", [host.scaling_players(), client.scaling_players()], [2, 2])
	th.check("the living zombie keeps its three-player stats", _has(z, three), str([z.max_hp, z.atk]))
	th.check_eq("nobody is down: the stage goes on", host.result, 0)
	z.kill()
	th.check("the client sees the zombie die", await th.wait_for(func(): return zc.killed, 400), str([zc.killed, zc.hp]))
	th.check("the zone respawns it", await th.wait_for(func(): return not z.removed and not z.killed and z.hp > 0.0, 900), str([z.removed, z.killed, z.hp]))
	th.check("the respawned zombie has the two-player stats on the host", _has(z, two) and is_equal_approx(z.hp, two.max_hp), str([z.max_hp, z.hp, z.atk, two]))
	th.check("... and on the client, whose own console judges its damage", await th.wait_for(func(): return not zc.killed and _has(zc, two), 600), str([zc.killed, zc.max_hp, zc.atk, two]))
	client.players[1].damage.died.emit()
	client.players[1].dead = true
	await th.wait_until(func(): return host.players[1].dead, 180, "the host sees the client dead")
	th.check_eq("one of the two still stands", host.result, 0)
	host.players[0].dead = true
	host.players[0].damage.died.emit()
	th.check("both who stayed are down: -2 on both consoles, the leaver is not waited for", await th.wait_for(func(): return host.result == -2 and client.result == -2, 300), str([host.result, client.result]))
	for n in t:
		n.shutdown()
	th.finish()
