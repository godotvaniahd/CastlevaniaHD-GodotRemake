# Debug render (not headless): godot --path godot --script res://tests/tools/mino_flame_render.gd -- <out prefix>
# Minotaur death flames (docs/enemies/minoHD.md PS3-mino-1): a row of flames of the three anims, additive palette row 6, rolled by atan2(-1, 30 sin 16 t) and
# squashed by cos(8.75 t^2); snapshots over their 1.3 s life; nothing may be left afterwards.
extends SceneTree
var f := 0
var stage := Node2D.new()
var pre := "user://minoflame"

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: pre = a[0]
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.25, 0.3)
	bg.size = Vector2(4000, 4000)
	bg.position = Vector2(-2000, -2000)
	bg.z_index = -4000
	root.add_child(bg)
	stage.scale = Vector2(3.0, 3.0)
	stage.position = Vector2(-100, -100)
	root.add_child(stage)
	for i in 6:
		MinoFlame.spawn(stage, Vector2(60 + i * 60, 200), i % 3)
		var ref := FxSprite.spark(stage, i % 3, Vector2(60 + i * 60, 100))   # unrotated reference of the same anim
		if ref != null:
			ref.sprite_frames.set_animation_loop(ref.animation, true)
			ref.play(ref.animation)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _physics_process(_d: float) -> bool:
	f += 1
	match f:
		12, 24, 36, 48, 60, 72:
			_snap("f%d" % f)
		150:
			print("left: ", stage.get_children().filter(func(c): return c is MinoFlame).size())
			return true
	return false
