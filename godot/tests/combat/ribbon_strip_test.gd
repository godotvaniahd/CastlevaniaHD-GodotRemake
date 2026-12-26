# The joined ribbon mesh 0x823d75f8 (neighbour segments share their joint; the joint direction is the plain average of the two unit directions, not normalised again) and its two users:
# the mummy's bandage (0x824ed0f0: half width 4; the hand's v is 0 on the same side (dy, -dx) for both facings) and the Cave Troll tongue pulling back (0x824acab8: 30 segments that wave).
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _near(a: Vector2, b: Vector2, e: float = 0.01) -> bool:
	return a.distance_to(b) < e

func _init() -> void:
	SePlayer.enabled = false
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	var corner := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)])
	var s: Array = RibbonStrip.sides(corner, 4.0)
	th.check("start: side A above for a ribbon going right", _near(s[0][0], Vector2(0, -4)) and _near(s[1][0], Vector2(0, 4)), str(s))
	th.check("joint: average direction (0.5, 0.5), not normalised: 4 x (0.5, -0.5)", _near(s[0][1], Vector2(12, -2)) and _near(s[1][1], Vector2(8, 2)), str(s))
	th.check("end: its own direction", _near(s[0][2], Vector2(14, 10)) and _near(s[1][2], Vector2(6, 10)), str(s))
	for left: bool in [false, true]:
		var r := MumRibbon.make(Vector2(500, 300), 1, left, 15.0, null, null)
		root.add_child(r)
		r.set_physics_process(false)
		for i in 8: r._physics_process(DT)
		var m: Array = r.strip()
		th.check("bandage left %s: 9 joints" % left, m[0].size() == 9)
		th.check("bandage left %s: v 0 on side A (0x823d46c8 table, flip 0 / 2)" % left, RibbonStrip.mesh(m[0], m[1], m[2])[1][0] == Vector2(0.1, 0.0))
		var d: Vector2 = (r.pts[1] - r.pts[0]).normalized()
		th.check("bandage left %s: side A = (dy, -dx) x 4" % left, _near(m[0][0], r.pts[0] + Vector2(d.y, -d.x) * 4.0), str(m[0][0]))
		r.free()
	for sx: int in [1, -1]:
		var t := EnemyCaveTrollTongue.new()
		t.position = Vector2(200, 100)
		t.dir = Vector2(sx, 0)
		t.max_len = 5.0
		root.add_child(t)
		t.set_physics_process(false)
		var n := 0
		while t.sub < 2 and n < 100:
			t._physics_process(DT)
			n += 1
			if n == 3:
				th.check("tongue %d: growing sprite at (-s, s) px (vt+0x38), not flipped" % sx, t.spr.visible and t.spr.position == Vector2(-sx, sx) and not t.spr.flip_v, str(t.spr.position))
		th.check("tongue %d: the plain sprite hides when it pulls back" % sx, t.sub == 2 and not t.spr.visible)
		var p: PackedVector2Array = t.ribbon_points()
		th.check("tongue %d: 31 points, straight at first, tip at 80 px" % sx, p.size() == 31 and _near(p[30], Vector2(80, 0)), str(p[30]))
		for i in 10: t._physics_process(DT)
		# ten steps of 1/60: length 5 - 10 x 0.3 = 2; timers start when i <= T x 1.5 x 27 with the T before the step
		var tt := 0.0
		var ti := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		for k in 10:
			for i in 6:
				if float(i + 1) <= tt * 1.5 * 27.0: ti[i] += DT
			tt += DT
		p = t.ribbon_points()
		th.check("tongue %d: length 2" % sx, absf(t.length - 2.0) < 0.001, str(t.length))
		th.check("tongue %d: tip wave -s sin(18 t6) x 2 x 6.4" % sx, _near(p[30], Vector2(32.0, -sx * sin(18.0 * ti[5]) * 12.8)), "%s %s" % [p[30], ti])
		th.check("tongue %d: knot 2 at a third" % sx, _near(p[10], Vector2(32.0 / 3.0, -sx * sin(18.0 * ti[1]) * 12.8 / 3.0)), str(p[10]))
		var m: Array = t.strip()
		var mid: Vector2 = (m[0][30] + m[1][30]) * 0.5
		th.check("tongue %d: mesh x / max x length, y halved" % sx, _near(mid, Vector2(32.0 * 2.0 / 5.0, p[30].y * 0.5)), str(mid))
		th.check("tongue %d: u runs %s" % [sx, "1 -> 0" if sx > 0 else "0 -> 1"], m[2].size() == 30 and m[2][0].x == (1.0 if sx > 0 else 0.0) and m[2][29].y == (0.0 if sx > 0 else 1.0))
		t.free()
	th.finish()
