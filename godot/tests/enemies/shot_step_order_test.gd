# Headless: godot --headless --path godot --script res://tests/enemies/shot_step_order_test.gd
# The order of one shot update in the original (base 0x824822b8 then 0x824823a0): slot +0x64, base gravity (+0x106), move, slot +0x68, tile contact.
# Seed ball (0x824faa08 is slot +0x68 and moves the ball itself, after the base move) and Minotaur rock (0x824ee470 is slot +0x64, bounce 0x824eea70,
# knock 0x824eeea8). Expected values are worked out here from the raw routines, not taken from the shots.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: quit(1))
	await process_frame
	_ball_path()
	_ball_burst()
	_rock_path()
	_rock_knock()
	_rock_push_out()
	_scythes()
	_cast_fireball()
	_doll()
	_pillar()
	_dlc()
	th.finish()

func _ball_path() -> void:
	var b := EnemySeedBall.make(Vector2(100, 100), 1, 60.0, 5.0)
	root.add_child(b)
	var v := Vector2(cos(PI / 6.0), -sin(PI / 6.0)) * 60.0
	var p := Vector2(100, 100)
	for i in 60:
		if i > 0:
			p += v * DT        # base move; the first update has no speed yet
		v.y += 250.0 * DT
		p += v * DT            # the ball's own move
		b._physics_process(DT)
	th.check("seed ball: moved twice per update (60 updates)", b.position.distance_to(p) < 0.05, "%s want %s" % [b.position, p])
	b.free()

func _ball_burst() -> void:
	var b := EnemySeedBall.make(Vector2(100, 100), 1, 60.0, 5.0)
	root.add_child(b)
	b.is_solid = func(_p: Vector2) -> bool: return true   # a contact in every update
	SePlayer.played.clear()
	var dead_at := -1
	for i in 6:
		b._physics_process(DT)
		if b.dead:
			dead_at = i
			break
	var hop := SePlayer.played.count("SE_EN_SHOKUJINBANA_HANE")
	th.check("seed ball: three contacts, three bounce sounds, burst in the update after the third", hop == 3 and dead_at == 3 and SePlayer.played.count("SE_EN_SHOKUJINBANA_ENJYOU") == 1, "hops %d burst update %d %s" % [hop, dead_at, SePlayer.played])

func _grid(floor_row: int) -> StageHit:
	var sh := StageHit.new()
	sh.w = 60
	sh.h = 40
	sh.data.resize(sh.w * sh.h * 2)
	for y in range(floor_row, sh.h):
		for x in sh.w:
			sh.data[(y * sh.w + x) * 2 + 1] = 3
	return sh

func _rock(at: Vector2, v: Vector2, floor_row := 39) -> EnemyMinoShot:
	var r := EnemyMinoShot.new()
	r.launch(at, v, 10.0)
	var g := _grid(floor_row)
	r.stage_hit = g
	r.is_solid = g.point
	r.set_physics_process(false)
	root.add_child(r)
	return r

func _rock_path() -> void:
	var r := _rock(Vector2(200, 200), Vector2(50, -100))
	var p := Vector2(200, 200)
	var v := Vector2(50, -100)
	for i in 30:
		if i > 0:
			v.y += 5.0         # state 0 only sets the speed up
		p += v * DT
		r.step()
	th.check("rock: free flight (30 updates)", r.position.distance_to(p) < 0.01, "%s want %s" % [r.position, p])
	r.free()

func _rock_knock() -> void:
	var r := _rock(Vector2(200, 200), Vector2(50, -100))
	r.step()
	r.take_player_hit(1.0, 0, Vector2.ZERO)   # no push vector: x -0.5, base gravity on
	var v := Vector2(-25, 50)
	var p := r.position
	var t := 0.0
	for i in 20:
		v.y += 5.0
		t += DT
		v.y += 9.8 * t
		p += v * DT
		r.step()
	th.check("rock: a knocked rock also falls with the base gravity", r.vel.distance_to(v) < 0.01 and r.position.distance_to(p) < 0.01, "%s want %s" % [r.vel, v])
	r.free()

func _rock_push_out() -> void:
	# floor top at y 320. The probe 10 px below the rock runs before the move; the push-out 0x82483aa0 looks at the rock's own point, still above the floor.
	var r := _rock(Vector2(200, 309), Vector2(50, 200), 20)
	r.step()                                   # state 0: only the move, to y 312.33
	var y0 := r.position.y
	r.step()
	th.check("rock: the floor probe bounces it before it moves", r.bounces == 1 and is_equal_approx(r.vel.y, -20.5) and absf(r.position.y - (y0 - 20.5 * DT)) < 0.01, "n %d v %s y %.2f from %.2f" % [r.bounces, r.vel, r.position.y, y0])
	r.free()
	# the rock's point is inside the floor (y 325): the bounce lifts it to the free row above (y 325 -> 319)
	var r2 := _rock(Vector2(200, 325), Vector2(50, 0), 20)
	r2.age = 1.0
	r2.set("started", true)
	r2.step()
	th.check("rock: a bounce pushes it out of the floor", r2.position.y < 320.0, "y %.2f n %d" % [r2.position.y, r2.bounces])
	r2.free()

## Scythe class 0x824efe18: the end of the flight time (0x824f0360) leaves the speed alone, so it drifts on while the anim runs backwards; only a wall
## (0x824f09b8) stops it.
func _scythes() -> void:
	var s := DeathScythe.make(2, Vector2(100, 100), Vector2.RIGHT, false, 1.0, null)
	s.set_physics_process(false)
	root.add_child(s)
	s.state = 2
	s.vel = Vector2(96, 0)
	s.t = 10.0
	s._physics_process(DT)
	var x0 := s.position.x
	for i in 12:
		s._physics_process(DT)
	th.check("Death's scythe drifts on while it vanishes", s.state == 3 and absf(s.position.x - x0 - 96.0 * 12 * DT) < 0.01, "state %d dx %.2f" % [s.state, s.position.x - x0])
	s.free()
	for wall in [false, true]:
		var c := CharlotteDeathscythe.new()
		c.heading = Vector2.RIGHT
		c.position = Vector2(100, 100)
		if wall:
			c.is_solid = func(_p: Vector2) -> bool: return true
		c.set_physics_process(false)
		root.add_child(c)
		c.state = 2
		c.vel = Vector2(96, 0)
		c.t = 0.0 if wall else 5.0
		c.step(DT)
		var cx := c.position.x
		for i in 12:
			c.step(DT)
		var want := 0.0 if wall else 96.0 * 12 * DT
		th.check("Charlotte's scythe %s" % ("stops at a wall" if wall else "drifts on after its flight time"), c.state == 3 and absf(c.position.x - cx - want) < 0.01, "state %d dx %.2f want %.2f" % [c.state, c.position.x - cx, want])
		c.free()

## Dracula form 2's cast fireball, tile slot 0x824bb568: where the flame chain starts.
func _cast_fireball() -> void:
	var floor_at := _grid(20)                      # floor top y 320
	var wall := _grid(39)
	for y in range(0, 39):                         # a wall from x 320 on
		for x in range(20, wall.w):
			wall.data[(y * wall.w + x) * 2 + 1] = 3
	for c in [["on the floor: the chain starts at the surface", floor_at, Vector2(200, 316), 1], ["into a tall wall: no chain", wall, Vector2(316, 200), 0]]:
		var made := []
		var b := DraculaCastFireball.new()
		b.position = c[2]
		b.is_solid = (c[1] as StageHit).point
		b.spawn_shot = func(s: Node2D) -> void: made.append(s)
		b.set_physics_process(false)
		root.add_child(b)
		for i in 10:
			b._physics_process(DT)
			if b.dead: break
		var ok: bool = b.dead and made.size() == int(c[3])
		if ok and made.size() == 1:
			ok = is_equal_approx(made[0].position.y, 319.0)
		th.check("cast fireball " + str(c[0]), ok, "made %d %s" % [made.size(), str(made[0].position) if made.size() > 0 else ""])
		for m in made: m.free()

## Puppet Master's doll 0x824ba138: no region and not mirrored while it pops out; in flight it aims from the point it is drawn at (with the bob) and turns its
## picture only with each new speed (every 1.4 s).
func _doll() -> void:
	var t := Node2D.new()
	t.position = Vector2(400, 200)
	root.add_child(t)
	var d := PuppetDoll.make("res://assets/enemies/boss_puppet", Vector2(200, 200), t, 5.0)
	d.set_physics_process(false)
	root.add_child(d)
	d._physics_process(DT)
	th.check("doll: harmless and unmirrored while it pops out", d.state == 1 and d.hit_rects().is_empty() and d.hurt_rect().size == Vector2.ZERO and not d.spr.flip_h, "state %d flip %s" % [d.state, d.spr.flip_h])
	d.spr.stop()
	d._physics_process(DT)
	th.check("doll: mirrored toward a player on the right once it flies", d.state == 2 and d.spr.flip_h, "state %d flip %s" % [d.state, d.spr.flip_h])
	d.sp_t = 0.0
	d.path = Vector2(300, 200)
	d.position = Vector2(300, 240)   # 40 px of bob below its path
	d.dir = Vector2.RIGHT
	t.position = Vector2(400, 200)
	d._physics_process(DT)
	th.check("doll: aims from its bobbing point (up here)", d.dir.y < -0.0001, str(d.dir))
	t.position = Vector2(100, 200)
	for i in 5: d._physics_process(DT)
	th.check("doll: keeps its picture until the next speed", d.spr.flip_h)
	for i in 90: d._physics_process(DT)
	th.check("doll: turned with the next speed", not d.spr.flip_h or d.dead)
	d.free()
	t.free()

## Pillar 0x824c11c0 state 5: the base flames shrink 1 / s while the column closes 2 / s.
func _pillar() -> void:
	var p := DraculaPillarCtl.DraculaPillar.new()
	p.base_pt = Vector2(200, 300)
	p.set_physics_process(false)
	root.add_child(p)
	p._reset_flames()
	for f in p.flames:
		f.k = 1.0
		f.on = true
	p.state = 5
	p.w = 1.0
	for i in 15: p._physics_process(DT)
	th.check("pillar: its flames shrink with the column", absf(p.flames[0].k - 0.75) < 0.01 and absf(p.w - 0.5) < 0.01, "k %.2f w %.2f" % [p.flames[0].k, p.w])
	p.free()

## DLC shots: 0x85492678 (a Beelzebub fly that pops) leaves the speed alone, so it drifts on while it fades; Ukobach's flame takes the shell's tile test
## (0x824823a0 / 0x82482ac0), where a jump-through floor cell (type 1) counts as a contact.
func _dlc() -> void:
	var f := DllShotPsBeelFly.new()
	f.position = Vector2(100, 100)
	f.set_physics_process(false)
	root.add_child(f)
	f.slot = 0
	f.state = DllShotPsBeelFly.S_PATH
	f.vel = Vector2(400, 0)
	f._pop(false)
	for i in 12: f._physics_process(DT)
	th.check("fly: drifts on while it fades", not f.dead and absf(f.position.x - 100.0 - 400.0 * 12 * DT) < 0.01, "x %.2f" % f.position.x)
	f.free()
	var g := _grid(39)
	g.data[(12 * g.w + 12) * 2 + 1] = 1
	var u := DllShotPsUkobach.make(Vector2(200, 200), false, 5.0)
	u.hit = g
	u.is_solid = g.point
	u.set_physics_process(false)
	root.add_child(u)
	u._physics_process(DT)
	th.check("Ukobach's flame: goes out inside a jump-through floor cell", u.state == 1, "state %d" % u.state)
	u.free()
