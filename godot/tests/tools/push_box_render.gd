# Debug render (not headless): godot --path godot --script res://tests/tools/push_box_render.gd -- <out prefix>
# PushBox (docs/gimmicks/PushBox.md): a crate on the floor, one falling (mid air), two stacked; the solid rect outlined in red.
extends SceneTree
var f := 0
var pre := "user://push_box"

class Outline extends Node2D:
	var b: GimmickPushBox
	func _draw() -> void:
		draw_rect(b.rect(), Color(1, 0, 0), false, 1.0)

func _init() -> void:
	SePlayer.enabled = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: pre = args[0]
	var bg := ColorRect.new()
	bg.color = Color(0.2, 0.22, 0.3)
	bg.size = Vector2(1280, 720)
	bg.z_index = -4000
	root.add_child(bg)
	var fl := ColorRect.new()
	fl.color = Color(0.35, 0.28, 0.2)
	fl.size = Vector2(1280, 40)
	fl.position = Vector2(0, 300)
	fl.z_index = -3999
	root.add_child(fl)
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.process_mode = Node.PROCESS_MODE_DISABLED   # no terrain here: the crates would fall
	var spots := [Vector2(200, 299), Vector2(500, 200), Vector2(800, 299), Vector2(800, 267)]
	for s in spots:
		var b := GimmickPushBox.add_to(so, {"x": s.x, "y": s.y, "index": 0, "params": []})
		b.set_physics_process(false)
		var o := Outline.new()
		o.b = b
		o.z_index = 100
		so.add_child(o)

func _physics_process(_d: float) -> bool:
	f += 1
	if f == 20:
		root.get_texture().get_image().save_png(pre + ".png")
	return f > 25
