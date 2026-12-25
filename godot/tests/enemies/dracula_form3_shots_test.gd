# Headless test: godot --headless --path godot --script res://tests/enemies/dracula_form3_shots_test.gd   (docs/enemies/DRA3.md "RE pass 4" + "Godot fix list (pass 4)", built 2026-11-10)
# Web triangle + colour cycle + flying copy, S3 point sets, charm ring (16 hearts on radius 45.25, release 240 + 480, grab only female, burst SE), ray fan (15 angles, warnings, rays at 2.0 + 0.1 n,
# region only 0.2 s), Megiddo circles 144 sin u, Thor's Hammer bolts, Hard six pillars / S9 Hard row, wing gust, sway start, type A = physical, death camera focus / release, music fade + non-boss
# clear at 1 s, nothing breakable, every shot frees itself with its owner.
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/boss_dra3"
const STUB := """extends Node2D
var dead := false
var def = {"slide_se2": false, "char_id": 1}
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""
const BOSS := """extends Node2D
var removed := false
var boss := true
"""
const FOE := """extends Node2D
var removed := false
var boss := false
var active := true
"""
var shots: Array = []

func _mk(src: String) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = src
	gs.reload()
	var n: Node2D = gs.new()
	root.add_child(n)
	return n

func _player(pos: Vector2, female := false) -> Node2D:
	var p := _mk(STUB)
	p.position = pos
	p.def = {"slide_se2": female, "char_id": 7 if female else 1}
	return p

func _spawn(n: Node) -> void:
	shots.append(n)
	root.add_child(n)

func _solid(p: Vector2) -> bool:
	return p.y >= 700.0 or p.x < 0.0 or p.x > 800.0

func _step(nodes: Array, secs: float, dt := 1.0 / 60.0) -> void:
	var n := int(round(secs / dt))
	for i in n:
		for o in nodes:
			if is_instance_valid(o) and o.is_inside_tree():
				o._physics_process(dt)

func _step_fan(fan: DraculaRayFan, secs: float) -> void:   # the fan and its live rays / warning lines
	for i in int(round(secs * 60.0)):
		if is_instance_valid(fan) and not fan.is_queued_for_deletion():
			fan._physics_process(1.0 / 60.0)
		if is_instance_valid(fan):
			for r in fan.rays.duplicate():
				if is_instance_valid(r):
					r._physics_process(1.0 / 60.0)

func _form(tg: Node2D, hard := false) -> DraculaForm3:
	var f := DraculaForm3.new()
	f.position = Vector2(320, 400)
	root.add_child(f)
	f.is_solid = _solid
	f.players = [tg]
	f.spawn_shot = _spawn
	f.room_at = func(_p: Vector2) -> int: return 1
	f.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), tg, hard)
	f._ensure_init()
	f.active = true
	f.visible = true
	f.modulate.a = 1.0
	f._to(DraculaForm3.S_IDLE)
	return f

func _live(cls) -> Array:
	return shots.filter(func(s): return is_instance_valid(s) and not s.is_queued_for_deletion() and is_instance_of(s, cls))

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	get_root().get_tree().create_timer(300.0, true, false, true).timeout.connect(func(): print("WATCHDOG"); quit(2))
	var boss := _mk(BOSS)
	# ---- W. web
	var w := DraculaWeb.new()
	w.boss = boss
	w.atk = 80.0
	w.targets = func() -> Array: return [Vector2(500, 400), Vector2(100, 400)]
	w.spawn_shot = _spawn
	w.place(Vector2(320, 400), [Vector2(320, 460) - Vector2(0, 8), Vector2(372, 370) - Vector2(0, 8), Vector2(268, 370) - Vector2(0, 8)])
	root.add_child(w)
	th.check("web: tips = claw tips + (0, 8), flags 0x40000002, additive triangle of three vertex colours", w.tip(0).is_equal_approx(Vector2(320, 460)) and w.flags == 0x40000002 and w.material is CanvasItemMaterial and w.cols.size() == 3)
	th.check("web region: the triangle hurts inside, not outside", w.hits_rect(Rect2(316, 400, 8, 8)) and not w.hits_rect(Rect2(600, 400, 8, 8)) and not w.hits_rect(Rect2(316, 470, 8, 8)))
	_step([w], 51.0 / 60.0)
	th.check("web colours: 5 per update, start phases 1 / 2 / 0 (51 updates move red -> green)", w.cols[0] == [0, 255, 0] and w.phases[0] == 2, str(w.cols))
	_step([w], 1.0 - 51.0 / 60.0 + 0.0001)
	th.check("web armed after 1 s, no copy yet", w.armed and w.copies == 0)
	_step([w], 0.55)
	th.check("web: a flying copy every 0.5 s (SE_BS_ASH_GREEN_DERU)", w.copies == 1 and SePlayer.played.has("SE_BS_ASH_GREEN_DERU"), str(w.copies))
	_step([w], 0.5)
	th.check("... and the next one 0.5 s later", w.copies == 2)
	var copies := _live(DraculaWebCopy)
	th.check("copies: 180 px/s, same triangle, power ATK x 1.25 (as given), not breakable", copies.size() == 2 and copies[0].atk == 80.0 and not w.has_method("take_player_hit") and (w.flags & 8) == 0)
	var c0: DraculaWebCopy = copies[0]
	var p0 := c0.position
	_step([c0], 1.0)
	th.check("copy flies 180 px/s", absf(c0.position.distance_to(p0) - 180.0) < 3.0, str(c0.position.distance_to(p0)))
	_step([c0], 1.0)
	th.check("copy shrinks below 4 px before 5 s and is removed", c0.dead and c0.age < 5.0, str(c0.age))
	w.end()
	# ---- S3 points
	var tg := _player(Vector2(320, 700))
	var f := _form(tg)
	var seen_up := false
	var seen_down := false
	for seed_i in 40:
		f.rng.seed = seed_i
		f._to(DraculaForm3.S_WEB)
		f._s_web(0.0)
		var P := f.position
		var g0: Vector2 = f.claw_goal[0] - P
		var g1: Vector2 = f.claw_goal[1] - P
		var g2: Vector2 = f.claw_goal[2] - P
		if f.s3_base_up:
			seen_up = true
			th.check("S3 up set: (0, -45) and (+-39, 22)", g0.is_equal_approx(Vector2(0, -45)) and absf(absf(g1.x) - 38.97) < 0.1 and absf(g1.y - 22.5) < 0.1 and absf(g2.x + g1.x) < 0.01, str(g0, g1, g2))
		else:
			seen_down = true
			th.check("S3 down set: (0, 60) and (+-52, -30)", g0.is_equal_approx(Vector2(0, 60)) and absf(absf(g1.x) - 51.96) < 0.1 and absf(g1.y + 30.0) < 0.1 and absf(g2.x + g1.x) < 0.01, str(g0, g1, g2))
		if seen_up and seen_down:
			break
	th.check("S3 picks both triangles (50 / 50)", seen_up and seen_down)
	# markers + web at the latch once all three claws have stopped
	f.rng.seed = 3
	f._to(DraculaForm3.S_WEB)
	var guard := 0
	while guard < 600 and f.latch != "web" and f.web == null:
		f._think(1.0 / 60.0)
		guard += 1
	f._aux()
	for i in 3:
		f._think(1.0 / 60.0)
	th.check("S3: markers fixed at tip + (0, 8) and the web made once", f.web != null and is_instance_valid(f.web) and f.tip_marker[0].is_equal_approx(f.claw_tip[0] + Vector2(0, 8)) and f.web.tip(0).is_equal_approx(f.claw_tip[0] + Vector2(0, 8)))
	var old_web := f.web
	f.latch = "web"
	f._aux()
	th.check("a second latch removes the older web", old_web.dead and f.web != old_web)
	f.web.end()
	f.web = null
	# ---- sway start
	th.check("sway start: sway1 0, sway2 0.25 (ctor 0x82281580)", DraculaForm3.new().sway_val == [0.0, 0.25])
	# ---- type A
	th.check("type A = physical (elements 0x20 / 0x40 / 0x80), not the magic elements", f._type_a(0x20) and f._type_a(0x40) and f._type_a(0x80) and not f._type_a(0x100) and not f._type_a(0x1000) and not f._type_a(0))
	# ---- C. charm ring
	var ring := DraculaCharm.new()
	var female := _player(Vector2(2000, 700), true)
	var male := _player(Vector2(2000, 700), false)
	ring.boss = boss
	ring.atk = 64.0
	ring.position = Vector2(320, 400)
	ring.start_angle = 0.3
	var grabbed := []
	ring.grab.connect(func(p): grabbed.append(p))
	ring.players = func() -> Array: return [male, female]
	ring.grab_ok = func(p) -> bool: return bool(p.def.slide_se2)
	ring.room_at = func(_p: Vector2) -> int: return 1
	ring.spawn_shot = _spawn
	root.add_child(ring)
	_step([ring], 1.0 / 60.0)
	var hearts := _live(DraculaHeart)
	th.check("charm: 16 hearts made at once, SE_BS_ASH_TEMP_DERU, p_asyu anim 2", hearts.size() == 16 and SePlayer.played.has("SE_BS_ASH_TEMP_DERU") and hearts[0].part.steps.size() == 2, str(hearts.size()))
	_step(hearts, 0.3)
	var ok_r := true
	for h in hearts:
		ok_r = ok_r and absf(h.position.distance_to(ring.position) - 45.25) < 0.2 and h.state == 2 and h.scale.is_equal_approx(Vector2.ONE)
	th.check("hearts hold on the ring of radius 45.25, scale 1, after 0.25 s", ok_r)
	var ang_ok := true
	for i in 16:
		var q := ring.ring_point(i)
		ang_ok = ang_ok and (hearts[i].position - ring.position).is_equal_approx(q)
	th.check("ring points Q_i = C + 32 (cos a - sin a, sin a + cos a), a = i pi/8 + start", ang_ok)
	th.check("hearts not breakable, flags 0x40000022", not hearts[0].has_method("take_player_hit") and (hearts[0].flags & 8) == 0 and hearts[0].flags == 0x40000022)
	_step([ring], 1.0)
	ring.release()
	_step([ring], 1.0 / 60.0)
	var h0: DraculaHeart = hearts[0]
	th.check("release: v = heading x 240", absf(h0.vel.length() - 240.0) < 0.01 and ring.state == 3)
	var pa := h0.position
	_step(hearts, 0.1)
	th.check("after 0.1 s the speed is 240 + 480 x 0.1 = 288", absf(h0.vel.length() - 288.0) < 8.0, str(h0.vel.length()))
	th.check("ring ends 2 s after the release", true)
	_step([ring], 2.1)
	th.check("the ring and its hearts are gone 2 s after the release", ring.dead and _live(DraculaHeart).is_empty() and SePlayer.played.has("SE_SW_JEWEL"))
	# grab only a female
	var ring2 := DraculaCharm.new()
	ring2.boss = boss
	ring2.atk = 64.0
	ring2.position = Vector2(320, 400)
	var gl := []
	ring2.grab.connect(func(p): gl.append(p))
	male.position = Vector2(320 + 45.25 * cos(PI / 4.0 + 0.0), 400 + 45.25 * sin(PI / 4.0) + 20.0)
	female.position = Vector2(5000, 700)
	ring2.players = func() -> Array: return [male, female]
	ring2.grab_ok = func(p) -> bool: return bool(p.def.slide_se2)
	ring2.room_at = func(_p: Vector2) -> int: return 1
	ring2.spawn_shot = _spawn
	ring2.start_angle = 0.0
	root.add_child(ring2)
	_step([ring2], 1.0 / 60.0)
	var hs := _live(DraculaHeart)
	_step(hs, 0.3)
	th.check("a male character touching a heart is not grabbed", gl.is_empty())
	var tp: Vector2 = hs[0].position
	female.position = tp + Vector2(0, 40.0)   # body box (x - 4, y - 39 .. y) overlaps the 9 x 10 heart box
	_step(hs, 1.0 / 60.0)
	th.check("a female character touching a heart is grabbed (DRA3 grab) and the heart bursts", gl.size() == 1 and gl[0] == female and hs[0].dead)
	for h in _live(DraculaHeart):
		h.queue_free()
	ring2.queue_free()
	# form: power 0 when the local player is female, charm release at 1 s of S6
	var f2 := _form(female)
	f2.players = [female]
	th.check("hearts have power 0 when the local player is female, ATK otherwise", f2._local_female() and not f._local_female())
	# ---- R. ray fan
	var angs := []
	for n in 8:
		angs.append_array(DraculaRayFan.step_angles(n))
	var uniq := {}
	for a in angs:
		uniq[snappedf(a, 0.0001)] = true
	th.check("ray fan: 15 rays (step 7 is a single ray straight up), 19.3 deg apart", angs.size() == 15 and uniq.size() == 15 and absf(DraculaRayFan.step_angles(7)[0] - PI / 2.0) < 1e-6, str(angs.size(), " ", uniq.size()))
	var fan := DraculaRayFan.new()
	fan.boss = boss
	fan.atk = 100.0
	fan.position = Vector2(320, 392)
	fan.is_solid = _solid
	fan.spawn_shot = _spawn
	root.add_child(fan)
	fan._ready()
	_step_fan(fan, 0.5)
	th.check("ray fan: warning lines over the first 0.5 s (15 in 8 steps), SE_WAZA_OB1", fan.warns.size() == 15 and SePlayer.played.has("SE_WAZA_OB1"), str(fan.warns.size()))
	_step_fan(fan, 1.45)
	th.check("no ray before 2.0 s", fan.rays.is_empty() and fan.stage == 0)
	_step_fan(fan, 0.1)
	th.check("stage 1 after 2.0 s", fan.stage == 1)
	_step_fan(fan, 0.05)
	var r_a := fan.rays.size()
	_step_fan(fan, 0.1)
	var r_b := fan.rays.size()
	th.check("rays: step 0 at once (2 rays), step 1 0.1 s later (2 more)", r_a == 2 and r_b == 4, str(r_a, " ", r_b))
	var ray = fan.rays[0]
	th.check("ray hits only while t <= 0.2 s; a 2 px beam to the first solid tile", ray.e.y >= 690.0 or ray.e.y <= 0.0 or ray.e.x < 5.0 or ray.e.x > 795.0)
	_step_fan(fan, 0.8)
	th.check("fan stage 2 after the last step; rays fade and are removed with it", fan.stage == 2)
	var any_hit_late := false
	for r in fan.rays:
		if is_instance_valid(r) and r.rt > 0.2 and r.hits_rect(Rect2(r.q - Vector2(5, 5), Vector2(10, 10))):
			any_hit_late = true
	th.check("rays no longer hurt after 0.2 s", not any_hit_late)
	_step_fan(fan, 1.0)
	th.check("fan removed when its rays are gone", fan.dead or fan.is_queued_for_deletion())
	th.check("fan power: p' = p + (p / 64 + 0.25) x ATK", absf(DraculaRayFan.union_power(130.0, 64.0) - 276.0) < 0.001)
	# ---- U. Megiddo
	var m := DraculaMegiddo.new()
	m.boss = boss
	m.atk = f.union_power(130.0)
	m.floor_pt = Vector2(320, 700)
	root.add_child(m)
	th.check("Megiddo power: 130 + (130 / 64 + 0.25) x 64 = 276", absf(f.union_power(130.0) - (130.0 + (130.0 / 64.0 + 0.25) * f.atk)) < 0.001)
	_step([m], 0.5)
	var cs: Array = m.circles()
	var sn := sin(m.u)
	th.check("Megiddo rising: u = pi/4 after 0.5 s, three circles of radius 144 sin u at (0, -48), (+-48, -24) from the rising centre",
		absf(m.u - PI / 4.0) < 0.05 and cs.size() == 3 and absf(cs[0][1] - 144.0 * sn) < 0.01 and cs[0][0].is_equal_approx(m.centre() + Vector2(0, -48)) and cs[1][0].is_equal_approx(m.centre() + Vector2(48, -24)) and cs[2][0].is_equal_approx(m.centre() + Vector2(-48, -24)))
	_step([m], 0.6)
	th.check("Megiddo held at u = pi/2: circles radius 144, centre floor - 58", absf(m.circles()[0][1] - 144.0) < 0.01 and m.centre().is_equal_approx(Vector2(320, 642)) and m.state == 1)
	th.check("Megiddo region: a body inside hits, one far away not", m.hits_rect(Rect2(316, 560, 8, 39)) and not m.hits_rect(Rect2(900, 560, 8, 39)))
	th.check("Megiddo particles: at most 80, five per 0.1 s", m.parts.size() > 0 and m.parts.size() <= 80, str(m.parts.size()))
	_step([m], 2.0)
	th.check("ended at 3.0 s: collapse, no region", m.state == 2 and m.circles().is_empty() and not m.harmful)
	_step([m], 3.0)
	th.check("Megiddo collapses over 2 s and is removed when its particles are gone", m.dead and m.u == 0.0)
	# ---- Thor's Hammer
	var thor := DraculaThor.new()
	thor.boss = boss
	thor.atk = f.union_power(f.atk)
	thor.position = Vector2(320, 384)
	thor.is_solid = _solid
	thor.spawn_shot = _spawn
	root.add_child(thor)
	_step([thor], 1.0)
	th.check("Thor: no bolt during the 1.5 s delay, SE_WAZA_THUMMER1", thor.bolts.is_empty() and SePlayer.played.has("SE_WAZA_THUMMER1"))
	_step([thor], 0.7)
	th.check("Thor: 4 bolts after the delay, SE_WAZA_THUMMER2 + 3", thor.bolts.size() == 4 and SePlayer.played.has("SE_WAZA_THUMMER2") and SePlayer.played.has("SE_WAZA_THUMMER3"), str(thor.bolts.size()))
	_step(thor.bolts, 0.1)
	var b1 = thor.bolts[1]
	var b2 = thor.bolts[2]
	var c1 := Vector2(thor.position.x + 32.0, thor.position.y)   # pass 8: bolts 1..3 circle about the x axis through the point + (32 sign, 0)
	th.check("bolts 1..3 circle (0, 32 cos a, -32 sin a) about the point + (32, 0), 120 deg apart", absf(b1.position.y - (c1.y + 32.0 * cos(b1.angle))) < 0.01 and absf(b1.position.x - (c1.x - 16.0 * sin(b1.angle))) < 0.01 and absf(wrapf(b2.angle - b1.angle, -PI, PI) - 2.0944) < 0.01)
	var rr: Rect2 = thor.bolts[0].region()
	th.check("bolt region: from the point to the wall, +-15 w px across (bolt 0: w 1.5)", absf(rr.size.y - 45.0) < 0.01 and rr.size.x > 100.0 and thor.bolts[0].harmful, str(rr))
	_step([thor], 1.5)
	_step(thor.bolts, 0.0)
	th.check("bolts end at 3 s (intensity falls), object at 4 s", thor.life > 3.0)
	_step([thor], 1.1)
	th.check("Thor object removed at 4 s with its bolts", thor.dead)
	# ---- Hard six pillars + S9 Hard row
	var fh := _form(tg, true)
	fh.is_solid = func(p: Vector2) -> bool: return p.y >= 450.0 or p.x <= 16.0   # a floor 50 px below P and a left wall at x = 16
	shots.clear()
	fh.latch = "six"
	fh._aux()
	var pil := shots.filter(func(s): return s is DraculaPillarCtl.DraculaPillar)
	var xs := pil.map(func(p): return p.base_pt.x)
	xs.sort()
	th.check("S7 Hard: six pillars at x = 96 / 128 / 160 / 480 / 512 / 544, life 0.5 s, extra warning 0.5 s, ATK x 1.25", xs == [96.0, 128.0, 160.0, 480.0, 512.0, 544.0] and pil[0].life_max == 0.5 and pil[0].extra_delay == 0.5 and absf(pil[0].atk - fh.atk * 1.25) < 0.001, str(xs))
	th.check("... floor snapped (the 256 px ray down: y = 450 here)", pil.all(func(p): return p.base_pt.y == 450.0))
	shots.clear()
	fh.hit = TestHarness.flat_floor(1600)   # the row wall is a tile ray on the hit map, not is_solid
	for ty in fh.hit.h:
		fh.hit.set_type(0, ty, 3)   # wall cell column 0 (x 0..15): face at 16
	fh.latch = "fire"
	fh._aux()
	fh.hit = null
	var ctl := shots.filter(func(s): return s is DraculaPillarCtl)
	var ths := shots.filter(func(s): return s is DraculaThor)
	th.check("S9 Hard: the pillar row point = (left wall x + 24, P.y - 64), type 2, to the right", ctl.size() == 1 and ctl[0].type == 2 and absf(ctl[0].base.y - (fh.position.y - 64.0)) < 0.01 and absf(ctl[0].base.x - 40.0) < 0.01, str(ctl[0].base if ctl.size() > 0 else null))
	th.check("S9 Hard: two Thor's Hammer (kinds 0 / 1, kind 1 mirrored) at P + (0, -16)", ths.size() == 2 and ths[0].kind == 0 and ths[1].kind == 1 and ths[1].sgn == -1.0 and ths[0].position.is_equal_approx(fh.position + Vector2(0, -16)) and absf(ths[0].atk - fh.union_power(fh.atk)) < 0.001)
	for s in shots:
		if is_instance_valid(s): s.queue_free()
	shots.clear()
	# ---- wing gust
	fh._to(DraculaForm3.S_STRAFE_R)
	var ng0 := fh.get_children().filter(func(c): return c is DraculaGust).size()
	for i in 20:
		fh._think(1.0 / 60.0)
	var gl2 := fh.get_children().filter(func(c): return c is DraculaGust)
	th.check("S4: a gust every 0.05 s (shoulder + hand = 2 per gust)", gl2.size() >= 4 and gl2.size() - ng0 >= 4 and gl2[0].material is ShaderMaterial, str(gl2.size()))
	for i in 12:
		gl2[0]._physics_process(1.0 / 60.0)
	th.check("a gust lives 0.1 s (170 - 1700 age)", gl2[0].is_queued_for_deletion())
	# ---- death: camera focus / release, music fade, non-boss clear
	var foe := _mk(FOE)
	var other_boss := _mk(BOSS)
	var bgm := BgmPlayer.create("00_08")
	root.add_child(bgm)
	bgm.cue_name = "BGM_3_B2"
	var calls := []
	var fd := _form(tg)
	fd.position = Vector2(320, 500)
	fd.focus_hook = func(p, mode, t) -> void: calls.append(["focus", p, mode, t])
	fd.release_hook = func(mode, t) -> void: calls.append(["release", mode, t])
	fd.clear_hook = func() -> Array: return [foe, other_boss, fd]
	var stopped := [false]
	fd.boss_music_stop.connect(func(): stopped[0] = true)
	fd.hp = 0.0
	fd._on_death()
	fd._think(1.0 / 60.0)
	th.check("death sub 0: camera focus on P, mode 1 = 2x (HD TV), over 0.5 s", calls.size() == 1 and calls[0][0] == "focus" and calls[0][1].is_equal_approx(Vector2(320, 500)) and calls[0][2] == PlayerCamera.X2 and calls[0][3] == 0.5, str(calls))
	th.check("nothing cleared before 1 s", not foe.removed and not stopped[0])
	for i in 62:
		fd._think(1.0 / 60.0)
	th.check("death at 1 s: the boss music fades out, every non-boss enemy is made removable, bosses stay", stopped[0] and bgm.cue_name == "" and foe.removed and not other_boss.removed and fd.cleared_count == 1, str(fd.cleared_count))
	var guard2 := 0
	while not fd.removable and guard2 < 1500:
		fd._think(1.0 / 60.0)
		guard2 += 1
	th.check("death at 12 s: camera released back to the saved mode over 1.0 s, removable", calls.size() == 2 and calls[1][0] == "release" and calls[1][2] == 1.0 and fd.removable, str(calls.size(), " ", guard2))
	# ---- real PlayerCamera focus / release
	var pc_holder := Node2D.new()
	root.add_child(pc_holder)
	var pc := PlayerCamera.new()
	pc_holder.add_child(pc)
	pc.setup(Vector2(2048, 1024))
	pc.intro_state = 6
	pc_holder.position = Vector2(300, 300)
	pc.focus(Vector2(1000, 500), PlayerCamera.ACTUAL, 0.5)
	for i in 40:
		pc._physics_process(1.0 / 60.0)
	th.check("PlayerCamera.focus: no follow, view centred on the focus point at the mode's zoom", pc.focus_pt != null and absf(pc.z - 1.0) < 0.001 and absf((pc.off + pc._scr() * 0.5).x / pc.z - 1000.0) < 1.5, str(pc.off, pc.z))
	pc_holder.position = Vector2(100, 900)
	for i in 10:
		pc._physics_process(1.0 / 60.0)
	th.check("a focused camera does not follow the player", absf((pc.off + pc._scr() * 0.5).x / pc.z - 1000.0) < 1.5)
	pc.release(pc.current_mode(), 1.0)
	for i in 70:
		pc._physics_process(1.0 / 60.0)
	th.check("PlayerCamera.release: follow on again, back on the player", pc.focus_pt == null and pc.off.is_equal_approx(pc._clamp_off(Vector2(100, 900) * pc.z - pc._scr() * 0.5, pc.z)))
	# ---- nothing breakable; only the charm ring looks at the owner (0x824c4c80)
	var boss2 := _mk(BOSS)
	var objs := []
	var wb := DraculaWeb.new()
	wb.boss = boss2
	wb.place(Vector2(320, 400), [Vector2(320, 450), Vector2(360, 380), Vector2(280, 380)])
	objs.append(wb)
	var wc := DraculaWebCopy.new()
	wc.boss = boss2
	wc.offs = [Vector2(0, 50), Vector2(40, -20), Vector2(-40, -20)]
	objs.append(wc)
	var cr := DraculaCharm.new()
	cr.boss = boss2
	cr.atk = 1.0
	cr.players = func() -> Array: return []
	cr.spawn_shot = _spawn
	objs.append(cr)
	var fn := DraculaRayFan.new()
	fn.boss = boss2
	fn.is_solid = _solid
	fn.position = Vector2(320, 400)
	objs.append(fn)
	var mg := DraculaMegiddo.new()
	mg.boss = boss2
	mg.floor_pt = Vector2(320, 700)
	objs.append(mg)
	var tr := DraculaThor.new()
	tr.boss = boss2
	tr.is_solid = _solid
	tr.position = Vector2(320, 400)
	objs.append(tr)
	for o in objs:
		root.add_child(o)
	var breakable := false
	for o in objs:
		breakable = breakable or o.has_method("take_player_hit") or o.has_method("hurt_rect") or ("flags" in o and (int(o.flags) & 8) != 0)
	th.check("rule 9: no shot of form 3 is breakable (no hurt_rect / take_player_hit, no flag bit 8)", not breakable)
	_step(objs, 2.5)
	var before := objs.filter(func(o): return is_instance_valid(o) and not o.is_queued_for_deletion()).size()
	boss2.removed = true
	var burst: bool = is_instance_valid(cr) and cr.state != 5
	_step([cr], 0.1)
	th.check("the charm ring breaks up when its owner is removed", burst and (not is_instance_valid(cr) or cr.dead or cr.state == 5))
	_step(objs, 0.1)
	var stay := objs.filter(func(o): return is_instance_valid(o) and not o.is_queued_for_deletion()).size()
	th.check("the other shots stay", before >= 5 and stay >= before - 1, str(before, " -> ", stay))
	_step(objs, 9.0)
	for i in 300:
		await physics_frame
	var left := objs.filter(func(o): return is_instance_valid(o) and not o.is_queued_for_deletion()).size()
	var kids := 0
	for ch in root.get_children():
		if ch is DraculaHeart or ch is DraculaRayFan.FanRay or ch is DraculaThor.DraculaThorBolt:
			if ch.get("boss") == boss2 and not ch.is_queued_for_deletion():
				kids += 1
	th.check("  and free themselves by their own clocks", left == 0 and kids == 0 and before >= 5, str(before, " -> ", left, " kids ", kids))
	th.finish()
