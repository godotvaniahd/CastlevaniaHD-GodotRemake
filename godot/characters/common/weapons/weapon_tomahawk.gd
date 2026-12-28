## Cast object of weapon row 0x47 (Tomahawk): a spinning axe thrown straight ahead (300 px/s) that ends on its first contact.
## Facts and addresses: ATTACK_AND_CANDLES.md 3b and "Code notes: WeaponTomahawk".
class_name WeaponTomahawk extends Node2D
const SPR_DIR := "res://assets/fx/weapon/wp/wp65"
const SPEED := 300.0
const SPIN := 25.132741928100586
const MAX_AGE := 60.0
const OFFSET := Vector2(5.0, -8.0)
const OFFSET_CROUCH := Vector2(5.0, -3.0)
const PROBE_X := 2.0
const HALF := 6.0

var dir := 1
var age := 0.0
var state := 0               # +0x17c: 0 flying, 1 hit / stopped (removed next frame)
var angle := 0.0
var dead := false
var done: Dictionary = {}    # candles / bones this axe hit
var terrain: StageHit = null # solid test (probe 2 px ahead)
var pivot: Node2D = null

static func start_pos(cast: Vector2, p_dir: int, crouch: bool) -> Vector2:
	var o := OFFSET_CROUCH if crouch else OFFSET
	return cast + Vector2(o.x * float(p_dir), o.y)

func setup(p_dir: int) -> void:
	dir = -1 if p_dir < 0 else 1

func _ready() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR_DIR + "/object.json"))
	var fr = data.frames[1]
	var spr := Sprite2D.new()
	spr.material = OpdLoader.make_material(SPR_DIR)
	spr.texture = load(SPR_DIR + "/" + fr.png)
	spr.centered = true
	spr.flip_h = dir < 0
	spr.position = Vector2((float(fr.ox) + float(fr.w) * 0.5) * float(dir), float(fr.oy) + float(fr.h) * 0.5)
	pivot = Node2D.new()
	pivot.add_child(spr)
	add_child(pivot)
	z_index = DrawOrder.WEAPON

func step(dt: float) -> void:
	if dead:
		return
	if state == 1:
		dead = true
		queue_free()
		return
	position.x += float(dir) * SPEED * dt
	if terrain != null and terrain.solid(int(position.x + float(dir) * PROBE_X), int(position.y)):
		struck(true)
		return
	age += dt
	if age > MAX_AGE:
		state = 1
		return
	angle -= float(dir) * SPIN * dt
	if pivot != null:
		pivot.rotation = -angle   # Godot rotates clockwise for positive angles: forward spin for a right throw (INFERRED)

# Hit response: stop, vanish next frame. `spark`: tile (vt+0x6c) and guard region (vt+0x90, 0x8258edb0) show the hit effect + SE 0x2a at position + probe;
# an enemy body, candle or breakable shot (vt+0x94, 0x82580eb0) stops without them.
func struck(spark := false) -> void:
	if state == 0:
		if spark:
			AttackFx.stop_spark(self, get_parent(), position + Vector2(float(dir) * PROBE_X, 0.0))
		state = 1

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func hit_rects() -> Array:
	if dead or state != 0:
		return []
	return [Rect2(position.x - HALF, position.y - HALF, HALF * 2.0, HALF * 2.0)]
