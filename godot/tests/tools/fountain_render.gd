# Debug render (not headless): godot --path godot --script res://tests/tools/fountain_render.gd -- <out_prefix>
# Loads stage00_00 (main.tscn), parks Soma on the first book fountain (320, 2352) and saves the view after the intro anim and
# a spin phase (book anim 4 -> anim 1 loop above the pedestal: a..e = idle with rings / 3 sparkles), then the opening host states 3..5
# (f g h: rings shrink onto the book, 5 sparkles; set by hand at tick 210 without the Grimoire, which would open after 0.6 s).
extends SceneTree
const MOMENTS := {40: "a", 100: "b", 160: "c", 200: "d", 205: "e", 214: "f", 226: "g", 244: "h"}
var ticks := 0
var main: Node

func _init() -> void:
	main = load("res://main/main.tscn").instantiate()
	root.add_child(main)

func _physics_process(_d: float) -> bool:
	ticks += 1
	var p: Player = main.player
	if p == null or ticks < 5:
		return false
	p.position = Vector2(340, 2352); p.fx = 340.0; p.fy = 2352.0   # parked inside the use box of the fountain (320, 2352) so the prompt shows
	if ticks == 208:
		var f: GimmickFountain = main.objs.get_children().filter(func(c): return c is GimmickFountain)[0]
		f.fx_state = 3
		f._open_t = f.OPEN_TIME
	if MOMENTS.has(ticks):
		var args := OS.get_cmdline_user_args()
		var pre: String = args[0] if args.size() > 0 else "user://fountain"
		root.get_texture().get_image().save_png("%s_%s.png" % [pre, MOMENTS[ticks]])
	return ticks > 246
