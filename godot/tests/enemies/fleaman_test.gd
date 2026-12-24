# Headless test: godot --headless --path godot --script res://tests/enemies/fleaman_test.gd   (docs/roadmap/M1/20)
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 300.0

func _make(param: int, target: Node2D, y := FLOOR) -> EnemyFleaman:
	var e := EnemyFleaman.new()
	e.param = param
	e.position = Vector2(200, y)
	e.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	root.add_child(e)
	e.setup("res://assets/enemies/nirus", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/nirus/enemy.json")), target)
	return e

func _init() -> void:
	var target := Node2D.new()
	target.position = Vector2(1000, FLOOR)
	root.add_child(target)
	var e := _make(0, target)
	th.check("EnemyParam HP 5 ATK 8", e.max_hp == 5.0 and e.atk == 8.0, "%s %s" % [e.max_hp, e.atk])
	var top := FLOOR
	for i in 120:
		await physics_frame
		top = minf(top, e.position.y)
	th.check("mode 0 hops in place", e.state == EnemyFleaman.S_HOP and absf(e.position.x - 200.0) < 0.01, "state=%d x=%.1f" % [e.state, e.position.x])
	th.check("hop is vertical table 3..5", e.last_jump >= 3 and e.last_jump <= 5, str(e.last_jump))
	th.check("hop height <= 450^2/3000 = 67.5 px", FLOOR - top <= 68.0 and FLOOR - top > 2.0, str(FLOOR - top))
	var ses: Array = []
	e.on_se = func(id: int, _p: Vector2) -> void: ses.append(id)
	target.position = Vector2(350, FLOOR)
	for i in 120: await physics_frame
	th.check("player in 200 box -> chase", e.state == EnemyFleaman.S_CHASE, "state=%d" % e.state)
	var vmax := 0.0
	for i in 300:
		await physics_frame
		vmax = maxf(vmax, e.vel.y)
	th.check("chase landings play SE 0x9a", ses.size() >= 2 and ses.all(func(x): return x == 0x9a), str(ses))
	th.check("fall speed capped at 250", vmax <= 250.0 and vmax > 0.0, str(vmax))
	# chase pick (0x8233ed90): vx keeps the table sign; vertical bias only in normal mode
	var k := _make(0, target)
	k.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
	var vert_n := 0
	var vert_h := 0
	var signed_ok := true
	for i in 3000:
		k.hard = false
		k._chase_jump()
		if k.last_jump >= 3 and k.last_jump <= 5: vert_n += 1
		var tj: Vector2 = EnemyFleaman.JUMPS[k.last_jump]
		signed_ok = signed_ok and k.jump_v.y == tj.y and absf(k.jump_v.x) == absf(tj.x)
		k.hard = true
		k._chase_jump()
		if k.last_jump >= 3 and k.last_jump <= 5: vert_h += 1
	th.check("vx from the table, not along facing", signed_ok)
	th.check("normal mode: more vertical hops (1/3 + 2/3*1/3 = 5/9)", vert_n > 1500 and vert_n < 1850, str(vert_n))
	th.check("hard mode: 1/3 vertical", vert_h > 850 and vert_h < 1150, str(vert_h))
	# probe 0x8233f808: room at part 0 + (vx, 0) vs the spawn room (not a 16 px wall / edge test)
	k.position.x = 300.0
	k.room_at = func(p: Vector2) -> int: return 0 if p.x < 350.0 else 1
	k.spawn_room = -999
	th.check("room probe: vx 30 stays in the room, vx 150 leaves it", not k._blocked_ahead(30.0) and k._blocked_ahead(150.0) and not k._blocked_ahead(-150.0), "")

	k.queue_free()

	var c := _make(1, Node2D.new())
	for i in 60: await physics_frame
	th.check("mode 1 crouches", c.state == EnemyFleaman.S_CROUCH and c.position.y == FLOOR, "state=%d" % c.state)
	c.receive_hit(1.0)
	th.check("hit wakes it", c.state == EnemyFleaman.S_CHASE, "state=%d" % c.state)

	var d := _make(2, Node2D.new(), FLOOR - 100.0)
	await physics_frame
	await physics_frame
	# state 3 (0x8233eac0) only waits while the point is inside a floor (fleaman_head_probe_test); in the air it starts hopping at once
	th.check("mode 2 in the air: state 2 at once", d.state == EnemyFleaman.S_HOP, "state=%d" % d.state)
	var d_landed := false
	for i in 300:   # random hops: 120 frames were not always enough
		await physics_frame
		if d.position.y == FLOOR: d_landed = true
	th.check("mode 2 hops down to the floor", d_landed, "state=%d y=%.1f" % [d.state, d.position.y])
	d.kill()
	th.check("death removes", d.removed and not d.visible)
	# vt+0xb0 0x8233fc70: 200 px box around part 0 from the player body centre (+0x60), AND the same room id
	var pl := Player.new()
	var q := _make(0, pl)
	q.position = Vector2(780, FLOOR)
	pl.position = Vector2(780, FLOOR + 200)   # feet 200 below, body centre 179.5 below = 190.5 under part 0 (the pivot, 11 above the feet): inside by the centre
	var by_centre := q._player_near()
	var sh := StageHit.new()
	sh.w = 100; sh.h = 50
	sh.data = PackedByteArray(); sh.data.resize(sh.w * sh.h * 2)
	for ty in sh.h:
		for tx in sh.w:
			sh.data[(ty * sh.w + tx) * 2] = 1 if tx < 50 else 2
	q.hit = sh
	pl.position = Vector2(830, FLOOR)
	var other_room := q._player_near()
	pl.position = Vector2(730, FLOOR)
	th.check("notice box from the body centre, same room only", by_centre and not other_room and q._player_near())
	q.hit = null
	q.target = null
	pl.free()
	th.finish()
