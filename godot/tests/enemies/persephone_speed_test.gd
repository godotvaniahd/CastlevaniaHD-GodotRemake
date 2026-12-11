# Headless test: godot --headless --path godot/godot --script res://tests/enemies/persephone_speed_test.gd   (docs/enemies/pros.md PS3-pros-1)
# The exe's anim start 0x8225cec0 does not write the part speed: it persists across anim starts until a vt+0xec call.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	var target := Node2D.new()
	target.position = Vector2(1000, 200)
	root.add_child(target)
	var p := EnemyPersephone.new()
	p.position = Vector2(400, 200)
	p.facing = -1
	root.add_child(p)
	p.setup("res://assets/enemies/pros", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/pros/enemy.json")), target)
	await physics_frame
	th.check_near("spawn: speed 1.0", p.spr.speed_scale, 1.0, 0.0001)
	p._start(6, false, 1.5)
	th.check_near("quick swing: 1.5", p.spr.speed_scale, 1.5, 0.0001)
	p._start(10, false)
	th.check_near("death anim started during the swing keeps 1.5", p.spr.speed_scale, 1.5, 0.0001)
	p._start(15, true, 0.5)
	p._start(9)
	th.check_near("suck anim started during the charge keeps 0.5", p.spr.speed_scale, 0.5, 0.0001)
	p._start(16, true, 1.0)
	p._start(17)
	th.check_near("explicit 1.0 (state 11 end) then a plain start: 1.0", p.spr.speed_scale, 1.0, 0.0001)
	th.finish()
