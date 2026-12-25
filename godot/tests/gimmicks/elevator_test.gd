# Headless test: godot --headless --path godot --script res://tests/gimmicks/elevator_test.gd   (docs/roadmap/M1/50, switch part of 48)
extends SceneTree
var th := TestHarness.new(self)
var press := false


func _init() -> void:
	GameInput.setup()
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.setup(hit, "00_00", [p])
	var lever: LeverSwitch = so.nodes_by_index[53]
	var el: GimmickElevator = so.nodes_by_index[54]
	th.check("switch 53 snapped to floor, box +-48 x 64", lever.half_w == 48 and lever.box_h == 64, "%d %d y=%.0f" % [lever.half_w, lever.box_h, lever.position.y])
	th.check("elevator type 0 starts at the top of shaft x 2616", el.position == Vector2(2616, 224), str(el.position))
	lever.use_pressed = func() -> bool: return press
	p.fx = lever.position.x; p.fy = lever.position.y; p.position = Vector2(p.fx, p.fy)
	p.process_mode = Node.PROCESS_MODE_DISABLED   # held in the use box while the prompt window opens (0.2 s)
	await th.wait_until(func(): return lever.prompt.can_confirm(), 60, "lever prompt open")
	press = true
	await physics_frame
	await physics_frame
	press = false
	p.process_mode = Node.PROCESS_MODE_INHERIT
	th.check("RT in the box starts the 0.2 s throw", lever.state == 3, "state=%d" % lever.state)
	for i in 13: await physics_frame   # one physics step already passed in the press: lever flips, the doors have not moved yet
	th.check("after 0.2 s lever flipped and the car rides", lever.current and el.riding, "cur=%s ride=%s" % [lever.current, el.riding])
	var tl: GimmickElevator.Door = el.doors[0]
	th.check("lock 0x20b sent when the car starts: lever locked", lever.locks == 1, "locks=%d" % lever.locks)
	th.check("3 doors for type 0 (no bottom-left) at x 2568 / 2664 / 2664", el.doors.size() == 3 and tl.x == 2568.0 and el.doors[1].x == 2664.0 and el.doors[2].end == 1 and el.doors[2].x == 2664.0, str(el.doors.size()))
	th.check("top doors start open (car there), bottom-right door closed 1648..1744", not tl.active() and el.doors[2].rect() == Rect2(2656, 1648, 16, 96), str(el.doors[2].rect()))
	th.check("closed bottom door is solid in StageHit", hit.mover_solid(2664, 1700))
	th.check("car floor 80 x 32 at (x-40, y), roof (x-40, y-128, 80 x 32)", el.rect() == Rect2(2576, 224, 80, 32) and el.roof.rect() == Rect2(2576, 96, 80, 32), str(el.rect()) + str(el.roof.rect()))
	th.check("arm drawn on type 0, 8 sprites' worth of layer-3 z", el.arm != null and el.rope.z_index == DrawOrder.layer_depth(3, 5065.536) and el.rope.z_index >= el.get_child(0).z_index and el.rope.z_index < DrawOrder.ENEMY)
	th.check("depths: rails 5000, cage front 20000, ornament over arm over doors; bottom-right door depth 0",
		el.get_child(0).z_index == DrawOrder.layer_depth(3, 5000.0) and not el.get_child(0).z_as_relative and DrawOrder.layer_depth(3, 20000.0) == 2 and el.orn_spr.z_index == 2 and el.doors[2].spr.z_index == DrawOrder.layer_depth(3, 0.0) and el.doors[0].spr.z_index == 2)
	while el.state != 3: await physics_frame
	th.check("ornament offset 0 in state 3 (doors shut)", el.orn == 0.0 and tl.frac == 1.0, "orn=%.1f" % el.orn)
	var t3 := 0
	th.check("state 3: ornament anim id +0x104 = 1 (anim 1 of p_hd_elev0, steps read from the OPD)", el.orn_anim == 1 and el.anim_end.size() == 2 and absf(el.anim_end[0][1] - 4.0 / 60.0) < 1e-6 and absf(el.anim_end[1][1] - 30.0 / 60.0) < 1e-6)
	while el.state == 3:
		await physics_frame
		t3 += 1
	th.check("state 3 waits for the ornament anim (34 ticks of 1/60 s)", t3 >= 30, "frames=%d" % t3)
	th.check("+0x104 back to 0 when state 3 ends", el.orn_anim == 0)
	th.check("top doors closed (0.5 s) before the move: box 128..224", tl.active() and tl.rect() == Rect2(2560, 128, 16, 96) and hit.mover_solid(2568, 200), str(tl.rect()))
	SePlayer.played.clear()
	th.check("car still at the top when the move starts", el.position.y == 224.0, str(el.position))
	var spark_total := 0
	var dir_ok := true
	var dir_n := 0
	for i in 120:
		await physics_frame
		spark_total = el.sparks
		for c in el.get_parent().get_children():
			if c is RibbonSpark and c.age < 0.001 and c.hist.size() == 1:
				var left: bool = c.hist[0][0].x < el.x
				dir_n += 1
				# The 20 degree spread can carry a strip slightly past vertical.
				var axis: Vector2 = Vector2(1.0 if left else -1.0, -3.0)
				dir_ok = dir_ok and absf(axis.angle_to(c.vel)) <= 0.349066
	th.check("sparks emitted while riding down in the rail segments", spark_total > 0, str(spark_total))
	th.check("downward ride uses the inward and upward rail cone", dir_n > 0 and dir_ok, str(dir_n))
	var before_arrival: int = SePlayer.played.count(SePlayer.cue(0x109))
	th.check("the motor cue starts again every 0.2 s of the ride (9 or 10 in 2 s): %d" % before_arrival, before_arrival in [9, 10])
	var expect := 224.0 + 480.0 * (2.0 - 4.0 / PI)   # integral of the cosine ramp over 2 s
	th.check("2 s cosine ramp ~349 px", absf(el.position.y - expect) < 12.0, "%.1f vs %.1f" % [el.position.y, expect])
	while el.state != 5: await physics_frame
	th.check("arrives at the bottom 1744", el.position.y == 1744.0, str(el.position))
	for i in 3: await physics_frame
	th.check("arrival bump negative after a downward ride (state 5)", el.state == 5 and el.orn <= 0.0, "orn=%.2f" % el.orn)
	for i in 40: await physics_frame
	th.check("bottom door still closed during the 0.75 s settle", el.doors[2].frac == 1.0, str(el.doors[2].frac))
	while el.riding: await physics_frame
	th.check("bottom door open after 0.5 s, direction flipped, ornament at rest 48", not el.doors[2].active() and el.going_up and not hit.mover_solid(2664, 1700) and el.orn == 48.0, str(el.doors[2].frac))
	th.check("0x20c sent in state 7: lever unlocked", lever.locks == 0, "locks=%d" % lever.locks)
	lever.message()
	for i in 30: await physics_frame
	th.check("switch again -> doors close, rides up", el.riding and el.doors[2].frac > 0.0, "state=%d" % el.state)
	while el.state != 5: await physics_frame
	th.check("back at the top 224", el.position.y == 224.0, str(el.position))
	th.check("rope + 3 door sprites", el.rope != null and el.doors.all(func(d): return d.spr != null))
	while el.state != 1: await physics_frame
	th.check("rope spans from top - 0xa0 to car y - 136 (24 px at the top), alpha opaque", el.rope.region_rect.size.y == 24.0 and el.rope.position.y == 224 - 0xa0 - el.position.y and el.rope.texture.get_image().get_pixel(0, 0).a == 1.0, str(el.rope.region_rect))
	_rules()
	th.finish()

# static rules: type, spark segments (no stage needed)
func _rules() -> void:
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	var dummy := {"params": [5, 0, 0, 0]}
	var e0 := GimmickElevator.add_to(so, dummy)
	th.check("type p0 >= 2 becomes 0 (not clamped to 1)", e0.typ == 0 and e0.x == 2616.0)
	var e1 := GimmickElevator.add_to(so, {"params": [1, 0, 0, 0]})
	th.check("type 1: x 3256, starts at the bottom, no arm, doors TR + BL (fix 10)", e1.typ == 1 and e1.position == Vector2(3256, 1728) and e1.arm == null and e1.doors.size() == 2 and e1.doors[0].x == 3304.0 and e1.doors[0].end == 0 and e1.doors[1].x == 3208.0 and e1.doors[1].end == 1)
	var dd: GimmickElevator.Door = e0.doors[2]
	dd.frac = 0.5
	e0._sync()
	th.check("fix 11: door draw shows the lower h px (region starts at v 48 at frac 0.5)", dd.spr.region_rect == Rect2(0, 48, 16, 48), str(dd.spr.region_rect))
	th.check("type 0 sparks: both rails in [224, 288)", e0.rails_for(230.0) == [0, 1], str(e0.rails_for(230.0)))
	th.check("type 0 sparks: left only in [288, 1024)", e0.rails_for(500.0) == [0], str(e0.rails_for(500.0)))
	th.check("type 0 sparks: none in [1024, 1600)", e0.rails_for(1300.0).is_empty())
	th.check("type 0 sparks: both in [1600, 1648), left in [1648, 1760)", e0.rails_for(1620.0) == [0, 1] and e0.rails_for(1700.0) == [0] and e0.rails_for(1760.0).is_empty())
	th.check("type 1 sparks: [1200, 1328) both, [1328, 1536) none, [1728, 1776) both", e1.rails_for(1250.0) == [0, 1] and e1.rails_for(1400.0).is_empty() and e1.rails_for(1730.0) == [0, 1])
	_check_rail_sparks(e0, false)
	_check_rail_sparks(e0, true)


## Emit at the same two-rail segment in each direction and check the first velocity step.
func _check_rail_sparks(car: GimmickElevator, up: bool) -> void:
	var parent: Node = car.get_parent()
	var start: int = parent.get_child_count()
	car.going_up = up
	car.position.y = 230.0 + (car.CAR_H if up else 0.0)
	car._sparks()
	var dt: float = 1.0 / 60.0
	var delta_v: Vector2 = Vector2(0, 5000.0 * dt) if up else Vector2.ZERO
	var front: bool = true
	var motion: bool = true
	for index: int in range(start, parent.get_child_count()):
		var spark: RibbonSpark = parent.get_child(index) as RibbonSpark
		var before: Vector2 = spark.vel
		spark._physics_process(dt)
		front = front and spark.z_index == DrawOrder.FRONT
		motion = motion and spark.vel.is_equal_approx(before + delta_v)
	var ride: String = "up" if up else "down"
	th.check(ride + " emits two strips per rail", parent.get_child_count() == start + 4)
	th.check(ride + " draws sparks in front", front)
	th.check(ride + " spark velocity step", motion)
