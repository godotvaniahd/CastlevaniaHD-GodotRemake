# Debug render (not headless): godot --path godot --script res://tests/tools/guillotine_render.gd -- <out prefix>
# guillotine draw from 0x823a0f50 (docs/gimmicks/guillotine.md pass 2): left extreme, bottom, right extreme; the three hurt boxes outlined in red.
extends SceneTree
var f := 0
var gs: Array = []
var so_ref: Node = null
var pre := "user://guillotine"

class Boxes extends Node2D:
	var g: GimmickGuillotine
	func _draw() -> void:
		for b in g.boxes():
			draw_rect(b, Color(1, 0, 0), false, 1.0)

func _init() -> void:
	SePlayer.enabled = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: pre = args[0]
	var bg := ColorRect.new()
	bg.color = Color(0.2, 0.22, 0.3)
	bg.size = Vector2(1280, 720)
	bg.z_index = -4000
	root.add_child(bg)
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	so_ref = so
	root.add_child(so)
	so.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 3:
		var g := GimmickGuillotine.add_to(so, {"x": 200 + i * 300, "y": 50, "params": [1, 220, 1109393408, [3212836864, 0, 1065353216][i], 1077936128]})
		g.set_physics_process(false)
		gs.append(g)
		var o := Boxes.new()
		o.g = g
		o.z_index = 100
		so.add_child(o)

func _physics_process(_d: float) -> bool:
	f += 1
	if f == 10:
		for g in gs:
			g.queue_redraw()
		for c in so_ref.get_children():
			if c is Boxes:
				c.queue_redraw()
	if f == 20:
		root.get_texture().get_image().save_png(pre + ".png")
	return f > 25
