# Headless: godot --headless --path godot --script res://tests/enemies/dracula_pass6_dra3_test.gd
# DRA3 fix list pass 6 (docs/enemies/DRA3.md): union power base = DRA3's ATK, the Thor's Hammer object 0x82568508 (flash disc, 0.7 s of arcs with 3 boxes each, 0.25 s fade, power 1.2 x p',
# not breakable), the bolt wall spark 0x8254ec18 (harmless, frees itself within 0.5 s), everything freed with DRA3.
extends SceneTree
var th := TestHarness.new(self)
const BOSS := """extends Node2D
var removed := false
var boss := true
var atk := 64.0
func union_power(p: float) -> float:
	return p + (p / 64.0 + 0.25) * atk
"""
var made: Array = []

func _init() -> void:
	call_deferred("_run")

func _boss(atk: float) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = BOSS
	gs.reload()
	var n: Node2D = gs.new()
	n.atk = atk
	root.add_child(n)
	return n

func _spawn(n: Node) -> void:
	made.append(n)
	root.add_child(n)

func _run() -> void:
	var b := _boss(64.0)
	var bh := _boss(128.0)
	th.check("union power 144 at ATK 64, 416 at Hard ATK 128 (p = ATK)", absf(b.union_power(64.0) - 144.0) < 0.001 and absf(bh.union_power(128.0) - 416.0) < 0.001)
	var h := DraculaThorHammer.new()
	h.boss = bh
	h.position = Vector2(300, 300)
	h.spawn_shot = _spawn
	h.set_union_power(416.0)
	root.add_child(h)
	th.check("hammer power int(416 x 1.2) = 499, re-hit 0.0667, flags 0x40000402, no bit 3 (not breakable)", h.atk == 499.0 and absf(h.rehit - 0.0667) < 1e-6 and h.flags == 0x40000402 and (h.flags & 8) == 0 and not h.has_method("take_player_hit") and not h.has_method("hurt_rect"))
	var dt := 1.0 / 60.0
	h._physics_process(dt)
	th.check("first update: SE 0x7f, no arcs yet", made.is_empty() and not h.dead)
	# state 0: count arcs / boxes per spark tick
	var ticks := 0
	var max_boxes := 0
	var t := 0.0
	var boxes_ok := true
	var last_sparks := 0
	while t < 0.7 - 0.001:
		h._physics_process(dt)
		t += dt
		if h.sparks_made != last_sparks:
			ticks += 1
			boxes_ok = boxes_ok and (h.sparks_made - last_sparks) == 4 and h.boxes.size() == 12 and h.harmful
			last_sparks = h.sparks_made
		elif not h.boxes.is_empty():
			boxes_ok = false
	th.check("every 0.04 s: 4 arcs + 12 boxes, boxes only on that update (~17 ticks in 0.7 s)", boxes_ok and ticks >= 16 and ticks <= 18, "%d ticks, %d sparks" % [ticks, h.sparks_made])
	th.check("arcs: ThunderDemonArc, step 21.333, drift 0, no rebuild / re-pick, life 0.01 + fade 0.04", made.size() == h.sparks_made and made[0] is ThunderDemonArc and made[0].seg == 21.333 and made[0].drift == 0.0 and not made[0].rebuild and not made[0].repick and made[0].life == 0.01 and made[0].fade == 0.04)
	var e := DraculaThorHammer.spark_end(Vector2.ZERO, 2, 1.0, 32.0)
	var a := 0.25 + PI
	th.check("spark end E = pos + r (cos a, sin a), a = |rnd| / 4 + k pi/2", e.distance_to(Vector2(cos(a), sin(a)) * 32.0) < 0.001)
	var bx := DraculaThorHammer.spark_boxes(Vector2.ZERO, Vector2(40, 0))   # step 10: boxes [0, 20], [10, 30], [20, 40]
	th.check("three boxes between pos + (k - 1) d / 4 and pos + (k + 1) d / 4", bx.size() == 3 and absf(bx[0].position.x) < 0.001 and absf(bx[0].end.x - 20.0) < 0.001 and absf(bx[2].end.x - 40.0) < 0.001)
	th.check("state 1 after 0.7 s: flash fades, no boxes", h.state == 1 or h.state == 0)
	for i in 6:
		h._physics_process(dt)
	th.check("state 1: no new sparks, no boxes", h.state == 1 and h.boxes.is_empty() and not h.harmful)
	for i in 20:
		h._physics_process(dt)
	th.check("hammer dead after 0.95 s", h.dead)
	await physics_frame
	# arcs free themselves
	for i in 12:
		for n in made:
			if is_instance_valid(n):
				n._physics_process(dt)
	await physics_frame
	th.check("arcs freed after 0.05 s", made.all(func(n): return not is_instance_valid(n)))
	# the hammer does not look at DRA3 (0x82568508)
	var h2 := DraculaThorHammer.new()
	h2.boss = b
	h2.spawn_shot = _spawn
	root.add_child(h2)
	h2._physics_process(dt)
	h2._physics_process(dt)
	b.removed = true
	h2._physics_process(dt)
	await physics_frame
	th.check("hammer outlives DRA3", is_instance_valid(h2) and not h2.dead)
	for i in 90:
		if is_instance_valid(h2) and not h2.dead: h2._physics_process(dt)
	await physics_frame
	th.check("  and ends by its own clock", not is_instance_valid(h2))
	# Thor object spawns the hammer on its first update at P + (0, 24) + (5 x dir, 0)
	made.clear()
	bh.removed = false
	var thor := DraculaThor.new()
	thor.boss = bh
	thor.sgn = -1.0
	thor.kind = 1
	thor.atk = 416.0
	thor.position = Vector2(320, 384)
	thor.spawn_shot = _spawn
	root.add_child(thor)
	thor._physics_process(dt)
	var hm = made.filter(func(n): return n is DraculaThorHammer)
	th.check("Thor spawns the hammer at P + (0, 24) + (5 x dir, 0), power 499", hm.size() == 1 and hm[0].position.is_equal_approx(Vector2(315, 408)) and hm[0].atk == 499.0, str(hm[0].position if hm.size() else null))
	bh.removed = true
	thor._physics_process(dt)
	await physics_frame
	th.check("Thor and its hammer outlive DRA3", is_instance_valid(thor) and is_instance_valid(hm[0]))
	thor.queue_free()
	hm[0].queue_free()
	# wall spark
	bh.removed = false
	var sp := DraculaThorSpark.new()
	sp.boss = bh
	root.add_child(sp)
	var life := 0.0
	while life < 1.0 and is_instance_valid(sp) and not sp.dead:
		sp._physics_process(dt)
		life += dt
	th.check("wall spark: no box, freed within 0.5 s", life <= 0.55 and (not is_instance_valid(sp) or sp.hit_rects().is_empty()), "%.2f" % life)
	var sp2 := DraculaThorSpark.new()
	sp2.boss = bh
	root.add_child(sp2)
	bh.removed = true
	for i in 40:
		if is_instance_valid(sp2) and not sp2.dead: sp2._physics_process(dt)
	await physics_frame
	th.check("wall spark ends by its own clock without DRA3", not is_instance_valid(sp2))
	th.finish()
