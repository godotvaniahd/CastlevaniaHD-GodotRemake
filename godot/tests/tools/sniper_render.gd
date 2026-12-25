# Debug render (not headless): godot --path godot --script res://tests/tools/sniper_render.gd -- <out prefix>
# Amalaric Sniper (docs/enemies/amala.md): two copies (facing right / left): hover, bow draw, shot arrow, turn tilt, star burst, death puffs and 5 s after; nothing may be left.
extends SceneTree
var f := 0
var es: Array = []
var stage := Node2D.new()
var pre := "user://sniper"
var pl := Node2D.new()

func _init() -> void:
	SePlayer.enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: pre = a[0]
	var bg := ColorRect.new()
	bg.color = Color(0.5, 0.5, 0.5)
	bg.size = Vector2(4000, 4000)
	bg.position = Vector2(-2000, -2000)
	bg.z_index = -4000
	root.add_child(bg)
	root.canvas_transform = Transform2D(0.0, Vector2(2, 2), 0.0, Vector2(-120, -120))

	root.add_child(stage)
	pl.position = Vector2(5000, 100)
	stage.add_child(pl)
	for i in 2:
		var e := EnemySniper.new()
		e.param = 0
		e.position = Vector2(180 + 260 * i, 200)
		e.facing = 1 if i == 0 else -1
		e.spawn_shot = func(s) -> void: stage.add_child(s)
		stage.add_child(e)
		e.setup("res://assets/enemies/amala", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/amala/enemy.json")), pl)
		es.append(e)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _physics_process(_d: float) -> bool:
	f += 1
	match f:
		1:
			for e in es: pl.position = e.position + Vector2(5000, 0)
		2:
			pl.position = es[0].position + Vector2(100, 40)   # in the 400 box: the entrance starts
		30: _snap("entrance")
		60: _snap("entrance2")
		160: _snap("materialise")
		260: _snap("hover")
		261:
			for e in es:
				e._go(EnemySniper.S_SHOOT)
				e.bow_played = false
				e.shot_fired = false
				e.play(2, false)
		290: _snap("bow")
		340: _snap("shot")
		420:
			es[0]._go(EnemySniper.S_AIM)
			es[1]._go(EnemySniper.S_SPIN)
		430: _snap("turn")
		470: _snap("burst0")
		560: _snap("burst")
		700:
			for e in es: e.kill()
		710: _snap("dead0")
		760: _snap("dead1")
		840: _snap("dead2")
		1500:
			var left := stage.get_children().filter(func(c): return not (c is ColorRect or c == pl or c is EnemySniper))
			print("left: ", left.size(), " ", left.map(func(c): return c.get_class()))
			return true
	return false
