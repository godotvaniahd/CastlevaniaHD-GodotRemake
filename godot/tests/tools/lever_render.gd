# Debug render (not headless): godot --path godot --script res://tests/tools/lever_render.gd -- <out prefix>
# switch lever (docs/gimmicks/switch.md): both sprite sets (p0 = 1 top row, p0 = 0 bottom row) off / quarter / half / three quarters / on.
extends SceneTree
var f := 0
var so := StageObjects.new()
var pre := "user://lever"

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
		for k in 5:
			var l := LeverSwitch.add_to(so, {"x": 120 + k * 200, "y": 150 + row * 150, "params": [1 - row, 0, 0, 0, 0]})
			l.process_mode = Node.PROCESS_MODE_DISABLED   # freeze the pose (set_physics_process(false) is not enough: the lever kept stepping)
			l.state = 3
			l.t = k * 0.05   # progress 0, .25, .5, .75, 1
			l._draw_lever()

func _physics_process(_d: float) -> bool:
	f += 1
	if f == 12:
		root.get_texture().get_image().save_png("%s.png" % pre)
	return f > 16
