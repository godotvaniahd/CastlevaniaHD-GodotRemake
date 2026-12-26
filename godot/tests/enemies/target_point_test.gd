# Enemies aim at the player's target point +0x60 (0x82448730 = body centre), not at the feet: White Dragon's breath / lunge aim 0x82369b4c, Cave Troll's
# tongue 0x82300008, Yorick's near box vt+0xb0 0x82358150 (+-200, +-100 about part 0, same room).
# godot --headless --fixed-fps 60 --path godot --script res://tests/enemies/target_point_test.gd
extends SceneTree
var th := TestHarness.new(self)

class Body extends Node2D:
	func target_point() -> Vector2:
		return position + Vector2(0, -24)

func _init() -> void:
	SePlayer.enabled = false
	await process_frame
	var p := Body.new()
	p.position = Vector2(500, 300)
	root.add_child(p)
	var d := EnemyWhiteDragon.new()
	d.target = p
	d.facing = 1
	d._aim_from(Vector2(400, 276), 1.2)
	th.check("White Dragon: aims level at a body centre level with its head", d.aim.is_equal_approx(Vector2(1, 0)), str(d.aim))
	var c := EnemyCaveTroll.new()
	c.target = p
	th.check_eq("Cave Troll: the tongue's target is the body centre", c._tgt(), Vector2(500, 276))
	var y := EnemyYorick.new()
	y.target = p
	var got := []
	for dy in [-104, -106]:   # his part 0 is 19 px above his feet: centre - part 0 = dy + (24 - 19)
		y.position = Vector2(400, 300 + dy)
		got.append(y._player_near())
	th.check_eq("Yorick: near box down to 100 px from part 0 to the body centre", got, [true, false])
	y.position = Vector2(400, 300)
	var g := StageHit.new()
	g.w = 40; g.h = 40
	g.data = PackedByteArray(); g.data.resize(40 * 40 * 2)
	for i in 1600: g.data[i * 2] = 1 if i % 40 < 28 else 2
	y.hit = g
	th.check("Yorick: not near in another room", not y._player_near())
	for e: Node in [d, c, y]: e.free()
	th.finish()
