# Headless test: godot --headless --path godot --script res://tests/characters/weapon_arts_alucard_pass3_test.gd
# Alucard weapon arts pass 3 (docs/attacks/art/weapon-art-alucard.md "Fix list, pass 3"): WA-AL07b Moon Rod contact ends + sparkle fade, WA-AL09b..h Daybreak (probe, ghosts,
# streaks, marker, the six unit classes, arrows, wizard spell, witch fire), WA-AL19 / 19b Heaven's Sword + finisher flare, contact callbacks, objects freeing with their owner.
# suite-timeout: 200
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
const WB := 51
var p: Player
var arts: WeaponArts
var atk: AlucardAttack
var floor_hit: StageHit
var world: Node2D

class Dummy extends Node2D:
	var hp := 1000.0
	var removed := false
	var guard := false
	var got := 0
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -48), Vector2(16, 48))]
	func guard_boxes() -> Array:
		return hurt_boxes() if guard else []
	func receive_hit(power: float, _flags := 0) -> float:
		got += 1
		return power

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _dummy(at: Vector2, guard := false) -> Dummy:
	var d := Dummy.new()
	d.position = at
	d.guard = guard
	world.add_child(d)
	atk.enemies.append(d)
	return d

func _clear_dummies() -> void:
	for e in atk.enemies:
		if is_instance_valid(e):
			e.queue_free()
	atk.enemies.clear()

func _of(cls) -> Array:
	return world.get_children().filter(func(o): return is_instance_valid(o) and is_instance_of(o, cls) and not ("dead" in o and o.dead))

func _init() -> void:
	create_timer(190.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(2))
	SePlayer.enabled = false
	var h := StageHit.new()
	floor_hit = h
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	for ty in range(20, 30):
		h.data[(ty * h.w + 55) * 2 + 1] = 3   # a wall at x 880..896
	world = Node2D.new()
	root.add_child(world)
	p = Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	world.add_child(p)
	atk = AlucardAttack.new()
	p.add_child(atk)
	atk.setup_alucard(p, null, p.def)
	p.attack = atk
	arts = WeaponArts.new()
	p.add_child(arts)
	arts.setup_weapon_arts(p, SaveData.new(), null)
	await _frames(3)
	arts.art_row = 9
	arts.art_hand = 0
	atk.set_hands(ItemDef.of(WB + 85), null)
	await _moon_rod()
	await _daybreak_main()
	await _units()
	await _shots()
	await _heavens()
	await _owner_removed()
	th.finish()

# --- WA-AL07b
func _moon_rod() -> void:
	var mr := MoonRodArt.new()
	mr.setup_art(1, Callable(), Vector2(200, FLOOR - 40))
	mr.terrain = floor_hit
	world.add_child(mr)
	await _frames(1)
	mr.set_physics_process(false)
	mr.moons[0].state = 1   # 0x8256dff4: `if +0x17c < 0.05: += dt, else row + 1 and 0`: a new palette row every 4 updates; sparkles 0.2 s
	mr.moons[0].row_t = 0.0
	mr.moons[0].row = 0
	mr.moons[0].t = 0.0
	var rows := []
	for i in 12:
		mr._step_moon(mr.moons[0], 1.0 / 60.0)
		rows.append(mr.moons[0].row)
	th.check("Moon Rod: palette row every 4 updates", rows == [0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3], str(rows))
	mr.set_physics_process(true)
	mr.moons[0].state = 3
	mr.moons[0].scale = 1.0
	mr.moons[0].pos = Vector2(300, FLOOR - 30)
	mr.moons[1].state = 3
	mr.moons[1].scale = 1.0
	mr.moons[1].pos = Vector2(500, FLOOR - 30)
	_dummy(Vector2(300, FLOOR - 10))
	mr.contacts(atk)
	th.check("WA-AL07b: a crescent touching an enemy body ends (state 4)", mr.moons[0].state == 4 and mr.moons[1].state == 3, "%d %d" % [mr.moons[0].state, mr.moons[1].state])
	_clear_dummies()
	_dummy(Vector2(500, FLOOR - 10), true)
	mr.contacts(atk)
	th.check("WA-AL07b: a guard region ends a crescent too", mr.moons[1].state == 4)
	_clear_dummies()
	var sps := _of(ArtSparkle)
	th.check("WA-AL07b: end burst sparkles fade (fade flag, alpha < 1 after 0.25 s)", sps.size() >= 12 and sps.all(func(s): return s.fade))
	await _frames(15)
	var a := -1.0
	for s in _of(ArtSparkle):
		if s.part.pivot != null:
			a = s.part.pivot.modulate.a
			break
	th.check("sparkle alpha about 1 - age / 0.5", a > 0.3 and a < 0.8, str(a))
	mr.finish()
	await _frames(40)

# --- WA-AL09b..e
func _daybreak_main() -> void:
	var far := DaybreakArt.new()
	far.setup_art(1, Callable(), Vector2(320, FLOOR - 120), 0, Callable(arts, "register"))
	far.terrain = floor_hit
	world.add_child(far)
	await _frames(1)
	th.check("WA-AL09b: blade shown from the start (no fade-in), part at (20 f, -10)", far.part.pivot != null and far.part.pivot.modulate.a == 1.0 and far.part.pivot.position == Vector2(20, -10))
	th.check("WA-AL09b: probe range 100 px: a floor 164 px below the blade is not found", far.probe() == Vector2.INF)
	await _frames(40)
	th.check("no spot -> state 5, removed at 0.3 s without a fade", far.state == 5 or far.dead, str(far.state))
	await _frames(20)
	th.check("state 5 object removed", not is_instance_valid(far) or far.dead)
	var d9 := DaybreakArt.new()
	d9.setup_art(1, Callable(), Vector2(320, FLOOR - 30), 12, Callable(arts, "register"))
	d9.terrain = floor_hit
	world.add_child(d9)
	await _frames(1)
	var sp := d9.probe()
	th.check("WA-AL09b: probe finds the floor within 100 px, ahead and down", sp != Vector2.INF and sp.y >= FLOOR and sp.y < FLOOR + 5 and sp.distance_to(d9.blade()) <= 100.0, str(sp))
	th.check("variant 12: six slots", d9.count == 6)
	await _frames(40)
	th.check("WA-AL09c: red ghosts of the blade in states 1..3 (every 0.3 s)", _of(BraunerGhost).size() >= 1)
	th.check("WA-AL09b: four stable reads -> state 3, spots snapped onto the surface", d9.state >= 3 and d9.spots.all(func(s): return s.spot.y == FLOOR - 1), str(d9.spots.map(func(s): return s.spot)))
	await _frames(4)
	var streaks := world.get_children().filter(func(o): return o is DaybreakArt.DaybreakStreak)
	th.check("WA-AL09d: streak heads (one per slot, 1/30 s apart) with line trails", streaks.size() >= 1 and _of(LineTrail).size() >= 1, str(streaks.size()))
	if streaks.size() > 0:
		var st: DaybreakArt.DaybreakStreak = streaks[0]
		var end := st.from_pt + st.v0 * 0.5 + 0.5 * st.acc * 0.25
		th.check("streak lands on a spot at 0.5 s", d9.spots.any(func(s): return s.spot.distance_to(end) < 0.01))
	await _frames(40)
	th.check("WA-AL09e: markers spawned in state 4", _of(DaybreakMarker).size() >= 1 or d9.state == 5)
	await _frames(30)
	var units := _of(DaybreakSoldier)
	var classes := units.map(func(u): return u.cls)
	classes.sort()
	th.check("WA-AL09e: variant 12 summons the six classes, sub-variant 2", classes == [0, 1, 2, 3, 4, 5] and units.all(func(u): return u.sub == 2), str(classes))
	var pw := WeaponArts.art_power_of(9, atk.hand_power(0))
	th.check("sub-variant 2: power x 1.2", units.size() > 0 and units.all(func(u): return is_equal_approx(float((u.get_meta("snap") as Dictionary).power), float(int(pw * 1.2)))))
	for u in units:
		u.finish()
	await _frames(60)
	for o in _of(DaybreakShot):
		o.finish()
	await _frames(5)

func _unit(cls: int, at: Vector2, facing := 1, sub := 0) -> DaybreakSoldier:
	var u := DaybreakSoldier.new()
	u.setup_unit(facing, at, cls, sub, Callable())
	u.terrain = floor_hit
	u.spawner = Callable(arts, "register")
	arts.register(u)
	return u

# --- WA-AL09f..h
func _units() -> void:
	var u := _unit(2, Vector2(200, FLOOR - 50))
	await _frames(1)
	th.check("WA-AL09f: archer part at (0, -23), flipped for f > 0 (the art faces left)", u.part.pivot.position == Vector2(0, -23) and u.part.sprite.flip_h)
	await _frames(40)
	th.check("WA-AL09f: gravity 500 + floor snap: stands on the floor", u.position.y >= FLOOR - 1.5 and u.position.y < FLOOR, str(u.position))
	await _frames(10)
	var arrows := _of(DaybreakShot).filter(func(o): return o.kind == DaybreakShot.ARROW)
	th.check("WA-AL09g: one arrow at anim clock 0.65 s", arrows.size() == 1 and u.shots == 1, str(arrows.size()))
	if arrows.size() == 1:
		th.check("arrow from (19 f, -38), vx 500 f", absf(arrows[0].vel.x - 500.0) < 0.01, str(arrows[0].vel))
	await _frames(120)
	th.check("WA-AL09g: two arrows, then the 0.5 s fade", is_instance_valid(u) and u.shots == 2 and u.fading, "%d %s" % [u.shots, u.fading])
	await _frames(40)
	th.check("archer removed after the fade", not is_instance_valid(u) or u.dead)
	for o in _of(DaybreakShot):
		o.finish()
	# walker: palette row, part offset, walks, enemy contact ends it
	var w := _unit(1, Vector2(300, FLOOR - 1), -1, 2)
	await _frames(1)
	th.check("WA-AL09f: walker part at (4 f, -23), not flipped for f < 0", w.part.pivot.position == Vector2(-4, -23) and not w.part.sprite.flip_h)
	var wx := w.position.x
	await _frames(30)
	th.check("walker 48 px/s toward f", absf((wx - w.position.x) - 24.0) < 3.0, str(wx - w.position.x))
	_dummy(w.position + Vector2(-4, 0))
	await _frames(2)
	th.check("WA-AL09f: a unit ends (fade) on its first enemy contact", w.fading)
	_clear_dummies()
	await _frames(35)
	th.check("faded walker removed", not is_instance_valid(w) or w.dead)
	# walker front probe: the wall at x 880
	var w2 := _unit(0, Vector2(860, FLOOR - 1), 1)
	await _frames(40)
	th.check("WA-AL09f: the front probe (10 f, -16) at a wall ends the walker", w2.fading or w2.dead, str(w2.position))
	# wizard
	var z := _unit(4, Vector2(300, FLOOR - 1), 1)
	var tgt := _dummy(Vector2(500, FLOOR - 120))
	await _frames(92)
	var spells := _of(DaybreakShot).filter(func(o): return o.kind == DaybreakShot.SPELL)
	th.check("WA-AL09h: wizard casts two spells at 1.5 s", spells.size() == 2 and z.shots == 1, str(spells.size()))
	await _frames(70)
	if spells.size() > 0 and is_instance_valid(spells[0]):
		var sp: DaybreakShot = spells[0]
		th.check("spell homes toward the nearest enemy (450 px)", sp.target == tgt and sp.state >= 1 and sp.vel.length() > 0.0, "%s %s" % [sp.state, sp.vel])
	await _frames(100)
	th.check("spell ends on its first enemy (stop + fade) or flew on", tgt.got >= 1, str(tgt.got))
	th.check("WA-AL09h: wizard fades at 4 s after two casts", z.shots == 2 and (z.fading or z.dead))
	_clear_dummies()
	for o in _of(DaybreakShot):
		o.finish()
	await _frames(40)
	# witch
	var wi := _unit(5, Vector2(300, FLOOR - 1), 1)
	await _frames(185)
	var fires := _of(DaybreakShot).filter(func(o): return o.kind == DaybreakShot.FIRE)
	th.check("WA-AL09h: witch makes one fire at 3.0 s, at (0, -64)", fires.size() == 1 and fires[0].position.distance_to(wi.position + Vector2(0, -64)) < 1.0, str(fires.size()))
	await _frames(90)
	th.check("witch launches the fire at 4.46 s", fires.size() == 1 and is_instance_valid(fires[0]) and fires[0].state == 2 and fires[0].vel.x > 0.0)
	await _frames(20)
	th.check("fire puffs (p_x1dr00 anim 10, fade)", _of(ArtSparkle).any(func(s): return s.src_part == "boss_x1dr00" and s.fade))
	await _frames(130)
	th.check("witch: anim 12 for 2.1 s then the fade", wi.fading or wi.dead)
	for o in _of(DaybreakShot):
		o.finish()
	await _frames(40)

# --- arrow / spell contact rules
func _shots() -> void:
	var ar := DaybreakShot.new()
	ar.setup_shot(DaybreakShot.ARROW, 1, Vector2(300, FLOOR - 40), Callable())
	ar.terrain = floor_hit
	arts.register(ar)
	await _frames(2)
	_dummy(ar.position + Vector2(0, 20))
	await _frames(2)
	th.check("WA-AL09g: arrow stops on an enemy (state 2, hit off)", ar.state == 2 and not ar.hit_on and ar.vel == Vector2.ZERO)
	_clear_dummies()
	var ar2 := DaybreakShot.new()
	ar2.setup_shot(DaybreakShot.ARROW, 1, Vector2(300, FLOOR - 40), Callable())
	ar2.terrain = floor_hit
	arts.register(ar2)
	await _frames(2)
	_dummy(ar2.position + Vector2(4, 20), true)
	await _frames(2)
	th.check("arrow bounces off a guard region (-0.2 v, falls)", ar2.state == 1 and ar2.vel.x < 0.0 and absf(ar2.vel.x + 100.0) < 5.0, str(ar2.vel))
	_clear_dummies()
	await _frames(40)
	th.check("both arrows removed after 0.5 s", (not is_instance_valid(ar) or ar.dead) and (not is_instance_valid(ar2) or ar2.dead))
	var ar3 := DaybreakShot.new()
	ar3.setup_shot(DaybreakShot.ARROW, 1, Vector2(840, FLOOR - 40), Callable())
	ar3.terrain = floor_hit
	arts.register(ar3)
	await _frames(10)
	th.check("arrow hits the wall tile -> bounce", ar3.state == 1 or ar3.dead)
	await _frames(40)

# --- WA-AL19 / 19b
func _heavens() -> void:
	atk.set_hands(ItemDef.of(WB + 120), ItemDef.of(WB + 120))
	arts.commands.clear()
	p.mp = 100.0
	for w in [BelmontCommands.DOWN, BelmontCommands.DOWN | BelmontCommands.RIGHT, BelmontCommands.RIGHT, BelmontCommands.RIGHT | BelmontCommands.X]:
		arts.script_keys = w
		await physics_frame
	arts.script_keys = 0
	await _frames(1)
	var hs: Array = WeaponCasts.live(atk).filter(func(o): return o is HeavensSwordArt)
	th.check("WA-AL19: Heaven's Sword (row 0x13) pushes HeavensSwordArt", arts.art_row == 0x13 and hs.size() == 1, str(arts.art_row))
	if hs.is_empty():
		return
	var o: HeavensSwordArt = hs[0]
	th.check("aim = start + (172 f, 0)", o.aim == o.start + Vector2(172, 0), str(o.aim - o.start))
	th.check("re-hit 0.01 s in the snapshot", is_equal_approx(float((o.get_meta("snap") as Dictionary).rehit_time), 0.01))
	await _frames(20)
	th.check("leader loops back: behind the start x at 0.35 s", o.leader().pos.x < o.start.x - 20.0, str(o.leader().pos - o.start))
	th.check("children along the path (one per 0.02667 s)", o.blades.size() >= 10, str(o.blades.size()))
	th.check("children: palette chain, alpha 0xbb, additive", o.blades.size() > 1 and o.blades[1].part.pivot != null and is_equal_approx(o.blades[1].part.pivot.modulate.a, 0xbb / 255.0))
	th.check("no box before the strike", o.hit_rects().is_empty())
	await _frames(23)
	th.check("leader at start + (0, -64) after 0.7 s, about 26 children", o.leader().state >= 4 and o.leader().pos.distance_to(o.start + Vector2(0, -64)) < 0.5 and o.blades.size() >= 25 and o.blades.size() <= 28, "%s %d" % [o.leader().pos - o.start, o.blades.size()])
	var d := _dummy(o.aim + Vector2(-40, 30))
	await _frames(20)
	th.check("blades strike: boxes in flight (frame 5 box 0, 32 x 8)", o.blades.any(func(b): return b.state == 6) or o.blades.any(func(b): return b.state == 7))
	await _frames(15)
	th.check("blades pass through enemies (not stopped) and parked on the aim", o.blades.filter(func(b): return b.state == 7).all(func(b): return b.pos.distance_to(o.aim) < 0.01) and d.got >= 1 and not o.blades.any(func(b): return b.stopped), str(d.got))
	await _frames(10)
	var fl := _of(HeavensSwordFlare)
	th.check("WA-AL19b: finisher flare at the aim 0.6 s after the launch", fl.size() == 1 and fl[0].position == o.aim)
	if fl.size() == 1:
		var r: Array = fl[0].hit_rects()
		th.check("flare box: a horizontal line 8 px tall, up to 256 wide, shrinking", r.size() == 1 and (r[0] as Rect2).size.y == 8.0 and (r[0] as Rect2).size.x <= 256.0 and (r[0] as Rect2).size.x > 100.0, str(r))
	th.check("all blades fade (state 8) after the finisher step", o.blades.all(func(b): return b.state == 8 or b.done))
	await _frames(30)
	th.check("flare removed at 0.4 s, blades gone, object freed", _of(HeavensSwordFlare).is_empty() and (not is_instance_valid(o) or o.dead))
	_clear_dummies()
	# wall clip: a wall 100 px ahead
	var o2 := HeavensSwordArt.new()
	o2.setup_art(1, Callable(), Vector2(800, FLOOR - 30), floor_hit)
	th.check("aim wall-clipped to hit - 20", o2.aim.x == 800.0 + (880.0 - 800.0) - 20.0, str(o2.aim))
	o2.free()
	# guard stops a blade
	var o3 := HeavensSwordArt.new()
	o3.setup_art(1, Callable(), Vector2(300, FLOOR - 30), floor_hit)
	world.add_child(o3)
	await _frames(43)
	_dummy(o3.aim + Vector2(-60, 30), true)
	await _frames(25)
	o3.contacts(atk)
	th.check("a guard region stops the blades in flight (state 8, v x 0.1)", o3.blades.any(func(b): return b.stopped))
	_clear_dummies()
	await _frames(120)
	th.check("o3 freed", not is_instance_valid(o3) or o3.dead)

# --- every new object frees itself when its owner is removed
func _owner_removed() -> void:
	var owner_node := Node2D.new()
	world.add_child(owner_node)
	var pt := Callable(owner_node, "get_position")
	var made: Array = []
	var hs := HeavensSwordArt.new()
	hs.setup_art(1, pt, Vector2(100, 100), floor_hit)
	made.append(hs)
	var fl := HeavensSwordFlare.new()
	fl.setup_flare(1, pt, Vector2(100, 100), floor_hit)
	made.append(fl)
	for c in 6:
		var u := DaybreakSoldier.new()
		u.setup_unit(1, Vector2(100 + 40 * c, FLOOR - 1), c, 0, pt)
		made.append(u)
	for k in [DaybreakShot.ARROW, DaybreakShot.SPELL, DaybreakShot.FIRE]:
		var s := DaybreakShot.new()
		s.setup_shot(k, 1, Vector2(200, 300), pt)
		made.append(s)
	var m := DaybreakMarker.new()
	m.setup_marker(Vector2(100, FLOOR - 1), 1, pt)
	made.append(m)
	for o in made:
		world.add_child(o)
	await _frames(3)
	owner_node.queue_free()
	await _frames(3)
	th.check("WA-AL09 / 19: units, shots, marker, Heaven's Sword and flare free themselves when the owner is removed", made.all(func(o): return not is_instance_valid(o) or o.dead))
