# Debug render (not headless): godot --path godot --script res://tests/tools/rotate_needle_render.gd -- <out prefix>
# rotateNeedle (docs/gimmicks/rotateNeedle.md): both chapter-1 placements ([0,1,2,3] four slots; [1,0] two opposite arms) at 0 / 45 / 90 deg, rod polygons outlined red.
extends SceneTree
var f := 0
var pre := "user://rotate_needle"
var ns: Array = []

class Outline extends Node2D:
	var n: GimmickRotateNeedle
	func _draw() -> void:
		for r in n.hit_rects():
			draw_rect(r, Color(1, 0, 0), false, 1.0)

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
	root.add_child(so)
	so.process_mode = Node.PROCESS_MODE_DISABLED
	for k in 3:
		for row in 2:
			var params := [k * 45, 1090519040, 0, 1, 2, 3] if row == 0 else [k * 45, 1090519040, 1, 0]
			var n := GimmickRotateNeedle.add_to(so, {"x": 90 + k * 160, "y": 90 + row * 160, "params": params})
			n.set_physics_process(false)
			ns.append(n)
			var o := Outline.new()
			o.n = n
			o.z_index = 100
			so.add_child(o)

func _physics_process(_d: float) -> bool:
	f += 1
	if f == 20:
		root.get_texture().get_image().save_png(pre + ".png")
	return f > 22
