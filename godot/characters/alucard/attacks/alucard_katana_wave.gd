## Katana wave (weapon rows 6 Muramasa, 7 Yasutsuna, 10 Masamune, DLC 0x8d / 0x8e; docs/attacks/cast-object/katana-wave.md; wrapper 0x82584110, ctor 0x825841b8,
## update 0x82584660, box 0x82584a50). Spawns at the cast point + (30 f, -8) and follows the owner for 0.25 s; one box 60 x 60 centred on it after 0.05 s; pierces.
## The slash copies (AL-I-8, CONFIRMED update 0x82584660, class 0x821f2400 / update 0x82571f78 = the Masamune slash, MasamuneArt.Slash): p_com00 frame 0x1f5 in palette
## row 0x94 rows 6 / 0x8e, 0x98 row 10, 0x9b rows 7 / 0x8d, one per 0.02 s at the (4, 4), (4, -4), (-4, -4), (-4, 4), (0, 0) cycle, yaw / pitch / roll = the running sums
## (1.11 n, 2.34 n f, 4.32 n f), flipped for f < 0; each lives 0.2 s at its spawn point (alpha 1 - 5 age, roll spin -+5 pi rad/s), outliving the wave.
class_name AlucardKatanaWave extends AlucardCastObject

const LIFE := 0.25
const BOX_FROM := 0.05
const EVERY := 0.02
const OFFSET := Vector2(30.0, -8.0)
const CYCLE := [Vector2(4, 4), Vector2(4, -4), Vector2(-4, -4), Vector2(-4, 4), Vector2(0, 0)]

const FRAME := 0x1f5   # p_com00 frame 501 (moon2) in every copy (KW-F1); the row selects the palette row
var palette := 0x94
var _n := 0
var copies: Array = []

## Palette row of the slash copies by weapon row (KW-F1; the +0x196 row cycle 0x94..0x9b is not reached by any cast, kind unread).
static func palette_of(row: int) -> int:
	if row == 10:
		return 0x98
	return 0x9b if row == 7 or row == 0x8d else 0x94

func setup_wave(row: int, facing: int, point: Callable, cast_point: Vector2) -> void:
	palette = palette_of(row)
	setup_cast(facing, point, cast_point + Vector2(OFFSET.x * (-1 if facing < 0 else 1), OFFSET.y))
	life = LIFE

func hit_rects() -> Array:
	if dead or age < BOX_FROM:
		return []
	return [Rect2(position - Vector2(30, 30), Vector2(60, 60))]

func _update(dt: float) -> void:
	_follow()
	for i in spawns_due(dt, EVERY, LIFE):   # one copy per 0.02 s (0x825847dc)
		var k: Vector2 = CYCLE[_n % 5]
		_n += 1
		_add_copy(position + Vector2(k.x * dir, k.y), _n)

## One slash (MasamuneArt.Slash, count n = the running sum index): its own object, freed by itself after 0.2 s.
func _add_copy(at: Vector2, n: int) -> void:
	if get_parent() == null:
		return
	var s := MasamuneArt.Slash.make(n, dir, at, palette)
	if s == null:
		return
	get_parent().add_child(s)
	copies.append(s)
