# Headless test: godot --headless --path godot --script res://tests/enemies/dll_shot_fuma_fugubara_test.gd   (docs/enemies/DLL_FuFugubara.md "Shots", docs/DLC_ENEMIES.md "Shot (0, 0x50)")
# DllShotFumaFugubara = dllshotSoulFumaFugubara (0, 0x50): falls (640), crawls at 80 on the floor, bursts on a wall / after 3 s / on player contact; not breakable.
extends SceneTree
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var floor_y := 100.0
var wall_x := 1.0e9
var floor_end := 1.0e9

func _solid(p: Vector2) -> bool:
	return (p.y >= floor_y and p.x < floor_end) or p.x >= wall_x

func _spawn(spec: Dictionary) -> DllShotFumaFugubara:
	var s := DllShotFumaFugubara.make(spec)
	s.is_solid = _solid
	root.add_child(s)
	s._build()
	return s

func _step(s: Node, n: int) -> void:
	for i in n:
		if s.dead:
			return
		s._physics_process(DT)

func _init() -> void:
	var base := {"pos": Vector2(0, 40), "vel": Vector2.ZERO, "flags": 0x40000042, "power": 19.0}
	var probe: DllShotFumaFugubara = _spawn(base)
	probe.hit = StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	probe.hit.set_type(199, 39, 0)
	probe.hit.set_type(199, 40, 1)
	probe.hit.set_type(200, 39, 3)
	probe.position = Vector2(3199, 638.5)
	probe.state = 1
	probe._update(0.0)
	th.check_eq("signed floor correction preserves fractional y", probe.position.y, 635.5)
	probe._update(0.0)
	th.check("first walk rearms wall probes", probe.wall_probes and not probe.burst_flag)
	probe._update(0.0)
	th.check("right edge bursts", probe.burst_flag)
	probe.hit.set_type(199, 40, 0x41)
	th.check_eq("slope row six corrects the probe to row five", probe._surface(Vector2(3190, 650)), 645.0)
	probe.free()
	var s := _spawn(base)
	th.check("init: dir +1, mirrored (flip 2), anim 2, hit box on, v 0", s.dir == 1.0 and s._mirror and s.spr.animation == &"a002" and s.harmful and s.vel == Vector2.ZERO)
	var l := _spawn({"pos": Vector2(0, 40), "face_left": true, "flags": 0x40000042, "power": 1.0})
	th.check("facing flag -> dir -1, not mirrored", l.dir == -1.0 and not l._mirror)
	th.check("not breakable (flags bit 3 clear, no take_player_hit / hurt_rect)", (s.flags & 8) == 0 and not s.has_method("take_player_hit") and not s.has_method("hurt_rect"))
	th.check("hit box from the frame", s.hit_rects().size() == 1, str(s.hit_rects()))
	_step(s, 1)
	th.check("state 0 -> 1 on the first update", s.state == 1)
	_step(s, 20)
	th.check("falls with gravity 640", s.state == 1 and absf(s.vel.y - 640.0 * 20.0 * DT) < 20.0 or s.state == 2, "%s %s" % [s.state, s.vel])
	var g := 0
	while s.state < 2 and g < 200:
		_step(s, 1)
		g += 1
	th.check("lands: y = floor - 4, state 2", s.state == 2 and absf(s.position.y - (floor_y - 4.0)) <= 1.0, str(s.position))
	var x0 := s.position.x
	_step(s, 60)
	th.check("crawls right at 80 px/s along the floor", absf((s.position.x - x0) - 80.0) < 4.0 and absf(s.position.y - (floor_y - 4.0)) <= 1.0 and s.vel.x == 80.0, "%s" % (s.position.x - x0))
	var lx := _spawn({"pos": Vector2(0, 40), "face_left": true, "flags": 0x40000042, "power": 1.0})
	_step(lx, 100)
	th.check("facing left crawls left", lx.vel.x == -80.0 and lx.position.x < 0.0)
	# life: burst after 3 s, hidden one update later, removed the one after
	var t := 0
	while not s.burst_flag and t < 400:
		_step(s, 1)
		t += 1
	th.check("burst when the 3 s life is over", absf(s.timer - 3.0) < 2.0 * DT and not s.harmful and s.vel == Vector2.ZERO, "%.3f" % s.timer)
	_step(s, 1)
	th.check("next update: state 3, hidden", s.state >= 3 and not s.spr.visible)
	_step(s, 2)
	th.check("then removed", s.dead)
	# wall
	wall_x = 40.0
	var w := _spawn({"pos": Vector2(0, 40), "flags": 0x40000042, "power": 1.0})
	g = 0
	while not w.burst_flag and g < 400:
		_step(w, 1)
		g += 1
	th.check("wall on the motion side bursts it (probe x + 2)", w.burst_flag and w.position.x > 30.0 and w.position.x < 40.0 and g < 100, str(w.position))
	wall_x = 1.0e9
	# ledge: floor ends, it falls (state 1, v.x 0) and lands on a lower floor
	floor_end = 60.0
	var e := _spawn({"pos": Vector2(0, 40), "flags": 0x40000042, "power": 1.0})
	g = 0
	while e.state != 1 or e.position.y > floor_y - 3.0 and g < 10:
		_step(e, 1)
		g += 1
		if g > 400: break
	var saw_fall := false
	for i in 200:
		_step(e, 1)
		if e.state == 1 and e.position.x > 50.0 and e.vel.x == 0.0 and e.vel.y > 0.0:
			saw_fall = true
			break
	th.check("ledge: falls straight down off the edge", saw_fall, str(e.position))
	floor_end = 1.0e9
	# player contact / attack slot bursts
	var c := _spawn(base)
	_step(c, 5)
	c.on_player_hit()
	th.check("player contact: burst handler (v 0, hit box off)", c.burst_flag and not c.harmful and c.vel == Vector2.ZERO)
	_step(c, 4)
	th.check("contact: removed", c.dead)
	# the spec's int word 14 (5) is the draw layer, not a life (PS3-dll-ryukotsu-1): a rank-13 soul (3 + 0.25 x 12 = 6 s) is alive at 5.5 s and bursts at 6 s
	var hl := DllShotFumaFugubara.make_player(Vector2(0, 40), 1, 1.0, 13)
	hl.is_solid = _solid
	root.add_child(hl)
	hl._build()
	_step(hl, 330)
	th.check("rank-13 soul alive at 5.5 s (no host cap)", not hl.dead and not hl.burst_flag)
	_step(hl, 40)
	th.check("it bursts at its own 6 s life", hl.burst_flag and absf(hl.timer - 6.0) < 3.0 * DT, "%.3f" % hl.timer)
	# frees with the stage / parent
	var stage := Node2D.new()
	root.add_child(stage)
	var o := DllShotFumaFugubara.make(base)
	o.is_solid = _solid
	stage.add_child(o)
	stage.free()
	th.check("shot frees with its owner node", not is_instance_valid(o))
	th.finish()
