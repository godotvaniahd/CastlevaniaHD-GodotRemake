# Debug render (not headless): godot --path godot --script res://tests/tools/sakyu_render.gd -- <out prefix>
# Succubus (docs/enemies/sakyu.md): disguise + wake, fly, backstep, claw and latch afterimages, kiss (blood, ghost), both facings, death dissolve + petals
# and 5 s after; nothing may be left.
extends SceneTree
const STUB := """extends Node2D
var held_by: Node = null
var dead := false
var max_hp := 100.0
var hp := 100.0
var damage = self
func defense() -> float: return 0.0
func magic_defense() -> float: return 0.0
func elem_resist() -> Array: return []
func body_rect() -> Rect2: return Rect2(position - Vector2(8, 40), Vector2(16, 40))
func drain(d: float) -> bool:
	hp -= d
	return false
func _draw() -> void:
	draw_rect(Rect2(-8, -40, 16, 40), Color(0.2, 0.5, 1.0, 0.8))
"""
var f := 0
var es: Array = []
var pls: Array = []
var stage := Node2D.new()
var pre := "user://sakyu"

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
	stage.scale = Vector2(2.0, 2.0)
	stage.position = Vector2(-60, -120)
	root.add_child(stage)
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	for i in 2:
		var pl: Node2D = gs.new()
		pl.position = Vector2(300 if i == 0 else 700, 250)
		stage.add_child(pl)
		pls.append(pl)
		var e := EnemySuccubus.new()
		e.position = Vector2(200 if i == 0 else 800, 250)
		e.facing = 1 if i == 0 else -1
		stage.add_child(e)
		e.setup("res://assets/enemies/sakyu", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/sakyu/enemy.json")), pl)
		e.rng.seed = 3 + i
		es.append(e)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _physics_process(_d: float) -> bool:
	f += 1
	for i in 2:   # keep the player 50 px in front while she flies so the attacks fire
		var e: EnemySuccubus = es[i]
		if e.state == EnemySuccubus.FLY and f > 200 and f < 1200:
			pls[i].position = e.position + Vector2(50 * e.facing, 0)
	match f:
		30: _snap("disguised")
		40:
			for e in es: e.receive_hit(1.0)
		70: _snap("wake")
		100:
			for e in es: e._ghost(e.position + Vector2(-80 * e.facing, -30))   # kiss snap copy (PS3-sakyu-1: never mirrored), offset so it shows beside her
		102: _snap("ghost")
		160: _snap("fly")
		250, 270, 290, 310, 330, 350, 370, 390, 410, 430, 450, 470, 490, 510, 530, 550, 600, 650, 700, 750, 800, 850, 900:
			_snap("act%d" % f)
		1300:
			for e in es: e.kill()
		1306: _snap("dead0")
		1312: _snap("dead1")
		1320: _snap("dead2")
		1340: _snap("dead3")
		1400: _snap("dead4")
		1600: _snap("dead5")
		1700:
			var left := stage.get_children().filter(func(c): return not (c is ColorRect or c in pls or c is EnemySuccubus))
			print("left: ", left.size(), " ", left.map(func(c): return c.get_class()))
			return true
	return false
