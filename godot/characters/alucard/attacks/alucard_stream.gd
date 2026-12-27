## Laevatain flames (weapon row 0x19) and Rahab's Frost crystals (row 0x20): docs/attacks/cast-object/laevatain.md, rahabs-frost.md. The main object (ctor 0x82584c58 /
## 0x8258acc0) sits at the cast point + (15 f, -15) (x 0 when crouching, Frost only), follows the owner for 0.4 s and, during the first 0.2 s, queues a child every 0.025 s
## (8) at position + (240 cos a x t f, 240 sin a x t + rand(-10, 10)), t = the main life; a = 0 or pi/4 (CONFIRMED 0x830118d0: pressed crouching with down + left / right
## held, AlucardAttack.diag_cast).
## The children are AlucardCastObjects of their own (own box list, own life): flame (p_com00 anim 0x3b, scale 0.5) or ice crystal (p_sp06 anim, scale 0.6, spin).
class_name AlucardStream extends AlucardCastObject

const LIFE := 0.4
const QUEUE_UNTIL := 0.2
const EVERY := 0.025
const SPEED := 240.0

var row := 0x19
var angle := 0.0
var spawn_child: Callable = Callable()   # (AlucardCastObject) -> void: AlucardAttack._spawn_cast
var _queued := 0           # +0x18c: children the last update queued, all with its age (+0x190)
var _queue_age := 0.0

func setup_stream(p_row: int, facing: int, point: Callable, cast_point: Vector2, crouching: bool, down: bool, spawner: Callable) -> void:
	row = p_row
	var dx := 0.0 if (crouching and p_row == 0x20) else 15.0
	setup_cast(facing, point, cast_point + Vector2(dx * (-1 if facing < 0 else 1), -15.0))
	angle = PI / 4.0 if down else 0.0
	spawn_child = spawner
	life = LIFE

func _update(dt: float) -> void:
	_follow()
	for i in _queued:   # the pre-step 0x825851b0 makes what the update before queued
		var t := _queue_age
		var at := position + Vector2(SPEED * cos(angle) * t * dir, SPEED * sin(angle) * t + randf_range(-10.0, 10.0))
		var c := AlucardStreamChild.new()
		c.setup_child(row, dir, at)
		if spawn_child.is_valid():
			spawn_child.call(c)
	_queue_age = age - dt
	_queued = spawns_due(dt, EVERY, QUEUE_UNTIL)   # 0x82585614 / 0x8258b5d4
