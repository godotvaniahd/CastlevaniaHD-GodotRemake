# Headless test: godot --headless --path godot --script res://tests/enemies/gergoth_confine_test.gd
# V 2026-10-26: Gergoth never goes through a solid object. Real stage 00_00; since 2026-11-05 the exe base collision does it (EnemyTerrain:
# wall probes 42 px ahead while |vx| > 0, the mover capped at 480 px/s): long wall-ward velocities and the jump back from every spot end inside
# the room (the logged root stays 39 px off each wall; MARGIN allows the probe sampling), never in a solid point. (A body placed inside a wall
# with no velocity is not pushed out in the exe either: no wall probes are registered then.)
extends SceneTree
var th := TestHarness.new(self)

## Measure the free span independently of the boss movement probes.
## The sample row is a test fixture inside the arena.
func _arena_span(g: EnemyGergoth) -> Vector2:
	var y: float = g.position.y - 36.0
	var mid: float = EnemyGergoth.ARENA_MID
	var left: float = mid
	var right: float = mid
	if not g.is_solid.is_valid() or g._solid(Vector2(mid, y)):
		return Vector2(NAN, NAN)
	while left > mid - 1200.0 and not g._solid(Vector2(left - 1.0, y)):
		left -= 1.0
	while right < mid + 1200.0 and not g._solid(Vector2(right + 1.0, y)):
		right += 1.0
	return Vector2(left, right)

func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var p := Node2D.new()
	var stand_in := GDScript.new()   # gimmicks read the player's body_rect(): a bare Node2D raised SCRIPT ERRORs (as enemy_fall_test)
	stand_in.source_code = "extends Node2D\nfunc body_rect() -> Rect2:\n\treturn Rect2(position + Vector2(-4, -39), Vector2(8, 39))\n"
	stand_in.reload()
	p.set_script(stand_in)
	p.position = Vector2(3300, 336)
	root.add_child(p)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", [p])
	for i in 3:
		await physics_frame
	var g: EnemyGergoth
	for e in so.all_enemies():
		if e is EnemyGergoth:
			g = e
	th.check("found Gergoth", g != null)
	if g == null:
		th.finish()
		return
	var span: Vector2 = _arena_span(g)
	th.check("found both arena walls", span.is_finite())
	if not span.is_finite():
		th.finish()
		return
	const MARGIN: float = 19.0   # pushing into a wall the exe stops at the last free column - 20 (right: the (20, 64) probe meets the wall cell first) / wall + 42 (left)
	var lo: float = span.x + MARGIN
	var hi: float = span.y - MARGIN
	th.check_eq("walls are the arena room (3088..3536)", [absf(span.x - 3088.0) < 20.0, absf(span.y - 3536.0) < 20.0], [true, true])
	# long wall-ward velocity in the air and on the floor for 3 s: the root never leaves the room, never in a solid point
	var worst_out := 0.0
	var in_solid := 0
	for vx in [900.0, -900.0]:
		g.position = Vector2(3330.0, 368.0)
		g.reset_terrain()
		g.jp.play(EnemyGergoth.A_IDLE, true)   # from the idle stance: in the wake-up roar (vx always 0 in the game) his lowest wall probe is inside the floor object
		g.jp.take_root_dx()
		g._enter(EnemyGergoth.S_IDLE)
		g.decide_t = 1.0e9
		g.vel = Vector2(vx, 0.0)
		for i in 180:
			g.vel.x = vx
			await physics_frame
			if g.state == EnemyGergoth.S_TURN:   # the AI turned at the wall: the measured 78 px anchor swap of the turn is not a wall push
				break
			if g.state == EnemyGergoth.S_BACK or g.state == EnemyGergoth.S_WALK:   # 2026-11-13: at the wall the exe AI steps back (target behind, wall ahead < 128 px); walk / step back
				break   # zero vx on their foot-plant poses (0x822913f0 / 0x822917a8), which drops the wall probes in the exe too, so a forced push is not contained there
			worst_out = maxf(worst_out, maxf(lo - g.position.x, g.position.x - hi))
			if hit.solid(int(g.position.x), int(g.position.y) - 2):
				in_solid += 1
	th.check_eq("root stays inside the room under a 900 px/s push", worst_out <= 0.01, true)
	th.check_eq("root never in a solid point", in_solid, 0)
	# V 2026-10-27: the jump back (state 17) from every spot, both facings: he must end inside the room, standing on the floor, never stuck in a wall
	var bad := []
	for facing_ in [1, -1]:
		for x0 in [3170.0, 3220.0, 3300.0, 3380.0, 3450.0, 3495.0]:
			g.position = Vector2(x0, 368.0)
			g.reset_terrain()
			g.vel = Vector2.ZERO
			g.facing = facing_
			g._enter(EnemyGergoth.S_SLIDE)
			var n := 0
			while g.state == EnemyGergoth.S_SLIDE and n < 600:
				await physics_frame
				n += 1
				if g.position.x < lo - 0.01 or g.position.x > hi + 0.01 or hit.solid(int(g.position.x), int(g.position.y) - 10):   # the landing probe point may sit a fall step inside the floor for one update (exe)
					bad.append("x0=%d f=%d t=%d x=%.0f y=%.0f" % [x0, facing_, n, g.position.x, g.position.y])
					break
			await physics_frame
			if absf(g.position.y - 368.0) > 2.0:
				bad.append("not on the floor: x0=%d f=%d y=%.0f state=%d" % [x0, facing_, g.position.y, g.state])
	th.check_eq("jump back from every spot ends inside the room on the floor", bad, [])
	th.finish()
