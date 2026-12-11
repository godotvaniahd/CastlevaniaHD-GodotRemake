# Debug render (not headless): godot --path godot --script res://tests/tools/evil_render.gd -- <out prefix>
# Malachi (docs/enemies/evil.md): both facings through the idle hover (anim 1), the hover-descend (anim 4 -> 6), the aim (anim 0), the cast
# (anim 3 -> scythe -> anim 2) and the death fade + 5 s; nothing may be left on the stage afterwards.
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
var pre := "user://evil"
const FLOOR_Y := 320.0

func _init() -> void:
	SePlayer.enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: pre = a[0]
	var bg := ColorRect.new()
	bg.color = Color(0.3, 0.3, 0.35)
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
	floor_r.z_index = -3999   # behind every enemy / effect layer (above the background)
	stage.add_child(floor_r)
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	for i in 2:
		var pl: Node2D = gs.new()
		pl.position = Vector2(400 if i == 0 else 500, FLOOR_Y - 80)   # the second Malachi (x 700) has its player on its LEFT: it casts left
		stage.add_child(pl)
		pls.append(pl)
		var e := EnemyMalachi.new()
		e.position = Vector2(300 if i == 0 else 700, FLOOR_Y - 80)
		stage.add_child(e)
		e.hit = TestHarness.flat_floor(int(FLOOR_Y))   # a real floor (without one the Malachi falls out of the picture)
		e.is_solid = e.hit.point
		e.setup("res://assets/enemies/evil", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/evil/enemy.json")), pl)
		es.append(e)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _physics_process(_d: float) -> bool:
	f += 1
	match f:
		3:
			es[0].facing = 1   # its player is on the right
			es[1].facing = -1   # on the left
			for e in es: e.timer = 100.0
		10, 30, 50, 70, 90, 110: _snap("idle%d" % f)
		130:
			for e in es: e._enter(EnemyMalachi.S_HOVER)
		140, 160, 180, 200, 220, 240, 260, 280: _snap("hover%d" % f)
		320:
			for e in es: e._enter(EnemyMalachi.S_AIM)
		330, 350, 370, 390, 410: _snap("aim%d" % f)
		450:
			for e in es:
				e.vel = Vector2.ZERO
				e.spr.stop()   # as after a landing (anim 6 ended): the cast waits for the anim to finish
				e._enter(EnemyMalachi.S_CAST)
		500:
			for e in es:
				print("pos ", e.position, " spr ", e.spr.position, " flip ", e.spr.flip_h, " facing ", e.facing, " box ", e.hurt_boxes(), " circle ", e.scythe.position if e.scythe != null else "-")
			_snap("cast%d" % f)
		460, 480, 520, 540, 560, 580, 600, 620, 640, 660, 680, 700: _snap("cast%d" % f)
		720:
			for e in es: e.receive_hit(9999.0)
		722, 726, 732, 740, 750, 765, 780, 800, 840: _snap("dead%d" % f)
		1200:
			for e in es: print("removed ", e.removed)
		1300:
			var left := stage.get_children().filter(func(c): return not (c is ColorRect or c in pls or c is EnemyMalachi))
			print("left: ", left.size(), " ", left.map(func(c): return c.get_class()))
			return true
	return false
