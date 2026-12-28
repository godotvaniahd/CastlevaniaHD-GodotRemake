# Headless test: godot --headless --path godot/godot --script res://tests/gimmicks/cell_view_test.gd
# The jelly cells of 00_02 (227 pieces) wobble only while the camera shows them (picture only; M6/01, 2026-12-28: 8.45 -> 5.15 ms per frame); everything else of a cell runs everywhere.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	seed(3)
	await process_frame
	var so := Node2D.new()
	root.add_child(so)
	var cam := Camera2D.new()
	so.add_child(cam)
	cam.position = Vector2(500, 400)
	cam.make_current()
	var near := GimmickCell.add_to(so, Vector2(500, 400), 0)
	var far := GimmickCell.add_to(so, Vector2(6000, 400), 0)
	for i in 3: await physics_frame
	th.check("both cells start", near.state >= 2 and far.state >= 2)
	for i in 140: await physics_frame
	th.check("both reach the live state", near.state == 3 and far.state == 3)
	th.check("the seen cell wobbles, the far one rests", near.kicks > 0 and far.kicks == 0 and near.seen and not far.seen, "%d %d" % [near.kicks, far.kicks])
	cam.position = Vector2(6000, 400)
	for i in 60: await physics_frame
	th.check("it starts when the camera comes", far.seen and far.kicks > 0 and not near.seen)
	cam.position = Vector2(500, 400)
	for i in 3: await physics_frame
	var before := far.disp.duplicate()
	for i in 10: await physics_frame
	th.check("and rests again as it was", far.disp == before)
	far.take_hit(1.0, null)
	for i in 5: await physics_frame
	th.check("a far cell still breaks", far.broken and far.state == 4)
	cam.enabled = false
	for i in 2: await physics_frame
	th.check("no camera: every cell counts as seen", near.seen)
	th.finish()
