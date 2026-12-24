# Debug render (not headless): godot --path godot --script res://tests/tools/camera_modes_render.gd -- <out prefix> [stage id] [width height]
# The stage start in play at every camera mode (Actual Size, 2x, 3x, Full Screen): compare with docs/ref/hud/hud_ingame_stage00_01.jpg (Actual Size on
# Xenia: the candelabra at world (919, 1967) and (1399, 2319) are 320 x 232 px apart in a 1280 px window; CAMERA.md "Screen size").
extends SceneTree
const MODES := [PlayerCamera.ACTUAL, PlayerCamera.X2, PlayerCamera.X3, PlayerCamera.FULL]
var ticks := 0
var i := 0
var main: Node
var pre := "user://camera_modes"

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		pre = a[0]
	main = load("res://main/main.tscn").instantiate()
	main.stage_id = a[1] if a.size() > 1 else "00_00"
	root.add_child(main)
	if a.size() > 3:
		root.size = Vector2i(int(a[2]), int(a[3]))

func _process(_d: float) -> bool:
	ticks += 1
	var cam: PlayerCamera = main.cam
	if cam == null or cam.intro_state != 6:
		return false
	if not has_meta("t0"):
		set_meta("t0", ticks)
		cam._switch(MODES[0], 0.0)
	if ticks - int(get_meta("t0")) < 30 * (i + 1):
		return false
	var v := cam.get_canvas_transform().affine_inverse()
	print("mode %d: z %.4f view %s size %s" % [MODES[i], cam.z, v * Vector2.ZERO, v.basis_xform(root.get_visible_rect().size)])
	root.get_texture().get_image().save_png("%s_%d.png" % [pre, MODES[i]])
	i += 1
	if i >= MODES.size():
		quit()
		return true
	cam._switch(MODES[i], 0.0)
	return false
