# Headless test: godot --headless --path godot --script res://tests/stage/skeleton_bones_test.gd
# A co-op skeleton falls apart when it dies (docs/COOP.md "Skeleton death"): expected values from the exe (death Enter 0x830a93b0, init 0x8246a428, update
# 0x8246a698, draw 0x8246aff0), on a flat floor and against a wall, then on another console's copy.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
const DT := 1.0 / 60.0

func _bones(p: Player) -> SkeletonBones:
	for n in p.get_parent().get_children():
		if n is SkeletonBones and not n.is_queued_for_deletion():
			return n
	return null

func _player(world: Node, hit: StageHit, x: float) -> Player:
	var p := Player.new()
	p.def = load("res://characters/soma/soma.tres")
	p.hit = hit
	world.add_child(p)
	p.set_physics_process(false)
	p.position = Vector2(x, FLOOR)
	p.fx = x
	p.fy = FLOOR
	p.on_ground = true
	return p

func _init() -> void:
	await th.setup()
	var hit := TestHarness.flat_floor(FLOOR)
	for ty in hit.h:
		hit.data[(ty * hit.w + 50) * 2 + 1] = 3   # a wall at x 800..815
	var world := Node2D.new()
	root.add_child(world)
	var p := _player(world, hit, 400.0)
	SkeletonForm.become(p)
	p.facing = 1
	SePlayer.played.clear()
	p.hp = 0.0
	p.damage = PlayerDamage.new()
	p.add_child(p.damage)
	p.damage.setup(p, null)
	p.damage.set_physics_process(false)
	p.die(2)   # an even hit type: toward the facing, to the right
	p.damage._death_voice()
	th.check_eq("down at once, no hop, the body is not drawn", [p.dead, p.down, p.vel, p.spr.visible], [true, true, Vector2.ZERO, false])
	th.check("no death voice", SePlayer.played.is_empty(), str(SePlayer.played))
	var b := _bones(p)
	th.check("six bones", b != null and b.bones.size() == 6)
	b.set_physics_process(false)
	var limbs := range(6).filter(func(i): return i != SkeletonBones.SKULL)
	th.check("bones fly to the hit's side: 30..120 across, 60..180 up", limbs.all(func(i): return b.bones[i].vel.x >= 30.0 and b.bones[i].vel.x <= 120.0 and b.bones[i].vel.y >= -180.0 and b.bones[i].vel.y <= -60.0))
	var skull: Dictionary = b.bones[SkeletonBones.SKULL]
	th.check("the skull goes straight up, 120..180", skull.vel.x == 0.0 and skull.vel.y >= -180.0 and skull.vel.y <= -120.0, str(skull.vel))
	th.check("they start where the skeleton stood", b.bones.all(func(e): return e.pos == Vector2(400, FLOOR + p.def.body_box.end.y - 18.0)) and skull.off == Vector2(7, -15), str([skull.pos, skull.off]))
	th.check("spin 0.2..0.4 an update, clockwise to the right", b.spin >= 0.2 and b.spin <= 0.4)
	# the first updates in the open against the exe's formula
	var y: float = skull.pos.y
	var v: float = skull.vel.y
	for n in 10:
		y += v * DT
		v += 9.8 * (n + 1) * DT
		b.step(DT)
	th.check("gravity grows with the fall time (vy += 9.8 t per update)", absf(skull.pos.y - y) < 0.001 and absf(skull.vel.y - v) < 0.001, str([skull.pos.y, y]))
	th.check_near("... ten turns", skull.turn, b.spin * 10.0, 0.0001)
	th.check_near("the bones fade by 2 of 255 an update", b.bones[0].spr.modulate.a, 235.0 / 255.0, 0.001)
	th.check_eq("the skull does not", skull.spr.modulate.a, 1.0)
	# down to the floor
	var before := Vector2.ZERO
	var n := 10
	while b.skull_hits == 0 and n < 127:
		before = skull.vel
		b.step(DT)
		n += 1
	th.check("the skull lands and bounces at 0.3 of its speed", b.skull_hits == 1 and absf(skull.vel.y + 0.3 * before.y) < 0.001 and skull.t == 0.0, str([n, before, skull.vel]))
	th.check("... with its sound", SePlayer.played == [SePlayer.cue(0xa9)], str(SePlayer.played))
	while n < 127:
		b.step(DT)
		n += 1
	th.check("no bone sank into the floor or left the stage", b.bones.all(func(e): return (e.pos + e.off).y <= FLOOR + 4.0 and (e.pos + e.off).x < 800.0), str(b.bones.map(func(e): return e.pos + e.off)))
	th.check("127 updates: still there", not b.is_queued_for_deletion())
	b.step(DT)
	th.check("the 128th ends it, with a spark at the skull", b.is_queued_for_deletion() and world.get_children().any(func(c): return c is FxSprite and c.position.distance_to(skull.pos + skull.off) < 24.0))

	# A wall sends a bone back, a floor does not
	th.check_eq("side test: into the wall / onto the floor", [SkeletonBones.side_test(hit, Vector2(60, 1), Vector2(801, 300)), SkeletonBones.side_test(hit, Vector2(60, 100), Vector2(400, FLOOR + 1))], [-1.0, 1.0])

	# Back on its feet: drawn again
	p.spr.visible = false
	var cd := CoopDeath.new()
	cd.session = StageSession.new()
	cd.session.players = [p]
	cd.respawn(0, p, false)
	th.check("the respawned skeleton is drawn", p.spr.visible and not p.dead)

	# A copy on another console
	await process_frame
	var me := _player(world, hit, 100.0)
	var copy := _player(world, hit, 600.0)
	copy.use_script = true
	var ns := NetSession.new()
	ns.players = [me, copy]
	ns.local_slot = 0
	p.position = Vector2(600, FLOOR)
	p.die(1)   # odd: away from the facing, to the left
	_bones(p).free()
	var msg := func() -> Array: return [NetSession.PLAYER, 1, 600.0, float(FLOOR), "a002", 0, 1, p.hp, 100.0, p.dead, 0.0, 0.0, NetSession.copy_status(p), NetSession.motion_of(p), NetSession.look_of(p)]
	p.dead = false
	ns._apply_player(msg.call())
	p.dead = true
	ns._apply_player(msg.call())
	var cb := _bones(copy)
	th.check("the copy falls apart too, to the same side", cb != null and cb.bones[0].vel.x < 0.0 and not copy.spr.visible)
	ns._apply_player(msg.call())
	th.check_eq("... once", world.get_children().filter(func(c): return c is SkeletonBones).size(), 1)
	th.finish()
