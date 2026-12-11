# Headless test: godot --headless --path godot --script res://tests/enemies/dll_shot_soul_fcmummy_test.gd   (docs/enemies/DLL_FCmummy.md "Shots", docs/DLC_ENEMIES.md "Shot (0, 0x4c)")
# DllShotSoulFcMummy = dllshotSoulFCmummy (0, 0x4c) orb: 90 px/s along the spec direction with a +-20 px sine wave (1.5 s), 3 s life, breakable, pop part, frees itself and with its owner.
extends SceneTree
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var wall_x := 1.0e9

func _solid(p: Vector2) -> bool:
	return p.x >= wall_x or p.x <= -wall_x

func _spawn(spec: Dictionary, parent: Node = null) -> DllShotSoulFcMummy:
	var s := DllShotSoulFcMummy.make(spec, RandomNumberGenerator.new())
	s.is_solid = _solid
	(parent if parent != null else root).add_child(s)
	s._build()
	return s

func _step(s: Node, n: int) -> void:
	for i in n:
		if not is_instance_valid(s) or s.dead:
			return
		s._physics_process(DT)

func _until_dead(s: DllShotSoulFcMummy, max_frames := 2000) -> int:
	var n := 0
	while not s.dead and n < max_frames:
		_step(s, 1)
		if s.state == 4 and s.fx != null:
			s._fx_done = true   # the headless sprite clock is not driven here
		n += 1
	return n

func _init() -> void:
	var base := {"pos": Vector2(100, 200), "vel": Vector2(1, 0), "flags": 0x4000000a, "power": 28.0}
	var s := _spawn(base)
	th.check("init: dir +1, move (90, 0), hit box on, anim 3, not mirrored, v 0", s.dir == 1.0 and s.move.is_equal_approx(Vector2(90, 0)) and s.harmful and s.spr.animation == &"a003" and not s.spr.flip_h and s.vel == Vector2.ZERO)
	var l := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, 0), "face_left": true, "flags": 0x4000000a, "power": 1.0})
	th.check("facing flag -> dir -1, move (-90, 0), mirrored", l.dir == -1.0 and l.move.is_equal_approx(Vector2(-90, 0)) and l.spr.flip_h)
	var h := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, -0.6), "flags": 0x4000000a, "power": 1.0})
	th.check("Hard spec (1, -0.6): unit x 90", absf(h.move.length() - 90.0) < 0.01 and h.move.y < 0.0, str(h.move))
	var z := _spawn({"pos": Vector2.ZERO, "vel": Vector2.ZERO, "flags": 0x4000000a, "power": 1.0})
	th.check("zero spec velocity -> (1, 0) default", z.move.is_equal_approx(Vector2(90, 0)))
	th.check("breakable: flags bit 3 + hurt_rect + take_player_hit", (s.flags & 8) != 0 and s.has_method("take_player_hit") and s.has_method("hurt_rect"))
	th.check("hit box from the frame (-7, -3, 13, 7)", s.hit_rects().size() == 1 and s.hit_rects()[0].size == Vector2(13, 7), str(s.hit_rects()))
	# motion: x = 100 + 90 t, y = 200 + 20 sin(2 pi t / 1.5)
	_step(s, 22)   # 0.3667 s
	var t := 22.0 * DT
	th.check("x advances at 90 px/s", absf(s.position.x - (100.0 + 90.0 * t)) < 1.0, str(s.position))
	th.check("y = 200 + 20 sin(2 pi t / 1.5)", absf(s.position.y - (200.0 + 20.0 * sin(TAU * t / 1.5))) < 0.5, str(s.position.y))
	var top := 0.0
	var bottom := 0.0
	for i in 90:
		_step(s, 1)
		top = minf(top, s.position.y - 200.0)
		bottom = maxf(bottom, s.position.y - 200.0)
	th.check("wave amplitude about 20 both ways", absf(top + 20.0) < 1.0 and absf(bottom - 20.0) < 1.0, "%.2f %.2f" % [top, bottom])
	# life 3 s: pop, then removed
	var n := 0
	while not s.burst_flag and n < 400:
		_step(s, 1)
		n += 1
	th.check("burst at the 3 s life (hit box off, pending)", absf(s.timer - 3.0) < 2.0 * DT and not s.harmful, "%.3f" % s.timer)
	_step(s, 1)
	th.check("next update: state 4, part 0 hidden, pop part shown", s.state == 4 and not s.spr.visible and s.fx != null)
	n = _until_dead(s)
	th.check("pop ends -> removed", s.dead)
	# player contact / attack
	var c := _spawn(base)
	_step(c, 5)
	c.on_player_hit()
	th.check("contact: hit box off at once, v 0", not c.harmful and c.hit_rects().is_empty() and c.move == Vector2.ZERO)
	_until_dead(c)
	th.check("contact: popped and removed", c.dead)
	var b := _spawn(base)
	_step(b, 5)
	var r: float = b.take_player_hit(5.0, 1, Vector2.ZERO)
	th.check("attack: take_player_hit pops it", not b.harmful and r == 0.0)
	_until_dead(b)
	th.check("broken orb freed", b.dead)
	# tile
	wall_x = 160.0
	var w := _spawn(base)
	n = 0
	while not w.burst_flag and n < 200:
		_step(w, 1)
		n += 1
	th.check("tile contact pops it in front of the wall", w.burst_flag and w.position.x < 160.0, str(w.position))
	wall_x = 1.0e9
	# the spec's int word 14 (5) is the draw layer, not a life (PS3-dll-ryukotsu-1): no early removal, the orb lives to its own 3 s clock
	var f := _spawn({"pos": Vector2.ZERO, "vel": Vector2(1, 0), "flags": 0x4000000a, "power": 1.0})
	_step(f, 170)
	th.check("orb alive at 2.8 s", not f.dead and f.state == 0)
	# frees with its owner node
	var stage := Node2D.new()
	root.add_child(stage)
	var o := _spawn(base, stage)
	_step(o, 3)
	stage.free()
	th.check("shot frees with its owner node", not is_instance_valid(o))
	th.finish()
