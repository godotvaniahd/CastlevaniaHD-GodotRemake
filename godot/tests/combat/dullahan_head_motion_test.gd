# 0x82308d20: angle(current, .3 current + .7 desired), scaled by
# 2 * dt. 0x82305a40 case 8: bob = sin((elapsed/dt)*.62831855)*15*dt.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	var m := EnemyDullahan.new()
	var fixtures := [[1.0/120.0, Vector2(0.9998112096, 0.0194305195)], [1.0/60.0, Vector2(0.9992449098, 0.0388537024)], [1.0/30.0, Vector2(0.9969807796, 0.0776487287)]]
	for f in fixtures:
		for side in [-1, 1]:
			m.head_pos = Vector2.ZERO; m.hdir = Vector2.RIGHT
			m._steer(Vector2(0, 100 * side), f[0])
			var expected := Vector2(f[1].x, f[1].y * side)
			th.check("native gradual steering dt=%s side=%s" % [f[0], side], m.hdir.distance_to(expected) < 0.00001, str(m.hdir))
	m.head = {"anim": -1, "done": false}; m.hstate = m.H_ROAM; m.state = m.S_WAIT
	for dt in [1.0/120.0, 1.0/60.0]:
		m.ht = 0; m.head_pos = Vector2.ZERO; m.hgoal = Vector2(100, 0)
		m.hdir = Vector2.RIGHT; m.hspeed = 30; m.wobble = true
		m._head(dt)
		var expected: float = 0.587785267 * 15.0 * dt
		th.check_near("native bob scales displacement with dt=%s" % dt, m.head_pos.y, expected, 0.00001)
	m.spr.free(); m.free()
	th.finish()
