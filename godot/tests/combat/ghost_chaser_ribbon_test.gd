# 0x824d2e30 -> sprite mesh 1 x 8 (0x8225c920 -> 0x823d46c8):
# eight vertical texture slices. 824d21a8 writes float12 (821bf80c)
# to nine widths at object+218..238;824d2e30 passes them to823d7ff0.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	for g in [CharlotteGhostChaser.new(), EnemyGhostChaser.new()]:
		g.keys = [Vector2(0, 0), Vector2(10, 20), Vector2(30, 0), Vector2(40, 10)]
		th.check("native first quadratic spline segment", g.spline(1.0 / 6.0).distance_to(Vector2(3.75, 15)) < 0.0001)
		th.check("native last quadratic spline segment", g.spline(5.0 / 6.0).distance_to(Vector2(36.25, 1.25)) < 0.0001)
		th.check("native non-loop spline clamps at its endpoint", g.spline(1.2) == Vector2(40, 10))
		g.position = Vector2(100, 200)
		for i in g.POINTS: g.pts.append(g.position + Vector2(-10.0 * i, 0))
		var edges: Array = g._ribbon_edges()
		th.check_near("native ribbon spans 24 pixels", edges[0][0].distance_to(edges[1][0]), 24, 0.00001)
		for facing in [-1, 1]:
			g.dir = facing
			var head: PackedVector2Array = g._ribbon_uv(0)
			var tail: PackedVector2Array = g._ribbon_uv(7)
			th.check("head uses top of tall texture, facing %s" % facing, head[0].y == 0 and head[3].y == 0 and head[1].y == 0.125 and head[2].y == 0.125, str(head))
			th.check("tail uses bottom of tall texture, facing %s" % facing, tail[1].y == 1 and tail[2].y == 1, str(tail))
			th.check("lateral U follows native facing flip, facing %s" % facing, head[0].x == (1.0 if facing > 0 else 0.0) and head[3].x == (0.0 if facing > 0 else 1.0), str(head))
		g.free()
	th.finish()
