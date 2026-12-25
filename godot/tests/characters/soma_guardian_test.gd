# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/soma_guardian_test.gd
# RB driver (0x824501d0): toggle on the press, MP drain cost * dt, exhaustion stop, refusal rules, Bat count and hit (roadmap M1/13).
extends SceneTree
var th := TestHarness.new(self)


class Dummy extends Node2D:
	var hp := 1000.0
	var removed := false
	var hit_attacker: Node2D
	var hit_knock: float = -1.0
	var hit_from: Vector2
	var got: Array = []
	var flags_got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -40), Vector2(16, 40))]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		flags_got.append(_flags)
		hp -= power
		return power

func dt_f() -> float:
	return 1.0 / 60.0

func _initialize() -> void:
	await process_frame
	var p := TestPlayerStub.new()
	var world := Node2D.new()
	root.add_child(world)
	world.add_child(p)
	var souls := SomaSouls.new()
	var bat := 48
	th.check("Bat is local index 0x21", SomaSouls.local_index(bat) == 0x21)
	th.check("Bat equips in RB", souls.equip_guardian(bat))
	th.check("Bat class drives", SomaGuardian.drives(bat))
	th.check("Skeleton does not drive", not SomaGuardian.drives(38))
	var g := SomaGuardian.new()
	root.add_child(g)
	g.setup(p, world, souls)
	g.set_physics_process(false)
	var dt := 1.0 / 60.0
	g.frame(dt, false)
	th.check("no press: inactive", not g.active)
	g.frame(dt, true)
	th.check_eq("Bat on: VX_SOM_WAZA11 once (vt+0x45c, 0x1e)", SePlayer.played.count("VX_SOM_WAZA11"), 1)
	th.check("press starts", g.active and g.bats.size() == SomaSoulBat.count_for(souls.fire_level(bat) - 1))
	var cost := souls.bullet_cost(bat)
	th.check("cost is 2 MP/s", cost == 2.0)
	th.check("first frame drains cost*dt", absf(p.mp - (100.0 - cost * dt)) < 1e-4, str(p.mp))
	for i in 59:
		g.frame(dt, false)
	th.check("one second drains cost", absf(p.mp - (100.0 - cost * 60.0 * dt)) < 1e-3, str(p.mp))
	var bats_before: Array = g.bats.duplicate()
	g.frame(dt, true)
	th.check("second press stops (toggle)", not g.active)
	th.check_eq("... silently", SePlayer.played.count("VX_SOM_WAZA11"), 1)
	var before: float = p.mp
	g.frame(dt, false)
	th.check("no drain after stop", p.mp == before)
	for i in 16:
		g.frame(dt, false)
	g.frame(dt, true)
	th.check("RB again 0.3 s after switching off: stays off (vt+0x234, 0.5 s)", not g.active)
	for i in 50:   # the fade: 6 up and 10 down per update (about 63 updates)
		g.frame(dt, false)
	th.check("bats faded out and removed", g.bats.is_empty() and bats_before.all(func(b): return not is_instance_valid(b) or b.dead))
	p.mp = 0.5
	g.frame(dt, true)
	th.check("MP below 1.0: refused", not g.active)
	p.mp = 0.03
	p.mp = 10.0
	g.frame(dt, true)
	th.check("restart with MP", g.active)
	p.mp = 0.01
	g.frame(dt, false)
	th.check("MP below cost*dt: stops", not g.active)
	p.mp = 100.0
	for i in 60:
		g.frame(dt, false)
	g.frame(dt, true)
	th.check("1.0 s after the MP ran out: still locked (1.5 s)", not g.active)
	for i in 34:
		g.frame(dt, false)
	g.frame(dt, true)
	th.check("1.6 s after it: on again", g.active)
	g._stop()
	p.dead = true
	g.frame(dt, true)
	th.check("dead player: refused", not g.active)
	p.dead = false
	souls.guardian = 0
	g.frame(dt, true)
	th.check("empty RB slot: nothing", not g.active)
	th.check("Medusa Head not driven", souls.equip_guardian(62) and not SomaGuardian.drives(62))
	souls.equip_guardian(bat)
	# bat count by level and a hit on a nearby enemy
	th.check("count by type", SomaSoulBat.count_for(0) == 1 and SomaSoulBat.count_for(4) == 2 and SomaSoulBat.count_for(8) == 3)
	var e := Dummy.new()
	e.position = Vector2(60, 0)
	g.enemies = [e]
	p.position = Vector2(0, 0)
	g.frame(dt, true)
	for i in 600:
		g.frame(dt, false)
	th.check_eq("bat owner and knock", [e.hit_attacker == p, e.hit_knock], [true, 100.0])
	th.check("bat hit the enemy", e.got.size() > 0, str(e.got.size()))
	th.check("SO-P5-5 bat hit carries flags 0x80000022", e.flags_got.size() > 0 and e.flags_got.all(func(f): return f == 0x80000022), str(e.flags_got.slice(0, 2)))
	var ghost_p5 := SomaSoulGhost.new()
	ghost_p5.setup_bat(1, 1, 1, 5.0, Vector2.ZERO)
	th.check("SO-P5-5 ghost flags 0x80001002 knock 0", ghost_p5.get_meta("hit_flags") == 0x80001002 and ghost_p5.get_meta("knock_speed") == 0.0)
	ghost_p5.free()
	var pers_p5 := SomaSoulPersephone.new()
	pers_p5.setup_vacuum(0, 1, 5.0)
	th.check("SO-P5-5 Persephone flags 0x80000042", pers_p5.get_meta("hit_flags") == 0x80000042 and pers_p5.get_meta("hit_flags") == pers_p5.flags)
	pers_p5.free()
	g.frame(dt, true)   # stop the bats
	for i in 60:
		g.frame(dt, false)
	# Ghost (32, local 0x12, class 5 variant 5): same driver, SomaSoulGhost familiars, slow drift attack
	var ghost := 32
	th.check("Ghost is local index 0x12 and drives", SomaSouls.local_index(ghost) == 0x12 and SomaGuardian.drives(ghost) and SomaGuardian.is_built(ghost))
	th.check("Ghost equips in RB", souls.equip_guardian(ghost))
	p.mp = 999.0
	var e2 := Dummy.new()
	e2.position = Vector2(40, 0)
	g.enemies = [e2]
	g.frame(dt, true)
	th.check("Ghost press summons ghosts", g.active and g.bats.size() == SomaSoulGhost.count_for(souls.fire_level(ghost) - 1) and g.bats.all(func(b): return b is SomaSoulGhost))
	var first: SomaSoulGhost = g.bats[0]
	for i in 10:
		g.frame(dt, false)
	th.check("ghost fades in 6 per update from its third update on (byte alpha)", first.alpha == 6.0 * 9.0, "%.1f" % first.alpha)
	for i in 1800:
		g.frame(dt, false)
	th.check("ghost hit the enemy within 30 s", e2.got.size() > 0, str(e2.got.size()))
	th.check("ghost attack speed capped at 80", first.speed <= SomaSoulGhost.ATTACK_MAX + 0.01 or first.state == 2)
	g.frame(dt, true)
	for i in 70:
		g.frame(dt, false)
	th.check("ghosts fade out and are removed", g.bats.is_empty())
	# Bat / Ghost steering and the Bat attack states (0x82579c00, 0x8257b6e0; 0x8224ee38 turn step, SOULS.md "Guardian souls (RB)")
	var tgt := Dummy.new()
	tgt.position = Vector2(200, 0)
	world.add_child(tgt)
	var b := SomaSoulBat.new()
	world.add_child(b)
	b.setup_bat(1, 1, 1, 10.0, Vector2.ZERO)
	b.targets = func(): return [tgt]
	b.owner_point = func(): return Vector2.ZERO
	th.check("bat cruise speed 100..200, speed starts 0", b.cruise >= 100.0 and b.cruise <= 200.0 and b.speed == 0.0)
	var max_turn := 0.0
	var seen := {}
	var max_speed := 0.0
	for i in 6000:
		var hb: float = b.heading
		b.step(dt_f())
		max_turn = maxf(max_turn, absf(wrapf(b.heading - hb, -PI, PI)))
		if b.state == 3:
			seen[b.sub] = true
			max_speed = maxf(max_speed, b.speed)
		if seen.size() == 4 and b.state == 2:
			break
	th.check("bat turns at most 0.05 rad per update", max_turn <= SomaSoulBat.TURN + 1e-5, "%.4f" % max_turn)
	th.check("bat attack runs all four subs and returns to follow", seen.size() == 4 and b.state == 2, str(seen.keys()))
	th.check("bat dash speed capped at 400", max_speed <= SomaSoulBat.DASH_MAX + 0.01 and max_speed > 100.0, "%.1f" % max_speed)
	var gh := SomaSoulGhost.new()
	world.add_child(gh)
	gh.setup_bat(1, 1, 1, 10.0, Vector2.ZERO)
	gh.owner_point = func(): return Vector2.ZERO
	var gturn := 0.0
	th.check("ghost speed starts 0", gh.speed == 0.0)
	for i in 600:
		var hg: float = gh.heading
		gh.step(dt_f())
		gturn = maxf(gturn, absf(wrapf(gh.heading - hg, -PI, PI)))
	th.check("ghost turns at most 0.03 rad per update", gturn <= SomaSoulGhost.TURN + 1e-5, "%.4f" % gturn)
	th.check("ghost search radius 210, bat 300", SomaSoulGhost.RANGE == 210.0 and SomaSoulBat.RANGE == 300.0)
	# hit boxes = OPD frame boxes placed with the frame pivot (box getter 0x823d34e0), mirrored about the position when flying left
	if gh.spr == null: gh._ready()   # _ready has not run yet inside _init
	if b.spr == null: b._ready()
	gh.alpha = 255.0
	gh.mirror = false
	gh._place_spr()
	var gr: Array = gh.hit_rects()
	th.check("ghost box: A_BOR1 frame box 14 x 14 at (-6, -8)", gr.size() == 1 and gr[0] == Rect2(gh.position + Vector2(-6, -8), Vector2(14, 14)), str(gr))
	th.check("ghost sprite placed at offset - pivot (-10, -14)", gh.spr != null and gh.spr.position == Vector2(-10, -14), str(gh.spr.position if gh.spr else null))
	gh.mirror = true
	gh._place_spr()
	gr = gh.hit_rects()
	th.check("ghost box mirrored when flying left: (-8, -8)", gr.size() == 1 and gr[0] == Rect2(gh.position + Vector2(-8, -8), Vector2(14, 14)), str(gr))
	b.alpha = 255.0
	b.state = 3
	b.sub = 2   # the only state with a box (0x8257add0)
	b.mirror = false
	b.spr.play("a002")
	b.spr.frame = 0
	b._place_spr()
	var br: Array = b.hit_rects()
	th.check("bat box: anim 2 frame 0 box 13 x 26 at (-6, -19)", br.size() == 1 and br[0] == Rect2(b.position + Vector2(-6, -19), Vector2(13, 26)), str(br))
	th.finish()
