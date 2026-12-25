# Debug render (not headless): godot --path godot --script res://tests/tools/clock_hand_render.gd -- <out prefix>
# clockHand (docs/gimmicks/clockHand.md): 03:00, 12:15, 12:30, 08:45; platform strips outlined in red.
extends SceneTree
var f := 0
var pre := "user://clock_hand"

class Outline extends Node2D:
	var c: GimmickClockHand
	func _draw() -> void:
		for k in 2:
			var is_hour := k == 0
			if (is_hour and c.hour_platform) or (not is_hour and c.min_platform):
				var q := c.quad(is_hour)
				for i in 4: q[i] -= c.position
				draw_polyline(q + PackedVector2Array([q[0]]), Color(1, 0, 0), 1.0)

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
	root.add_child(so)
	so.process_mode = Node.PROCESS_MODE_DISABLED
	var times := [[3, 0], [12, 15], [12, 30], [8, 45]]
	for i in 4:
		GimmickClockHand.time_override = {"hour": times[i][0], "minute": times[i][1]}
		var c := GimmickClockHand.add_to(so, {"x": 200 + i * 300, "y": 250, "params": []})
		var o := Outline.new()
		o.c = c
		o.z_index = 100
		so.add_child(o)

func _physics_process(_d: float) -> bool:
	f += 1
	if f == 20:
		root.get_texture().get_image().save_png(pre + ".png")
	return f > 25
