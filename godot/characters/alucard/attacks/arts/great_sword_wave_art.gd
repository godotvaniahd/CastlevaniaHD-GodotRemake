## Weapon art row 13, Great Sword group lunge wave (docs/attacks/art/weapon-art-alucard.md row 13, ctor 0x82572e30, update 0x82573308, boxes 0x82573498, child 0x82573558): at cast + (47 f, 0)
## following the owner; SE 0x3b; for 0.35 s every 0.05 s a wave child (GreatSwordWave: p_com00 frame 500, 0.5 s, 80 px/s, fade, no box). Parent boxes (phase 0):
## (0, -12)..(32 f, 12) and (-32 f, -6)..(0, 6). Per-item wave palette row (0x55 / 0x56 / 0x58 / 0x59 / other) = GreatSwordWave.palette_of.
class_name GreatSwordWaveArt extends AlucardCastObject

const LIFE_T := 0.35
const EVERY := 0.05
var item := 0

func setup_art(facing: int, point: Callable, cast_point: Vector2, p_item := 0) -> void:
	item = p_item
	setup_cast(facing, point, cast_point + Vector2(47.0 * (-1 if facing < 0 else 1), 0.0))
	life = LIFE_T

func _ready() -> void:
	Player.attack_se(self, 0x3b, position)

func _update(dt: float) -> void:
	_follow()
	for i in spawns_due(dt, EVERY, LIFE_T):   # pre-step 0x82573198
		var w := GreatSwordWave.new()
		w.setup_wave(dir, position, item)
		if get_parent() != null:
			get_parent().add_child(w)

func hit_rects() -> Array:
	if dead:
		return []
	var f := float(dir)
	var a := Rect2(position + Vector2(minf(0.0, 32.0 * f), -12.0), Vector2(32.0, 24.0))
	var b := Rect2(position + Vector2(minf(-32.0 * f, 0.0), -6.0), Vector2(32.0, 12.0))
	return [a, b]

## Host slot-1 removal (vt+0x5c, `0x82573308`): freed at once; the wave children live on (AL-P2-1).
func host_remove() -> void:
	finish()
