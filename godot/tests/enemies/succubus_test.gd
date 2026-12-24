# Headless test: godot --headless --path godot --script res://tests/enemies/succubus_test.gd   (docs/enemies/sakyu.md, roadmap M4/01)
extends SceneTree
var th := TestHarness.new(self)

const STUB := """extends Node2D
var held_by: Node = null
var dead := false
var max_hp := 100.0
var hp := 100.0
var drained := 0.0
var damage = self
func defense() -> float: return 0.0
func magic_defense() -> float: return 0.0
func elem_resist() -> Array: return []
func body_rect() -> Rect2: return Rect2(position - Vector2(8, 40), Vector2(16, 40))
func drain(d: float) -> bool:
	drained += d
	hp -= d
	return false
"""

func _init() -> void:
	SePlayer.enabled = false
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = Vector2(800, 300)
	root.add_child(p)
	var s := EnemySuccubus.new()
	s.position = Vector2(400, 300)
	s.facing = 1
	root.add_child(s)
	s.setup("res://assets/enemies/sakyu", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/sakyu/enemy.json")), p)
	for i in 30: await physics_frame
	th.check("disguised start (anim 8)", s.state == EnemySuccubus.HIDDEN and s.spr.animation == &"a008", str(s.state))
	var hp0 := s.hp
	s.receive_hit(5.0)
	th.check("a hit wakes her without damage", s.state == EnemySuccubus.WAKE and s.hp == hp0)
	for i in 120: await physics_frame
	th.check("then flies", s.state == EnemySuccubus.FLY, str(s.state))
	var fly_v := 0.0
	for i in 10:
		await physics_frame
		fly_v = maxf(fly_v, absf(s.vel.x))
	th.check("flies at 60 px/s", is_equal_approx(fly_v, 60.0), str(fly_v))
	# player close in front: retreat or approach -> claw / latch; a latch holds and drains
	var kissed := false
	var held := false
	var retreat := false
	var claw := false
	s.rng.seed = 2
	for i in 6000:
		if s.state == EnemySuccubus.FLY: p.position = s.position + Vector2(50 * s.facing, 0)
		await physics_frame
		if s.state == EnemySuccubus.RETREAT: retreat = true
		if s.state == EnemySuccubus.CLAW: claw = true
		if p.held_by == s: held = true
		if p.drained > 0.0: kissed = true
		if kissed and held and p.held_by == null and s.state == EnemySuccubus.FLY: break
	th.check("latch holds the player", held)
	th.check("kisses drain HP", kissed and p.drained > 0.0, str(p.drained))
	th.check("lets go after the kiss", p.held_by == null)
	th.check("also claws or backsteps", claw or retreat, "%s %s" % [claw, retreat])
	# y band of 0x8234ab38: -44 < (player body middle - her y) < 0, body middle = feet - 20.5
	var band := func(feet_dy: float) -> bool:
		p.position = s.position + Vector2(50, feet_dy)
		return s._band(s._rel())
	th.check("y band: same floor level seen", band.call(0.0))
	th.check("y band: player feet 20 px below her seen (dy -0.5), 21 px not (dy +0.5)", band.call(20.0) and not band.call(21.0))
	th.check("y band: player feet 23 px above: seen, 24 px: not (dy -43.5 / -44.5)", band.call(-23.0) and not band.call(-24.0))
	s.receive_hit(9999.0)
	th.check("death", s.state == EnemySuccubus.DEAD)
	for i in 200: await physics_frame
	th.check("removed after 3 s", s.removed)
	th.finish()
