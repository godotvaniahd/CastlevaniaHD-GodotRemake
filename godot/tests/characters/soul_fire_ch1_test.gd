# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/soul_fire_ch1_test.gd
# Chapter 1 bullet souls built 2026-10-23 (roadmap M1/13, docs/SOULS.md): Amalaric Sniper archers, Fleaman, Spittle Bone, Une;
# the target re-hit list (key = slot kind, time = o2e / 59.94), bone/axe pass through, Merman 4 shots at every level;
# the B cast state (shot on the 12th update, refusal while casting, anims, cuts) and the Gergoth beam (charge, fire, width, length, hits).
extends SceneTree
var th := TestHarness.new(self)


class RehitStub extends RefCounted:
	var rehit_list := {}

class Dummy extends Node2D:
	var hp := 1.0e6
	var removed := false
	var got: Array = []
	var times: Array = []
	var t := 0.0
	var size := Vector2(16, 40)
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-size.x * 0.5, -size.y), size)]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		times.append(t)
		return power

var world: Node2D
var pl: TestPlayerStub
var atk: SomaSoulAttack
var dummy: Dummy

func _setup(id: int, level: int, dummy_at: Vector2, dummy_size := Vector2(16, 40), facing := 1) -> void:
	world = Node2D.new()
	root.add_child(world)
	pl = TestPlayerStub.new()
	pl.position = Vector2(100, 200)
	pl.facing = facing
	world.add_child(pl)
	dummy = Dummy.new()
	dummy.position = dummy_at
	dummy.size = dummy_size
	world.add_child(dummy)
	atk = SomaSoulAttack.new()
	world.add_child(atk)
	atk.setup(pl, world, [dummy], null)
	atk.souls.bullet = [id, 0, 0, 0]
	atk.souls.absorbed[id] = level

func _run(frames: int, each: Callable = Callable()) -> void:
	for f in frames:
		for s in atk.shots.duplicate():
			if is_instance_valid(s) and not s.dead:
				s._physics_process(1.0 / 60.0)
		atk._physics_process(1.0 / 60.0)
		dummy.t += 1.0 / 60.0
		if each.is_valid():
			each.call(f)

# Cast state: the shot is pushed on the 12th update after the request (state time >= 0.1835169 s, 0x830a18d0).
func _push_wait() -> void:
	_run(12)

func _of(cls) -> Array:
	return atk.shots.filter(func(s): return is_instance_valid(s) and is_instance_of(s, cls))

func _done() -> void:
	world.free()

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = ProjectSettings.globalize_path("res://assets/json")
	# Inspect damaging objects after their actual spawn callback, including children.
	for sample: Array in [[14, 0x80020902, 400.0], [22, 0x8002002a, 300.0], [23, 0x80020082, 300.0],
			[25, 0x80000102, 150.0], [27, 0x80000042, 0.0], [46, 0x80000042, 100.0], [49, 0x80000202, 100.0]]:
		var id: int = sample[0]
		_setup(id, 1, Vector2(700, 200))
		atk.cast_pending = {"id": id, "slot": 0}
		var source: Node2D = atk._push()[0]
		if id == 23:
			source._fire()
		elif id == 25:
			source._emit()
		elif id == 49:
			source.step(1.0 / 60.0)
		var contact: Node2D = atk.shots.back()
		th.check_eq("soul contact %d" % id, [contact.get_meta("hit_flags", 0), contact.get_meta("knock_speed", 0.0)], sample.slice(1))
		_done()
	# Re-hit time and clamp (0x82533c60, 0x8224e4e8)
	th.check("rehit Skeleton = 25 frames", absf(SomaSouls.rehit_time(38) - 25.0 * 0.01668335) < 1e-6, str(SomaSouls.rehit_time(38)))
	th.check("rehit Merman = 1 frame, Sniper 15, Spittle 32", absf(SomaSouls.rehit_time(49) - 0.01668335) < 1e-6 and absf(SomaSouls.rehit_time(23) - 15.0 * 0.01668335) < 1e-6 and absf(SomaSouls.rehit_time(25) - 32.0 * 0.01668335) < 1e-6)
	th.check("rehit clamp", SomaSouls.rehit_clamp(-1.0) == 0.25 and SomaSouls.rehit_clamp(0.5) == 0.5 and SomaSouls.rehit_clamp(3.0) == 2.0 and SomaSouls.rehit_clamp(2.0) == 0.25)
	th.check("sniper count by type", SomaSoulSniper.count_for(3) == 1 and SomaSoulSniper.count_for(4) == 2 and SomaSoulSniper.count_for(7) == 2 and SomaSoulSniper.count_for(8) == 3)

	# Amalaric Sniper (23): MP 12, archers behind Soma, one horizontal arrow each, arrow knocked away on its hit
	for lv in [1, 5, 9]:
		_setup(23, lv, Vector2(400, 200))
		var ok := atk.request(SomaSouls.SLOT_B)
		_push_wait()
		var archers := _of(SomaSoulSniper)
		var want: int = 1 if lv < 5 else (2 if lv < 9 else 3)
		var cast := atk.cast_origin()
		var xs := archers.map(func(a): return a.position.x - cast.x)
		th.check("Sniper L%d: %d archers, 12 MP" % [lv, want], ok and pl.mp == 88.0 and archers.size() == want, str(xs))
		if lv == 9:
			th.check("Sniper archers at -56 / -71 / -86 px", xs == [-56.0, -71.0, -86.0], str(xs))
		var arrows: Array = []
		var arrow_y := []
		_run(240, func(_f):
			for a in archers:
				if is_instance_valid(a) and a.last_arrow != null and not arrows.has(a.last_arrow):
					arrows.append(a.last_arrow)
					arrow_y.append(a.last_arrow.position - a.position))
		th.check("Sniper L%d: %d arrows at archer + (30, -32)" % [lv, want], arrows.size() == want and arrow_y.all(func(v): return v == Vector2(30, -32)), str(arrow_y))
		var dmg := atk.souls.soul_damage(23, atk.intel())
		th.check("Sniper L%d: dummy hit once per 0.25 s window, damage = soul damage" % lv, dummy.got.size() >= 1 and absf(dummy.got[0] - dmg) < 1e-4, str(dummy.got))
		if lv == 1:
			th.check("Sniper arrow knocked away (harmless) after its hit", arrows.size() == 1 and (not is_instance_valid(arrows[0]) or not arrows[0].harmful))
		_done()
	# arrow flies 600 px/s horizontally
	var ar := SomaSoulSniper.Arrow.new()
	ar.dir = Vector2(-1, 0)
	ar.position = Vector2(500, 100)
	ar.step(1.0 / 60.0)
	var p0 := ar.position
	ar.step(1.0 / 60.0)
	th.check("Sniper arrow: still on the first frame, then -600 px/s, y fixed", p0 == Vector2(500, 100) and absf(ar.position.x - 490.0) < 1e-3 and ar.position.y == 100.0, str(ar.position))
	ar.free()

	# Fleaman (46): one flea, MP 12, forward hop, harmless after 3 s, gone after the burn
	_setup(46, 1, Vector2(150, 200), Vector2(400, 200))
	var okf := atk.request(SomaSouls.SLOT_B)
	_push_wait()
	var fleas := _of(SomaSoulFleaman)
	th.check("Fleaman: one flea, 12 MP", okf and pl.mp == 88.0 and fleas.size() == 1)
	var fl: SomaSoulFleaman = fleas[0]
	var cast2 := atk.cast_origin()
	th.check("Fleaman: spawn cast + (10, -20), vx 84..144, vy -80..-60", fl.position == cast2 + Vector2(10, -20) and fl.vel.x >= 84.0 and fl.vel.x <= 144.0 and fl.vel.y >= -80.0 and fl.vel.y <= -60.0, str(fl.vel))
	fl.is_solid = func(p): return p.y >= 220.0
	var hops := [0]
	var harm_at := [-1.0]
	_run(185, func(f):
		if is_instance_valid(fl) and not fl.harmful and harm_at[0] < 0.0:
			harm_at[0] = (f + 1) / 60.0)
	th.check("Fleaman: harmless after 3.0 s", harm_at[0] >= 2.99 and harm_at[0] < 3.05, str(harm_at[0]))
	th.check("Fleaman: passes through and re-hits (0.5 s list)", dummy.got.size() >= 2 and dummy.times.size() >= 2 and dummy.times[1] - dummy.times[0] >= 0.49, str(dummy.times))
	th.check("Fleaman: damage = soul damage", absf(dummy.got[0] - atk.souls.soul_damage(46, atk.intel())) < 1e-4)
	_run(80)
	th.check("Fleaman: removed after the burn fade (64 frames)", not is_instance_valid(fl) or fl.dead)
	_done()

	# Spittle Bone (25): skull circles 0.588 s, flames every 0.02 s, flame life 1.6..2.0 (+0.1/level), harmful 80 %
	_setup(25, 1, Vector2(100, 190), Vector2(120, 80))
	var oks := atk.request(SomaSouls.SLOT_B)
	_push_wait()
	var skull: SomaSoulSpittle = _of(SomaSoulSpittle)[0]
	th.check("Spittle Bone: skull, 12 MP", oks and pl.mp == 88.0 and skull != null)
	var c3 := atk.cast_origin()
	th.check("Spittle Bone: skull starts at cast + (25 sin 0, -14)", skull.position == c3 + Vector2(0, -14), str(skull.position - c3))
	var life_f := [0]
	_run(60, func(f):
		if is_instance_valid(skull) and not skull.dead:
			life_f[0] = f + 1)
	var flames := _of(SomaSoulSpittle.Flame)
	th.check("Spittle Bone: skull lives 0.588 s (35 frames)", life_f[0] >= 34 and life_f[0] <= 36, str(life_f[0]))
	th.check("Spittle Bone: ~17 flames, life 1.6..2.0", flames.size() >= 15 and flames.size() <= 18 and flames.all(func(x): return x.life >= 1.6 and x.life <= 2.0), str(flames.size()))
	th.check("Spittle Bone: flame speed 30 px/s", flames.all(func(x): return absf(x.vel.length() - 30.0) < 1e-3))
	th.check("Spittle Bone: flames hit (shared 0.534 s list)", dummy.got.size() >= 1 and absf(dummy.got[0] - atk.souls.soul_damage(25, atk.intel())) < 1e-4, str(dummy.times))
	var ok_gap := true
	for i in range(1, dummy.times.size()):
		if dummy.times[i] - dummy.times[i - 1] < 32.0 * 0.01668335 - 1e-3:
			ok_gap = false
	th.check("Spittle Bone: hits at least 0.534 s apart", ok_gap, str(dummy.times))
	_done()

	# Une (27): MP 5, thrown (100, 100), lands, sprouts 20 ticks, harmful, lives 3.0 s (L1) / 5.0 s (L9); type 4 throws at 140
	for lv in [1, 5, 9]:
		_setup(27, lv, Vector2(160, 240), Vector2(40, 40))
		var oku := atk.request(SomaSouls.SLOT_B)
		_push_wait()
		var une: SomaSoulUne = _of(SomaSoulUne)[0]
		th.check("Une L%d: 5 MP, v = (%d, 100)" % [lv, 140 if lv == 5 else 100], oku and pl.mp == 95.0 and une.vel == Vector2(140.0 if lv == 5 else 100.0, 100.0), str(une.vel))
		une.is_solid = func(p): return p.y >= 240.0
		var land := [-1]
		var harm := [-1]
		var gone := [-1]
		_run(420, func(f):
			if land[0] < 0 and une.state >= 1: land[0] = f
			if harm[0] < 0 and une.harmful: harm[0] = f
			if gone[0] < 0 and une.dead: gone[0] = f)
		th.check("Une L%d: harmless in flight, harmful 20 ticks after landing" % lv, land[0] > 0 and harm[0] - land[0] >= 19 and harm[0] - land[0] <= 21, "%d %d" % [land[0], harm[0]])
		var want_life: float = 3.0 + 0.25 * (lv - 1)
		th.check("Une L%d: lives %.2f s after sprouting" % [lv, want_life], absf((gone[0] - harm[0]) / 60.0 - want_life) < 0.04, str((gone[0] - harm[0]) / 60.0))
		th.check("Une L%d: bites the dummy" % lv, dummy.got.size() >= 1)
		_done()

	# Skeleton bone passes through and re-hits after 0.417 s; two bones from the same slot share the entry
	_setup(38, 1, Vector2(130, 200), Vector2(200, 200))
	atk.request(SomaSouls.SLOT_B)
	_push_wait()
	var bone: SomaSoulShot = _of(SomaSoulShot)[0]
	# SO-P5-7: tier boxes as turned quads (level 9 = tier 2: -15..-3 and 5..17 thrown left)
	var sb := SomaSoulShot.new()
	sb.setup_soul(9, -1, 1.0)
	sb.position = Vector2(100, 100)
	var qs := sb.shapes()
	var xs0: Rect2 = (qs[0] as HitQuad).bounds()
	var xs1: Rect2 = (qs[1] as HitQuad).bounds()
	th.check("SO-P5-7 tier 2 thrown left: quads x -15..-3 and 5..17, 12 tall", absf(xs0.position.x - 85.0) < 0.01 and absf(xs0.end.x - 97.0) < 0.01 and absf(xs1.position.x - 105.0) < 0.01 and absf(xs1.end.x - 117.0) < 0.01 and absf(xs0.size.y - 12.0) < 0.01, str([xs0, xs1]))
	sb.facing = 1
	qs = sb.shapes()
	th.check("SO-P5-7 thrown right mirrors in x (3..15, -17..-5)", absf((qs[0] as HitQuad).bounds().position.x - 103.0) < 0.01 and absf((qs[1] as HitQuad).bounds().end.x - 95.0) < 0.01)
	sb.angle = PI / 2.0
	qs = sb.shapes()
	var q0: Rect2 = (qs[0] as HitQuad).bounds()
	th.check("SO-P5-7 angle pi/2: the quads lie along y", q0.size.x < 12.01 and absf(q0.size.y - 12.0) < 0.01 and absf((qs[1] as HitQuad).bounds().end.y - 95.0) < 0.01, str([q0, (qs[1] as HitQuad).bounds()]))
	sb.free()
	var t0 := SomaSoulShot.new()
	t0.setup_soul(1, -1, 1.0)
	th.check("SO-P5-7 tier 0 boxes 4 x 4 at -6 and 2", (t0.shapes()[0] as HitQuad).bounds().size == Vector2(4, 4) and absf((t0.shapes()[1] as HitQuad).bounds().position.x - 2.0) < 0.01)
	t0.free()
	_run(3)
	th.check("bone: first hit, bone still flying", dummy.got.size() == 1 and is_instance_valid(bone) and not bone.dead and bone.harmful, str(dummy.got))
	_run(26)
	th.check("bone: second hit after the 25-frame entry runs out", dummy.got.size() == 2 and absf(dummy.times[1] - dummy.times[0] - 26.0 / 60.0) < 0.01, str(dummy.times))
	_done()
	_setup(38, 1, Vector2(130, 200), Vector2(200, 200))
	atk.request(SomaSouls.SLOT_B)
	var again := atk.request(SomaSouls.SLOT_B)
	th.check("second B during the cast refused, MP once", not again and pl.mp == 88.0, str(pl.mp))
	_push_wait()
	atk.cancel()   # back-dash cut after the push (0x830aba90), then a new cast 0.2 s after the first bone
	atk.request(SomaSouls.SLOT_B)
	_push_wait()
	_run(2)
	th.check("two bones, same slot: one hit per 0.417 s", dummy.got.size() == 1 and _of(SomaSoulShot).size() == 2, str(dummy.got))
	_done()

	# Merman: 4 water shots at level 1 and level 9 (cast anim 59 ticks; holder has no level term)
	for lv in [1, 9]:
		_setup(49, lv, Vector2(160, 200))
		atk.request(SomaSouls.SLOT_B)
		var holder: SomaSoulMerman = _of(SomaSoulMerman)[0]
		pl.position.x += 0.0
		_run(70)
		th.check("Merman L%d: 4 water shots" % lv, holder.spawned.size() == 4, str(holder.spawned.size()))
		th.check("Merman L%d: each water shot is removed on its first enemy hit (0x8249c280, CC-SO-3): 4 hits" % lv, dummy.got.size() == 4, str(dummy.got.size()))
		_done()

	# --- B cast state (dllSoma 0x830a15d8 / 0x830a18d0 / 0x830a1ff0 / 0x830a22e0, busy 0x830a6520) ---
	_setup(38, 1, Vector2(400, 200))
	atk.request(SomaSouls.SLOT_B)
	th.check("cast: stand anim 0xef = p_soma 24, 40 ticks, nothing pushed at Enter", atk.casting and not atk.cast_air and atk.cast_opd == 24 and atk.cast_ticks == 40.0 and atk.shots.is_empty(), "%d %.0f" % [atk.cast_opd, atk.cast_ticks])
	_run(11)
	th.check("cast: no shot after 11 updates (11/60 < 0.1835169)", atk.shots.is_empty())
	_run(1)
	th.check("cast: bone pushed on the 12th update", _of(SomaSoulShot).size() == 1)
	th.check("cast: B refused while the cast runs (busy, kind 2..5)", not atk.request(SomaSouls.SLOT_B) and pl.mp == 88.0)
	_run(26)
	th.check("cast: still casting at tick 38", atk.casting)
	_run(1)
	th.check("cast: ends at total-minus-one (tick39 of40)", not atk.casting)
	th.check("cast: B accepted again after the cast", atk.request(SomaSouls.SLOT_B) and pl.mp == 76.0)
	_done()
	# air: anim 0xf0 = p_soma 26 (37 ticks); landing before the push cuts the cast and loses the shot
	_setup(38, 1, Vector2(400, 200))
	pl.on_ground = false
	atk.request(SomaSouls.SLOT_B)
	th.check("air cast: anim 0xf0 = p_soma 26, 37 ticks", atk.cast_air and atk.cast_opd == 26 and atk.cast_ticks == 37.0)
	_run(5)
	pl.on_ground = true
	_run(10)
	th.check("air cast: landing cuts it, no shot, MP spent", not atk.casting and atk.shots.is_empty() and pl.mp == 88.0)
	_done()
	# hurt before the push: cut, no shot
	_setup(38, 1, Vector2(400, 200))
	atk.request(SomaSouls.SLOT_B)
	_run(5)
	pl.hurt_t = 0.3
	_run(10)
	th.check("cast: hurt cuts it before the push", not atk.casting and atk.shots.is_empty())
	_done()
	# floor lost (stand cast) -> fall: cut
	_setup(38, 1, Vector2(400, 200))
	atk.request(SomaSouls.SLOT_B)
	_run(3)
	pl.on_ground = false
	_run(1)
	th.check("cast: floor lost cuts the stand cast", not atk.casting)
	_done()
	# crouch: with room -> stand cast; without room -> request taken (MP) but dropped
	_setup(38, 1, Vector2(400, 200))
	pl.crouching = true
	th.check("crouch B with room: stand cast", atk.request(SomaSouls.SLOT_B) and atk.casting and not atk.cast_air)
	_done()
	_setup(38, 1, Vector2(400, 200))
	pl.crouching = true
	pl.room = false
	var okc := atk.request(SomaSouls.SLOT_B)
	th.check("crouch B without room: accepted, MP paid, no cast", okc and pl.mp == 88.0 and not atk.casting and atk.cast_dropped == 1)
	_done()
	# back-dash cancel: stand cast yes, a cast out of a back-dash no
	_setup(38, 1, Vector2(400, 200))
	atk.request(SomaSouls.SLOT_B)
	th.check("back-dash may cancel the stand cast", atk.can_dash_cancel())
	_done()
	_setup(38, 1, Vector2(400, 200))
	pl.dash_t = 0.1
	atk.request(SomaSouls.SLOT_B)
	th.check("cast from a back-dash: no back-dash cancel", not atk.can_dash_cancel())
	_done()
	# Merman: anim 0xdf = p_soma 78 (59 ticks), holder at Enter, released by a cut: fewer shots
	_setup(49, 1, Vector2(160, 200))
	atk.request(SomaSouls.SLOT_B)
	var h2: SomaSoulMerman = _of(SomaSoulMerman)[0]
	th.check("Merman cast: anim 0xdf = p_soma 78, 59 ticks, holder at Enter", atk.cast_opd == 78 and atk.cast_ticks == 59.0 and h2 != null)
	_run(20)
	atk.cancel()
	_run(40)
	th.check("Merman cast cut at tick 20: 2 shots", h2.spawned.size() == 2 and h2.dead, str(h2.spawned.size()))
	_done()
	# SO-P5-4: hurt during the Merman cast = blocked state: the holder goes at once, no swell, no more shots
	_setup(49, 1, Vector2(160, 200))
	atk.request(SomaSouls.SLOT_B)
	var h3: SomaSoulMerman = _of(SomaSoulMerman)[0]
	_run(18)
	var n3 := h3.spawned.size()
	pl.hurt_t = 0.3
	_run(2)
	th.check("SO-P5-4 hurt at tick 18: holder dead / freed, no swell glow, no shot after", h3.dead and (not is_instance_valid(h3) or h3.is_queued_for_deletion()) and not atk.casting and h3.spawned.size() == n3, "%d -> %d" % [n3, h3.spawned.size()])
	th.check("SO-P5-4 hurt: the glow was not released (swell)", not is_instance_valid(h3) or h3.glow == null or not h3.glow.get("released"), "")
	_done()

	# --- Gergoth (14, local index 1): beam object 0x824b0cf8, player branch of vt+8 0x824b1018, states 0x824b22b0 ---
	th.check("Gergoth width cap = min(1, (type/8 + 1) / 2)", SomaSoulGergoth.width_for(0) == 0.5 and SomaSoulGergoth.width_for(4) == 0.75 and SomaSoulGergoth.width_for(8) == 1.0)
	for lv in [1, 9]:
		_setup(14, lv, Vector2(400, 200), Vector2(16, 40))
		var okg := atk.request(SomaSouls.SLOT_B)
		_push_wait()
		var beams := _of(SomaSoulGergoth)
		th.check("Gergoth L%d: 50 MP, one beam at cast + (32, -16)" % lv, okg and pl.mp == 50.0 and beams.size() == 1 and beams[0].position == atk.cast_origin() + Vector2(32, -16), str(beams))
		var bm: SomaSoulGergoth = beams[0]
		var dmg := floorf(atk.souls.soul_damage(14, atk.intel()))
		th.check("Gergoth L%d: power = int(soul damage), re-hit 0.5 s (o2e 30)" % lv, bm.power == dmg and absf(SomaSouls.rehit_time(14) - 30.0 / 59.94) < 1e-6, str(bm.power))
		var first_harm := [-1.0]
		var last_harm := [-1.0]
		var heights := []
		_run(460, func(f):
			if bm.harmful():
				var t: float = (f + 1) / 60.0
				if first_harm[0] < 0.0: first_harm[0] = t
				last_harm[0] = t
				var r: Rect2 = bm.hit_rects()[0]
				if not heights.has(r.size.y): heights.append(r.size.y))
		th.check("Gergoth L%d: harmless while charging 1.25 s (0x824b2428 + 0x824b7af0: the timer runs twice)" % lv, first_harm[0] > 1.25 and first_harm[0] < 1.33, str(first_harm[0]))
		var want_len: float = 1.0 + bm.width_max / 2.0
		th.check("Gergoth L%d: fires 1.0 s + shrink %.2f s" % [lv, bm.width_max / 2.0], absf(last_harm[0] - first_harm[0] - want_len) < 0.06, str(last_harm[0] - first_harm[0]))
		th.check("Gergoth L%d: full band = 48 x width (%d px)" % [lv, int(48 * bm.width_max)], heights.max() == 48.0 * bm.width_max, str(heights.max()))
		th.check("Gergoth L%d: hits pass through, 0.5 s apart, damage = power" % lv, dummy.got.size() == 3 and dummy.got.all(func(g): return g == dmg) and dummy.times[1] - dummy.times[0] >= 0.49, str(dummy.times))
		th.check("Gergoth L%d: removed 2 s after the beam ends" % lv, not is_instance_valid(bm) or bm.dead)
		_done()
	# SO-P6-4: owner block 0x82451df8: a hit on Soma (victim re-hit list non-empty) ends the beam (state 6); no hit keeps it firing
	for hit in [false, true]:
		_setup(14, 1, Vector2(400, 200), Vector2(16, 40))
		pl.damage = RehitStub.new()
		atk.request(SomaSouls.SLOT_B)
		_push_wait()
		var bg: SomaSoulGergoth = _of(SomaSoulGergoth)[0]
		_run(100)   # past the 1.25 s charge (state >= 3)
		var st_before: int = bg.state
		if hit:
			pl.damage.rehit_list[1] = 0.5
		_run(2)
		if hit:
			th.check("SO-P6-4: Gergoth beam, Soma hit -> state 6 on the next step", st_before in [3, 4] and bg.state == 6, "%d -> %d" % [st_before, bg.state])
		else:
			th.check("SO-P6-4: Gergoth beam, no hit -> keeps firing", st_before in [3, 4] and bg.state in [3, 4], "%d -> %d" % [st_before, bg.state])
		_done()
	# beam length: 8 px steps to the first solid point, 8192 px without terrain; follows Soma; ends when the owner is gone
	var g := SomaSoulGergoth.new()
	g.setup_soul(1, 1, 10.0)
	g.place(Vector2(100, 100))
	g.state = 4
	g.width = 0.5
	for tick: int in 64:
		g.step(1.0 / 64.0)
	th.check("Gergoth still fires at exactly one second", g.state == 4 and g.fire_t == 2.0)
	g.step(1.0 / 64.0)
	th.check("Gergoth shrinks on the next step", g.state == 5)
	g.state = 4
	g.step(1.0 / 60.0)
	th.check("Gergoth beam: 8192 px without terrain", g.length == 8192.0, str(g.length))
	g.is_solid = func(p): return p.x >= 332.0
	g.step(1.0 / 60.0)
	th.check("Gergoth beam: stops at the pixel before the wall face", g.length == 199.0 and g.hit_rects().size() == 1, str(g.length))
	# 0x824b2b60 rows: 8 px rows from the band top, a new box when a row is > 15 px shorter / longer; a step in the wall splits the beam
	g.is_solid = func(p): return p.x >= 332.0 or (p.y >= 84.0 and p.x >= 232.0)
	g.step(1.0 / 60.0)
	var rs: Array = g.hit_rects()
	th.check("Gergoth beam: wall step -> 2 boxes (rows 72, 80 long, rows 88, 96 short)", rs.size() == 2 and rs[0].size.x == 199.0 and rs[1].size.x == 99.0 and rs[0].end.y == 88.0 and rs[1].end.y == 96.0, str(rs))
	g.is_solid = func(p): return p.x >= 332.0
	# StageHit.beam_row (0x824b6058): cell walk, face of a solid cell, one-way and slope cells keep the landing point
	var sh := StageHit.new()
	sh.w = 40; sh.h = 20
	sh.data = PackedByteArray(); sh.data.resize(sh.w * sh.h * 2)
	sh.set_type(20, 6, 3)
	th.check("beam_row: solid cell at x 320 -> 187 px from 132 (cell face - 1)", sh.beam_row(132.0, 100.0, 1) == 187.0, str(sh.beam_row(132.0, 100.0, 1)))
	th.check("beam_row: facing left from 400 -> 64 px (cell right + 1 = 336)", sh.beam_row(400.0, 100.0, -1) == 64.0, str(sh.beam_row(400.0, 100.0, -1)))
	sh.set_type(20, 6, 1)
	th.check("beam_row: one-way cell stops at the landing point (132 + 192)", sh.beam_row(132.0, 100.0, 1) == 192.0, str(sh.beam_row(132.0, 100.0, 1)))
	var at := [Vector2(100, 100)]
	g.follow = func(): return at[0]
	at[0] = Vector2(150, 120)
	g.step(1.0 / 60.0)
	th.check("Gergoth beam: origin follows the cast point", g.position == Vector2(182, 104), str(g.position))
	g.owner_gone = func(): return true
	g.step(1.0 / 60.0)
	th.check("Gergoth beam: owner blocked -> ends (state 6)", g.state == 6 and not g.harmful())
	g.free()
	var gl := SomaSoulGergoth.new()
	gl.setup_soul(1, -1, 10.0)
	gl.place(Vector2(400, 100))
	th.check("Gergoth beam facing left: origin cast + (-32, -16)", gl.position == Vector2(368, 84))
	gl.state = 4
	gl.width = 0.5
	gl.is_solid = func(p): return p.x < 300.0
	gl.step(1.0 / 60.0)
	var rl: Rect2 = gl.hit_rects()[0]
	th.check("Gergoth beam facing left: band to the left, 24 px high at level 1", rl.end.x == 368.0 and rl.position.x == 368.0 - gl.length and rl.size.y == 24.0, str(rl))
	gl.free()

	th.finish()
