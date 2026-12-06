# Headless test: godot --headless --path godot --script res://tests/net/enemy_drop_kind_test.gd
# Enemy drops use the LOCAL player's current character (docs/roadmap/M5/35 MA-6, NETCODE.md 4 "Drops / loot": 0x82242f18 -> 0x823c98b0), solo and online,
# and a death replayed on another console rolls there exactly once.
extends SceneTree
var th := TestHarness.new(self)
var port := 25150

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

# a drop record whose common item is `id`, no rare roll
func _rec(id: int) -> Dictionary:
	var cat := StageSession.item_category(id)
	return {"o1c": cat, "o1e": id - GimmickChest.BASE[cat], "o46": 40, "o48": 0}

# first item `a` may use and `b` may not
func _only(a: int, b: int) -> int:
	for id in range(1, GimmickChest.BASE[13]):
		if ItemDef.of(id) != null and GimmickChest.allowed(id, a) and not GimmickChest.allowed(id, b):
			return id
	return 0

# the id a solo `char` gets from a sure drop of `id` (0 = nothing)
func _solo_drop(char_id: int, id: int) -> int:
	var world := Node2D.new()
	root.add_child(world)
	var p := Player.new()
	p.def = CharacterRegistry.kit(char_id).player_def()
	world.add_child(p)
	p.lck = 100000.0
	var s := StageSession.new()
	world.add_child(s)
	s.players = [p]
	var e := Node2D.new()
	world.add_child(e)
	s._drop_item(e, _rec(id))
	var pks := world.get_children().filter(func(n): return n is Pickup)
	var got: int = pks[0].id if pks.size() == 1 else 0
	world.queue_free()
	return got

func _pickups(l: TestLevel) -> int:
	return l.objs.pickups.filter(func(k): return is_instance_valid(k)).size()

func _init() -> void:
	await th.setup()
	var soma := CharacterRegistry.SOMA
	var jon := CharacterRegistry.JONATHAN
	var jon_only := _only(jon, soma)
	var soma_only := _only(soma, jon)
	th.check("both pools have an own item", jon_only > 0 and soma_only > 0, str([jon_only, soma_only]))
	th.check_eq("Jonathan gets the Jonathan item", _solo_drop(jon, jon_only), jon_only)
	th.check_eq("Jonathan never gets the Soma-only item", _solo_drop(jon, soma_only), 0)
	th.check_eq("Soma gets the Soma item, not Jonathan's", [_solo_drop(soma, soma_only), _solo_drop(soma, jon_only)], [soma_only, 0])
	# online: host Soma, client Jonathan; the host kills, the client's puppet replays the death
	var t := [th.net_node("H"), th.net_node("C")]
	t[0].char_id = soma
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, port)
	t[1].char_id = jon
	t[1].join_lobby("127.0.0.1", port)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var lv := [_level(t[0]), _level(t[1])]
	await th.wait_seconds(0.3)
	for c in 2:
		var z: EnemyBase = lv[c].zombie
		z.stats = z.stats.duplicate()
		z.stats["record"] = _rec(jon_only)
		for p in lv[c].session.players:
			p.lck = 100000.0
	var before := [_pickups(lv[0]), _pickups(lv[1])]
	await th.wait_until(func(): return lv[0].zombie.visible and lv[1].zombie.visible, 600)   # risen: a zombie still underground cannot be hit
	lv[0].zombie.kill()
	await th.wait_for(func(): return _pickups(lv[1]) > before[1], 400)   # the death reaches the puppet with a snapshot (at most the 2 s refresh)
	await th.wait_seconds(2.5)   # a second replay would add a second drop
	th.check_eq("Soma's console: no Jonathan item; Jonathan's console: one drop", [_pickups(lv[0]) - before[0], _pickups(lv[1]) - before[1]], [0, 1])
	for n in t:
		n.shutdown()
	th.finish()
