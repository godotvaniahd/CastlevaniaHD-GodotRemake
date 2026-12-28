## Cross afterimage ghost and its sparkles (ghost ctor 0x8251ca90 / vtable 0x821ee980 update 0x8251cc88 draw 0x8251ce28; sparkle ctor 0x8251cf18 / vtable 0x821ee9bc
## update 0x8251d150 draw 0x8251d350; cross.md pass 2). Ghost = p_uy00 frame 1 (3 at level 9) at the Cross, its rotation and flip, alpha 255 - 510 t, gone after 0.5 s;
## on its first frame it spawns 2..4 sparkles: p_uy00 anim 0, scale 0.4, v = 18 (cos a, sin a), a = frand(0, TAU), life frand(0.2, 0.8), alpha fading to 0. Both free themselves.
class_name BelmontCrossGhost extends Node2D

const LIFE := 0.5
var age := 0.0
var life := LIFE
var sparkle := false
var vel := Vector2.ZERO
var dir := 1
var frame := 1
var anim := false
var _steps: Array = []
var _clock := 0.0   ## sparkle anim clock (speed 0.3)
const ANIM_SPEED := 0.3
const LOOP := 7.0 / 59.94
var spr := Sprite2D.new()

## One ghost of the Cross at `at` with `rot`; spawns its sparkles at once.
static func ghost(parent: Node, at: Vector2, rot: float, facing: int, lvl_byte: int) -> BelmontCrossGhost:
	var g := BelmontCrossGhost.new()
	g.position = at
	g.rotation = rot
	g.dir = facing
	g.frame = 3 if lvl_byte == 8 else 1
	g.z_index = DrawOrder.SHOT   # depth 25000 + 32.768: just under the cross
	parent.add_child(g)
	for i in randi_range(2, 4):
		var s := BelmontCrossGhost.new()
		var a := randf_range(0.0, TAU)
		s.sparkle = true
		s.position = at
		s.rotation = -a   # part angles are counter-clockwise
		s.vel = 18.0 * Vector2(cos(a), sin(a))
		s.life = randf_range(0.2, 0.8)
		s.scale = Vector2.ONE * 0.4
		s.anim = true
		s.z_index = DrawOrder.SHOT   # depth 25000 + 32.768: just under the cross
		parent.add_child(s)
	return g

func _ready() -> void:
	add_child(spr)
	var o := BelmontShot.opd("uy00")
	if o.is_empty():
		return
	if anim:
		_steps = o.anims[0].steps if o.anims.size() > 0 else []
		if not _steps.is_empty():
			_show(o, int(_steps[0].frame))
	else:
		_show(o, frame)

func _show(o: Dictionary, n: int) -> void:
	if n >= o.frames.size():
		return
	var f: Dictionary = o.frames[n]
	if f.get("png") == null:
		spr.texture = null
		return
	spr.texture = OpdLoader.held(BelmontShot.UY + "uy00/" + f.png)
	spr.material = OpdLoader.make_material(BelmontShot.UY + "uy00", OpdLoader.BLEND_ADD)   # ghost 0x8251cc88 / sparkle 0x8251d150: vt+0xb8(1)
	spr.centered = false
	spr.flip_h = dir < 0
	spr.position = Vector2(f.ox, f.oy) if dir > 0 else Vector2(-(f.ox + f.w), f.oy)

func _physics_process(dt: float) -> void:
	step(dt)

func step(dt: float) -> void:
	age += dt
	if age > life:
		queue_free()
		return
	if sparkle:
		position += vel * dt
		modulate.a = clampf(1.0 - age / life, 0.0, 1.0)
		_clock += ANIM_SPEED * dt   # part vt+0xec 0x8225d170 = anim speed 0.3 (BS-I-3); loop length = total ticks - 1
		if _clock >= LOOP:
			_clock -= LOOP
		_show(BelmontShot.opd("uy00"), 8 + mini(int(_clock * 59.94 / 2.0), 3))   # anim 0: frames 8..11, 2 ticks each
	else:
		modulate.a = clampf((255.0 - 510.0 * age) / 255.0, 0.0, 1.0)
