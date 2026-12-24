# Debug render (not headless): godot --path godot --script res://tests/tools/puppet_intro_render.gd -- <out_prefix>
# Stage 00_01 start (main.tscn with `--stage 00_01`): the stage-intro camera slides to the Puppet Master's set point at zoom 1 and holds
# 8.5 s (vt+0x7c), then zooms out / in to the player; the entrance starts on his first frame (+0x117 at camera zoom 1.0, docs/enemies/puppet.md
# "Re-read 2026-11-14"), its pass-1 copy placed at the view of that frame. Saves the view at fixed ticks and prints the boss state / camera zoom.
extends SceneTree
const MOMENTS := [30, 90, 180, 300, 420, 600, 660, 760, 900, 1000, 1100, 1180]
var ticks := 0
var main: Node

func _init() -> void:
	main = load("res://main/main.tscn").instantiate()
	main.stage_id = "00_01"
	root.add_child(main)

func _physics_process(_d: float) -> bool:
	ticks += 1
	if ticks == 1101:   # Full Screen after the entrance: the boss Target label must show over his head (CAMERA.md "Boss Target label")
		(root.get_viewport().get_camera_2d() as PlayerCamera)._switch(PlayerCamera.FULL, 0.3)
	if ticks in MOMENTS:
		var args := OS.get_cmdline_user_args()
		var pre: String = args[0] if args.size() > 0 else "user://puppet_intro"
		var b = _find(main)
		var cam := root.get_viewport().get_camera_2d()
		print("t%d boss state %s sub %s fight %s cam z %s intro %s" % [ticks, b.state if b else "-", b.sub if b else "-", b.awake_fight if b else "-", cam.z if cam and "z" in cam else "-", cam.intro_state if cam and "intro_state" in cam else "-"])
		if b:
			print("   pos %s vis %s/%s z %s scale %s view %s cam off %s" % [b.position, b.visible, b.is_visible_in_tree(), b.z_index, b.scale, b._view(), cam.off if cam and "off" in cam else "-"])
		root.get_texture().get_image().save_png("%s_%d.png" % [pre, ticks])
	return ticks > MOMENTS[-1]

func _find(n: Node) -> EnemyPuppet:
	if n is EnemyPuppet:
		return n
	for c in n.get_children():
		var r := _find(c)
		if r != null:
			return r
	return null
