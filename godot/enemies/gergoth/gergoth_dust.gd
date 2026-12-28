# One puff of Gergoth's dust call 0x8229a038 (class 0x8222df60 on the effect base 0x82233840; decoded 2026-11-03, docs/enemies/gergoth.md "Dust"):
# p_com00 anim 0x21 (ani_smoke02, the ctor default), life = that anim's length (0x822338e0 with -1), mode 0xd (+0x88, set by the ctor): alpha fades 1 -> 0 over
# the life (bit 1), the scale goes from `base` to `end` (bit 4), spin rate `spin` (bit 8: +0x78 = +0x7c x age, added to the angle on every draw, so it grows
# quadratically, docs/gimmicks/sluice.md "Reads 2026-12-05"; y-up world, so the screen turn is negative); tint +0x54 = 0xCC660099 (RGBA); layer 5 (vt+0x38(5), Gergoth only; Dracula form 2 keeps layer 3); motion FUN_822285a8: pos += v dt, v += (0, 128) dt.
class_name GergothDust extends StepSprite
const GRAVITY := 128.0        # 0x821c0708 -> +0x24
const TINT := Color8(0xcc, 0x66, 0x00, 0x99)

var vel := Vector2.ZERO
var base := 1.0
var end_scale := 2.0
var life := 0.6
var t := 0.0
var spin := 0.0

static func spawn(parent: Node, at: Vector2, v: Vector2, p_base: float, p_end: float, p_spin := 0.0) -> GergothDust:
	if parent == null or not Dust._load():
		return null
	var d := GergothDust.new()
	var n := "a%03d" % Dust.ANIM
	var offs: Array = Dust._sf.get_meta("offsets")[n]
	d.sprite_frames = Dust._sf
	d.material = Dust._mat
	d.centered = false
	d.offset = offs[0]
	d.frame_changed.connect(func(): d.offset = offs[d.frame])
	d.position = at
	d.z_index = DrawOrder.FRONT
	d.self_modulate = TINT
	d.vel = v
	d.base = p_base
	d.end_scale = p_end
	d.spin = p_spin
	var len := OpdLoader.clock_end_ticks(Dust._sf, n)
	d.life = maxf(len / maxf(Dust._sf.get_animation_speed(n), 0.001), 0.05)
	d.scale = Vector2.ONE * p_base
	parent.add_child(d)
	d.play(n)
	return d

func _physics_process(dt: float) -> void:
	super(dt)
	dt = minf(dt, Player.DT_MAX)
	t += dt
	if t >= life:
		queue_free()
		return
	position += vel * dt
	vel.y += GRAVITY * dt
	var k := t / life
	modulate.a = 1.0 - k
	scale = Vector2.ONE * lerpf(base, end_scale, k)
	rotation -= spin * t
