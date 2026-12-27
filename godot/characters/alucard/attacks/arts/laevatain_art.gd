## Weapon art row 24 (0x18), Laevatain fire pillars (docs/attacks/art/weapon-art-alucard.md row 24, attack 0x8256b710, pre-step 0x8256bbd8): at cast + (5 f, -26), SE 0x35; while t < 1.0 s and fewer
## than 4 rounds, every 0.1 s one round of 6 flames (the Laevatain cast flame, AlucardStreamChild row 0x19: p_com00 anim 0x3b, scale 0.5, life 0.63 s, box 20 x 20 for 0.42 s, SE 0x38 each) at
## angle a = j 2 pi / 6, radius 16 n (n = rounds done: 0, 16, 32, 48 px), offset (cos a s, sin a) r, turned by (pi/2 + a) s, velocity 0 (no rise). Removed at 1.0 s. The parent has no box.
class_name LaevatainArt extends AlucardCastObject

const ROUNDS := 4
const EVERY := 0.1
var spawn_child: Callable = Callable()
var rounds := 0

func setup_art(facing: int, point: Callable, cast_point: Vector2, spawner: Callable) -> void:
	setup_cast(facing, point, cast_point + Vector2(5.0 * (-1 if facing < 0 else 1), -26.0))
	spawn_child = spawner
	life = 1.0

func _ready() -> void:
	Player.attack_se(self, 0x35, position)

func _update(dt: float) -> void:
	_follow()
	for i in mini(spawns_due(dt, EVERY, 1.0), ROUNDS - rounds):   # 0x8256bbd8
		var r := 16.0 * float(rounds)
		for j in 6:
			var a := float(j) * TAU / 6.0
			var c := AlucardStreamChild.new()
			c.setup_child(0x19, dir, position + Vector2(cos(a) * dir, sin(a)) * r)
			c.start_rot = (PI / 2.0 + a) * dir
			c.setup_art_values(0.0, Vector2.ZERO)
			if spawn_child.is_valid():
				spawn_child.call(c)
		rounds += 1
