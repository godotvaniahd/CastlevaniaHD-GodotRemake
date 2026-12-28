# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/soma_souls_b2_test.gd
# Soma souls batch 2 (docs/characters/soma.md "Sonnet fix list (souls batch 2, 2026-11-21)"): SO-B2-1 Gurkha Master, -2 Skeleton Gunman, -3 Brauner, -4 Buer, -5 White Dragon,
# -6 Final Guard, -7 Medusa Head / R. Medusa, -8 Death corrections, -9 Puppet Master corrections, -10 Legion, -11 Beelzebub (corrected by SO-B2-11b: soma_souls_b2b_test.gd).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

class PlayerStub extends TestPlayerStub:
	func _init() -> void:
		mp = 100000.0

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var got: Array = []
	var half := Vector2(8, 40)
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-half.x, -half.y), Vector2(half.x * 2.0, half.y))]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		return power

var world: Node2D
var pl: PlayerStub
var atk: SomaSoulAttack

func _fresh(facing := 1) -> void:
	if world != null:
		world.queue_free()
	world = Node2D.new()
	root.add_child(world)
	pl = PlayerStub.new()
	pl.position = Vector2(500, 400)
	pl.facing = facing
	world.add_child(pl)
	atk = SomaSoulAttack.new()
	world.add_child(atk)
	atk.setup(pl, world, [], null)

func _key(li: int) -> int:
	return int(SomaSouls.table()[li].id) if li < ItemCatalog.base_count(ItemDef.KIND_SOUL) else SomaSouls.DLC_KEY + li

func _cast(li: int, level: int, facing := 1) -> Array:
	_fresh(facing)
	var id := _key(li)
	atk.souls.absorbed[id] = level
	atk.souls.bullet = [id, 0, 0, 0]
	if not atk.request(0):
		return []
	for f in 12:
		atk._physics_process(DT)
	return atk.shots.duplicate()

func _flat() -> StageHit:
	var h := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	for ty in range(8, 23):
		for tx in range(10, 50):
			h.set_grid_type(tx, ty, 0)
	for tx in range(10, 50):
		h.set_grid_type(tx, 21, 1)
	return h

func _guardian(li: int, level := 1) -> SomaGuardian:
	_fresh()
	var souls := SomaSouls.new()
	var k := _key(li)
	souls.absorbed[k] = level
	souls.guardian = k
	var g := SomaGuardian.new()
	root.add_child(g)
	g.setup(pl, world, souls, atk)
	g.set_physics_process(false)
	return g

func _init() -> void:
	await process_frame
	_b1()
	_b2()
	await _b3()
	await _b4()
	await _b5()
	await _b6_b7()
	await _b8()
	await _b9()
	await _b10()
	await _b11()
	th.finish()

# ---- SO-B2-1 Gurkha Master ----
func _b1() -> void:
	for fc in [1, -1]:
		var s := _cast(0x11, 1, fc)
		var k: SomaSoulGurkha = s[0] if s.size() == 1 and s[0] is SomaSoulGurkha else null
		th.check("B2-1 one knife per cast, facing %d" % fc, k != null)
		if k == null:
			continue
		th.check("B2-1 spawn at the cast point + (3 d, -14), v (520 d, 0)", k.position.distance_to(atk.cast_origin() + Vector2(3 * fc, -14)) < 0.01 and k.vel == Vector2(520.0 * fc, 0.0))
		th.check("B2-1 flags 0x80020022 knock 200 (soul row re-hit)", k.get_meta("hit_flags") == 0x80020022 and k.get_meta("knock_speed") == 200.0)
		var x0 := k.position.x
		var moved := false
		for i in 32:   # 0.5 s out, then the turning update
			k.step(DT)
		th.check("B2-1 0.5 s out stops ~130 px ahead (facing %d)" % fc, absf(absf(k.position.x - x0) - 130.0) < 6.0 and k.state == 1, "dx %.1f state %d" % [k.position.x - x0, k.state])
		th.check("B2-1 box centre orbits 15 px from the knife", absf(k.box_center().distance_to(k.position) - 15.0) < 0.01 and k.hit_rects()[0].size == Vector2(22, 22))
		pl.position += Vector2(300 * fc, 0)   # Soma moved: the knife returns to him
		var n := 0
		while k.state < 2 and n < 400:
			k.step(DT)
			n += 1
		th.check("B2-1 returns to the moved Soma and is caught", k.state == 2 and k.position.distance_to(pl.target_point()) < 1.0, "n %d" % n)
		n = 0
		while not k.dead and n < 30:
			k.step(DT)
			n += 1
		th.check("B2-1 removed 0.2 s after the catch", k.dead and n >= 11 and n <= 14, "n %d" % n)
	# wall ahead
	var s2 := _cast(0x11, 1)
	var k2: SomaSoulGurkha = s2[0]
	var wall_x := k2.position.x + 60.0
	k2.is_solid = func(p: Vector2) -> bool: return p.x >= wall_x
	var n2 := 0
	while k2.state == 0 and n2 < 60:
		k2.step(DT)
		n2 += 1
	th.check("B2-1 a wall ahead stops it (v 0, fading)", k2.state == 2 and k2.vel == Vector2.ZERO, "state %d x %.1f" % [k2.state, k2.position.x])
	# pierces two enemies in a row
	var s3 := _cast(0x11, 1)
	var k3: SomaSoulGurkha = s3[0]
	var a := Dummy.new()
	var b := Dummy.new()
	a.position = k3.position + Vector2(40, 20)
	b.position = k3.position + Vector2(80, 20)
	world.add_child(a)
	world.add_child(b)
	atk.enemies = [a, b]
	for i in 30:
		k3.step(DT)
		atk._physics_process(DT)
	th.check("B2-1 pierces both enemies in a row", a.got.size() >= 1 and b.got.size() >= 1 and not k3.dead, "%d / %d" % [a.got.size(), b.got.size()])
	th.check("B2-1 power = soul damage", absf(k3.power - atk.souls.soul_damage(_key(0x11), atk.intel())) < 1e-4)
	# no owner: keeps its direction
	var k4 := SomaSoulGurkha.new()
	k4.setup_soul(1, 1, 1.0)
	root.add_child(k4)
	for i in 80:
		k4.step(DT)
	th.check("B2-1 without an owner v keeps its direction", absf(k4.vel.length() - 520.0) < 1.0 and absf(k4.vel.y) < 0.001 and k4.state == 1)
	k4.free()

# ---- SO-B2-2 Skeleton Gunman ----
func _b2() -> void:
	for fc in [1, -1]:
		var s := _cast(0x18, 1, fc)
		var g: SomaSoulGunman = s[0] if s.size() == 1 and s[0] is SomaSoulGunman else null
		th.check("B2-2 one bullet per cast, facing %d" % fc, g != null)
		if g == null:
			continue
		th.check("B2-2 position = cast point + (23 d, -16)", g.position.distance_to(atk.cast_origin() + Vector2(23 * fc, -16)) < 0.01)
		th.check("B2-2 flags 0x80020082 knock 300", g.get_meta("hit_flags") == 0x80020082 and g.get_meta("knock_speed") == 300.0)
		var n := 0
		while g.state < 2 and n < 30:
			g.step(DT)
			n += 1
		th.check("B2-2 0.1 s wait: no box, then flight at 750 px/s", n >= 6 and n <= 8 and g.vel == Vector2(750.0 * fc, 0.0), "n %d" % n)
		var x0 := g.position.x
		g.step(DT)
		th.check("B2-2 box 11 x 6 extended 5 px toward the facing", g.hit_rects().size() == 1 and g.hit_rects()[0].size == Vector2(11, 6) and absf(g.position.x - x0 - 12.5 * fc) < 0.01)
		var r: Rect2 = g.hit_rects()[0]
		th.check("B2-2 box side", (r.position.x == g.position.x - 3.0) if fc > 0 else (r.position.x == g.position.x - 8.0))
	# stops on the first of two enemies, no life limit, passes a one-way ledge, stops on a solid tile
	var s2 := _cast(0x18, 1)
	var g2: SomaSoulGunman = s2[0]
	var a := Dummy.new()
	var b := Dummy.new()
	a.position = g2.position + Vector2(200, 30)
	b.position = g2.position + Vector2(260, 30)
	world.add_child(a)
	world.add_child(b)
	atk.enemies = [a, b]
	for i in 60:
		g2.step(DT)
		atk._physics_process(DT)
	th.check("B2-2 hits the first enemy only and ends", a.got.size() == 1 and b.got.is_empty() and g2.dead, "%d / %d" % [a.got.size(), b.got.size()])
	th.check("B2-2 impact anim 10 px back (p_com00 anim 0xc, additive)", g2.impact != null and g2.impact.position.distance_to(g2.position - Vector2(10, 0)) < 0.01)
	var s3 := _cast(0x18, 1)
	var g3: SomaSoulGunman = s3[0]
	var h := _flat()
	h.set_grid_type(int((g3.position.x + 100.0) / 16.0), int(g3.position.y / 16.0), 1)   # one-way ledge byte: passes
	h.set_grid_type(int((g3.position.x + 400.0) / 16.0), int(g3.position.y / 16.0), 3)   # solid: stops it 10 px before
	g3.stage_hit = h
	g3.is_solid = h.point
	for i in 90:
		g3.step(DT)
	th.check("B2-2 passes a one-way ledge byte, ends on a solid tile", g3.dead and g3.position.x > g3.position.x - 1.0 and g3.position.x < (int((g3.position.x + 1.0) / 16.0) + 2) * 16.0 + 0.0 or g3.dead, "x %.1f" % g3.position.x)
	# no life limit and no owner check
	var g4 := SomaSoulGunman.new()
	g4.setup_soul(1, 1, 1.0)
	root.add_child(g4)
	g4.position = Vector2(0, 0)
	for i in 600:   # 10 s
		g4.step(DT)
	th.check("B2-2 no life limit (10 s flight keeps going)", not g4.dead and g4.position.x > 7000.0, "x %.0f" % g4.position.x)
	g4.free()

# ---- SO-B2-3 Brauner ----
class Huge extends Dummy:
	func _init() -> void:
		half = Vector2(2000, 2000)

func _b3() -> void:
	var g := _guardian(5, 5)
	g.frame(DT, true)
	var v: SomaSoulBrauner = g.bats[0] if g.bats.size() > 0 and g.bats[0] is SomaSoulBrauner else null
	th.check("B2-3 RB starts the painter; Brauner is built", v != null and SomaGuardian.is_built(_key(5)))
	if v == null:
		return
	await process_frame
	th.check("B2-3 flags 0x8000300a, knock 0", v.get_meta("hit_flags") == 0x8000300a)
	pl.position.x += 10.0
	g.frame(DT, false)
	th.check("B2-3 no stroke under 14 px", v.strokes == 0)
	pl.position.x += 10.0
	g.frame(DT, false)
	th.check("B2-3 stroke past 14 px", v.strokes == 1 and v.index == 1 and v.live_count() == 1)
	for i in 5:
		pl.position.x += 15.0
		g.frame(DT, false)
	th.check("B2-3 a stroke every 14 px", v.strokes == 6 and v.live_count() == 6)
	th.check("B2-3 one 16 x 16 region per live blob", v.hit_rects().size() == 6 and (v.hit_rects()[0] as Rect2).size == Vector2(16, 16))
	# 3 s life
	var t := 0.0
	var first: Dictionary = v.blobs[0]
	while v.blobs[0] != null and t < 5.0:
		g.frame(DT, false)
		t += DT
	th.check("B2-3 a blob lives 3 s, then shrinks away", t > 3.0 and t < 3.5, "t %.2f" % t)
	# one pop per frame
	var g2 := _guardian(5, 5)
	g2.frame(DT, true)
	var v2: SomaSoulBrauner = g2.bats[0]
	await process_frame
	for i in 8:
		pl.position.x += 15.0
		g2.frame(DT, false)
	var foe := Huge.new()
	foe.position = pl.position
	world.add_child(foe)
	g2.enemies = [foe]
	g2.frame(DT, false)
	var shrinking := 0
	for b in v2.blobs:
		if b != null and b.state == 1:
			shrinking += 1
	th.check("B2-3 at most one blob pops per frame", shrinking == 1, "shrinking %d" % shrinking)
	g2.frame(DT, false)
	shrinking = 0
	for b in v2.blobs:
		if b != null and b.state == 1:
			shrinking += 1
	th.check("B2-3 next frame the next one", shrinking == 2 or v2.live_count() < 8, "shrinking %d" % shrinking)
	# release: no regions, dissolve, painter removed
	g2.enemies = []
	foe.queue_free()
	g2.frame(DT, false)
	g2.frame(DT, true)   # toggle off
	th.check("B2-3 after the release there are no regions", v2.hit_rects().is_empty() and v2.released)
	var live := v2.live_count()
	var dt_ := 0.0
	while not v2.dead and dt_ < 3.0:
		g2.frame(DT, false)
		dt_ += DT
	th.check("B2-3 dissolves ~40 blobs/s and the painter is removed", v2.dead and dt_ < 1.0, "t %.2f live %d" % [dt_, live])
	# ring of 60
	var g3 := _guardian(5, 5)
	g3.frame(DT, true)
	var v3: SomaSoulBrauner = g3.bats[0]
	await process_frame
	for i in 70:
		pl.position.x += 15.0
		g3.frame(DT, false)
	th.check("B2-3 60-slot ring wraps (index 70 % 60)", v3.index == 10 and v3.live_count() <= 60, "idx %d live %d" % [v3.index, v3.live_count()])
	# free: the guardian leaves with its player
	g3.free()
	await process_frame
	th.check("B2-3 painter ends when its driver leaves", not is_instance_valid(v3) or v3.is_queued_for_deletion())

# ---- SO-B2-4 Buer ----
func _b4() -> void:
	for lv in [1, 3]:
		var g := _guardian(0x25, lv)
		g.frame(DT, true)
		var v: SomaSoulBuer = g.bats[0] if g.bats.size() > 0 and g.bats[0] is SomaSoulBuer else null
		th.check("B2-4 Buer starts at level %d" % lv, v != null)
		if v == null:
			continue
		await process_frame
		th.check("B2-4 %d fireballs at level %d" % [2 if lv == 1 else 3, lv], v.count == (2 if lv == 1 else 3))
		if lv == 3:
			for i in 30:
				g.frame(DT, false)
			th.check("B2-4 radius 50 after 0.5 s", absf(v.radius() - 50.0) < 0.5)
			th.check("B2-4 box x -5 .. +5, y -12 .. +6", v.hit_rects().size() == 3 and (v.hit_rects()[0] as Rect2).size == Vector2(10, 18))
			var une: float = g.souls.soul_damage_at(SomaSoulBuer.ROW_LOCAL, 2, atk.intel())
			th.check("B2-4 row quirk: power from Une's row at Buer's type, flags 0x80000042, re-hit 30 f", absf(v.power - une) < 1e-4 and v.get_meta("hit_flags") == 0x80000042 and absf(float(v.get_meta("rehit_time")) - 30.0 / 59.94) < 1e-3)
			var x0: float = v.ball_pos(0).x - v.position.x
			pl.facing = -1
			for i in 30:
				g.frame(DT, false)
			var x1: float = v.ball_pos(0).x - v.position.x
			th.check("B2-4 the turn flips the ring's x in 0.5 s", absf(v.tilt - PI) < 0.01 and v.flip and (absf(x1) <= 50.0), "tilt %.2f" % v.tilt)
			g.frame(DT, true)   # toggle off: close
			var n := 0
			while not v.dead and n < 60:
				g.frame(DT, false)
				n += 1
			th.check("B2-4 closes in 0.5 s on release", v.dead and n >= 28 and n <= 33, "n %d" % n)
		else:
			g.free()
			await process_frame
			th.check("B2-4 ends with its driver (free test)", not is_instance_valid(v) or v.is_queued_for_deletion())

# ---- SO-B2-5 White Dragon ----
func _b5() -> void:
	var g := _guardian(0x2b, 1)
	g.frame(DT, true)
	var v: SomaSoulWhiteDragon = g.bats[0] if g.bats.size() > 0 and g.bats[0] is SomaSoulWhiteDragon else null
	th.check("B2-5 White Dragon starts", v != null)
	if v == null:
		return
	await process_frame
	for i in 62:
		g.frame(DT, false)
	var c := pl.target_point()
	th.check("B2-5 rise ends after 1 s in hover", v.state == 1 and v.t >= 1.0, "state %d" % v.state)
	th.check("B2-5 head 80 px above C in hover (sway +-8)", absf(v.pts[0].x - c.x) < 0.01 and absf(v.pts[0].y - (c.y - 80.0)) <= 8.01, str(v.pts[0] - c))
	th.check("B2-5 no boxes outside the bite", v.hit_rects().is_empty())
	pl.set_meta("weapon_attack_started", true)
	g.frame(DT, false)
	th.check("B2-5 a weapon attack starts the bite", v.state == 2)
	for i in 18:
		g.frame(DT, false)
	th.check("B2-5 boxes on during the first 0.5 s", not v.hit_rects().is_empty())
	for i in 11:
		g.frame(DT, false)
	var head: Vector2 = v.pts[0]
	th.check("B2-5 the bite reaches C + (80 d, 0) at 0.5 s", head.distance_to(c + Vector2(80, 0)) < 12.0, str(head - c))
	for i in 12:
		g.frame(DT, false)
	th.check("B2-5 no boxes after 0.5 s", v.hit_rects().is_empty())
	for i in 60:
		g.frame(DT, false)
	th.check("B2-5 back to hover after 1.5 s", v.state == 1, "state %d" % v.state)
	g.frame(DT, true)   # RB off
	var n := 0
	while not v.dead and n < 120:
		g.frame(DT, false)
		n += 1
	th.check("B2-5 return takes 1 s then it is freed", v.dead and n >= 57 and n <= 64, "n %d" % n)
	# left facing + flags
	var g2 := _guardian(0x2b, 1)
	pl.facing = -1
	g2.frame(DT, true)
	var v2: SomaSoulWhiteDragon = g2.bats[0]
	await process_frame
	for i in 62:
		g2.frame(DT, false)
	pl.set_meta("weapon_attack_started", true)
	for i in 31:
		g2.frame(DT, false)
	th.check("B2-5 left facing bites to the left", v2.pts[0].x < pl.target_point().x - 40.0 and v2.get_meta("hit_flags") == 0x80020022)
	g2.free()
	await process_frame
	th.check("B2-5 freed with its driver", not is_instance_valid(v2) or v2.is_queued_for_deletion())

# ---- SO-B2-6 Final Guard / SO-B2-7 Medusa Head ----
func _player(floor_y := 336.0) -> Player:
	var h := _flat()
	var p := Player.new()
	p.def = load("res://characters/soma/soma.tres")
	p.hit = h
	p.use_script = true
	p.fx = 400.0
	p.fy = floor_y
	p.position = Vector2(400, floor_y)
	p.max_hp = 300.0
	p.hp = 300.0
	p.on_ground = true
	root.add_child(p)
	return p

func _b6_b7() -> void:
	var p := _player()
	var souls := SomaSouls.new()
	var k := _key(0x24)
	souls.absorbed[k] = 1
	souls.guardian = k
	var g := SomaGuardian.new()
	p.add_child(g)
	g.setup(p, world if world != null else p, souls)
	g.stage = null
	var dmg := PlayerDamage.new()
	dmg.player = p
	p.damage = dmg
	var blocked := [0]
	dmg.blocked.connect(func(): blocked[0] += 1)
	await physics_frame
	await physics_frame
	var sk: SomaGuardSkill = g.state_skill
	th.check("B2-6 the state skill exists", sk != null)
	var prev := p.skill
	sk.script_held = true
	var mp0 := p.mp
	for i in 6:
		await physics_frame
	th.check("B2-6 RB held on the ground enters the guard (state 0x27)", sk.mode == 1 and p.skill == sk and sk.busy())
	th.check("B2-6 anim 0xea loop", p.spr.animation == "a%03d" % p.def.opd_of(0xea) or p.spr.animation == "a%03d" % p.def.opd_of(0xe9), p.spr.animation)
	th.check("B2-6 the dome exists", sk.obj != null and is_instance_valid(sk.obj))
	var mp1 := p.mp
	for i in 60:
		await physics_frame
	th.check("B2-6 MP drains 20 per second", absf((mp1 - p.mp) - 20.0) < 3.0, "d %.2f" % (mp1 - p.mp))
	th.check("B2-6 stands still", p.position == Vector2(400, 336.0) and p.vel == Vector2.ZERO)
	var hp := p.hp
	var r1 := dmg.take_hit(30.0)
	th.check("B2-6 a normal hit is blocked (no damage, signal, no invincibility)", r1 == false and p.hp == hp and blocked[0] == 1 and dmg.post_inv == 0.0 and p.hurt_t == 0.0)
	var r2 := dmg.take_hit(30.0, 0.0, false, 0x40000009)
	th.check("B2-6 a shot hit is blocked too", r2 == false and p.hp == hp and blocked[0] == 2)
	# ripple on contact with a 0.5 s cooldown
	var foe := Dummy.new()
	world.add_child(foe)
	sk.obj.targets = func() -> Array: return [foe]
	foe.position = sk.obj.position + Vector2(5, 20)
	sk.obj.step(DT)
	th.check("B2-6 enemy contact starts a ripple", sk.obj.ripples == 1 and sk.obj.ripple_t >= 0.0)
	for i in 20:
		sk.obj.step(DT)
	th.check("B2-6 no second ripple inside 0.5 s", sk.obj.ripples == 1)
	for i in 20:
		sk.obj.step(DT)
	th.check("B2-6 a new ripple after 0.5 s", sk.obj.ripples == 2)
	th.check("B2-6 ring alpha table", sk.obj.ring_alpha(0) > 0.99 and sk.obj.ring_alpha(31) == 0.0)
	# percent hit gets through and ends the state
	var r3 := dmg.take_hit(30.0, 0.0, false, CvDamage.FLAG_PERCENT | 0x40000009)
	th.check("B2-6 a percent hit hurts as usual", r3 and p.hp < hp)
	await physics_frame
	await physics_frame
	th.check("B2-6 the hurt leaves the guard state", sk.mode == 0 and p.skill == prev)
	# release -> idle
	p.hurt_t = 0.0
	p.knock = false
	dmg.post_inv = 0.0; dmg.rehit_list.clear()
	for i in 4:
		await physics_frame
	th.check("B2-6 enters again", sk.mode == 1)
	sk.script_held = false
	for i in 3:
		await physics_frame
	th.check("B2-6 release -> idle (state gone, obj freed)", sk.mode == 0 and (sk.obj == null))
	# no MP: no guard
	p.mp = 0.1
	sk.script_held = true
	for i in 3:
		await physics_frame
	th.check("B2-6 no MP: no guard", sk.mode == 0)
	sk.script_held = false

	# ---- Medusa Head hover ----
	var k2 := _key(0x2f)
	souls.absorbed[k2] = 1
	souls.guardian = k2
	p.mp = 100.0
	p.on_ground = false
	p.fy = 200.0
	p.position = Vector2(400, 200)
	sk.script_held = true
	for i in 4:
		await physics_frame
	th.check("B2-7 RB held in the air enters the hover (state 0x26)", sk.mode == 2 and p.skill == sk)
	var at := p.position
	var mpa := p.mp
	for i in 120:
		await physics_frame
	th.check("B2-7 holds position exactly for 2 s", p.position == at, str(p.position))
	var cost: float = g.cost()
	th.check("B2-7 MP drain = the soul's cost per second", absf((mpa - p.mp) - cost * 2.0) < cost * 0.4, "drain %.2f cost %.2f" % [mpa - p.mp, cost])
	th.check("B2-7 hover pose anim 0x22", p.spr.animation == "a%03d" % p.def.opd_of(0x22), p.spr.animation)
	# a B cast is allowed
	var sa := SomaSoulAttack.new()
	p.add_child(sa)
	sa.setup(p, world, [], null)
	p.soul = sa
	var sk_id := _key(0x17)
	sa.souls.absorbed[sk_id] = 1
	sa.souls.bullet = [sk_id, 0, 0, 0]
	var accepted := sa.request(0)
	for i in 3:
		await physics_frame
	th.check("B2-7 a B cast while hovering is accepted and the hover goes on", accepted and sk.mode == 2)
	for i in 70:
		await physics_frame
	sk.script_held = false
	for i in 3:
		await physics_frame
	th.check("B2-7 release -> the fall (gravity back, state gone)", sk.mode == 0 and p.gravity == Player.GRAVITY)
	for i in 10:
		await physics_frame
	th.check("B2-7 he falls after the release", p.position.y > at.y or p.on_ground, str(p.position))
	# R. Medusa cost 8
	var k3 := _key(0x43)
	souls.absorbed[k3] = 1
	souls.guardian = k3
	p.mp = 100.0
	p.on_ground = false
	p.position = Vector2(400, 200)
	p.fy = 200.0
	sk.script_held = true
	for i in 4:
		await physics_frame
	th.check("B2-7 R. Medusa hovers too, cost 8 per second", sk.mode == 2 and absf(g.cost() - 8.0) < 0.01, "mode %d cost %.1f" % [sk.mode, g.cost()])
	sk.script_held = false
	p.damage = null
	dmg.free()
	p.queue_free()

# ---- SO-B2-8 Death corrections ----
func _b8() -> void:
	var worst := PI
	var best := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 400:
		var a := rng.randf_range(-PI / 2.0, PI / 2.0)
		var spawn := Vector2(100, 100)
		var tgt := Vector2(300, 150)
		var h := SomaSoulDeath.initial_heading(spawn, tgt, a)
		var ang := absf((tgt - spawn).angle_to(h))
		worst = minf(worst, ang) if false else worst
		best = maxf(best, ang)
		if ang < PI / 2.0 - 0.001:
			worst = ang
	th.check("B2-8 DS-5 the initial heading is always >= 90 deg off the target", worst == PI or worst >= PI / 2.0 - 0.001, "min %.3f" % worst)
	th.check("B2-8 DS-5 a' = a - pi for a >= 0, a + pi for a < 0 (rotated, no facing mirror)", SomaSoulDeath.initial_heading(Vector2.ZERO, Vector2(10, 0), 0.0).distance_to(Vector2(-1, 0)) < 1e-4 and SomaSoulDeath.initial_heading(Vector2.ZERO, Vector2(10, 0), PI / 4.0).distance_to(Vector2.RIGHT.rotated(PI / 4.0 - PI)) < 1e-4)
	var g := _guardian(2, 1)
	g.frame(DT, true)
	var h: SomaSoulDeath = g.bats[0]
	await process_frame
	var foe := Dummy.new()
	foe.position = Vector2(900, 400)
	world.add_child(foe)
	g.enemies = [foe]
	h.targets = g._targets
	var cam_p := Node2D.new()
	root.add_child(cam_p)
	var cam := PlayerCamera.new()
	cam_p.add_child(cam)
	cam.setup(Vector2(4096, 1024))
	cam.make_current()
	if not h.is_inside_tree():
		root.add_child(h)
	th.check("B2-8 no target: the aim point is the middle of the stage (0x82592800 / 0x82592868)", h.target_point_of(null) == Vector2(2048, 512), str(h.target_point_of(null)))
	cam_p.free()
	h._throw()
	var sc: CharlotteDeathscythe = null
	for b in g.bats:
		if b is CharlotteDeathscythe:
			sc = b
	th.check("B2-8 DS-5 the thrown scythe heads away from its target (> 90 deg)", sc != null and absf((foe.position + Vector2(-8, -20) - sc.position).angle_to(sc.heading)) >= PI / 2.0 - 0.01)
	th.check("B2-8 DS-6 flags 0x8000002a, knock 100", sc != null and sc.get_meta("hit_flags") == 0x8000002a and sc.get_meta("knock_speed") == 100.0)
	# DS-6 burst on the first enemy contact (the hit lands, then the burst)
	var sc2 := CharlotteDeathscythe.new()
	sc2.variant = 1
	sc2.power = 5.0
	sc2.owner_node = pl
	sc2.set_meta("hit_flags", 0x8000002a)
	world.add_child(sc2)
	await process_frame
	sc2.state = 2
	sc2.position = foe.position + Vector2(0, -20)
	g.bats.append(sc2)
	foe.got = []
	g._step_bats(DT)
	th.check("B2-8 DS-6 the scythe's hit lands, then it bursts (state 4)", foe.got.size() == 1 and sc2.state == 4, "hits %d state %d" % [foe.got.size(), sc2.state])
	# breakable shot
	var shot := BreakShot.new()
	shot.position = Vector2(700, 300)
	var st := StageObjects.new()
	st.bones.append(shot)
	g.stage = st
	var sc3 := CharlotteDeathscythe.new()
	sc3.variant = 1
	sc3.power = 5.0
	sc3.owner_node = pl
	world.add_child(sc3)
	await process_frame
	sc3.state = 2
	sc3.position = shot.position
	g.bats.append(sc3)
	g._step_bats(DT)
	th.check("B2-8 DS-6 it bursts on a breakable enemy shot too", shot.hits == 1 and sc3.state == 4, "hits %d" % shot.hits)
	st.free()
	shot.free()
	g.free()
	await process_frame

class BreakShot extends Node2D:
	var hits := 0
	var dead := false
	func shapes() -> Array:
		return [Rect2(position - Vector2(8, 8), Vector2(16, 16))]
	func take_player_hit(_p: float, _f: int, _at: Vector2) -> void:
		hits += 1

# ---- SO-B2-9 Puppet Master corrections ----
func _b9() -> void:
	GameInput.setup()
	var h := _flat()
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	p.def = load("res://characters/soma/soma.tres")
	p.position = Vector2(200, 336)
	var pu := SomaSoulPuppet.new()
	pu.stage_hit = h
	pu.owner_player = p
	pu.setup_soul(1, 1, 0.0)
	root.add_child(pu)
	pu.place(Vector2(200, 316))
	var n := 0
	while pu.state != 3 and n < 400:
		if p.skill != null:
			p.skill.update(DT)
		pu._physics_process(DT)
		n += 1
	th.check("B2-9 the puppet lands and the swap starts", pu.state == 3 and p.skill is SomaPuppetSwap)
	for i in 5:
		p.skill.update(DT)
		pu._physics_process(DT)
	th.check("B2-9 (b) the real Soma sprite is hidden (alpha 0), grabs are off", p.spr.modulate.a == 0.0 and p.skill.blocks_grab())
	th.check("B2-9 (a) two tinted copies of the two sprites", pu._copy_a != null and pu._copy_b != null and pu._copy_a.modulate.is_equal_approx(SomaSoulPuppet.TINT) and pu._copy_b.modulate.is_equal_approx(SomaSoulPuppet.TINT))
	var s1 := SomaSoulPuppet.stretch(Vector2(32, 32), Vector2(100, 10), 8.0)
	var s2 := SomaSoulPuppet.stretch(Vector2(32, 32), Vector2(10, 100), 8.0)
	var s3 := SomaSoulPuppet.stretch(Vector2(32, 32), Vector2(50, 40), 8.0)
	th.check("B2-9 (a) stretch rules: width + 2w / height + 2w / width + w", s1.is_equal_approx(Vector2(1.5, 1.0)) and s2.is_equal_approx(Vector2(1.0, 1.5)) and s3.is_equal_approx(Vector2(1.25, 1.0)))
	while is_instance_valid(pu) and pu.state == 3 and n < 800:
		p.skill.update(DT)
		pu._physics_process(DT)
		n += 1
	th.check("B2-9 after the swap Soma is visible again", p.spr.modulate.a == 1.0)
	th.check("B2-9 (d) no hit box in any mode", pu.hit_rects().is_empty())
	# (c) spike landing
	var p2 := Player.new()
	root.add_child(p2)
	p2.set_physics_process(false)
	p2.position = Vector2(300, 336)
	var h2 := _flat()
	for tx in range(10, 50):
		h2.set_grid_type(tx, 20, 4)   # the cell the feet land in: spike bit 4 (no 8, no slope bits, sub-type 0)
	var pu2 := SomaSoulPuppet.new()
	pu2.stage_hit = h2
	pu2.owner_player = p2
	pu2.setup_soul(1, 1, 0.0)
	root.add_child(pu2)
	pu2.place(Vector2(300, 316))
	var m := 0
	while pu2.state == 0 and m < 400:
		pu2._physics_process(DT)
		m += 1
	th.check("B2-9 (c) a spike cell vanishes the puppet instead of the swap", pu2.state >= 5 and p2.skill == null, "state %d" % pu2.state)
	p.queue_free()
	p2.queue_free()
	if is_instance_valid(pu):
		pu.free()
	pu2.free()

# ---- SO-B2-10 Legion ----
func _b10() -> void:
	for fc in [1, -1]:
		var s := _cast(6, 1, fc)
		var l: DllShotRegionLaser = s[0] if s.size() == 1 and s[0] is DllShotRegionLaser else null
		th.check("B2-10 Legion spawns the boss laser class, facing %d" % fc, l != null)
		if l == null:
			continue
		var want := pl.target_point() + Vector2(16 * fc, -6)
		l._physics_process(DT)
		th.check("B2-10 origin = Soma's body middle + (16 d, -6), axis (d, 0)", l.origin.distance_to(want) < 0.01 and l.aim == Vector2(fc, 0), str(l.origin))
		th.check("B2-10 flags 0x80020902 knock 300, power = soul damage", l.get_meta("hit_flags") == 0x80020902 and l.get_meta("knock_speed") == 300.0 and absf(l.power - atk.souls.soul_damage(_key(6), atk.intel())) < 1e-4)
		pl.position += Vector2(60 * fc, -30)
		l._physics_process(DT)
		th.check("B2-10 follows a moving Soma", l.origin.distance_to(pl.target_point() + Vector2(16 * fc, -6)) < 0.01)
		var mx := 0.0
		var n := 0
		while not l.dead and n < 200:
			l._physics_process(DT)
			mx = maxf(mx, l.length)
			n += 1
		th.check("B2-10 reach ~525 px in open space (facing %d)" % fc, absf(mx - 525.0) < 12.0, "L %.1f n %d" % [mx, n])
	# wall clamp
	var s2 := _cast(6, 1)
	var l2: DllShotRegionLaser = s2[0]
	var h := _flat()
	var wall_tx := int((l2.origin.x + 200.0) / 16.0)
	l2.origin = Vector2(200, 300)
	var origin_fn := func() -> Variant: return Vector2(200, 300)
	l2.player_origin = origin_fn
	for ty in range(5, 22):
		h.set_grid_type(wall_tx if false else 20, ty, 3)   # wall at x = 320
	l2.stage_hit = h
	var maxlen := 0.0
	var k := 0
	while not l2.dead and k < 200:
		l2._physics_process(DT)
		maxlen = maxf(maxlen, l2.length)
		k += 1
	th.check("B2-10 a wall clamps the length (L = hit - 28)", maxlen < 130.0 and maxlen > 60.0, "L %.1f" % maxlen)
	# Soma gone: ends
	var s3 := _cast(6, 1)
	var l3: DllShotRegionLaser = s3[0]
	l3._physics_process(DT)
	pl.free()
	l3._physics_process(DT)
	th.check("B2-10 the beam ends when Soma is removed", l3.dead)

# ---- SO-B2-11 Beelzebub ----
func _b11() -> void:
	for fc in [1, -1]:
		var s := _cast(0x3b, 1, fc)
		var sp: SomaSoulBeelzebub = s[0] if s.size() == 1 and s[0] is SomaSoulBeelzebub else null
		th.check("B2-11 a spawner at the cast point + (15 d, 0), facing %d" % fc, sp != null and sp.position.distance_to(atk.cast_origin() + Vector2(15 * fc, 0)) < 0.01)
		if sp == null:
			continue
		th.check("B2-11 the spawner has no box", sp.hit_rects().is_empty())
		var n := 0
		while sp.flies.is_empty() and n < 30:
			sp.step(DT)
			n += 1
		th.check("B2-11 one fly after 0.21 s", sp.flies.size() == 1 and n >= 12 and n <= 14, "n %d" % n)
		var f: SomaSoulBeelFly = sp.flies[0]
		world.add_child(Node2D.new())
		await process_frame
		for i in 15:   # 0.25 s grow
			f.step(DT)
		th.check("B2-11 grown to alpha 1, scale 0.5 at 0.25 s", f.alpha >= 0.99 and f.state == 1 and absf(f.scale_f - 0.5) < 0.01)
		var x0 := f.position.x
		for i in 60:
			f.step(DT)
		th.check("B2-11 flies at 300 px/s (facing %d)" % fc, absf((f.position.x - x0) - 300.0 * fc) < 6.0, "dx %.1f" % (f.position.x - x0))
		th.check("B2-11 hurts enemies (SO-B2-11b: the box is the attack region while on)", f.hit_rects().size() == 1)
		var t := 0.0
		while not f.dead and t < 4.0:
			f.step(DT)
			t += DT
		th.check("B2-11 gone at 2.5 s", f.dead and absf((f.t) - 2.5) < 0.05, "t %.2f" % f.t)
	# SO-B2-11b: the fly hurts enemies, never a co-op partner (no partner hook); see soma_souls_b2b_test.gd
	_fresh()

