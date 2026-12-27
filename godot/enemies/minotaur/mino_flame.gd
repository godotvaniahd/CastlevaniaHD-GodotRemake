# Minotaur death flame (class vtable 0x821e48b8, 200 B, a p_com00 effect object on base 0x82233840; docs/enemies/minoHD.md "Death flames").
# One per frame of death sub 1 (0x8233b450) at part 0 + (0, 30); ctor 0x8233b5b0: anim +0x66 = rand(0, 3) (ani_fire00..02), depth term
# +0xbc = n x 0.1 (n = flames made so far); start 0x8233b6c8: scale 1.5, rise speed +0xb8 = 70, +0xbc += 0.1; update 0x8233b870 (CONFIRMED):
# t += dt; x = start x + 30 sin(16 t); y += -1 x 70 x dt; alpha 0 -> 255 at 400 / s, then once t > 0.6 s 255 -> 0 at 400 / s, removed at 0.
# PS3-mino-1: start 0x8233b6c8 writes sprite +0x8c = 1 (additive) and palette row 6 (+0x58 -> +0x54); the update writes the sprite's angles +0x30 = 0 (pitch),
# +0x34 = spin += t x dt x 70 x 0.25 (= 8.75 t^2, yaw) and +0x38 = atan2(-1, 30 sin 16 t) (roll). The frame draw 0x823d2648 -> 0x823d69e0 -> 0x823d6bc8 builds
# a 3D matrix from them (0x8228e288 = RotationRollPitchYaw: roll first, then pitch, then yaw), no perspective: in 2D = rotate by the roll about the anchor,
# then squash x by cos(yaw). Roll sign as FxSprite.spin (y-up angle, Godot rotation = -roll). The depth swing (+0xbc x cos(spin) x 0.5) only changes
# the sort depth (not drawn: INFERRED, an orthographic sprite), backface culling not modelled (INFERRED, the flame is drawn through the edge-on turn).
class_name MinoFlame extends StepSprite

const SWAY := 30.0          # 0x821bfa84
const SWAY_W := 16.0        # 0x821bdd38
const RISE := 70.0          # +0xb8 = 0x821c4510
const ALPHA_RATE := 400.0   # 0x821eb7e0
const HOLD := 0.6           # 0x821c5144
const SCALE := 1.5          # 0x821c67c8
const PAL_ROW := 6          # +0x58 / sprite +0x54
const SPIN_K := 0.25        # 0x82103a2c: spin += t x dt x 70 x 0.25

static var _sf: SpriteFrames = null
static var _mat: ShaderMaterial = null
var t := 0.0                # +0xa4
var x0 := 0.0               # +0x94
var a := 0.0                # +0xa8
var full := false           # +0xc4
var spin := 0.0             # +0xac, the sprite's yaw +0x34
var roll := 0.0             # +0xb0, the sprite's roll +0x38

static func spawn(parent: Node, at: Vector2, anim: int) -> MinoFlame:
	if parent == null or not FileAccess.file_exists(FxSprite.DIR + "/object.json"):
		return null
	if _sf == null:
		_sf = OpdLoader.load_object(FxSprite.DIR, true)
		_mat = FxSprite.spark_material(PAL_ROW)   # sprite +0x8c = 1 (additive), palette row 6
	var s := MinoFlame.new()
	s.sprite_frames = _sf
	s.material = _mat
	s.centered = false
	s.position = at
	s.x0 = at.x
	s._orient()
	s.z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 65535 (0x8233b5e4)
	s.modulate.a = 0.0
	var n := "a%03d" % anim
	_sf.set_animation_loop(n, true)
	parent.add_child(s)
	s.frame_changed.connect(s._place)
	s.play(n)
	s._place()
	return s

func _place() -> void:
	offset = sprite_frames.get_meta("offsets")[animation][frame]

func _physics_process(dt: float) -> void:
	super(dt)
	if dt == 0.0:
		return
	t += dt
	var sway := sin(t * SWAY_W) * SWAY
	position = Vector2(x0 + sway, position.y - RISE * dt)
	roll = atan2(-1.0, sway)   # 0x825c0408(+0xa0 = -1, +0x9c = sway) -> sprite +0x38
	spin += t * dt * RISE * SPIN_K   # sprite +0x34
	_orient()
	if not full:
		a += dt * ALPHA_RATE
		if a > 255.0:
			a = 255.0
			full = true
	elif t > HOLD:
		a -= dt * ALPHA_RATE
		if a < 0.0:
			queue_free()
			return
	modulate.a = a / 255.0

# Rotate by the roll about the anchor, then squash x by cos(yaw) (the Euler matrix without perspective), times the effect scale 1.5.
func _orient() -> void:
	var cy := cos(spin)
	var g := -roll
	transform = Transform2D(Vector2(cy * cos(g), sin(g)) * SCALE, Vector2(-cy * sin(g), cos(g)) * SCALE, position)
