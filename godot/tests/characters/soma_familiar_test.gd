# suite-timeout: 90
# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/characters/soma_familiar_test.gd
# Soma's Bat and Ghost familiars against the exe (pre-update 0x82579a30 / 0x8257b228, update 0x82579c00 / 0x8257b6e0, box slot 0x8257add0 / 0x8257c610), through the RB driver:
# they stay behind Soma and turn with him, look where he looks, the Bat hurts only in its dash, the Ghost speeds up by 2 per update, the attack goes to the point seen at its start.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var hits := 0
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -40), Vector2(16, 40))]
	func receive_hit(_power: float, _flags := 0) -> float:
		hits += 1
		return 1.0

var p: TestPlayerStub
var world: Node2D

func _driver(soul: int) -> SomaGuardian:
	var souls := SomaSouls.new()
	souls.equip_guardian(soul)
	var g := SomaGuardian.new()
	root.add_child(g)
	g.set_physics_process(false)
	g.setup(p, world, souls)
	p.mp = 1.0e9
	return g

## Mean x of the familiar from Soma over 4 s, after 3 s to settle.
func _side(g: SomaGuardian) -> float:
	for i in 180:
		g.frame(DT, false)
	var sum := 0.0
	for i in 240:
		g.frame(DT, false)
		sum += g.bats[0].position.x - g._owner_point().x
	return sum / 240.0

func _initialize() -> void:
	await process_frame
	p = TestPlayerStub.new()
	world = Node2D.new()
	root.add_child(world)
	world.add_child(p)
	for soul in [48, 32]:
		var nm := "Bat" if soul == 48 else "Ghost"
		var g := _driver(soul)
		p.facing = 1
		g.frame(DT, true)
		var r := _side(g)
		th.check("%s: Soma looks right, it floats behind him (left)" % nm, r < -10.0, "%.1f" % r)
		th.check("%s: drawn mirrored (its art looks left)" % nm, g.bats[0].spr != null and g.bats[0].spr.flip_h)
		p.facing = -1
		var l := _side(g)
		th.check("%s: Soma turned left, it moved to his other side" % nm, l > 10.0, "%.1f" % l)
		th.check("%s: ... and looks left with him" % nm, not g.bats[0].spr.flip_h)
		# an enemy beside Soma, inside the search radius: when does the familiar touch it
		var e := Dummy.new()
		e.position = p.position + Vector2(-60, 0)
		world.add_child(e)
		g.enemies = [e]
		var b: Node2D = g.bats[0]
		var bad := 0
		var dash_boxes := 0
		var acc := {}
		var attacks := 0
		var prev := 2
		for i in 3600:
			var sp0: float = b.speed
			var st: int = b.state
			var su: int = b.sub
			g.frame(DT, false)
			if b.state == 3 and prev != 3:
				attacks += 1
			prev = b.state
			if b.state == 3 and b.sub == 1 and st == 3 and su == 1 and b.speed > sp0 and b.speed < 80.0:
				acc[snappedf(b.speed - sp0, 0.01)] = true
			if soul == 48:
				if not b.hit_rects().is_empty():
					if b.state == 3 and b.sub == 2:
						dash_boxes += 1
					else:
						bad += 1
		th.check("%s attacks" % nm, attacks > 3, str(attacks))
		if soul == 48:
			th.check("Bat: no hit box outside the dash", bad == 0, "%d updates" % bad)
			th.check("Bat: a hit box in the dash", dash_boxes > 0, str(dash_boxes))
		else:
			th.check_eq("Ghost: the attack speeds up by 2 per update", acc.keys(), [2.0])
		# armed search: once the roll came up with nobody near, the first enemy in reach is attacked at once
		g.enemies = []
		for i in 1800:
			g.frame(DT, false)
		g.enemies = [e]
		var n := 0
		while b.state != 3 and n < 600:
			g.frame(DT, false)
			n += 1
		th.check("%s: an enemy coming into reach after a long wait is attacked within 3 updates" % nm, n <= 3, str(n))
		# the attack goes to the point seen at its first update (+0x1ec is cleared in sub 0)
		g.frame(DT, false)
		var seen: Vector2 = EnemyAimPoint.of(e)
		e.position += Vector2(200, 0)
		g.frame(DT, false)
		g.frame(DT, false)
		th.check("%s: the attack keeps the first aim point" % nm, b.get("target_pos") != null and b.target_pos.distance_to(seen) < 0.5, str(b.get("target_pos")) + " " + str(seen))
		e.position = p.position + Vector2(5000, 0)
		var lim := 0
		while b.state == 3 and lim < 600:
			lim += 1
			g.frame(DT, false)
		# release: 6 up and 10 down per update from 255 (both in 0x82579c00 state 2)
		g.frame(DT, true)
		var k := 1
		while is_instance_valid(b) and not b.dead and k < 300:
			g.frame(DT, false)
			k += 1
		th.check("%s: the release fade lasts about 1.05 s" % nm, k >= 60 and k <= 67, "%d updates" % k)
		g.queue_free()
		e.free()
	th.finish()
