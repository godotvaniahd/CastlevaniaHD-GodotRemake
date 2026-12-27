class_name GergothFx extends RefCounted
# Split out of EnemyGergoth (M10 P4, pure move): the code below is the enemy's own, with member access through `g`.

var g: EnemyGergoth

func _init(p_g: EnemyGergoth) -> void:
	g = p_g

# One call of 0x8229a038 (decoded 2026-11-03): base scale frand(1, 2), end scale frand(2, 3), vy frand(-60, -30), vx frand(0, 30); walk / step back (states 0,
# 15) halve the end scale, the jump (2) doubles vx, the death (11) doubles the end scale and vx and takes 1.5 x the base and vy. Three puffs: at x, at x + 16,
# then x again (the -16 undoes the +16, as the code does) with vx negated. GergothDust does the motion, fade and growth.
func _dust3(at: Vector2) -> void:
	var b := g.rng.randf_range(1.0, 2.0)
	var e := g.rng.randf_range(2.0, 3.0)
	var vy := g.rng.randf_range(-60.0, -30.0)
	var vx := g.rng.randf_range(0.0, 30.0)
	var sp := g.rng.randf_range(-PI / 100.0, PI / 100.0)   # _UNK_821e0130 / 0x821e0134
	if g.state == g.S_WALK or g.state == g.S_BACK:
		e *= 0.5
	elif g.state == g.S_JUMP:
		vx *= 2.0
	elif g.state == g.S_DEATH:
		e *= 2.0
		b *= 1.5
		vx *= 2.0
		vy *= 1.5
		sp *= 5.0
	var x := at.x
	for i in 3:
		if i == 1:
			x += g.DUST_X
		elif i == 2:
			x -= g.DUST_X
			vx = -vx
		g.dust_n += 1
		GergothDust.spawn(g.get_parent(), Vector2(x, at.y), Vector2(vx, vy), b, e, sp)

# While asleep: one bubble per 0.5 s, 4 in a row, then the set is cleared and restarts (0x8229ad58).
func _sleep_bubbles(dt: float) -> void:
	g.bubble_t += dt
	if g.bubble_t < g.BUBBLE_T:
		return
	g.bubble_t -= g.BUBBLE_T
	if g.bubbles.size() >= g.BUBBLE_N:
		_clear_bubbles()
		return
	var k := g.bubbles.size()
	var head := g.jp.joint_pos(10) if g.jp != null and not g.jp.wx.is_empty() else Vector2.ZERO
	var b := Dust.bubble(g, head + Vector2(g.facing * g.BUBBLE_HEAD.x, g.BUBBLE_HEAD.y) + g.BUBBLE_STEP * Vector2(g.facing, 1) * (k + 1), k)
	if b != null:
		b.scale = Vector2.ONE * g.BUBBLE_SCALE
		b.z_index = DrawOrder.FRONT
		b.z_as_relative = false   # not under his own z
	g.bubbles.append(b)   # a null entry (no sheet, headless without assets) still counts for the timing

func _clear_bubbles() -> void:
	for b in g.bubbles:
		if b != null and is_instance_valid(b):
			b.queue_free()
	g.bubbles.clear()
	g.bubble_t = 0.0
