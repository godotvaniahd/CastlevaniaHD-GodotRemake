# Debug render (not headless): godot --path godot --script res://tests/tools/move_floor_render.gd -- <out prefix>
# moveFloor (docs/gimmicks/moveFloor.md): each type 0..5 moving (row 1, anim) and stopped (row 2, the table's stopped frame; types 1 / 5 have none and keep playing).
extends SceneTree
var f := 0
var so := StageObjects.new()
var pre := "user://move_floor"

func _init() -> void:
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	SePlayer.enabled = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: pre = args[0]
	root.add_child(so)
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.1, 0.16)
	bg.size = Vector2(1280, 720)
	bg.z_index = -4000
	so.add_child(bg)
	for row in 2:
		for t in 6:
			var o := {"x": 0, "y": 0, "fields": {"p1": false, "p2": true, "p4zero": row == 0, "reverse": false, "speed": 0.0, "type": float(t), "path": [[120.0 + t * 190, 120.0 + row * 120]]}}
			var m := GimmickMoveFloor.add_to(so, o)
			m.z_index = 1

func _physics_process(_d: float) -> bool:
	f += 1
	if f == 12:
		root.get_texture().get_image().save_png("%s.png" % pre)
	return f > 16
