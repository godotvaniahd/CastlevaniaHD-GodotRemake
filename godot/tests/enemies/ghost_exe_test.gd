# Headless test: godot --headless --path godot --script res://tests/enemies/ghost_exe_test.gd   (docs/enemies/sf_bor.md)
# Pivot placement (24, 22), direction x speed movement, 150 px pull-back, death effects that free themselves.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(5000, 100)
	root.add_child(target)
	var g := EnemyGhost.new()
	g.position = Vector2(100, 100)
	root.add_child(g)
	g.setup("res://assets/enemies/sf_bor", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/sf_bor/enemy.json")), target)
	await physics_frame
	await physics_frame
	th.check("art hangs from the pivot (24, 22)", g.origin_shift == Vector2(-24, -22))
	th.check("render layer 5 (part vt+0xb0(5)): in front of the players", g.z_index == DrawOrder.FRONT, str(g.z_index))
	th.check("faded: +-5 box around the position", g.boxes().size() == 1 and g.boxes()[0] == Rect2(95, 95, 10, 10), str(g.boxes()))
	for i in 270: await physics_frame
	var b: Rect2 = g.boxes()[0]
	var bx := -6.0 if g.facing == g.art_dir else -8.0   # mirrored about the pivot when facing right
	th.check("opaque: body box 14 x 14 at (-6, -8) from the pivot (mirrored by facing)", b.size == Vector2(14, 14) and is_equal_approx(b.position.x, g.position.x + bx) and is_equal_approx(b.position.y, g.position.y - 8.0), str(b, g.facing))
	th.check("state 1 faces along the velocity (0x82242960, last 10th count)", g.facing == (-1 if g.vel.x <= 0.0 else 1) or int(g.counter) % 10 != 0, str(g.facing, g.vel))
	var v0 := g.vel
	g.vel = Vector2(5, 0); g._face_vel(); var r1 := g.facing
	g.vel = Vector2(0, 5); g._face_vel(); var r2 := g.facing
	g.vel = Vector2.ZERO; g.facing = 1; g._face_vel(); var r3 := g.facing
	th.check("0x82242960: vx > 0 right, vx <= 0 left, zero velocity keeps", r1 == 1 and r2 == -1 and r3 == 1)
	g._face_point(g.position + Vector2(-3, 40)); var p1 := g.facing
	g._face_point(g.position + Vector2(0, 40)); var p2 := g.facing
	th.check("0x82242a88: left of it faces left, straight below keeps", p1 == -1 and p2 == -1)
	g.vel = v0
	th.check("velocity = direction x speed (about s)", g.vel.length() > 17.0 and g.vel.length() < 23.0, str(g.vel.length()))
	th.check("dir stays a unit vector", is_equal_approx(g.dir.length(), 1.0))
	target.position = g.position + Vector2(10 * g.facing, 0)   # in front: it notices nobody behind it
	for i in 5: await physics_frame
	target.position = g.position + Vector2(10, 0)
	for i in 55: await physics_frame
	th.check("chase faces the target point (0x82242a88 every 50th count)", g.facing == 1, str(g.facing))
	th.check("chase, speed up to 2 s near the player", g.state == EnemyGhost.S_CHASE and g.vel.length() > 30.0 and g.vel.length() <= 40.01, str(g.vel.length()))
	# 0x82353f64 -> 0x8224f0f8 with the sprite's flip: only a player in front (0..100 px along the facing) is noticed
	for side in [-1, 1]:
		g.state = EnemyGhost.S_FADE
		g.counter = 1.0   # the next faces only at a multiple of 10
		g.opaque = true
		g.position = Vector2(100, 100)
		g.facing = 1
		target.position = g.position + Vector2(50.0 * side, 0)
		g._think(1.0 / 60.0)
		th.check_eq("player 50 px %s a ghost that faces right" % ("behind" if side < 0 else "in front of"), g.state, EnemyGhost.S_FADE if side < 0 else EnemyGhost.S_CHASE)
	g.kill()
	for i in 3: await physics_frame
	var fx := func() -> int:
		return root.get_children().filter(func(c): return c is FxSprite or c is FxBlob or c is FxBurst).size()
	th.check("death: effects exist (anim 0 flame + emitter)", fx.call() >= 2, str(fx.call()))
	var rise: Array = root.get_children().filter(func(c): return c is FxSprite)   # PS3-sf_bor-1: p_com00 anim 0, additive, layer 5, scale 1.5
	th.check("death: the rising effect is anim 0, additive, layer 5, scale 1.5", rise.size() == 1 and rise[0].animation == &"a000" and (rise[0].material as ShaderMaterial).shader == OpdLoader.SHADERS[OpdLoader.BLEND_ADD] and rise[0].z_index == DrawOrder.layer_depth(5, 0.0) and rise[0].scale == Vector2.ONE * 1.5, str(rise.size()))
	th.check("ghost hidden, removed", g.removed and not g.visible)
	for i in 600: await physics_frame
	th.check("all effects freed after 10 s", fx.call() == 0, str(fx.call()))
	th.finish()
