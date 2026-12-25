# Headless test: godot --headless --path godot --script res://tests/coop/thunder_cross_test.gd
# Thunder Cross bolts end where the exe's line probe ends (0x82550e50 -> 0x823c37d0 mode 3, docs/attacks/union/thunder-cross.md): every cell with a floor or wall bit, a jump-through
# floor and a slope cell too; the joints move every 0.06 s and the second strip shows the step before; sp04 pictures.
# The probe steps 16 px at a time, so a bolt ends inside the cell it met.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _grid(floor_type: int) -> StageHit:   # a box of 60 x 40 cells, one row of `floor_type` at y 480
	var sh := StageHit.new()
	sh.w = 60
	sh.h = 40
	sh.data.resize(sh.w * sh.h * 2)
	for y in sh.h:
		for x in sh.w:
			sh.data[(y * sh.w + x) * 2] = 1
			var wall := x == 0 or y == 0 or x == sh.w - 1 or y == sh.h - 1
			sh.data[(y * sh.w + x) * 2 + 1] = 3 if wall else (floor_type if y == 30 else 0)
	return sh

func _down(floor_type: int) -> Array:
	var o := Player.new()
	o.hit = _grid(floor_type)
	root.add_child(o)
	o.set_physics_process(false)
	o.position = Vector2(480, 400)
	var u := UnionObject.make(UnionTable.THUNDER_CROSS)
	u.setup(o, null, UnionTable.THUNDER_CROSS, 0)
	root.add_child(u)
	u.set_physics_process(false)
	while u.life < 1.1:
		u.step(DT)
	return [u, o]

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	for c in [[1, 480.0, "a jump-through floor"], [0x41, 480.0, "a slope cell, at its top row"], [3, 480.0, "a full tile"], [0, 624.0, "nothing: the far wall"]]:
		var r := _down(c[0])
		var b: Node2D = r[0].bolts[1]   # the one pointing down
		th.check("the bolt ends at %s" % c[2], b.hit_wall and b.end_pt.y >= c[1] and b.end_pt.y < c[1] + 16.0, "%.1f" % b.end_pt.y)
		r[0].queue_free()
		r[1].queue_free()
	var q := _down(3)
	var d: Node2D = q[0].bolts[0]
	if d.off is Array:
		var now: PackedFloat32Array = d.off[0]
		for i in 5:
			q[0].step(DT)
		th.check("the second strip lags one step", d.off[1] == now and d.off[0] != now)
		th.check("its own pictures", not d._tex.has(null) and d._tex[0].resource_path.ends_with("sp04_00.png"))
	else:
		th.check("the second strip lags one step", false)
	q[0].request_release()
	th.check("the host's release ends it", q[0].dead)
	th.finish()
