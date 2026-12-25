# Debug render (not headless): godot --path godot --script res://tests/tools/specter_render.gd -- <out prefix>
# Specter (docs/enemies/spec00.md): both facings through the drift (anim 4, bob + pulse, the swinging lantern and its glow trail), the
# chase toward the player, then death (the body is invisible at once, the lantern drops and breaks on the floor: shards + fire) + 5 s;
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
var pre := "user://specter"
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
	stage.scale = Vector2(2.0, 2.0)
	stage.position = Vector2(0, -120)
	root.add_child(stage)
	var floor_r := ColorRect.new()
	floor_r.color = Color(0.25, 0.2, 0.2)
	floor_r.position = Vector2(0, FLOOR_Y)
	floor_r.size = Vector2(1000, 100)
	floor_r.z_index = -10
	stage.add_child(floor_r)
	var h := StageHit.new()
	h.w = 64
	h.h = 40
	h.data.resize(64 * 40 * 2)
	for x in 64:
		for y in 40:
			h.data[(y * 64 + x) * 2 + 1] = 3 if y >= 20 else 0
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	for i in 2:
		var pl: Node2D = gs.new()
		pl.position = Vector2(600, FLOOR_Y - 40)
		stage.add_child(pl)
		pls.append(pl)
		var e := EnemySpecter.new()
		e.position = Vector2(300 if i == 0 else 700, FLOOR_Y - 40)
		e.hit = h
		e.is_solid = h.point
		stage.add_child(e)
		e.setup("res://assets/enemies/spec00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/spec00/enemy.json")), pl)
		es.append(e)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _physics_process(_d: float) -> bool:
	f += 1
	match f:
		3:
			es[0].facing = 1
			es[1].facing = -1
			for e in es: e.home_range = 10000.0
			es[0].position.x = 200.0
			es[1].position.x = 450.0
		10, 40, 70, 100, 130, 160, 190, 220: _snap("drift%d" % f)
		240:
			# put both players near their specter -> they chase the player
			pls[0].position = es[0].position + Vector2(60, 0)
			pls[1].position = es[1].position + Vector2(-60, 0)
			for e in es: e.timer = 0.01
		250, 260, 270, 280, 300, 320, 340, 360, 380, 400, 420, 440: _snap("aim%d" % f)
		510, 520, 540, 560, 580, 600, 620: _snap("chase%d" % f)
		690:
			es[0].position = Vector2(220, FLOOR_Y - 60)   # bring both into view for the death
			es[1].position = Vector2(420, FLOOR_Y - 60)
		700:
			for e in es: e.receive_hit(9999.0)
		702, 706, 712, 716, 720, 724, 730, 738, 745, 760, 800: _snap("dead%d" % f)
		1100:
			for e in es: print("removed ", e.removed)
		1200:
			var left := stage.get_children().filter(func(c): return not (c is ColorRect or c in pls or c is EnemySpecter))
			print("left: ", left.size(), " ", left.map(func(c): return c.get_class()))
			return true
	return false
