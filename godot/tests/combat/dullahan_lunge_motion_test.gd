# Native dash contribution, isolated from authored root motion and preceding
# AI poses: 0x82303ba0 / 0x82304028 subtract deceleration before moving.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	var m := EnemyDullahan.new()
	var jp := JntPlayer.new()
	m.jp = jp
	for f in [[m.S_LUNGE, 150.0, 2.436111111, 47.666666667], [m.S_LUNGE_UP, 100.0, 1.633333333, 40.833333333]]:
		for facing in [-1, 1]:
			m.state = f[0]; m.sub = 2; m.dash = f[1]; m.position = Vector2.ZERO; m.facing = facing
			m._bd._lunge(1.0 / 60.0)
			th.check_near("native first dash step state=%s facing=%s" % [f[0], facing], m.position.x, f[2] * facing, 0.00001)
			for i in 59: m._bd._lunge(1.0 / 60.0)
			th.check_near("native integrated dash state=%s facing=%s" % [f[0], facing], m.position.x, f[3] * facing, 0.0001)
	jp.free(); m.spr.free(); m.free()
	th.finish()
