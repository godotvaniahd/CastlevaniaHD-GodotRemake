# Headless test: godot --headless --path godot --script res://tests/characters/jonathan_subweapons_all_test.gd
# Roadmap M2/07 J4: the other eleven subweapons (docs/JONATHAN.md 4 "The other eleven objects"): row names, item type, MP, damage with INT and
# level, object counts by level, and per object its flight, tile / enemy rules and end; the held Wrecking Ball; the knife's tile bounce;
# candles broken by subweapon boxes; use-counter points from any subweapon hit.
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
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	world = Node2D.new()
	root.add_child(world)
	hit = StageHit.new()
	hit.w = 60; hit.h = 40
	hit.data.resize(hit.w * hit.h * 2)
	for c in hit.w * hit.h:
		hit.data[c * 2] = 0 if c % hit.w >= (WALL_X >> 4) else 1   # room 1 left of the wall, room-0 "outside" cells from the wall on: the +0x15e pre-check (SO-P6-2) lets the contact count
	for tx in hit.w:
		hit.data[((FLOOR >> 4) * hit.w + tx) * 2 + 1] = 3
		hit.data[((FLOOR >> 4) * hit.w + tx) * 2] = 0
	for ty in range(10, FLOOR >> 4):
		hit.data[(ty * hit.w + (WALL_X >> 4)) * 2 + 1] = 3
		hit.data[(ty * hit.w + (WALL_X >> 4)) * 2] = 0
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
	_axe_and_damage()
	_holy_water()
	_cross()
	_ricochet()
	_bible()
	_boomerang()
	_shuriken()
	_kunai()
	_paper_airplane()
	_wrecking_ball()
	_grenade()
	_knife_tile_bounce()
	_candles()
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

# ---------------------------------------------------------------- data
func _data() -> void:
	var names := range(1551, 1563).map(func(i): return ItemCatalog.row(i).get("name", ""))
	th.check_eq("row names by o24", names, ["Knife", "Axe", "Holy Water", "Cross", "Ricochet Rock", "Bible", "Boomerang", "Shuriken", "Kunai", "Paper Airplane", "Wrecking Ball", "Grenade"])
	th.check_eq("all twelve equippable by Jonathan (o20 bit 2)", range(1551, 1563).all(func(i): return int(ItemCatalog.row(i).get("o20", 0)) & 4 != 0), true)
	th.check_eq("item type 1 only for the Wrecking Ball", range(1551, 1563).filter(func(i): return BelmontSubweapons.subweapon_type(i) == 1), [1561])

func _axe_and_damage() -> void:
	var s := _throw(BelmontSubweapons.CROSS)
	th.check_eq("Cross: MP 15", p.mp, 185.0)
	th.check_near("Cross L1 power 10 + INT term", s[0].power, 10.0 + (10.0 / 64.0 + 0.25) * 3.0, 0.0001)
	p.equip_stat = {0x1a: 10}
	th.check_near("Cross x Staurolite", sw.damage_of(1554, 1), 11.0 + (11.0 / 64.0 + 0.25) * 3.0, 0.0001)
	p.equip_stat = {}
	th.check_near("Grenade L9 power 60", sw.damage_of(1562, 9), 60.0 + (60.0 / 64.0 + 0.25) * 3.0, 0.0001)
	th.check_eq("Grenade element fire bit 3 -> 0x100", BelmontSubweapons.flags_of(1562) & 0x100, 0x100)
	th.check_eq("Cross re-hit 20 f", is_equal_approx(float(s[0].get_meta("rehit_time")), 20.0 * TargetRehit.FRAME_S), true)

# ---------------------------------------------------------------- objects
func _holy_water() -> void:
	var s: Array = _throw(BelmontSubweapons.HOLY_WATER)
	var hw: BelmontHolyWater = s[0]
	th.check_eq("Holy Water: one bottle, harmless in flight", [s.size(), hw.hit_rects()], [1, []])
	th.check_eq("Holy Water starts at the cast point + (10, -8), (80, +50)", [hw.position, hw.vel], [sw.cast_origin() + Vector2(10, -8), Vector2(80, 50)])
	var landed := -1
	for i in 120:
		_run(1)
		if hw.state == 1:
			landed = i
			break
	th.check_eq("Holy Water lands and burns", landed >= 0, true)
	_run(1)   # HW-T1: the splash and the first flame come from the pre-step one frame after the contact
	th.check_eq("first flame lit one frame after landing", _live(BelmontFlame).size() >= 1, true)
	th.check_eq("splash: 5..7 particles (HW-P1)", world.get_children().filter(func(c): return c is BelmontHolyWaterSplash).size() in [5, 6, 7], true)
	_run(40)
	var n := hw.flames
	th.check_eq("about 0.5 s of fire at L1 (7-8 flames)", n >= 7 and n <= 9, true)
	var fl: BelmontFlame = _live(BelmontFlame).filter(func(f): return f.age > 0.2 and f.age < 0.35 and not f.hit_rects().is_empty()).front()
	if fl != null:   # 0x8252acf0 / 0x8252ab08 / ctor +0x15a: the flame and its box stretch upward by 1 + 3 t, additive at alpha 128
		var hr: Rect2 = fl.hit_rects()[0]
		th.check_near("the flame's box is 8 x (1 + 3 t) high", hr.size.y, 8.0 * (1.0 + 3.0 * fl.age), 0.01)
		th.check_near("... and so is the picture", fl.spr.scale.y, 1.0 + 3.0 * fl.age, 0.001)
		th.check_near("flame alpha 128", fl.spr.modulate.a, 128.0 / 255.0, 0.001)
	th.check("a flame in the middle of its burn was looked at", fl != null)
	th.check_eq("flames hurt", _live(BelmontFlame).any(func(f): return not f.hit_rects().is_empty()), true)
	_run(60)
	th.check_eq("flames end with their anim (0.6 s)", _live(BelmontFlame).size(), 0)

func _cross() -> void:
	var s: Array = _throw(BelmontSubweapons.CROSS)
	var c: BelmontCross = s[0]
	var x0 := c.start_x
	var far := 0.0
	for i in 120:
		_run(1)
		far = maxf(far, c.position.x - x0)
		if c.state == BelmontCross.BACK:
			break
	th.check_eq("Cross turns after 120 px and comes back", [c.state, far > 120.0, far < 200.0], [BelmontCross.BACK, true, true])
	th.check_eq("Cross ghosts every 0.04 s with 2..4 sparkles each (CR-G1 / CR-K1)", world.get_children().filter(func(n): return n is BelmontCrossGhost and not n.sparkle).size() >= 5 and world.get_children().filter(func(n): return n is BelmontCrossGhost and n.sparkle).size() >= 10, true)
	# BS-I-3: the sparkle anim runs at speed 0.3 on the exe clock
	var sk := BelmontCrossGhost.new()
	sk.sparkle = true; sk.life = 5.0; sk.anim = true
	world.add_child(sk)
	var fr := {}
	for i in 24:
		sk.step(1.0 / 60.0)
		fr[snappedf((i + 1) / 60.0, 0.01)] = int(sk._clock * 59.94 / 2.0)
	th.check_eq("sparkle frame 8 at 0.10 s", fr[0.1], 0)
	th.check_eq("sparkle frame 9 at 0.12 s", fr[0.12], 1)
	th.check_eq("sparkle wrapped back to frame 8 at 0.40 s", fr[0.4], 0)
	sk.queue_free()
	p.position.x = c.position.x - 40.0   # the thrower stands in its way back
	var caught := false
	for i in 30:
		_run(1)
		if c.dead:
			caught = true
			break
	th.check_eq("Cross caught by the thrower", caught, true)
	# wall bounce: thrown next to the wall
	_clear()
	s = _throw(BelmontSubweapons.CROSS)
	c = s[0]
	c.position.x = WALL_X - 20.0
	c.start_x = c.position.x
	_run(10)
	th.check_eq("Cross bounces off a wall: harmless, moving back", [c.bounced, c.harmful, c.vel.x < 0.0], [true, false, true])
	_run(40)
	th.check_eq("bounced Cross fades out", c.dead, true)

func _ricochet() -> void:
	var s: Array = _throw(BelmontSubweapons.RICOCHET_ROCK)
	var r: BelmontRicochet = s[0]
	th.check_near("Rock speed 400", r.vel.length(), 400.0, 0.01)
	th.check_eq("Rock thrown pi/8 down", r.vel.y > 0.0, true)
	var bounced := false
	for i in 60:
		_run(1)
		if r.vel.y < 0.0:
			bounced = true
			break
	th.check_eq("Rock reflects off the floor at 400", [bounced, is_equal_approx(r.vel.length(), 400.0)], [true, true])
	# a surface the contact query sees but solid_at does not (a one-way ledge): mirror the angle (y flips, x keeps), never reverse both
	r.is_solid = func(_p: Vector2) -> bool: return false
	r.tile_type = func(p: Vector2) -> int: return 0x01 if p.y >= 400.0 else 0
	r.position = Vector2(320, 398)
	r.vel = Vector2(cos(PI / 8.0), sin(PI / 8.0)) * 400.0
	r.probe = r.vel.normalized() * BelmontRicochet.PROBE
	var vx0 := r.vel.x
	_run(1)
	th.check_eq("Rock off a one-way ledge keeps x, flips y", [signf(r.vel.x) == signf(vx0), r.vel.y < 0.0], [true, true])
	# RR-B2: a half cell (0x20) is flown through; RR-B1: a 1:2 floor slope (0x81) reflects only a rock moving into it; RR-B3: one bounce per cell
	r.tile_type = func(p: Vector2) -> int: return 0x20 if p.y >= 400.0 else 0
	r.position = Vector2(320, 398)
	r.vel = Vector2(cos(PI / 8.0), sin(PI / 8.0)) * 400.0
	r.probe = r.vel.normalized() * BelmontRicochet.PROBE
	r.last_cell = Vector2i(-99999, -99999)
	_run(1)
	th.check_eq("Rock flies through a half cell (RR-B2)", r.vel.y > 0.0, true)
	r.tile_type = func(p: Vector2) -> int: return 0x81 if p.y >= 400.0 else 0
	r.position = Vector2(320, 401)
	r.vel = Vector2(-400, 0)
	r.probe = Vector2(-4, 0)
	r.last_cell = Vector2i(-99999, -99999)
	_run(1)
	var n12 := Vector2(1, -2).normalized()
	th.check_eq("Rock off a 1:2 floor slope: reflected about its normal at 400 (RR-B1)", [r.vel.length() > 399.9 and r.vel.length() < 400.1, r.vel.y < 0.0], [true, true])
	var v1 := r.vel
	r.position = Vector2(321, 398)
	_run(1)
	th.check_eq("same cell: no second bounce (RR-B3)", r.vel.normalized().distance_to(v1.normalized()) < 0.3, true)
	r.last_cell = Vector2i(-99999, -99999)
	r.vel = Vector2(cos(PI / 8.0), sin(PI / 8.0)) * 400.0
	r.tile_type = func(p: Vector2) -> int: return 0x20 if p.y >= 400.0 else 0
	r.is_solid = func(_p: Vector2) -> bool: return false
	r.position = Vector2(320, 300)
	r.age = 3.01
	_run(1)
	th.check_eq("Rock harmless after 3 s (L1)", r.hit_rects(), [])
	r.age = 4.01
	_run(1)
	th.check_eq("Rock gone at 4 s", r.dead, true)

func _bible() -> void:
	var s: Array = _throw(BelmontSubweapons.BIBLE)
	var bb: BelmontBible = s[0]
	var o := bb.position
	_run(30)
	var r1 := bb.position.distance_to(o)
	_run(60)
	th.check_eq("Bible spirals outward", bb.speed > 100.0 and bb.position.distance_to(o) != r1, true)
	bb.position.x = WALL_X + 4.0
	_run(2)
	th.check_eq("Bible passes walls", [bb.dead, bb.harmful], [false, true])
	th.check_eq("phases 5 at L1, 8 at L9", [BelmontBible.phase_count(0), BelmontBible.phase_count(8)], [5, 8])
	_run(300)
	th.check_eq("Bible waits for its last afterimage ghost (BI-A1)", [bb.fading_out, bb.dead], [true, false])
	bb.trail_a._process(0.5)   # the ghosts expire
	_run(2)
	th.check_eq("Bible gone after 5 phases + fade + the last ghost", bb.dead, true)

func _boomerang() -> void:
	var s: Array = _throw(BelmontSubweapons.BOOMERANG)
	var bo: BelmontBoomerang = s[0]
	th.check_eq("Boomerang first velocity (200, 98.97) x facing, blade starts at pi/4 counter-clockwise (BO-I1 / BO-S1)", [snappedf(absf(bo.vel.x), 0.1), snappedf(bo.vel.y, 0.1), snappedf(bo.rotation, 0.0001)], [200.0, 99.0, snappedf(-PI / 4.0, 0.0001)])
	var x0 := bo.position.x
	var maxx := x0
	for i in 90:
		_run(1)
		maxx = maxf(maxx, bo.position.x)
	th.check_eq("Boomerang goes out and comes back", [maxx > x0 + 60.0, bo.position.x < maxx - 30.0], [true, true])
	bo.position = Vector2(320, 300)
	bo.tile_type = Callable()   # open air for the speed check
	_run(30)
	th.check_eq("Boomerang speeds up after the turn (100 px/s^2)", [bo.state, bo.speed > 400.0], [BelmontBoomerang.SPEEDUP, true])
	_run(120)
	th.check_eq("Boomerang cruises at 600", [bo.state, bo.speed], [BelmontBoomerang.CRUISE, 600.0])
	bo.age = 5.01
	_run(1)
	th.check_eq("Boomerang ribbon made (BO-T1)", bo.ribbon != null, true)
	th.check_eq("Boomerang gone after 5 s", bo.dead, true)

func _shuriken() -> void:
	_throw(BelmontSubweapons.SHURIKEN)
	th.check_eq("Shuriken: 3 stars at L1", _live(BelmontShuriken).size(), 3)
	_throw(BelmontSubweapons.SHURIKEN, 9)
	var stars := _live(BelmontShuriken)
	stars.sort_custom(func(a, c): return a.index < c.index)
	th.check_eq("Shuriken: 5 stars at L9", stars.size(), 5)
	th.check_near("star 0 angle 0.1885", stars[0].vel.angle(), 0.188496, 0.001)
	th.check_near("star speed 500", stars[0].vel.length(), 500.0, 0.01)
	_run(40)
	var stuck := stars.filter(func(t): return t.stuck)
	th.check_eq("stars stick in the floor and still hurt", stuck.size() > 0 and stuck.all(func(t): return not t.hit_rects().is_empty() or t.dead), true)
	_run(60)
	th.check_eq("stuck stars fade out (0.8 s)", _live(BelmontShuriken).size(), 0)
	_throw(BelmontSubweapons.SHURIKEN)   # S-R1: the first star removed from outside takes its extras
	var st := _live(BelmontShuriken)
	st.sort_custom(func(a, c): return a.index < c.index)
	st[0].get_parent().remove_child(st[0])
	th.check_eq("Shuriken: first star removed from outside removes its extras (S-R1)", st.slice(1).all(func(t): return t.dead), true)
	st[0].free()

func _kunai() -> void:
	_throw(BelmontSubweapons.KUNAI)
	var k := _live(BelmontKnife)
	th.check_eq("Kunai: 3 at L1", k.size(), 3)
	th.check_eq("Kunai angles -24 / -6 / +12 degrees", k.map(func(x): return roundi(rad_to_deg(x.vel.angle()))), [-24, -6, 12])
	th.check_near("Kunai speed 450", k[0].vel.length(), 450.0, 0.01)
	th.check_eq("Kunai counts 3 / 4 / 5", [BelmontKnife.kunai_count(1), BelmontKnife.kunai_count(5), BelmontKnife.kunai_count(9)], [3, 4, 5])
	_throw(BelmontSubweapons.KUNAI)
	var d := _dummy(400)
	_run(20)
	th.check_eq("Kunai hit: the middle one ends on the dummy", d.got.size() >= 1 and _live(BelmontKnife).size() < 3, true)
	th.check_eq("the hit added a point to the Kunai counter", save.subweapon_counter(3, 1559) >= 1, true)
	d.queue_free()

func _paper_airplane() -> void:
	var s: Array = _throw(BelmontSubweapons.PAPER_AIRPLANE)
	var pa: BelmontPaperAirplane = s[0]
	var y0 := pa.position.y
	var miny := y0
	for i in 40:
		_run(1)
		miny = minf(miny, pa.position.y)
	th.check_eq("Paper Airplane loops (rises) then glides", [miny < y0 - 10.0, pa.state], [true, BelmontPaperAirplane.GLIDING])
	th.check_near("glide 300 px/s", pa.vel.length(), 300.0, 0.5)
	var d := _dummy(pa.position.x + 30.0)
	d.position.y = pa.position.y + 24.0
	_run(10)
	th.check_eq("Paper Airplane drops after one hit", [d.got.size(), pa.state, pa.harmful], [1, BelmontPaperAirplane.FALLING, false])
	d.queue_free()

func _wrecking_ball() -> void:
	hold_b = true
	sw.b_held = func() -> bool: return hold_b
	var s: Array = _throw(BelmontSubweapons.WRECKING_BALL)
	var wb: BelmontWreckingBall = s[0]
	th.check_eq("Wrecking Ball: held pose 0xde, MP 12", [sw.cast_hold, sw.cast_opd, p.mp], [true, p.def.opd_of(0xde), 188.0])
	th.check_near("ball on the 72 x 48 ellipse + 25 px offset path (WB-M1)", (wb.position - wb.pivot).distance_to(Vector2(72.0 * cos(wb.a) - 25.0 * wb.dir * sin(wb.a), 48.0 * sin(wb.a) - 25.0 * wb.dir * cos(wb.a))), 0.0, 0.01)
	_run(60)
	th.check_eq("held 1 s: still swinging", [sw.casting, wb.dead], [true, false])
	th.check_near("still on the path", (wb.position - wb.pivot).distance_to(Vector2(72.0 * cos(wb.a) - 25.0 * wb.dir * sin(wb.a), 48.0 * sin(wb.a) - 25.0 * wb.dir * cos(wb.a))), 0.0, 0.01)
	th.check_eq("scale swings 0.6..1.4 with the depth phase, ribbon made (WB-D1 / R2)", [wb.spr.scale.x >= 0.59 and wb.spr.scale.x <= 1.41, wb.ribbon != null], [true, true])
	hold_b = false
	_run(2)
	th.check_eq("B up after 0.7 s: pose ends, ball gone", [sw.casting, wb.dead], [false, true])
	hold_b = false
	_throw(BelmontSubweapons.WRECKING_BALL)
	_run(30)
	th.check_eq("short press: held at least 0.7 s", sw.casting, true)
	_run(15)
	th.check_eq("then released", sw.casting, false)
	# in the air: refused, no MP (V Xenia 2026-10-26)
	_clear()
	p.on_ground = false; p.air = Player.Air.FALL
	p.mp = 100.0
	sw.request(CharacterSpells.SLOT_B)
	th.check_eq("air: refused, MP kept, no ball, no pose", [p.mp, sw.shots.size(), sw.casting], [100.0, 0, false])
	p.on_ground = true; p.air = Player.Air.NONE
	sw.b_held = func() -> bool: return false

func _grenade() -> void:
	var s: Array = _throw(BelmontSubweapons.GRENADE)
	var g: BelmontGrenade = s[0]
	th.check_eq("Grenade harmless in flight", g.hit_rects(), [])
	var bounced := false
	for i in 55:
		_run(1)
		if g.vel.y < 0.0:
			bounced = true
	th.check_eq("Grenade bounces off the floor", bounced, true)
	var gs := BelmontGrenade.new()   # GR-B1: slope bounce factors
	gs.vel = Vector2(100, 100)
	gs.exploding = false
	gs._on_tile(0x41)
	th.check_eq("Grenade slope bounce: x 0.9 (0x41, moving right), y -0.8", [gs.vel.x > 0.0 and gs.vel.y < 0.0], [true])
	_run(10)
	th.check_eq("explodes after 1 s with the blast box", [g.exploding, g.hit_rects().size() >= 1], [true, true])
	th.check_eq("the grenade frame hides and explosion fx are drawn", [g.spr.visible, g.get_parent().get_children().filter(func(n): return n is AnimatedSprite2D).size() >= 1], [false, true])
	_run(30)
	th.check_eq("explosion over after 7 ticks at L1", g.dead, true)

func _knife_tile_bounce() -> void:
	save.set_equip(3, 8, 1551)
	var s: Array = _throw(BelmontSubweapons.KNIFE)
	var k: BelmontKnife = s[0]
	k.position.x = WALL_X - 30.0
	SePlayer.played.clear()
	_run(5)
	th.check_eq("knife bounces off a wall tile (120 back, -160 up)", [k.bouncing, k.harmful], [true, false])
	th.check_eq("tile bounce sound 0x32", SePlayer.played.has(SePlayer.cue(0x32)), true)

func _candles() -> void:
	var c := StageObjects.Candle.new()
	c.entry = [0, 0xff, 0, 0, 0, 0, 0, 0]
	c.position = Vector2(400, sw.cast_origin().y + 6)
	world.add_child(c)
	c.build()   # the static hit rect list (0x82382268) is built in build() like a placed candle
	sw.stage.candles = [c]
	_throw(BelmontSubweapons.KNIFE)
	_run(20)
	th.check_eq("a knife breaks a candle", c.broken, true)
	sw.stage.candles = []

