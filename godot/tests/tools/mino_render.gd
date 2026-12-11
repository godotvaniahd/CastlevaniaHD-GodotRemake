# Debug render (not headless): godot --path godot --script res://tests/tools/mino_render.gd -- <out prefix>
# Minotaur (docs/enemies/minoHD.md): two copies (facing right / left) on a floor line, forced through guard (state 7), dig (state 5, six
# rocks), fire breath (state 6, spray), thrust (4, smoke puffs), leap (3: anim 2, trail, anim 3, landing puffs) and death (flames, axe drop,
# darkening fade); nothing may be left 5 s after the death.
extends SceneTree
const FLOOR := 300.0
var f := 0
var ms: Array = []
var stage := Node2D.new()
var pre := "user://mino"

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
	var fl := ColorRect.new()
	fl.color = Color(0.3, 0.3, 0.3)
	fl.size = Vector2(4000, 40)
	fl.position = Vector2(-2000, FLOOR)
	fl.z_index = -3999
	stage.add_child(fl)
	root.add_child(stage)
	for i in 2:
		var t := Node2D.new()
		t.position = Vector2(160 + 300 * i + (80 if i == 0 else -80), FLOOR)
		stage.add_child(t)
		var m := EnemyMinotaur.new()
		m.position = Vector2(160 + 300 * i, FLOOR)
		m.is_solid = func(p: Vector2) -> bool: return p.y >= FLOOR
		m.spawn_shot = func(s) -> void: stage.add_child(s)
		stage.add_child(m)
		m.setup("res://assets/enemies/mino_hd", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/mino_hd/enemy.json")), t)
		ms.append(m)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _force(st: int) -> void:
	for i in ms.size():
		var m: EnemyMinotaur = ms[i]
		m._back_to_walk()
		m.facing = 1 if i == 0 else -1
		m.state = st
		m.sub = 0
		m.ft = 0.0

func _physics_process(_d: float) -> bool:
	f += 1
	match f:
		5: _snap("dormant")
		10: _force(EnemyMinotaur.S_GUARD)
		40: _snap("guard")
		200: _force(EnemyMinotaur.S_DIG)
		300: _snap("dig_rocks")
		320: _snap("dig_rocks2")
		420: _force(EnemyMinotaur.S_BREATH)
		480: _snap("breath")
		520: _snap("breath1")
		560: _snap("breath2")
		640: _force(EnemyMinotaur.S_THRUST)
		750: _snap("thrust")
		820: _force(EnemyMinotaur.S_JUMP)
		890: _snap("leap_up")
		930: _snap("leap_swing")
		960: _snap("leap_land")
		1100:
			for m in ms: m.kill()
		1130: _snap("dead05")
		1190: _snap("dead15")
		1215, 1235, 1250, 1265: _snap("flames%d" % f)   # PS3-mino-1: additive palette-6 flames, rolled / squashed
		1280: _snap("dead30")
		1400: _snap("dead50")
		1450:   # 5.8 s after the death: nothing may be left
			print("left: ", stage.get_children().filter(func(c): return c is EnemyMinoShot or c is MinoFlame or c is FxSprite or (c is EnemyMinotaur and not c.removed)).size())
			return true
	return false
