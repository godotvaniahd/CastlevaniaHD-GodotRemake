## Holbein Dagger (weapon cast row 0x6e; docs/attacks/cast-object/holbein-dagger.md, wrapper 0x82580f70, ctor 0x82580ff8, update 0x825818b0, box 0x82581bf8): five p_com00 slash copies
## 0.07 s apart, copy i at the previous copy's position + tbl[i] (copy 0: cast point + (5 f, -8), y -3 when crouching), scale 1 / 0.8 / 0.6 / 0.4 / 0.2, p_com00 frame 0x1f5 in palette rows 0x99 / 0x98 / 0x98 / 0x97 /
## 0x97 (additive), turning pi/2 x clamp(5 t, 0, 1) and fading (1 - k) over 0.2 s, riding with the owner; SE 0xb4 per copy. Only copy 0 has the box (a 38 x 62 block shrinking to 8 x 4 over
## 0.48 s) and lives 0.48 s; copies 1..4 are removed when their 0.2 s fade ends. No tile / guard / enemy reaction.
class_name AlucardHolbeinDagger extends AlucardCastObject

const TBL := [Vector2(0, 0), Vector2(2, -8), Vector2(2, -6), Vector2(2, -4), Vector2(2, -3)]
const SCALES := [1.0, 0.8, 0.6, 0.4, 0.2]
const FRAME := 0x1f5   # p_com00 frame 501 (moon2, HD-F1); the table 0x821be5f8 = palette rows
const ROWS := [0x99, 0x98, 0x98, 0x97, 0x97]
const CHILD_AFTER := 0.07
const BOX_TIME := 0.48
const FADE := 0.2

var index := 0
var spawn_child: Callable = Callable()
var _child_done := false
var spr: Sprite2D = null

## Copy `i` at the point `at` (copy 0: the cast point).
func setup_copy(i: int, facing: int, point: Callable, at: Vector2, crouching: bool, spawner: Callable) -> void:
	index = i
	spawn_child = spawner
	var f := -1 if facing < 0 else 1
	var p: Vector2 = at + Vector2((TBL[i] as Vector2).x * f, (TBL[i] as Vector2).y)
	if i == 0:
		p += Vector2(5.0 * f, -3.0 if crouching else -8.0)
	setup_cast(facing, point, p)
	life = BOX_TIME if i == 0 else 0.0

func _ready() -> void:
	Player.attack_se(self, 0xb4, position)
	spr = AlucardCastObject.com00_sprite(FRAME, dir, ROWS[index], true)
	if spr != null:
		spr.scale = Vector2.ONE * float(SCALES[index])
		add_child(spr)

func hit_rects() -> Array:
	if dead or index != 0:
		return []
	var k := clampf(age / BOX_TIME, 0.0, 1.0)
	var a := Vector2(lerpf(30.0, 12.0, k) * dir, lerpf(32.0, -25.0, k))
	var b := Vector2(lerpf(-8.0, 4.0, k) * dir, lerpf(-30.0, -29.0, k))
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	return [Rect2(position + lo, hi - lo)]

func _update(dt: float) -> void:
	_follow()
	var k := clampf(5.0 * age, 0.0, 1.0)
	if spr != null:
		spr.rotation = -PI * 0.5 * k * float(dir)   # part angles are counter-clockwise
		spr.modulate.a = 1.0 - k
	if index < 4 and not _child_done and age >= CHILD_AFTER:
		_child_done = true
		var c := AlucardHolbeinDagger.new()
		c.setup_copy(index + 1, dir, owner_point, position, false, spawn_child)
		if spawn_child.is_valid():
			spawn_child.call(c)
	if index > 0 and age >= FADE:
		finish()
