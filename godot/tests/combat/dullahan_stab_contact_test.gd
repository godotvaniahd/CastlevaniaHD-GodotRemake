# 0x823044b0: joint 12 + (0,32), integer floor_ofs, then skeleton
# placement = that contact point and flags 0x64 (anchor bits already restored).
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	var h := StageHit.new()
	h.w = 40; h.h = 30; h.data.resize(h.w * h.h * 2)
	for x in h.w:
		for y in range(20, h.h): h.data[(y * h.w + x) * 2 + 1] = 3
	var m := EnemyDullahan.new()
	var jp := JntPlayer.new()
	jp.wx.resize(13); jp.wy.resize(13); jp.wa.resize(13)
	jp.wx[12] = 10.75; jp.wy[12] = 20.75
	m.jp = jp; m.position = Vector2(100.5, 270.5)
	m.hit = h; m.is_solid = h.point; m.on_se = func(_id, _at): pass
	m.spawn_shot = func(s): s.free()
	m.state = m.S_JUMP; m.sub = 2; m.stab = true; m.snap = false
	m.exe_terrain.gravity_on = false; jp.ground_anchor = false
	m._bd._jump(0.0)
	th.check("stab contact enters stuck state", m.sub == 3)
	th.check("native contact uses integer probe x and floor offset y", m.stuck_at == Vector2(111, 319), str(m.stuck_at))
	th.check("body immediately takes native contact placement", m.position == Vector2(111, 319), str(m.position))
	th.check("anchor restored at contact rather than animation completion", m.motion.flags == 0x64 and m.snap and m.exe_terrain.gravity_on)
	m._bd._jump(0.0)
	th.check("stuck state holds the same contact position", m.position == Vector2(111, 319), str(m.position))
	h.data[(20 * h.w + 6) * 2 + 1] = 0x41
	m.position = Vector2(100.5, 270.5); m.sub = 2; m.stab = true
	jp.ground_anchor = false
	th.check("slope fixture probe lies above the slope surface", not h.point(m.foot_tip()))
	m._bd._jump(0.0)
	th.check("native stab tests slope tile flags before floor correction", m.sub == 3 and m.stuck_at == Vector2(111, 323), str(m.stuck_at))
	h.data[(20 * h.w + 6) * 2 + 1] = 0x21
	m.position = Vector2(100.5, 270.5); m.sub = 2; m.stab = true
	m._bd._jump(0.0)
	th.check("one-way tile is excluded from stab contact", m.sub == 2)
	jp.free(); m.spr.free(); m.free()
	th.finish()
