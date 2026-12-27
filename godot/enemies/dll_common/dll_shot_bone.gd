# DLL shot (type 8, id 0x18) = `dllshotFCbone`, THROWN mode (spec word 8 = 1), docs/DLC_ENEMIES.md "Shot type 8" + docs/enemies/DLL_FCskl.md "Shots".
# Host object 0x1cc B (vtable 0x821ea188, ctor 0x8248db90 for a spec in the owner's list) around the DLL object; the spec gives position, velocity, the facing flag
# (word 6: 0 = right), power (word 9) and hit flags (0x4000004a: bit 3 = breakable by the player's attacks). The sprites are the OWNER's OPD (FCskl anims 6 "bone tate"
# and 7 "bone naname", box (-3, -3, 7, 7)), part 1 = FCcommon anim 2 (pop flame). DLL code (shot Init 0x83a91af0, Update 0x83a91cc8, spin 0x83a92160):
#   state 0: vy += 640 dt (UNK 0x83a81cf4), the host moves it by v dt; spin: every 0.06 s a counter n = (n + 1) % 6 picks the part flip and anim from a 6-step table
#   (below); life += dt, at 10 s (not yet popped): velocity 0, hit box off, state 3; states 3 pop (part 0 hidden, FCcommon anim 2 shown once) -> 4 wait for the anim
#   end -> 5 removed (vt+0x158).
# Motion + flags: CONFIRMED. Hit slots (read 2026-11-15, DLC_ENEMIES.md "Shot hit slots"): vt+0x38 (tile), vt+0x40 (flag-0x10 region), vt+0x48 (hit by a player attack)
# = 0x83a92110: for a thrown bone (+0x32a = 1) once (+0x329): flag +0x328, velocity 0, hit box off -> pop; vt+0x44 (its attack hit the player's body) = the stub 0x83a90010:
# the bone flies on through the player it hurts. vt+0x3c (the record handler) is not used: the shot ctor sets +0x1f4 = 1, so vt+0x1fc sends hits through 0x82484918.
class_name DllShotBone extends DllShotBase
const DIR := "res://assets/enemies_dlc/02/dll_fcskl/fcskl"
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const GRAVITY := 640.0        # UNK 0x83a81cf4
const LIFE := 10.0            # DAT 0x83a81ce4
const SPIN_T := 0.06          # DAT 0x83a81cf8
const POP_ANIM := "a002"      # FCcommon anim 2 (fire small), played once on part 1
const BOX := Rect2(-3, -3, 7, 7)   # frame 6 / 7 box 0
# Spin steps (counter after the increment) -> [anim, part flip] for facing flag 0 (right) / 1 (left); flip 0 normal, 1 vertical, 2 horizontal, 3 both (1 / 3 INFERRED reading of the flip word).
const SPIN_RIGHT := [[6, 2], [7, 2], [7, 3], [6, 1], [7, 1], [7, 2]]
const SPIN_LEFT := [[6, 0], [7, 0], [7, 1], [6, 3], [7, 3], [7, 0]]

var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x4000004a
var index0 := false           # DLC-5: index 0 = the summoned skeleton (Init 0x83a91af0: state 1, anim 0 "skl", hit off, no gravity, no timeout, no spin; r-summon-skeleton.md)
var left := false             # spec word 6
var state := 0                # +0x318
var life := 0.0               # +0x320
var spin_t := 0.0             # +0x330
var spin_n := 0               # +0x334
var flip := 0                 # part 0 +0x30
var anim := 6
var is_solid: Callable = Callable()   # unit tests without a stage (hit == null)
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames
var _fx_done := false
var _blink := false           # +0x32b (index 0): toggled every update, copied to part 0's shown byte (0x83a920e4..0x83a920f8)

static func make(at: Vector2, v: Vector2, p_left: bool, p_atk: float, rng: RandomNumberGenerator) -> DllShotBone:
	var b := DllShotBone.new()
	b.position = at
	b.vel = v
	b.left = p_left
	b.atk = p_atk
	b.flip = 0 if p_left else 2           # Init: dir = +1 when flag 0; flip 2 when dir > 0
	b._fx_mirror = rng.randi_range(0, 999) < 500   # Init: callback (0, 1000) < 500 -> part 1 flip 2
	return b

## DLC-5 (Charlotte's R. Summon Skeleton): the index-0 object, p_FCskl anim 0 "skl" at `at`, part 0 flipped by the facing and drawn every other update (TR-3),
## no hit box, nothing moves it. The random roll (rand(0, 1000) < 500) is the hidden pop part's.
static func make_skeleton(at: Vector2, p_left: bool, rng: RandomNumberGenerator) -> DllShotBone:
	var b := DllShotBone.new()
	b.index0 = true
	b.position = at
	b.left = p_left
	b.harmful = false
	b.flip = 0 if p_left else 2           # 0x83a91af0: part 0 +0x30 = 2 when dir > 0
	b._fx_mirror = rng.randi_range(0, 999) < 500
	return b

func _ready() -> void:
	_build()

func _build() -> void:
	if spr != null:
		return
	z_index = DrawOrder.FRONT   # the DLL gives part 0 layer 5
	_sf = OpdLoader.load_object(DIR)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	_sf.set_animation_loop("a006", true)
	_sf.set_animation_loop("a007", true)
	add_child(spr)
	if index0:
		_sf.set_animation_loop("a000", true)
		spr.frame_changed.connect(_place)
		_set_anim(0)
		return
	_set_anim(6)

func _set_anim(a: int) -> void:
	anim = a
	spr.play("a%03d" % a)
	_place()

func _place() -> void:   # part 0: OPD offset of the frame, mirrored about the shot origin by the flip word (bit 1 = horizontal, bit 0 = vertical)
	var o: Vector2 = _sf.get_meta("offsets")[spr.animation][spr.frame]
	var tex := _sf.get_frame_texture(spr.animation, spr.frame)
	var w := float(tex.get_width()) if tex else 0.0
	var h := float(tex.get_height()) if tex else 0.0
	var fh := (flip & 2) != 0
	var fv := (flip & 1) != 0
	spr.flip_h = fh
	spr.flip_v = fv
	spr.position = Vector2(-(o.x + w) if fh else o.x, -(o.y + h) if fv else o.y)

func box_local() -> Rect2:
	var x := BOX.position.x
	var y := BOX.position.y
	if (flip & 2) != 0:
		x = -(x + BOX.size.x)
	if (flip & 1) != 0:
		y = -(y + BOX.size.y)
	return Rect2(x, y, BOX.size.x, BOX.size.y)

func hit_rects() -> Array:
	if index0 or dead or not harmful or state > 0:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

# Rule 9: breakable (hit flags 0x4000004a have bit 3; a player attack reaches vt+0x48 = 0x83a92110: pop).
func hurt_rect() -> Rect2:
	return box_rect()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if state == 0 and not index0:
		_pop()
	return 0.0

func _pop() -> void:   # states 3 / 4 / 5
	_build()
	state = 3
	harmful = false
	vel = Vector2.ZERO
	spr.visible = false
	fx = DllPuff.new()   # co-op: a DllPuff child (enemy-script node) streams to clients as a world sprite (NetVisuals _world_root_ok)
	var fsf := OpdLoader.load_object(COMMON_DIR)
	fsf.set_animation_loop(POP_ANIM, false)
	fx.sprite_frames = fsf
	fx.material = OpdLoader.make_material(COMMON_DIR)
	fx.centered = false
	fx.z_index = 1
	add_child(fx)
	fx.frame_changed.connect(_place_fx)
	fx.animation_finished.connect(func() -> void: _fx_done = true)
	fx.play(POP_ANIM)
	_place_fx()
	state = 4

func _spin(dt: float) -> void:   # FUN_83a92160
	spin_t += dt
	if spin_t <= SPIN_T:
		return
	spin_t -= SPIN_T
	spin_n = (spin_n + 1) % 6
	var s: Array = (SPIN_LEFT if left else SPIN_RIGHT)[spin_n]
	flip = s[1]
	if s[0] != anim:
		_set_anim(s[0])
	else:
		_place()

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	if index0:   # state 1: no gravity, no timeout, no tile test; the host moves it by its (zero) velocity
		_blink = not _blink
		spr.visible = _blink
		return
	if state >= 4:
		if _fx_done:
			dead = true
			queue_free()
		return
	# DLC shot frame order (AT-P3-3, 0x824823a0): the base tick moves by the previous update's v, the DLL update runs (life, gravity, spin), then ONE point tile test
	# at the final position (no sweep): contact -> vt+0x38 = 0x83a92110: velocity 0, hit box off, pop at the next Update
	position += vel * dt
	life += dt
	if life > LIFE:   # timeout: velocity 0, hit box off, pop
		_pop()
		return
	vel.y += GRAVITY * dt
	vel = shell_cap(vel)
	_spin(dt)
	if _shell_tile_hit(position + vel * dt):   # tile offset +0x6c / +0x70 = the new v x dt (0x83a91e4c): one step ahead
		_pop()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)
