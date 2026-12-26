# Headless: godot --headless --path godot --script res://tests/enemies/zombie_test.gd   (task 68 Z3: zone walk rect sink)
extends SceneTree
var th := TestHarness.new(self)

func _walker(has_zone: bool) -> EnemyZombie:
	var tgt := Node2D.new(); tgt.position = Vector2(1000, 200); root.add_child(tgt)
	var z := EnemyZombie.new()
	z.position = Vector2(100, 200)
	root.add_child(z)
	z.setup("res://assets/enemies/zombi", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json")), tgt)
	z.active = false
	z.has_zone = has_zone
	z.zone_rect = Rect2(80, 200, 40, 0)
	z.state = EnemyZombie.S_WALK
	z.rise_room = 0   # no room_at hook -> room 0
	z.facing = 1
	z.vel.x = 30.0
	return z

func _init() -> void:
	var a := _walker(true)   # zone x 80..120, y 200: the zombie stays while x0 < x < x1 and y0 - 16 < y < y1 + 16 (0x8224fb40)
	a.position = Vector2(119.0, 210.0)
	a._think(1.0 / 60.0)
	th.check("inside the rect, 10 px under it: keeps walking", a.state == EnemyZombie.S_WALK, "state %d" % a.state)
	a.position.x = 121.0
	a._think(1.0 / 60.0)
	th.check("past the rect in x: sinks", a.state == EnemyZombie.S_SINK, "state %d" % a.state)
	var b := _walker(false)
	b.position.x = 300.0
	b._think(1.0 / 60.0)
	th.check("no zone: rect ignored", b.state == EnemyZombie.S_WALK, "state %d" % b.state)
	th.finish()
