## Weapon art row 22 (0x16), Rahab's Frost ice crystals (docs/attacks/art/weapon-art-alucard.md row 22, attack 0x8256eec0, pre-step 0x8256f380): at cast + (5 f, -26), SE 0x36; while t < 0.5 s one ice
## crystal every 1/120 s (60 in all): crystal n at angle a = (n mod 4) pi/2 + rand(0, 2 pi) x 0.25 on a 40 px ring (cos(a + pi/2) 40, cos(a) 40) around the object, flying inward at offset x -12.5
## (500 px/s), hold 0.4 s, no per-crystal SE, no rise. The crystal is the built Rahab cast crystal (AlucardStreamChild row 0x20) with these values. The crystal's own box (8 x 8) is
## the cast twin's (the parent box 0x8255a1a8 is unread). 
## The glow disc (0x8256f240, update 0x8256f6b0): centre white with alpha 221 x t / 0.7 up to 0.7 s, then 255 x (1 - 4 t) for 0.25 s, then the art is removed. Its depth
## (25000.021) lies among the crystals' (25000.001 + 0.001 x object number): drawn behind them.
class_name RahabArt extends AlucardCastObject

const SPAWN_UNTIL := 0.5
const EVERY := 1.0 / 120.0
const GLOW_TIME := 0.7
const FADE_TIME := 0.25
var spawn_child: Callable = Callable()
var _n := 0
var glow: ArtGlowDisc = null
var fading := false
var fade_t := 0.0

func setup_art(facing: int, point: Callable, cast_point: Vector2, spawner: Callable) -> void:
	setup_cast(facing, point, cast_point + Vector2(5.0 * (-1 if facing < 0 else 1), -26.0))
	spawn_child = spawner

func _ready() -> void:
	Player.attack_se(self, 0x36, position)
	glow = ArtGlowDisc.make(self, Color8(0xff, 0xff, 0xff), Color8(0xcc, 0xcc, 0xff, 0), DrawOrder.FRONT)

func _update(dt: float) -> void:
	_follow()
	if fading:
		if fade_t >= FADE_TIME - CLOCK_EPS:
			finish()
			return
		glow.alpha = 255.0 * (1.0 - 4.0 * fade_t)
		fade_t += dt
	elif age - dt >= GLOW_TIME - CLOCK_EPS:
		fading = true
	else:
		glow.alpha = 221.0 * (age - dt) / GLOW_TIME
	for i in spawns_due(dt, EVERY, SPAWN_UNTIL):   # 0x8256f380
		var a := float(_n % 4) * PI / 2.0 + randf_range(0.0, TAU) * 0.25
		var off := Vector2(cos(a) * dir, sin(a)) * 40.0
		var c := AlucardStreamChild.new()
		c.setup_child(0x20, dir, position + off)
		c.setup_art_values(0.4, off * -12.5)
		if spawn_child.is_valid():
			spawn_child.call(c)
		_n += 1
