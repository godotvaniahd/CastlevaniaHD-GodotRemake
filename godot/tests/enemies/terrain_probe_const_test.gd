# Two probe distances of the base collision 0x82243ea8 (vector constants 0x821f8ab0 = 1 and 0x821f89f0 = 16 in the code; our decompile text had named their neighbours 14 and 48):
# on the ground the head is tested 1 px above the head probe, and a slope counts from 16 px ahead of the foot.
extends SceneTree
var th := TestHarness.new(self)

func _map() -> StageHit:
	var h := StageHit.new()
	h.w = 60
	h.h = 20
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		for r in 3:
			h.data[((12 + r) * h.w + tx) * 2 + 1] = 3   # floor from y 192
	return h

var _h: StageHit

func _body(h: StageHit, x: float) -> EnemyTerrain:
	_h = h
	var t := EnemyTerrain.new()
	t.pos = Vector2(x, 192)
	t.prev = t.pos
	t.feet = [Vector2(0, -1), Vector2(-6, -1), Vector2(6, -1)]
	t.n_feet = 3
	t.heads = [Vector2(0, -40)]
	t.n_heads = 1
	return t

func _walk(t: EnemyTerrain, vx: float, n: int) -> void:
	for i in n:
		t.vel = Vector2(vx, 0.0)
		t.pos.x += vx / 60.0
		t.resolve(_h, 1.0 / 60.0)

func _init() -> void:
	var gaps := {2: true, 6: true, 12: true}
	for g: int in gaps:   # a ceiling whose bottom row is g px above the head probe (head at y 152)
		var h := _map()
		var t := _body(h, 200.0)
		t.heads = [Vector2(0, -48 + g)]   # head at 144 + g; the ceiling cell ends at y 143
		for tx in range(14, 40):
			h.data[(8 * h.w + tx) * 2 + 1] = 3
		_walk(t, 60.0, 60)
		th.check("ceiling %d px above the head: walks 60 px, stays on the floor" % g, absf(t.pos.x - 260.0) < 1.5 and absf(t.pos.y - 192.0) < 1.5, str(t.pos))
	for f: int in [1, -1]:
		var h2 := _map()
		h2.data[(11 * h2.w + 30) * 2 + 1] = 0x41   # slope cell x 480..495 on the floor
		var t2 := _body(h2, 440.0 if f > 0 else 536.0)
		var edge := 480.0 if f > 0 else 495.0
		var at := -1.0
		for i in 60:
			_walk(t2, 60.0 * f, 1)
			if t2.slope:
				at = absf(edge - t2.pos.x)
				break
		th.check("slope ahead, walking %d: counts from 16 px on" % f, at >= 14.0 and at <= 17.0, str(at))
	th.finish()
