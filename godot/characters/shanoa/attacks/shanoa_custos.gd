## Dextro Custos / Sinestro Custos (weapon rows 0x89 / 0x8a, docs/attacks/glyph/custos.md; dllshotGlyphDextroCustos 0x84c918e8.., Sinestro word for word the same): the wolf's head
## a press sends out. It rides on Shanoa's feet point, punches forward for 0.34 s while slowing to a stop, then fades for 0.3 s. It passes walls, guards and enemies (every contact
## slot is a stub) and nothing can break it (rule 9: no hurt bit). One hit per enemy: the re-hit time, 24 frames, is longer than the hit time.
class_name ShanoaCustos extends Node2D

const ROWS := {0x89: ["res://assets/fx/skill/dlc_ram0c", 0x800201a2], 0x8a: ["res://assets/fx/skill/dlc_ram0d", 0x800202a2]}   # sprite, hit flags (0x82533088)
const ANIM := "a000"
const SE_START := 0x145
const OFFSET := [Vector2(16.0, -32.0), Vector2(8.0, -24.0)]   # by hand (X, Y), x by facing
const DEPTH := [10000.0, 25000.0]     # X behind the players, Y in front (0x84cb1428 / 0x84cb1434)
const SPEED := 188.235                # +0x328
const BRAKE := 2.94118                # a = -v x this
const PUNCH := 0.34
const FADE := 0.3
const LOW_Y := 16.0                   # crouch ease +0x334
const LOW_RATE := 75.0

const NET_SKIP := ["caster", "_sf"]   # online replica (NetVisuals): it loads the sprite itself from `row`

var row := 0x89
var dir := 1
var hand := 0
var power := 0.0
var dead := false
var done: Dictionary = {}             # candles / bones hit (CharacterAttack._apply_boxes)
var caster: Node2D = null
var feet_point: Callable = Callable()
var state := 0
var t := 0.0
var age := 0.0
var v := 0.0
var off := Vector2.ZERO
var low := 0.0
var _sf: SpriteFrames = null

func setup_custos(p_row: int, facing: int, p_hand: int, dmg: float, p_caster: Node2D) -> void:
	row = p_row
	dir = -1 if facing < 0 else 1
	hand = clampi(p_hand, 0, 1)
	power = dmg
	caster = p_caster
	v = SPEED * dir
	z_index = DrawOrder.layer_depth(3, DEPTH[hand])
	position = _feet()

func _ready() -> void:
	var path: String = ROWS[row][0]
	if FileAccess.file_exists(path + "/object.json"):
		_sf = OpdLoader.load_object(path)
		material = OpdLoader.make_material(path)

func _feet() -> Vector2:
	if feet_point.is_valid():
		return feet_point.call()
	return caster.beam_feet_point() if caster.has_method("beam_feet_point") else caster.position

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func step(dt: float) -> void:
	if dead:
		return
	if state == 3 or not is_instance_valid(caster):
		dead = true
		queue_free()
		return
	var crouched: bool = caster.has_method("beam_feet_state") and caster.beam_feet_state()
	if crouched:
		low = LOW_Y if state == 0 else minf(low + LOW_RATE * dt, LOW_Y)
	else:
		low = maxf(low - LOW_RATE * dt, 0.0)
	age += dt
	match state:
		0:
			SePlayer.play(SE_START, position)   # start slot +0x14; not in _ready, which a replica runs too
			off = Vector2(OFFSET[hand].x * dir, OFFSET[hand].y)
			state = 1
		1:
			t += dt
			if t < PUNCH:
				v -= SPEED * dir * BRAKE * dt
				if v * dir < 0.0:
					v = 0.0
			else:
				state = 2
				t = 0.0
				v = 0.0
		2:
			t += dt
			modulate.a = maxf(1.0 - t / FADE, 0.0)
			if t >= FADE:
				state = 3
	off.x += v * dt   # the first update moves too (shared tail 0x84c91eb0)
	position = _feet() + off + Vector2(0.0, low)
	queue_redraw()

func _frame() -> int:
	return mini(int(age * OpdLoader.TICK_RATE / 3.0), _sf.get_frame_count(ANIM) - 1)

func hit_rects() -> Array:   # the frame box (frames 0..7) while the hit is on
	if dead or state != 1 or _sf == null:
		return []
	return HitCheck.frame_boxes(_sf, ANIM, _frame()).map(func(b) -> Rect2: return SpriteFlip.box(b, position, dir < 0))

func on_hit(_e: Node2D) -> void:   # contact slots 0x84c99df8: empty
	pass

## Two quads side by side; the rear edge's vertices have alpha 0 (vertex hook 0x84c91f10, PS3 DrawOpdDissolve), so the head dissolves toward her.
func _draw() -> void:
	if state == 0 or _sf == null:
		return
	var k := _frame()
	var tex := _sf.get_frame_texture(ANIM, k)
	var o: Vector2 = _sf.get_meta("offsets")[ANIM][k]
	var size := tex.get_size()
	for half in 2:
		var u0 := 0.5 * half
		var u1 := u0 + 0.5
		var x0 := (o.x + size.x * u0) * dir
		var x1 := (o.x + size.x * u1) * dir
		var rear := Color(1, 1, 1, 0.0 if half == 0 else 1.0)
		draw_polygon(PackedVector2Array([Vector2(x0, o.y), Vector2(x1, o.y), Vector2(x1, o.y + size.y), Vector2(x0, o.y + size.y)]),
			PackedColorArray([rear, Color.WHITE, Color.WHITE, rear]), PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)]), tex)
