# Original 0x82307780 registers one quad from pts4 indices 0..3.
# Verified loop bound: 0x823085bc..0x823085c8 adds four, repeats only while <4.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	var m := EnemyDullahan.new()
	var jp := JntPlayer.new()
	jp.sk = {"joints": [{"flipX": false, "flipY": false}], "points4": []}
	jp.wx = PackedFloat32Array([0]); jp.wy = PackedFloat32Array([0]); jp.wa = PackedInt32Array([0]); jp.cur_a = PackedInt32Array([0])
	for distance in [10, 100]:
		for angle in [0, 0x40, 0x80, 0xc0]: jp.sk.points4.append([angle, 0, distance, 0])
	m.jp = jp; m.sword = true
	var shapes := m.contact_shapes()
	th.check("one native sword region", shapes.size() == 1, str(shapes.size()))
	th.check("sword keeps quad geometry", shapes.size() == 1 and shapes[0] is HitQuad)
	th.check("empty corner of sword bounds does not hit", not HitCheck.any(shapes, Rect2(7, 7, 1, 1)))
	th.check("unregistered second pts4 quad does not hit", not HitCheck.any(shapes, Rect2(30, 0, 1, 1)))
	th.check("blade interior does hit", HitCheck.any(shapes, Rect2(-1, -1, 2, 2)))
	m.sword = false
	th.check("inactive sword has no contact region", m.contact_shapes().is_empty())
	m.spr.free(); m.free(); jp.free()
	th.finish()
