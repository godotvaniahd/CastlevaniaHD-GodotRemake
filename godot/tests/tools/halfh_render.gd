# Debug render (not headless): godot --path godot --script res://tests/tools/halfh_render.gd -- <out prefix>
# Dead Warrior (docs/enemies/halfh.md): both facings through the gallop, the skid turn (dust), the lunge (frame part 14..16) and death + 5 s;
# nothing may be left on the stage afterwards.
extends SceneTree
const STUB := """extends Node2D
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func _draw() -> void:
	draw_rect(Rect2(-8, -40, 16, 40), Color(0.2, 0.5, 1.0, 0.8))
"""
var f := 0
var es: Array = []
var pls: Array = []
var stage := Node2D.new()
var pre := "user://halfh"
const FLOOR_Y := 304.0

func _init() -> void:
	SePlayer.enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: pre = a[0]
	var bg := ColorRect.new()
	bg.color = Color(0.4, 0.4, 0.4)
	bg.size = Vector2(4000, 4000)
	bg.position = Vector2(-2000, -2000)
	bg.z_index = -4000
	root.add_child(bg)
	stage.scale = Vector2(1.5, 1.5)
	stage.position = Vector2(0, -60)
	root.add_child(stage)
	var floor_r := ColorRect.new()
	floor_r.color = Color(0.25, 0.2, 0.2)
	floor_r.position = Vector2(0, FLOOR_Y)
	floor_r.size = Vector2(1000, 100)
	floor_r.z_index = -10
	stage.add_child(floor_r)
	var h := StageHit.new()   # without a terrain grid he never falls back after the lunge
	h.w = 64
	h.h = 40
	h.data.resize(64 * 40 * 2)
	for x in 64:
		for y in 40:
			h.data[(y * 64 + x) * 2 + 1] = 3 if y >= 19 else 0
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	for i in 2:
		var pl: Node2D = gs.new()
		pl.position = Vector2(1500, FLOOR_Y)
		stage.add_child(pl)
		pls.append(pl)
		var e := EnemyDeadWarrior.new()
		e.position = Vector2(200 if i == 0 else 700, FLOOR_Y - EnemyDeadWarrior.FEET)
		e.facing = -1 if i == 0 else 1     # set.dat flag 0 = faces right, flag 1 = left
		e.hit = h
		e.is_solid = h.point
		e.staged = true
		stage.add_child(e)
		e.setup("res://assets/enemies/halfh", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/halfh/enemy.json")), pl)
		es.append(e)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _lunge() -> void:
	for i in 2:
		var e = es[i]
		e.armed = true
		e.state = EnemyDeadWarrior.S_LUNGE
		e.sub = 0
		e.timer = 0.0
		pls[i].position = Vector2(e.position.x + 90.0 * e.dir.x, FLOOR_Y)

func _physics_process(_d: float) -> bool:
	f += 1
	match f:
		12, 20, 28: _snap("gallop%d" % f)                          # anim 1 both facings
		50, 54, 58, 64, 70, 80, 100, 110, 120: _snap("turn%d" % f)  # the skid at the range limit (anim 2, dust), the flip and the start again
		300: _lunge()
		312, 322, 330, 336, 342, 350, 360, 372, 384, 400: _snap("lunge%d" % f)
		500:
			for i in 2:   # bring both back into view for the death
				es[i].position.x = 200.0 + 350.0 * i
				pls[i].position.x = es[i].position.x + 1000.0
				es[i].receive_hit(9999.0)
		502, 506, 512, 520, 530, 545, 560, 580, 620, 700: _snap("dead%d" % f)
		900:
			var left := stage.get_children().filter(func(c): return not (c is ColorRect or c in pls or c is EnemyDeadWarrior))
			print("left: ", left.size(), " ", left.map(func(c): return c.get_class()))
			return true
	return false
