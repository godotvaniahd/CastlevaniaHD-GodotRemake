## Weapon art row 22 (0x16), Rahab's Frost ice crystals (docs/attacks/art/weapon-art-alucard.md row 22, attack 0x8256eec0, pre-step 0x8256f380): at cast + (5 f, -26), SE 0x36; while t < 0.5 s one ice
## crystal every 1/120 s (60 in all): crystal n at angle a = (n mod 4) pi/2 + rand(0, 2 pi) x 0.25 on a 40 px ring (cos(a + pi/2) 40, cos(a) 40) around the object, flying inward at offset x -12.5
## (500 px/s), hold 0.4 s, no per-crystal SE, no rise. The crystal is the built Rahab cast crystal (AlucardStreamChild row 0x20) with these values. The crystal's own box (8 x 8) is
## the cast twin's (the parent box 0x8255a1a8 is unread). Removed at 1.0 s INFERRED from the glow (the doc gives only the glow alpha ramp to 0.5 s).
class_name RahabArt extends AlucardCastObject

const SPAWN_UNTIL := 0.5
const EVERY := 1.0 / 120.0
var spawn_child: Callable = Callable()
var _n := 0

func setup_art(facing: int, point: Callable, cast_point: Vector2, spawner: Callable) -> void:
	setup_cast(facing, point, cast_point + Vector2(5.0 * (-1 if facing < 0 else 1), -26.0))
	spawn_child = spawner
	life = 0.6

func _ready() -> void:
	Player.attack_se(self, 0x36, position)

func _update(dt: float) -> void:
	_follow()
	for i in spawns_due(dt, EVERY, SPAWN_UNTIL):   # 0x8256f380
		var a := float(_n % 4) * PI / 2.0 + randf_range(0.0, TAU) * 0.25
		var off := Vector2(cos(a + PI / 2.0) * 40.0 * dir, cos(a) * 40.0)
		var c := AlucardStreamChild.new()
		c.setup_child(0x20, dir, position + off)
		c.setup_art_values(0.4, off * -12.5)
		if spawn_child.is_valid():
			spawn_child.call(c)
		_n += 1
