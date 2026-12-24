# Headless test: godot --headless --path godot --script res://tests/enemies/white_dragon_test.gd   (docs/enemies/wdrag.md, roadmap M4/01)
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(700, 260)
	root.add_child(target)
	var shots := []
	var d := EnemyWhiteDragon.new()
	d.position = Vector2(500, 200)
	d.facing = 1
	d.is_solid = func(p: Vector2) -> bool: return p.x < 480.0   # wall on the left
	d.spawn_shot = func(s) -> void:
		root.add_child(s)
		shots.append(s)
	root.add_child(d)
	d.setup("res://assets/enemies/wdrag", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/wdrag/enemy.json")), target)
	# the player's contact check / debug overlay can query before the dragon's first physics frame (crash index 18 / 0, V 2026-10-30)
	th.check("boxes before the first frame (init on first use)", d.boxes().size() >= 0 and d.neck_boxes().size() >= 0 and d.base.size() == 19)
	await physics_frame
	await physics_frame
	th.check("root snapped to the wall face", is_equal_approx(d.position.x, 480.0), str(d.position.x))
	th.check("19 nodes, 8 px apart along the facing", d.base.size() == 19 and is_equal_approx(d.base[18].x, 144.0), str(d.base[18]))
	th.check("weights: 0.01 i (i < 3), 0.0030247 i^2 + 0.02", is_equal_approx(d.weight[2], 0.02) and absf(d.weight[18] - 1.0) < 0.001, "%f %f" % [d.weight[2], d.weight[18]])
	th.check("oscillator ranges", d.amp_a.e >= 50.0 and d.amp_a.e <= 75.0 and d.amp_b.e >= 15.0 and d.amp_b.e <= 25.0 and d.spd_a.e >= 1.2 * PI and d.spd_a.e <= 1.6 * PI)
	# idle: the head moves, the root stays, node 17 trails behind the head
	var h0 := d.head_world()
	for i in 60: await physics_frame
	th.check("idle: head moves, root fixed", d.head_world().distance_to(h0) > 1.0 and d.world(0).distance_to(d.position) < 0.5, "%s %s" % [d.head_world(), d.world(0)])
	th.check("neck follows (node 17 displaced)", d.disp[17].length() > 0.5, str(d.disp[17]))
	# attacks: player in the room -> breath or lunge after 2 s
	var breath := false
	var particles := false
	var strike := false
	var strike_len := 0.0
	d.rng.seed = 5
	for i in 4000:
		await physics_frame
		if d.state == EnemyWhiteDragon.S_BREATH and d.spray != null: breath = true
		for s in shots:
			if is_instance_valid(s) and not (s is EnemySpray): particles = true
		if d.state == EnemyWhiteDragon.S_LUNGE and d.sub == 6:
			strike = true
			strike_len = maxf(strike_len, d.head_world().distance_to(d.world(0)))
		if breath and particles and strike and d.state == EnemyWhiteDragon.S_IDLE: break
	th.check("breath: spray emitter on, fire particles", breath and particles)
	th.check("lunge: neck strikes out to 18 x 10.4 px along the aim", strike and absf(strike_len - 187.2) < 0.5, str(strike_len))
	th.check("back to idle", d.state == EnemyWhiteDragon.S_IDLE, str(d.state))
	# draw depth (0x82368ea0 / 0x8236c058 / 0x82369d90): head in front of the neck only while its z lane < 0; neck quads sorted by z, largest first
	var seen_front := false
	var seen_back := false
	var sorted_ok := true
	for i in 400:
		await physics_frame
		if d.state == EnemyWhiteDragon.S_LUNGE:
			continue
		var zh: float = d.zdisp[EnemyWhiteDragon.HEAD]
		if zh < 0.0 and d.pivot.z_index == 1: seen_front = true
		if zh > 0.0 and d.pivot.z_index == -1: seen_back = true
		for k in d.draw_order.size() - 1:
			if d.zdisp[d.draw_order[k]] < d.zdisp[d.draw_order[k + 1]]: sorted_ok = false
	th.check("head in front while z < 0, behind the neck while z > 0; neck drawn back to front by z", seen_front and seen_back and sorted_ok, "%s %s %s" % [seen_front, seen_back, sorted_ok])
	var hard := false
	for s in shots:
		if is_instance_valid(s) and s.has_method("take_player_hit"): hard = true
	th.check("rule 9: spray particles are not breakable (no flag 8)", not hard)
	# neck quads: right facing upright; left facing = mirrored in x (not turned upside down)
	var h1: Node2D = d.neck[5]
	th.check("neck quad facing right: upright, not mirrored", h1.scale.x > 0.0 and h1.global_transform.y.y > 0.0)
	var l := EnemyWhiteDragon.new()
	l.position = Vector2(1500, 200)
	l.facing = -1
	l.is_solid = func(p: Vector2) -> bool: return p.x > 1520.0   # wall on the right
	l.spawn_shot = d.spawn_shot
	root.add_child(l)
	l.setup("res://assets/enemies/wdrag", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/wdrag/enemy.json")), target)
	for i in 3: await physics_frame
	var h2: Node2D = l.neck[5]
	th.check("neck quad facing left: mirrored in x, still upright", h2.global_transform.x.x < 0.0 and h2.global_transform.y.y > 0.0, str(h2.global_transform))
	# neck contact at half ATK, head at full
	var hr := d.boxes()
	th.check("head box exists", not hr.is_empty())
	var nb := d.neck_boxes()
	th.check("neck boxes alternate (5 / 4 nodes)", nb.size() == 5 or nb.size() == 4, str(nb.size()))
	if not nb.is_empty() and d.boxes().size() > 0:
		d.atk = 101.0
		var pr: Rect2 = nb[0]
		var only_neck := not HitCheck.any(d.contact_boxes(), pr)
		var got := d.contact_damage(pr, 0.0, 0.0, 9999.0)
		var want := CvDamage.enemy_hits_player(50.0, 0x40000001, 0.0, 0.0, 9999.0, [])
		th.check("neck power is int(ATK x 0.5) (101 -> 50, not 50.5)", not only_neck or got == want, "%s %s" % [got, want])
	d.receive_hit(9999.0)
	th.check("death state 5", d.state == EnemyWhiteDragon.S_DEAD)
	for i in 3: await physics_frame
	var fl: Debris = null
	for c in root.get_children():
		if c is Debris: fl = c
	th.check("the head is flung straight up at 150 px/s (0x8236a858: 0x82247d00 launch vector (0, -150)), spin within +-2 pi", fl != null and absf(d._head_v.y + 150.0) <= 280.0 * 3.0 / 60.0 + 0.01 and d._head_v.x == 0.0 and absf(d._head_spin) <= TAU, str(d._head_v))
	th.check("the piece is OPD frame 0 (closed mouth)", fl != null and fl.texture == d.sf.get_frame_texture("a001", 0))
	var vy0 := d._head_v.y
	for i in 30: await physics_frame
	th.check("gravity 280 px/s^2 (+0xf354, 0x8236ad00)", absf(d._head_v.y - vy0 - 140.0) < 0.1, "%.2f -> %.2f" % [vy0, d._head_v.y])
	for i in 60: await physics_frame
	th.check("no fade: the piece is still there at full alpha after 1.5 s", is_instance_valid(fl) and fl.modulate.a == 1.0)
	th.check("a head that touches no terrain counts no contact (+0xfcf8 = 0, the kill hit does not count) and the last explosion waits", not d.removed and d.hits == 0, str(d.hits))
	for i in 220: await physics_frame
	th.check("no timeout even after the last neck pop", not d.removed and not d.shown[0])
	d._on_part_contact()
	d._death(0.0)
	th.check("one contact leaves the dragon active", not d.removed)
	d._on_part_contact()
	var at := d._head_c
	d._death(0.0)
	th.check("two contacts end the wait", d.removed and not d.visible)
	var burst: FxBurst = null
	for c in root.get_children():
		if c is FxBurst: burst = c
	th.check("the last explosion is at the piece, not at the neck's end; the piece is gone", burst != null and burst.global_position.distance_to(at) < 1.0 and at.distance_to(d.head_world()) > 50.0 and (not is_instance_valid(fl) or fl.is_queued_for_deletion()), "%s %s" % [burst.global_position if burst != null else "-", at])
	var early := EnemyWhiteDragon.new()
	root.add_child(early)
	early.setup("res://assets/enemies/wdrag", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/wdrag/enemy.json")), target)
	early._ensure_init()
	early.receive_hit(9999.0)
	early._death(0.0)
	early._death(0.0)
	early._on_part_contact()
	early._on_part_contact()
	early._death(0.0)
	th.check("contacts finish between pops with nodes remaining", early.removed and early.shown[0] and early.death_i >= 0)
	early.queue_free()
	d.queue_free()
	for i in 300: await physics_frame
	var left := 0
	for c in root.get_children():
		if c is FxBurst or c is FxSprite or c is FxBlob or c is Debris:
			left += 1
	th.check("explosions and the flung head free themselves after the dragon is gone", left == 0, str(left))
	# wall snap 0x82368278: 16 px steps, edge probe 0x823c2468 / 0x823c2720
	var sh := StageHit.new()
	sh.w = 100
	sh.h = 30
	sh.data.resize(100 * 30 * 2)
	sh.set_type(30, 12, 3)   # solid tile x 480..495
	sh.set_type(70, 12, 3)   # solid tile x 1120..1135
	var sr := EnemyWhiteDragon.new()
	sr.position = Vector2(700, 200)   # y 200 = row 12
	sr.facing = 1
	sr.hit = sh
	sr._snap_to_wall()
	th.check("wall snap facing right: x steps 700, 684 ... 492 (tile 30), x = 492 + 4 = 496 (tile face)", sr.position.x == 496.0, str(sr.position.x))
	var sl := EnemyWhiteDragon.new()
	sl.position = Vector2(700, 200)
	sl.facing = -1
	sl.hit = sh
	sl._snap_to_wall()
	th.check("wall snap facing left: x steps 700, 716 ... 1124 (tile 70), x = 1124 + (-1 - 4) + 1 = 1120", sl.position.x == 1120.0, str(sl.position.x))
	sr.free()
	sl.free()
	th.finish()
