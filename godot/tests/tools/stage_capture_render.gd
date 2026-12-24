# Windowed (needs a renderer): <Godot> --path godot --script res://tests/tools/stage_capture_render.gd -- <output prefix>
# RQ-imp-2: a fully cloaked Imp in front of a solid magenta "player" shows the stage background only; none of the magenta may appear inside its silhouette.
extends SceneTree
var solid: Image
var f := 0
var imp: EnemyImp
var actor: ColorRect
var pre := "user://stage_capture"

func _init() -> void:
	SePlayer.enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		pre = a[0]
	for i in 40:   # the stage: grey stripes in the background band
		var s := ColorRect.new()
		s.color = Color(0.2, 0.3, 0.3) if i % 2 == 0 else Color(0.3, 0.5, 0.4)
		s.size = Vector2(40, 1200)
		s.position = Vector2(i * 40, 0)
		s.z_index = DrawOrder.STAGE_BG
		root.add_child(s)
	actor = ColorRect.new()
	actor.color = Color(1, 0, 1)
	actor.size = Vector2(300, 300)
	actor.position = Vector2(150, 150)
	actor.z_index = DrawOrder.PLAYER
	root.add_child(actor)
	imp = EnemyImp.new()
	imp.position = Vector2(300, 300)
	imp.scale = Vector2(4, 4)
	root.add_child(imp)
	imp.setup("res://assets/enemies/imp", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/imp/enemy.json")), null)
	imp.set_physics_process(false)
	imp.visible = true
	imp.spr.visible = true
	imp._set_cloak(0.0)

func _magenta(c: Color) -> bool:
	return c.r > 0.8 and c.g < 0.2 and c.b > 0.8

func _process(_dt: float) -> bool:
	f += 1
	imp.visible = true   # it hides itself until it appears
	imp.spr.visible = true
	imp.spr.pause()
	imp.spr.set_physics_process(false)
	imp.spr.frame = 0
	imp._optcam_mat.set_shader_parameter("amount", 0.0 if f < 12 else 1.0)
	Optcam.update_quad(imp.spr, imp._optcam_mat)
	if f == 12:   # amount 0: the solid Imp gives the silhouette
		solid = root.get_texture().get_image()
	if f < 24:
		return false
	var img := root.get_texture().get_image()
	img.save_png(pre + ".png")
	var inside := 0
	var wrong := 0
	for y in range(int(actor.position.y) + 1, int(actor.position.y + actor.size.y) - 1):
		for x in range(int(actor.position.x) + 1, int(actor.position.x + actor.size.x) - 1):
			if not _magenta(solid.get_pixel(x, y)):
				inside += 1
				wrong += int(_magenta(img.get_pixel(x, y)))
	var ok := inside > 500 and wrong == 0
	print("%s the cloaked Imp shows none of the player behind it (%d of %d pixels)" % ["PASS" if ok else "FAIL", wrong, inside])
	quit(0 if ok else 1)
	return true
