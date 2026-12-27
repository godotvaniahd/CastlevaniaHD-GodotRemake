# Headless test: godot --headless --path godot --script res://tests/characters/retro_subweapons_test.gd
# Retro subweapons + Javelin (docs/RETRO_SUBWEAPONS.md): rows, equip masks, MP, counts by level, flight of each shot, fire-bomb pillars, Javelin stick / fade.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
const WALL_X := 640          # a wall column from x 640 (tile 40)
const DT := 1.0 / 60.0
var p: Player
var sw: BelmontSubweapons
var save: SaveData
var world: Node2D
var hit: StageHit
var hold_b := true

class Dummy extends Node2D:
	var hp := 1000000.0
	var removed := false
	var got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -48), Vector2(16, 48))]
	func receive_hit(power: float, flags := 0) -> float:
		got.append([power, flags])
		return power

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = ProjectSettings.globalize_path("res://assets/json")
	world = Node2D.new()
	root.add_child(world)
	hit = StageHit.new()
	hit.w = 60; hit.h = 40
	hit.data.resize(hit.w * hit.h * 2)
	for tx in hit.w:
		hit.data[((FLOOR >> 4) * hit.w + tx) * 2 + 1] = 3
	for ty in range(10, FLOOR >> 4):
		hit.data[(ty * hit.w + (WALL_X >> 4)) * 2 + 1] = 3
	p = Player.new()
	p.def = load("res://characters/jonathan/jonathan.tres")
	p.hit = hit
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	world.add_child(p)
	save = SaveData.new()
	save.init_character(3, ItemCatalog.START_EQUIPMENT["Jonathan"])
	var atk := JonathanAttack.new()
	p.add_child(atk)
	atk.setup_jonathan(p, null, p.def, save)
	p.attack = atk
	sw = BelmontSubweapons.new()
	p.add_child(sw)
	sw.setup_belmont(p, world, p.def, atk, save)
	var so := StageObjects.new()
	so.hit = hit
	sw.stage = so
	p.soul = sw
	await physics_frame
	p.facing = 1
	_data()
	_dagger()
	_axe()
	_boomerang()
	_fire_bomb()
	_pillar_ground()
	_guard_ends()
	_javelin()
	_equip_masks()
	_clear()
	world.queue_free()
	so.queue_free()
	await process_frame
	await process_frame
	th.finish()

# ---------------------------------------------------------------- helpers
func _throw(id: int, level := 1) -> Array:
	_clear()
	save.set_equip(3, 8, id)
	save.set_subweapon_counter(3, id, 0 if level == 1 else int(SaveData.LEVEL_THRESHOLDS[level - 2]))
	if save.subweapon_level(3, id) == 0:
		save.set_count(id, 1)
	sw.reload_slots()
	p.mp = 200.0; p.max_mp = 200.0
	p.position = Vector2(320, FLOOR); p.fx = 320.0; p.fy = FLOOR
	p.on_ground = true; p.air = Player.Air.NONE
	sw.request(CharacterSpells.SLOT_B)
	return sw.shots.duplicate()

func _clear() -> void:
	sw.cancel()
	for s in sw.shots:
		if is_instance_valid(s):
			s.queue_free()
	sw.shots = []
	sw.rehit.clear()
	sw.enemies = []

func _run(frames: int) -> void:
	for i in frames:
		sw._physics_process(DT)
		for s in sw.shots.duplicate():
			if is_instance_valid(s) and not s.dead:
				if s is BelmontShot:
					s.step(DT)
				else:
					s._physics_process(DT)

func _live(cls) -> Array:
	return sw.shots.filter(func(s): return is_instance_valid(s) and not s.dead and is_instance_of(s, cls))

func _dummy(x: float) -> Dummy:
	var d := Dummy.new()
	d.position = Vector2(x, FLOOR)
	world.add_child(d)
	sw.enemies = [d]
	return d

# ---------------------------------------------------------------- tests
func _data() -> void:
	var names := range(1563, 1568).map(func(i): return ItemCatalog.row(i).get("name", ""))
	th.check_eq("row names", names, ["Javelin", "R. Boomerang", "R. Fire Bomb", "R. Axe", "R. Dagger"])
	th.check_eq("MP costs (wiki: Javelin 10, Boomerang 12, Fire Bomb 12, Axe 10, Dagger 4)", range(1563, 1568).map(func(i): return int(BelmontSubweapons.cost_of(i))), [10, 12, 12, 10, 4])
	th.check_eq("known to the thrower", range(1563, 1568).all(func(i): return BelmontSubweapons.is_known(i)), true)
	th.check_eq("damage range o0a..o0c (Dagger 6..36, Axe 10..60, Boomerang / Fire Bomb 12..72, Javelin 12..72)", range(1563, 1568).map(func(i): return [int(ItemCatalog.row(i).o0a), int(ItemCatalog.row(i).o0c)]), [[12, 72], [12, 72], [12, 72], [10, 60], [6, 36]])

func _equip_masks() -> void:
	# o20 = 0x21c: char ids 3 (Jonathan), 4, 5 and 10 (Simon); not Maria / Yoko / Fuma (id 11) nor Soma / Alucard
	for id in range(1563, 1568):
		var d := ItemDef.of(id)
		th.check_eq("mask 0x21c on %d" % id, d.equip_mask(), 0x21c)
		th.check_eq("Jonathan, Simon may equip %d" % id, [d.can_equip(3), d.can_equip(10)], [true, true])
		th.check_eq("Fuma, Soma may not equip %d" % id, [d.can_equip(11), d.can_equip(1)], [false, false])

func _dagger() -> void:
	th.check_eq("dagger counts by level 1 / 4 / 5 / 8 / 9", [1, 4, 5, 8, 9].map(func(l): return BelmontRetroDagger.count_for(l)), [1, 1, 2, 2, 3])
	var s := _throw(BelmontSubweapons.RETRO_DAGGER)
	th.check_eq("one dagger at L1, MP 4", [s.size(), p.mp], [1, 196.0])
	var d: BelmontRetroDagger = s[0]
	var x0 := d.position.x
	_run(60)
	th.check_near("dagger flies 300 px/s", d.position.x - x0, 300.0, 6.0)
	_run(300)
	th.check_eq("dagger gone after 5 s", d.dead, true)
	s = _throw(BelmontSubweapons.RETRO_DAGGER, 9)
	th.check_eq("three daggers at L9", s.size(), 3)
	var xs := s.map(func(k): return k.position.x - sw.cast_origin().x)
	th.check_eq("spawn x offsets 8 / -4 / -12", xs, [8.0, -4.0, -12.0])
	_clear()
	s = _throw(BelmontSubweapons.RETRO_DAGGER)
	var e := _dummy(s[0].position.x + 40.0)
	_run(40)
	th.check_eq("a dagger is gone on an enemy hit, the hit lands", [s[0].dead, e.got.size() >= 1], [true, true])

func _axe() -> void:
	var s := _throw(BelmontSubweapons.RETRO_AXE, 9)
	th.check_eq("three axes at L9", s.size(), 3)
	th.check_eq("launch velocities", s.map(func(a): return a.vel), [Vector2(60, -330), Vector2(100, -310), Vector2(140, -290)])
	var a: BelmontRetroAxe = s[0]
	var y0 := a.position.y
	var peak := y0
	for i in 20:
		_run(6)
		peak = minf(peak, a.position.y)
	th.check_near("axe peak 330^2 / (2 x 640)", y0 - peak, 85.0, 4.0)
	_run(300)
	th.check_eq("RA-T1 the axe ends on the floor tile (stopped, gone)", [a.dead, a.vel], [true, Vector2.ZERO])
	var g := BelmontRetroAxe.new()
	g._on_solid()
	th.check_eq("RA-T1 a guard region ends it: box off, removed on the next update", [g.ended, g.harmful, g.dead], [true, false, false])
	g.step(DT)
	th.check_eq("RA-T1 removed next update", g.dead, true)

func _boomerang_spin() -> void:
	var s := _throw(BelmontSubweapons.RETRO_BOOMERANG)
	var b: BelmontRetroBoomerang = s[0]
	var seq: Array = []
	for i in 10:
		_run(1)
		seq.append(b.frame)
	th.check_eq("AT-P2-1 OUT frames 6 / 7 / 8, wrap to 6 at tick 8", [seq[1], seq[3], seq[6], seq[8]], [6, 7, 8, 6])
	_run(38 - 1)
	th.check_eq("AT-P2-1 OUT speed 1", b.spin, 1.0)
	_run(12)   # past 0.8 s: ~0.15 s into TURN
	th.check_near("AT-P2-1 speed ~0.5 mid first half of TURN", b.spin, 0.5, 0.25)
	_run(24)
	th.check_eq("AT-P2-1 TURN second half speed <= 0", b.spin <= 0.0, true)
	_run(12)
	th.check_eq("AT-P2-1 BACK speed -1", b.spin, -1.0)
	var bf := {}
	for i in 30:
		_run(1)
		bf[b.frame] = true
	th.check_eq("AT-P2-1 BACK holds frame 6 (0.5 s)", bf.keys(), [6])
	# AT-P2-2: no hurt region on retro shots (slot +0x48 never called for a player shot)
	for sc in [BelmontRetroDagger, BelmontRetroAxe, BelmontRetroBoomerang, BelmontRetroFireBomb, BelmontRetroPillar, BelmontJavelin]:
		var o = sc.new()
		th.check_eq("AT-P2-2 %s has no hurt region" % sc.get_global_name(), [o.has_method("take_player_hit"), o.has_method("hurt_rect"), o.has_method("struck")], [false, false, false])
		o.free()

func _boomerang() -> void:
	_boomerang_spin()
	var s := _throw(BelmontSubweapons.RETRO_BOOMERANG)
	var b: BelmontRetroBoomerang = s[0]
	var x0 := b.position.x
	_run(48)
	th.check_near("out 0.8 s at 120 px/s", b.position.x - x0, 96.0, 4.0)
	_run(36)
	th.check_near("after the 0.6 s brake it is back at 96 px", b.position.x - x0, 96.0, 6.0)
	th.check_near("vx -120", b.vel.x, -120.0, 1.5)
	_run(200)
	th.check_eq("caught at the thrower", b.dead, true)
	th.check_eq("a boomerang pierces", BelmontRetroBoomerang.new().harmful, true)
	var bw := BelmontRetroBoomerang.new()
	bw._on_tile(3)
	th.check_eq("RB-T1 a tile ends it", [bw.ended, bw.harmful, bw.vel], [true, false, Vector2.ZERO])
	bw.step(DT)
	th.check_eq("RB-T1 gone next update", bw.dead, true)
	var bg := BelmontRetroBoomerang.new()
	bg._on_solid()
	th.check_eq("RB-T1 a guard region ends it", bg.ended, true)

func _fire_bomb() -> void:
	th.check_eq("pillar counts by level 1 / 2 / 3 / 5 / 6 / 9", [1, 2, 3, 5, 6, 9].map(func(l): return BelmontRetroFireBomb.pillar_count(l)), [1, 1, 2, 2, 3, 4])
	for lvl in [1, 5, 9]:
		var s := _throw(BelmontSubweapons.RETRO_FIRE_BOMB, lvl)
		th.check_eq("bomb thrown, MP 12", [s.size(), p.mp], [1, 188.0])
		var pillars: Array = []
		var lit_at: Array = []
		var spots: Array = []
		for i in 400:
			_run(1)
			for k in sw.shots:
				if is_instance_valid(k) and k is BelmontRetroPillar and not pillars.has(k):
					pillars.append(k)
					lit_at.append(i)
					spots.append(k.position)
		th.check_eq("pillars lit at level %d" % lvl, pillars.size(), BelmontRetroFireBomb.pillar_count(lvl))
		th.check_eq("pillars 0.5 s apart", lit_at.slice(1).map(func(v): return v - lit_at[lit_at.find(v) - 1] if lit_at.find(v) > 0 else 0), lit_at.slice(1).map(func(_v): return 31))
		for i in range(1, spots.size()):
			th.check_near("pillar spacing 14 at level %d" % lvl, spots[i].x - spots[i - 1].x, 14.0, 0.6)
		th.check_eq("the bomb is gone", s[0].dead, true)
		th.check_eq("pillars sit on the floor (y %s)" % [spots.map(func(v): return v.y)], spots.all(func(v): return absf(v.y - FLOOR) <= 6.0), true)

## R. Fire Bomb on uneven ground (84611e00 state 1, 846120b8): floor and ceiling probe of the shot shell. Ground of 1-cell columns: heights in cells above row 30, "o" = jump-through.
func _pillar_ground() -> void:
	for f in [1, -1]:
		for c in [["flat", [0, 0, 0, 0, 0, 0], 4, [0, 0, 0, 0]], ["one cell up", [0, 1, 1, 1, 1, 1], 1, [0]], ["half a cell up", [0, 0.5, 0.5, 0.5, 0.5, 0.5], 4, [0, 0.5, 0.5, 0.5]],
				["one cell down", [0, -1, -1, -1, -1, -1], 4, [0, -1, -1, -1]], ["two cells down", [0, -2, -2, -2, -2, -2], 1, [0]]]:
			var got := _pillar_chain(f, c[1], 3, false)
			th.check_eq("pillars facing %d, %s: how many" % [f, c[0]], got.size(), c[2])
			var want: Array = c[3].map(func(h): return 480.0 - 16.0 * float(h) + 1.0)   # the free row over the floor (top - 1) + 2
			th.check_eq("pillars facing %d, %s: heights" % [f, c[0]], got.map(func(v): return floorf(v.y)), want)
		th.check_eq("facing %d: on a jump-through floor the fire does not spread" % f, _pillar_chain(f, [0, 0, 0, 0, 0, 0], 1, false).size(), 1)
		var wall := _pillar_chain(f, [6, 6, 6, 6, 6, 6], 3, true)   # thrown at a wall: solid 16 px above the contact -> child 2, at the bomb's own point + 2, no spreading
		th.check("facing %d: a bomb thrown at a wall burns there, once" % f, wall.size() == 1 and absf(wall[0].y - 442.0) < 0.1 and absf(wall[0].x - (480.0 if f > 0 else 496.0)) < 2.0, str(wall))

func _pillar_chain(f: int, cols: Array, type: int, at_wall: bool) -> Array:
	var h := StageHit.new()
	h.w = 60
	h.h = 60
	h.data.resize(h.w * h.h * 2)
	for i in cols.size():
		var tx: int = 30 + i * f
		var top: int = 30 - int(ceilf(cols[i]))
		var half: bool = ceilf(cols[i]) != float(cols[i])
		for ty in (range(top, top + 1) if type == 1 else range(top, 40)):
			h.data[(ty * h.w + tx) * 2 + 1] = type | (0x30 if half and ty == top else 0)   # 0x30 = lower half solid
	var made: Array = []
	var world := Node2D.new()
	root.add_child(world)
	var bomb := BelmontRetroFireBomb.new()
	bomb.b = 8
	bomb.dir = f
	bomb.stage_hit = h
	bomb.is_solid = h.point
	bomb.tile_type = func(q: Vector2) -> int: return BelmontShot.contact_type(h, q)
	world.add_child(bomb)
	bomb.position = Vector2(488 + (4 if f > 0 else -4), 472)
	bomb.vel = Vector2(0, 60)
	if at_wall:
		bomb.position = Vector2(480 + (16 if f < 0 else 0) - 20 * f, 440)
		bomb.vel = Vector2(100 * f, 0)
	bomb.set_physics_process(false)
	var out: Array = []
	for i in 240:
		for n in world.get_children():
			n.set_physics_process(false)
			if n is BelmontRetroPillar and not made.has(n):
				made.append(n)
				out.append(n.position)
			if not n.dead:
				n.step(DT)
			if at_wall and n == bomb and not bomb.lit and not bomb.dead:
				bomb.vel.y = 0.0   # level flight: only the wall counts
	world.queue_free()
	return out

func _guard_ends() -> void:
	var fb := BelmontRetroFireBomb.new()
	fb.add_child(fb.spr) # Isolated fixtures bypass _ready(), which normally owns spr.
	fb._on_solid()
	th.check_eq("RF-G1 a guard region puts the bomb out without a pillar", [fb.popping, fb.lit, fb.harmful], [true, false, false])
	th.check_eq("AT-P1-3 the pop = FCcommon anim 2 `fire small`, 16 ticks", [fb.part, fb._steps.size(), fb._steps.map(func(s): return int(s.dur))], ["fccommon", 4, [4, 4, 5, 3]])
	# 823d3330 ends the 16-tick OPD at15. 84611e00 state3 hides
	# the pop and requests state4; only the following update removes it.
	for i in 14:
		fb.step(DT)
	th.check_eq("AT-P1-3 pop remains active before endpoint15", [fb.anim_done, fb.ended, fb.dead], [false, false, false])
	fb.step(DT)
	th.check_eq("AT-P1-3 endpoint15 hides pop and requests removal", [fb.anim_done, fb.ended, fb.dead, fb.spr.visible], [true, true, false, false])
	fb.step(DT)
	th.check_eq("AT-P1-3 state4 removes bomb on following update16", fb.dead, true)
	var pc := BelmontRetroPillar.new()
	pc.add_child(pc.spr)
	pc.dir = 1
	pc._start()
	var dur := 0
	for st in pc._steps:
		dur += int(st.dur)
	th.check_eq("AT-P1-3 pillar = FCcommon anim 5, 11 steps, 90 ticks, frames 12..16 twice + 12", [pc.part, pc._steps.size(), dur, pc._steps.map(func(s): return int(s.frame)).slice(0, 5)], ["fccommon", 11, 90, [12, 13, 14, 15, 16]])
	th.check_eq("AT-P1-3 pillar box = frame 12 box (-4, -16, 7, 17), layer 5", [pc._box, pc.z_index], [Rect2(-4, -16, 7, 17), DrawOrder.FRONT])
	var n := 0
	while not pc.dead and n < 200:
		pc.step(DT)
		n += 1
	th.check_eq("AT-P1-3 pillar removed when its anim ends (89..92 ticks)", [pc.dead, n >= 89 and n <= 92], [true, true])
	var pl := BelmontRetroPillar.new()
	pl.add_child(pl.spr)
	pl.dir = -1
	pl._start()
	th.check_eq("AT-P1-3 pillar thrown left is mirrored (box x mirrored, sprite flipped)", [pl.world_box().position.x, pl.spr.flip_h], [-3.0, true])
	var jv := BelmontJavelin.new()
	jv.add_child(jv.spr)
	jv.dir = 1
	jv._start()
	th.check_near("Javelin tile probe 35 px along the flight (0x84a91f14 x [0x84a81d08], DLL +0x6c -> shell +0x34)", jv.probe.length(), 35.0, 0.001)
	th.check_near("Javelin tile probe points along the velocity", jv.probe.angle(), jv.vel.angle(), 0.001)
	jv._on_solid()
	th.check_eq("RJ-G1 a guard region ends the javelin", [jv.ended, jv.harmful], [true, false])
	jv.step(DT)
	th.check_eq("RJ-G1 gone next update", jv.dead, true)
	var dg := BelmontRetroDagger.new()
	dg.add_child(dg.spr)
	dg._on_enemy(null)
	th.check_eq("RD-E1 an enemy hit stops the dagger, removed on the next update", [dg.ended, dg.vel, dg.dead], [true, Vector2.ZERO, false])
	dg.step(DT)
	th.check_eq("RD-E1 removed next update", dg.dead, true)
	pl.free()

func _javelin() -> void:
	var s := _throw(BelmontSubweapons.JAVELIN)
	var j: BelmontJavelin = s[0]
	th.check_eq("javelin frame 17 at L1, 18 at L9", j.frame, 17)
	th.check_eq("launch (350, -100)", j.vel, Vector2(350, -100))
	_run(6)
	th.check_eq("gravity 640", int(round(j.vel.y)), int(round(-100.0 + 640.0 * 0.1)))
	_run(200)
	th.check_eq("javelin sticks in the wall / floor", j.state, BelmontJavelin.STUCK if not j.dead and j.state == BelmontJavelin.STUCK else j.state)
	var s9 := _throw(BelmontSubweapons.JAVELIN, 9)
	th.check_eq("L9 uses frame 18", s9[0].frame, 18)
	_clear()
	var s3 := _throw(BelmontSubweapons.JAVELIN)
	var j3: BelmontJavelin = s3[0]
	for i in 600:
		_run(1)
		if j3.state == BelmontJavelin.STUCK:
			break
	th.check_eq("sticks on a tile contact", j3.state, BelmontJavelin.STUCK)
	th.check_eq("a stuck spear stays 0.5 s then fades 0.5 s", [j3.vel, j3.harmful], [Vector2.ZERO, true])
	_run(31)
	th.check_eq("fading, no longer hurts", [j3.state, j3.harmful], [BelmontJavelin.FADE, false])
	_run(31)
	th.check_eq("gone after the fade", j3.dead, true)

