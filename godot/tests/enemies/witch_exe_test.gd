# Headless test: godot --headless --path godot --script res://tests/enemies/witch_exe_test.gd   (docs/enemies/majo.md, checklist 2026-11-02)
# HP row 26 (23); spawn hovers in place (no first-frame drop: Load = base 0x82240b88, no drop probe, +0x1b0 stays 0); boxes per frame
# (frame 5 reversed, the 2-box split, the 1-box = body + contact, the death frames 28..33 keep body + contact); facing mirrors the sprite
# and boxes about the part point (every pivot (0, 0), _pivot_x 0); the two p_com00 smoke bursts free themselves; the death slide keeps vy 2;
# the heal probes 0..196 and places the zone at the probe row + 7; the orb is not breakable (rule 9).
extends SceneTree
var th := TestHarness.new(self)

const DIR := "res://assets/enemies/majo"
const FLOOR := 300.0

func _make(pos: Vector2, target: Node2D) -> EnemyWitch:
	var e := EnemyWitch.new()
	e.position = pos
	e.facing = -1
	e.is_solid = func(q: Vector2) -> bool: return q.y >= FLOOR
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	root.add_child(e)
	e.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target)
	return e

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(5000, FLOOR)
	root.add_child(target)
	var e := _make(Vector2(1000, 200), target)
	await physics_frame
	await physics_frame
	th.check("HP from row 26 (23)", e.max_hp >= 23.0, str(e.max_hp))
	# spawn: hover in place, no floor drop (the majo Load is base 0x82240b88, no drop box, so the base first-frame drop never runs)
	th.check("spawn: hovers at the set.dat point (no first-frame drop)", e.position == Vector2(1000, 200), str(e.position))
	# facing: Init 0x822e7df0 writes no facing; the part flags stay 0 (art faces left) whatever the set.dat flip is
	var l := _make(Vector2(1100, 200), target)
	l.facing = 1   # set.dat flip 1
	await physics_frame
	th.check("spawn faces left whatever the set.dat flip is", l.facing == -1, str(l.facing))
	# boxes per OPD frame (freeze the AI, show a fixed frame; facing -1 = unmirrored, boxes at position + frame box)
	e.set_physics_process(false)
	e.facing = -1
	e.show_frame(5)   # box 0 = broom, box 1 = torso (REVERSED)
	th.check("frame 5: body = broom, contact = torso (reversed)", e.hurt_boxes() == [Rect2(Vector2(978, 179), Vector2(44, 8))] and e.contact_boxes() == [Rect2(Vector2(987, 156), Vector2(20, 40))], "%s %s" % [str(e.hurt_boxes()), str(e.contact_boxes())])
	e.show_frame(6)   # box 0 = torso, box 1 = broom
	th.check("frame 6: body = torso, contact = broom", e.hurt_boxes() == [Rect2(Vector2(987, 156), Vector2(20, 40))] and e.contact_boxes() == [Rect2(Vector2(978, 179), Vector2(44, 8))], "%s %s" % [str(e.hurt_boxes()), str(e.contact_boxes())])
	e.show_frame(15)  # one box: body AND contact
	th.check("frame 15: one torso box is body and contact", e.hurt_boxes() == [Rect2(Vector2(987, 156), Vector2(20, 40))] and e.contact_boxes() == [Rect2(Vector2(987, 156), Vector2(20, 40))], str(e.boxes()))
	e.show_frame(28)  # death frame: one 24x24 box, still body + contact (no dead override in the exe 0x82245af8)
	th.check("death frame 28: one 24x24 box is body and contact", e.hurt_boxes() == [Rect2(Vector2(988, 176), Vector2(24, 24))] and e.contact_boxes() == [Rect2(Vector2(988, 176), Vector2(24, 24))], str(e.boxes()))
	# facing mirrors about the part point (pivot (0, 0)); _pivot_x returns 0, not the body box centre
	th.check("mirror axis = the part point (_pivot_x 0)", e._pivot_x() == 0.0)
	e.show_frame(6)
	e.facing = -1
	var bl: Rect2 = e.hurt_boxes()[0]
	e.facing = 1
	var br: Rect2 = e.hurt_boxes()[0]
	th.check("facing mirrors the body box about position.x", absf(bl.position.x - (e.position.x - 13.0)) < 0.01 and absf(br.position.x - (e.position.x - 7.0)) < 0.01, "%s -> %s" % [str(bl), str(br)])
	# death smoke: entry + vanish bursts, each frees itself (before any other FxSprite exists)
	var w := _make(Vector2(3000, 200), target)
	w.spawn_shot = func(s: Node) -> void: root.add_child(s)
	w.is_solid = func(q: Vector2) -> bool: return q.y >= FLOOR or q.x >= 3060.0   # wall 60 px ahead
	await physics_frame
	w.facing = 1   # set after Init (Init forces the spawn facing left)
	w.kill()
	th.check("death entry smoke burst", w.smokes >= 1, str(w.smokes))
	for i in 300:
		await physics_frame
		if w.removed:
			break
	th.check("vanish smoke burst (state 5, part 0 - (12, 12))", w.smokes >= 2 and w.removed, "smokes=%d removed=%s" % [w.smokes, w.removed])
	for i in 120:   # life <= 1.2 s: every smoke frees itself
		await physics_frame
	var left_fx := root.get_children().filter(func(c): return c is FxSprite).size()
	th.check("smoke bursts free themselves", left_fx == 0, "left=%d" % left_fx)
	# death slide: vy 2 (0x822e9158 sub 10), vel.x = heading x speed only
	var d := _make(Vector2(2000, 200), target)
	d.spawn_shot = func(s: Node) -> void: root.add_child(s)
	d.is_solid = func(q: Vector2) -> bool: return q.y >= FLOOR or q.x >= 2060.0   # wall 60 px ahead
	await physics_frame
	d.facing = 1   # set after Init (Init forces the spawn facing left)
	d.kill()
	var vy_seen := 0.0
	for i in 300:
		await physics_frame
		if d.state == EnemyWitch.S_DEATH and d.sub == 1:
			vy_seen = d.vel.y
			break
	th.check("death slide: vy = 2.0 (was 0)", is_equal_approx(vy_seen, 2.0), str(vy_seen))
	for i in 300:
		await physics_frame
		if d.removed:
			break
	var slope: EnemyWitch = _make(Vector2(160, FLOOR), target)
	slope._ensure_init()
	slope.hit = TestHarness.flat_floor(304)
	slope.sub = 1
	slope.speed = EnemyWitch.V0
	for dir: int in [-1, 1]:
		slope.heading = Vector2(dir, 0)
		for flag: int in [0x40, 0x80, 0xc0, 3]:
			slope.hit.set_grid_type(10, int(FLOOR) >> 4, flag)
			slope._death(0.0)
			th.check_eq("slide %d raw %d" % [dir, flag], slope.vel, Vector2(dir * (56 if flag & 0xc0 else 80), 2))
	slope.queue_free()
	# heal: probes 0..196, places the zone at the probe row + 7 (the exe y += 7 before the result counts, 0x822e8c18)
	var h := _make(Vector2(1000, 200), target)
	h.want_heal = true
	var zones: Array = []
	h.spawn_shot = func(s: Node) -> void: zones.append(s); root.add_child(s)
	h.is_solid = func(q: Vector2) -> bool: return q.y >= 396.0   # 200 + 196: only the last probe hits
	h._enter(EnemyWitch.S_HEAL)
	h._heal(0.0)
	th.check("heal: the 196 px probe finds a floor the 189 px loop would miss", h.heals == 1 and zones.size() == 1 and is_instance_valid(zones[0]), "heals=%d" % h.heals)
	if zones.size() == 1 and is_instance_valid(zones[0]):
		th.check("heal zone at the probe row + 7 (200 + 196 + 7)", is_equal_approx(zones[0].position.y, 200.0 + 196.0 + 7.0), str(zones[0].position))
	var h2 := _make(Vector2(1000, 200), target)
	h2.spawn_shot = func(s: Node) -> void: root.add_child(s)
	h2.is_solid = func(q: Vector2) -> bool: return q.y >= 404.0   # 200 + 204: past the last probe -> no floor
	h2._enter(EnemyWitch.S_HEAL)
	h2._heal(0.0)
	th.check("heal: no floor within 200 px -> idle", h2.heals == 0 and h2.state == EnemyWitch.S_IDLE, "heals=%d state=%d" % [h2.heals, h2.state])
	# orb: not breakable by the player (flags 0x40000001, no bit 3 = 8, no HP / hurt rect)
	var orb := EnemyEnergyFlow.make_enemy(1, 10.0, Vector2.ZERO, func() -> Array: return [])
	th.check("orb: not breakable (no flag bit 3 = 8, no hurt_rect / take_player_hit)", (orb.flags & 8) == 0 and not orb.has_method("hurt_rect") and not orb.has_method("take_player_hit") and not ("hp" in orb), "flags=%x" % orb.flags)
	orb.free()
	# cleanup so the headless run exits cleanly
	for c in root.get_children():
		if c != target:
			c.queue_free()
	await physics_frame
	await physics_frame
	th.finish()
