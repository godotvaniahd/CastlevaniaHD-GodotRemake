## Holy Water splash particle (class vtable 0x821ef2b8, update 0x824f5618, draw 0x824f5758; holy-water.md pass 2): a p_com00 frame (5..10) at scale 0.3, thrown up
## in a fan (v = 100 (cos a, sin a), a = frand(10, 14) x pi/8), gravity 588.011 (no cap), alpha 255 - 850 age, gone after 0.3 s. Frees itself.
class_name BelmontHolyWaterSplash extends Node2D

const DIR := "res://assets/fx/common/com00"
const LIFE := 0.3
const SPEED := 100.0

var vel := Vector2.ZERO
var age := 0.0
var spr := Sprite2D.new()

## Spawns one particle at `at` (the bottle) under `parent`.
static func spawn(parent: Node, at: Vector2) -> BelmontHolyWaterSplash:
	var s := BelmontHolyWaterSplash.new()
	var a := randf_range(10.0, 14.0) * PI / 8.0
	s.position = at + Vector2(randf_range(-3.0, 3.0), -randf_range(2.0, 6.0))
	s.vel = SPEED * Vector2(cos(a), sin(a))
	s.scale = Vector2.ONE * 0.3
	s.z_index = DrawOrder.SHOT   # depth 25000 + 32.768: just under the bottle
	s.set_meta("frame", randi_range(5, 10))
	if parent != null:
		parent.add_child(s)
	return s

func _ready() -> void:
	add_child(spr)
	var path := DIR + "/object.json"
	if FileAccess.file_exists(path):
		var o = JSON.parse_string(FileAccess.get_file_as_string(path))
		var n: int = int(get_meta("frame", 5))
		if o != null and n < o.frames.size() and o.frames[n].get("png") != null:
			var f: Dictionary = o.frames[n]
			spr.texture = load(DIR + "/" + f.png)
			spr.material = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)   # part vt+0xb8(1) (0x8252aedc)
			spr.centered = false
			spr.position = Vector2(f.ox, f.oy)

func _physics_process(dt: float) -> void:
	step(dt)

func step(dt: float) -> void:
	age += dt
	if age > LIFE:
		queue_free()
		return
	vel.y += BelmontShot.G * dt
	position += vel * dt
	modulate.a = clampf((255.0 - 850.0 * age) / 255.0, 0.0, 1.0)
