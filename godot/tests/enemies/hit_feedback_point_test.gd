# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/enemies/hit_feedback_point_test.gd
# The hit feedback (damage number, spark) sits at the contact point on the struck part (HitCheck.mark_contact, 0x823c70a8), not on hurt box 0:
# two enemies side by side, a swing on the second shows nothing on the first; a Gergoth leg hit shows at the leg, not at his head.
extends SceneTree
var th := TestHarness.new(self)

class Dummy extends EnemyBase:
	var box := Rect2()
	func hurt_boxes() -> Array:
		return [box]

class StubGergoth extends EnemyGergoth:
	func hurt_boxes() -> Array:
		return [Rect2(0, 0, 40, 40), Rect2(100, 0, 40, 40), Rect2(1000, 0, 4, 4), Rect2(1100, 0, 4, 4), Rect2(1200, 0, 4, 4), Rect2(200, 0, 40, 40), Rect2(1300, 0, 4, 4)]
	func contact_boxes() -> Array:
		return hurt_boxes()

func _numbers(world: Node) -> Array:
	return world.get_children().filter(func(n): return n is DamageNumber)

func _init() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	var p := Player.new()
	p.def = load("res://characters/jonathan/jonathan.tres")
	p.hit = h
	p.use_script = true
	p.fx = 20.0; p.fy = 100.0
	world.add_child(p)
	var atk := JonathanAttack.new()
	p.add_child(atk)
	atk.setup_jonathan(p, null, p.def, SaveData.new())
	var head := Dummy.new()
	head.box = Rect2(500, 0, 40, 40)
	var knight := Dummy.new()
	knight.box = Rect2(300, 0, 40, 80)
	var g := StubGergoth.new()
	g.max_hp = 1200.0
	g.hp = 1200.0
	g.broken = true
	g._init_legs()
	for e in [head, knight]:
		e.max_hp = 1000.0
		e.hp = 1000.0
		e.def = 0.0
	for e in [head, knight, g]:
		world.add_child(e)
	atk.enemies = [head, knight, g]
	await physics_frame

	# the knight (hurt box 0 at x 300) stands beside the head; the swing lands on the head only
	var before := knight.hp
	atk._apply_boxes([Rect2(530, 30, 8, 8)], {})
	var nums := _numbers(world)
	th.check("swing on the head: only the head loses HP", head.hp < 1000.0 and knight.hp == before)
	th.check("one number, at the contact point inside the head's box", nums.size() == 1 and Rect2(500, 0, 40, 40).grow(1).has_point(nums[0].position), str(nums.map(func(n): return n.position)))
	for n in nums:
		n.free()
	atk.rehit.clear()

	# a swing on the knight's lower body: number at the contact point, not the top of its box
	atk._apply_boxes([Rect2(310, 60, 8, 8)], {})
	nums = _numbers(world)
	th.check("swing on the knight: number at the contact (y 60..68), not at its box top", nums.size() == 1 and nums[0].position.y > 40.0 and nums[0].position.x > 300.0, str(nums.map(func(n): return n.position)))
	for n in nums:
		n.free()
	atk.rehit.clear()

	# Gergoth: hurt box 0 is the head/body at x 0..40; a hit on leg A (x 100..140) shows at the leg
	atk._apply_boxes([Rect2(110, 10, 4, 4)], {})
	nums = _numbers(world)
	th.check("Gergoth leg hit: number at the leg, not at the head", nums.size() == 1 and nums[0].position.x >= 100.0 and nums[0].position.x <= 140.0, str(nums.map(func(n): return n.position)))
	th.check("the point is consumed by the hit", not g.hit_at.is_finite() and not head.hit_at.is_finite())
	th.finish()
