# Headless test: godot --headless --path godot --script res://tests/gimmicks/move_floor_test.gd   (docs/roadmap/M1/52)
extends SceneTree
var th := TestHarness.new(self)


func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	so.stage_started = true   # the path runs from the stage start on
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var floors := so.movers.filter(func(m): return m is GimmickMoveFloor)
	th.check("12 moveFloors placed", floors.size() == 12, str(floors.size()))
	var m: GimmickMoveFloor = floors[0]
	th.check("first path point start, 90 px/s", m.position == Vector2(2232, 1326) and m.speed == 90.0, str(m.position))
	for i in 60: await physics_frame
	th.check("moves 90 px in 1 s along the path", absf(m.position.x - (2232 - 90)) < 2.0 and m.position.y == 1326.0, str(m.position))
	for i in 60: await physics_frame
	# 144 px to the corner, then up: 180 px total after 2 s -> 36 px up
	th.check("leftover distance carries into the next segment", absf(m.position.x - 2088) < 0.01 and absf(m.position.y - (1326 - 36)) < 2.0, str(m.position))
	for i in 120: await physics_frame
	th.check("ping-pong reverses at the end", m.dir == -1, "dir=%d pos=%s" % [m.dir, m.position])
	var st: GimmickMoveFloor = floors[11]
	th.check("no path -> static at set.dat x,y", st.position == Vector2(1136, 1112))
	th.check("one-way top (p2 = 1)", not m.solid_kind() and hit.oneway_floor(int(m.position.x), int(m.position.y)))
	# rider: a player standing on the platform is carried
	GameInput.setup()
	var p := Player.new()
	p.hit = hit
	root.add_child(p)
	var v: GimmickMoveFloor = floors[1]   # vertical (1184, 2200) <-> (1184, 2304), 40 px/s
	so.players = [p]
	p.fx = v.position.x; p.fy = v.position.y; p.position = Vector2(p.fx, p.fy); p.on_ground = true
	var y0 := v.position.y
	for i in 30: await physics_frame
	th.check("player rides the platform", absf(p.fy - v.position.y) < 1.5 and absf(v.position.y - y0) > 5.0, "p=%.1f plat=%.1f" % [p.fy, v.position.y])
	# --- checklist fix list (docs/gimmicks/moveFloor.md): loop wrap is a move, reverse starts, 0x209 / 0x20a, layer 3
	var so2 := StageObjects.new()
	so2.stage_started = true   # the path runs from the stage start on
	root.add_child(so2)
	var loop_o := {"x": 0, "y": 0, "fields": {"p1": true, "p2": true, "p4zero": true, "reverse": false, "speed": 120.0, "type": 5.0,
		"path": [[1584.0, 1792.0], [1584.0, 2816.0], [1712.0, 2816.0], [1712.0, 1280.0], [1584.0, 1280.0]]}}   # 00_10 loop floor: the last point is not the first
	var lf := GimmickMoveFloor.add_to(so2, loop_o)
	lf.position = Vector2(1584, 1280)   # standing on the last point, the next target is point 0
	lf.seg = 4
	lf._next_point()
	th.check("loop: past the last point the target is point 0 (index 0), no teleport", lf.seg == 0 and lf.position == Vector2(1584, 1280))
	lf.step(1.0)
	th.check("loop wrap moves 120 px/s from the last point back down toward point 0", absf(lf.position.y - 1400.0) < 0.01 and lf.position.x == 1584.0, str(lf.position))
	lf.step(4.3)
	th.check("... and arrives at point 0 (512 px) then carries on to point 1", lf.seg == 1 and lf.position.y > 1792.0, "%s seg %d" % [lf.position, lf.seg])
	var rl := {"x": 0, "y": 0, "fields": {"p1": true, "p2": true, "p4zero": true, "reverse": true, "speed": 100.0, "type": 3.0, "path": [[100.0, 100.0], [200.0, 100.0], [200.0, 200.0]]}}
	var rlf := GimmickMoveFloor.add_to(so2, rl)
	th.check("reverse loop starts at point 0 heading for the last point (backward)", rlf.position == Vector2(100, 100) and rlf.seg == 2 and rlf.dir == -1, "%s seg %d" % [rlf.position, rlf.seg])
	rlf.step(1.0)
	th.check("reverse loop moves toward the last point at once", rlf.position.distance_to(Vector2(100, 100).move_toward(Vector2(200, 200), 100.0)) < 0.01, str(rlf.position))
	rlf.position = Vector2(100, 100)
	rlf.seg = 0
	rlf.dir = -1
	rlf._next_point()
	th.check("reverse loop backward below point 0 wraps to the last point", rlf.seg == 2)
	var rp := {"x": 0, "y": 0, "fields": {"p1": false, "p2": true, "p4zero": false, "reverse": true, "speed": 24.0, "type": 0.0, "path": [[752.0, 2096.0], [704.0, 2144.0]]}}   # 00_03 stopped reverse floor
	var rpf := GimmickMoveFloor.add_to(so2, rp)
	th.check("reverse ping-pong starts at the last point going backward (00_03)", rpf.position == Vector2(704, 2144) and rpf.seg == 0 and rpf.dir == -1 and not rpf.moving, "%s %d" % [rpf.position, rpf.seg])
	rpf.step(1.0)
	th.check("stopped (p4 != 0): does not move", rpf.position == Vector2(704, 2144))
	rpf.message(null)
	th.check("0x209 toggles moving on", rpf.moving)
	rpf.step(1.0)
	th.check("moving toward point 0 at 24 px/s", absf(rpf.position.distance_to(Vector2(704, 2144)) - 24.0) < 0.01, str(rpf.position))
	rpf.message(false)
	th.check("0x20a with 0 stops it", not rpf.moving)
	rpf.message(true)
	th.check("0x20a with a byte sets it moving", rpf.moving)
	th.check("drawn in layer 3 (the gimmick band z)", lf.z_index == DrawOrder.layer_depth(3, 5065.536) and lf.z_index < DrawOrder.ENEMY)
	th.finish()
