# Serpent sweeper sparkle (docs/enemies/brau.md Stage D4: helper 0x824a1c20 -> ctor 0x824a1d10, effect class vtable 0x821ea7b8, 0x8c bytes; init 0x824a1e28,
# update 0x824a20b0). One per 0.01 s of the sweeper's run at the sweeper position, brau00 frame 0x7a + rand(0, 4) = 122..125 (8 x 8), initial direction = the
# sweeper velocity. Init: speed frand(50, 100), fade rate frand(400, 600), layer 5; dir = normalize(v); pos += perpendicular x frand(-10, 10); heading =
# atan2(dir) + frand(-0.7, 0.7). Update: t += dt; pos += dir x speed x dt; alpha = 255 - rate x t; removed at <= 0 (0.43..0.64 s). Visual only: no box
# (no `harmful`), never on the damage list.
class_name BraunerSparkle extends Node2D

const BRAU := "res://assets/enemies/brau00"

static var _mat: ShaderMaterial = null
static var _data: Dictionary = {}

var dir := Vector2.RIGHT
var speed := 75.0
var rate := 500.0
var t := 0.0

static func make(at: Vector2, velocity: Vector2, rng: RandomNumberGenerator) -> BraunerSparkle:
	var s := BraunerSparkle.new()
	s.speed = rng.randf_range(50.0, 100.0)
	s.rate = rng.randf_range(400.0, 600.0)
	var d := velocity.normalized() if velocity != Vector2.ZERO else Vector2.RIGHT
	var r := rng.randf_range(-10.0, 10.0)
	s.position = at + Vector2(-d.y, d.x) * r
	var ang := atan2(d.y, d.x) + rng.randf_range(-0.7, 0.7)
	s.dir = Vector2(cos(ang), sin(ang))
	s.z_index = DrawOrder.FRONT   # layer 5, depth base + 2 x 65.536 (behind the trail segments)
	var f: int = 0x7a + rng.randi_range(0, 3)
	s._build(f)
	return s

func _build(frame: int) -> void:
	if _data.is_empty():
		_data = JsonCache.read(BRAU + "/object.json")
		_mat = OpdLoader.make_material(BRAU)
	var fr = _data.frames[frame]
	var sp := Sprite2D.new()
	sp.texture = OpdLoader.held(BRAU + "/" + fr.png)
	sp.material = _mat
	sp.centered = false
	sp.offset = Vector2(float(fr.ox), float(fr.oy))
	add_child(sp)

func _physics_process(dt: float) -> void:
	t += dt
	position += dir * speed * dt
	var a := 255.0 - rate * t
	if a <= 0.0:
		queue_free()
		return
	modulate.a = a / 255.0
