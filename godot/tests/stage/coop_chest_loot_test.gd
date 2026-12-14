# Headless test: godot --headless --path godot --script res://tests/stage/coop_chest_loot_test.gd   (roadmap M5/12)
# Offline co-op: opening a chest (boss chest in particular) gives every other local player its OWN roll, a skeleton included; the opener gets exactly one;
# the blue chest (Water of Life) and solo play are unchanged.
extends SceneTree
var th := TestHarness.new(self)

func _mk(n: int) -> Array:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var ps: Array = []
	for i in n:
		var p := Player.new()
		p.hit = hit
		root.add_child(p)
		p.set_physics_process(false)
		p.save = SaveData.new()
		ps.append(p)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", ps)
	for p in ps:
		var pd := PlayerDamage.new()
		p.add_child(pd)
		pd.setup(p, so)
		pd.set_physics_process(false)
		p.damage = pd
	var hud := Hud.create(ps)
	root.add_child(hud)
	var s := StageSession.new()
	root.add_child(s)
	s.setup(ps, so, hud)
	return [ps, so, s]

func _chest(s: StageSession, type: int, at: Vector2) -> GimmickChest:
	var c := GimmickChest.new()
	c.type = type
	c.coop = s.coop
	c.pairs = [[(14 << 16) | 0, 1000]]   # one weighted item (category 14), the pool is just it
	c.position = at
	root.add_child(c)
	s.hook_chests([c])
	return c

func _initialize() -> void:
	_go()

func _go() -> void:
	await process_frame
	await th.setup()
	var item: int = GimmickChest.BASE[14]
	# ---- boss chest, 2 players: opener (slot 0) + a living player (slot 1)
	var m := _mk(2)
	var ps: Array = m[0]
	var s: StageSession = m[2]
	s.coop_death.local_slots = [0, 1]
	var c := _chest(s, GimmickChest.BOSS, Vector2(1000, 1000))
	for p in ps:
		p.position = Vector2(1000, 1000)
	th.check("boss chest opens", c.try_open(ps[0]))
	var got := {}
	for d in c._pending:
		got[d[0]] = got.get(d[0], 0) + 1
	th.check("opener has exactly one delivery", got.get(ps[0], 0) == 1, str(got.get(ps[0], 0)))
	th.check("second player rolled its own", got.get(ps[1], 0) == 1 and s.own_loot.get(c, {}).get(1, 0) == item, str(s.own_loot))
	th.check("opener is not in own_loot (no second roll)", not s.own_loot.get(c, {}).has(0))
	th.check("boss chest clears the stage", s.result == 1)
	# ---- skeleton revived by that chest also rolls
	var m2 := _mk(2)
	var ps2: Array = m2[0]
	var s2: StageSession = m2[2]
	s2.coop_death.local_slots = [0, 1]
	SkeletonForm.become(ps2[1])
	var c2 := _chest(s2, GimmickChest.BOSS, Vector2(1000, 1000))
	ps2[0].position = Vector2(1000, 1000)
	c2.try_open(ps2[0])
	var skel_got := false
	for d in c2._pending:
		if d[0] == ps2[1] and d[1] == item:
			skel_got = true
	th.check("skeleton gets its roll", skel_got)
	s2.coop_death.step(1.0 / 60.0)
	th.check("and is revived at result 1", not SkeletonForm.is_skeleton(ps2[1]))
	var n0: int = ps2[1].save.count(item)
	c2._give(ps2[1], item)
	th.check("delivery lands in the revived player's own save", ps2[1].save.count(item) == n0 + 1)
	# ---- normal (green) chest in co-op: every local player rolls too
	var m3 := _mk(2)
	var s3: StageSession = m3[2]
	s3.coop_death.local_slots = [0, 1]
	var c3 := _chest(s3, 1, Vector2(1000, 1000))
	for p in m3[0]:
		p.position = Vector2(1000, 1000)
	c3.try_open(m3[0][0])
	th.check("normal chest: second player rolls as well", s3.own_loot.get(c3, {}).get(1, 0) == item)
	# ---- Mimic chest whose Mimic is gone: an ordinary chest, every local player rolls
	var m6 := _mk(2)
	var s6: StageSession = m6[2]
	s6.coop_death.local_slots = [0, 1]
	var c6 := _chest(s6, GimmickChest.MIMIC, Vector2(1000, 1000))
	for p in m6[0]:
		p.position = Vector2(1000, 1000)
	c6.try_open(m6[0][0])
	th.check("Mimic chest without its Mimic: second player rolls as well", s6.own_loot.get(c6, {}).get(1, 0) == item)
	# ---- blue chest: opener only
	var m4 := _mk(2)
	var s4: StageSession = m4[2]
	s4.coop_death.local_slots = [0, 1]
	var c4 := _chest(s4, GimmickChest.BLUE, Vector2(1000, 1000))
	for p in m4[0]:
		p.position = Vector2(1000, 1000)
	c4.try_open(m4[0][0])
	th.check("blue chest: Water of Life for the opener only", s4.own_loot.get(c4, {}).is_empty() and c4._pending.size() == 1 and c4._pending[0][1] == GimmickChest.WATER_OF_LIFE)
	# ---- solo
	var m5 := _mk(1)
	var s5: StageSession = m5[2]
	var c5 := _chest(s5, GimmickChest.BOSS, Vector2(1000, 1000))
	m5[0][0].position = Vector2(1000, 1000)
	c5.try_open(m5[0][0])
	th.check("solo boss chest: one delivery, no extra roll", c5._pending.size() == 1 and s5.own_loot.is_empty())
	th.finish()
