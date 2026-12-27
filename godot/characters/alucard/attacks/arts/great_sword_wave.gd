## One wave child of the Great Sword art (class 0x82573558, update 0x825739d0): p_com00 frame 500 (additive, palette row by item id: WA-AL13b), life 0.5 s, k = clamp(1 - 2 t, 0, 1), scale (2 - k) x 0.5, alpha k, 80 px/s forward. No box.
class_name GreatSwordWave extends Node2D

var dir := 1
var age := 0.0
var s: Sprite2D = null
var item := 0   # the weapon's item id (weaponset row, +0x188) selecting the palette row

## WA-AL13b: palette row by item id.
static func palette_of(p_item: int) -> int:
	match p_item:
		0x55: return 0x99
		0x56: return 0x97
		0x58: return 0x98
		0x59: return 0x95
	return 0x9b

func setup_wave(facing: int, at: Vector2, p_item := 0) -> void:
	dir = facing
	item = p_item
	position = at
	z_index = DrawOrder.WEAPON   # layer 3, depth 15000 + 0.001 x index (0x82573850): just in front of him

func _ready() -> void:
	s = AlucardCastObject.com00_sprite(500, dir, palette_of(item), true)   # additive, palette row by item (WA-AL13b); flip when f < 0
	if s != null:
		add_child(s)
		s.scale = Vector2.ONE * 0.5

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	age += dt
	position.x += 80.0 * dir * dt
	var k := clampf(1.0 - 2.0 * age, 0.0, 1.0)
	if s != null:
		s.scale = Vector2.ONE * 0.5 * (2.0 - k)
		s.modulate.a = k
	if age >= 0.5:
		queue_free()
