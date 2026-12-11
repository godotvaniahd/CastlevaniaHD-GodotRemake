# DLL shot (type 8, id 0x17) = `dllshotFCfireball` (Origins/dll/shot, base 0x83a00000; docs/DLC_ENEMIES.md "Shot type 8 / 0x17"), fired by DLL_FCbigbat and
# DLL_FCbonep (spec mode word 8 = 0: the host moves it by v dt). Sprites = the shared FCcommon OPD only (the DLL names no other OPD): part 0 = anim 1 "fireball"
# (looped, flip 2 when moving right: the art faces left), part 1 = anim 2 "fire small" (pop, played once, random flip).
# DLL code: Init 0x83a11ab8: v = unit(spec v) x 150 (UNK 0x83a01cf8), dir = +1 when vx >= 0; spec v = 0 -> (150 dir, 0) from the facing flag (word 6).
#   Update 0x83a11e88: life += dt; life > 3 s (UNK 0x83a01d64) -> v = 0, hit box off (vt+0x19c(0)), next update state 2 = pop (part 0 hidden, part 1 shown),
#   state 3 waits for the part 1 anim end, state 4 removed (vt+0x158).
# CONFIRMED from the DLL. Not read (host 0x82482ac0 / 0x82490cf0, as for DllShotBone): tile contact and player hit responses; Godot removes it on a tile contact and
# pops it on a player hit (INFERRED). Not used by the owners built: the +25 dir / -4 start offset (only when host flag vt+0x578 = the owner's object flag bit 1,
# set by 0x8248db90; enemies INFERRED 0) and the extra shots by the rank byte +0x204 (table 0x83a01d00, 0 for rank 0).
class_name DllShotFireball extends DllShotBase
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const SPEED := 150.0          # UNK 0x83a01cf8
const LIFE := 3.0             # UNK 0x83a01d64
const ANIM := "a001"          # FCcommon anim 1 "fireball"
const POP_ANIM := "a002"      # FCcommon anim 2 "fire small"

var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x4000010a       # spec word 10 (bigbat / bonep): bit 3 = breakable by the player's attacks (project rule 9)
var dir := 1.0                # +0x324
var state := 0                # +0x318
var life := 0.0               # +0x320
var is_solid: Callable = Callable()
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames
var _fx_done := false

static func make(at: Vector2, v: Vector2, p_left: bool, p_atk: float, rng: RandomNumberGenerator, p_flags := 0x4000010a) -> DllShotFireball:
	var s := DllShotFireball.new()
	s.position = at
	s.atk = p_atk
	s.flags = p_flags
	if absf(v.x) >= 0.00001 or absf(v.y) >= 0.00001:   # UNK 0x83a01ce0
		s.dir = 1.0 if v.x >= 0.0 else -1.0
		s.vel = v.normalized() * SPEED
	else:
		s.dir = -1.0 if p_left else 1.0
		s.vel = Vector2(s.dir * SPEED, 0.0)
	s._fx_mirror = rng.randi_range(0, 999) < 500   # Init: callback (0, 1000) < 500 -> part 1 flip 2
	return s

func _ready() -> void:
	_build()

func _build() -> void:
	if spr != null:
		return
	z_index = DrawOrder.SHOT
	_sf = OpdLoader.load_object(COMMON_DIR)
	_sf.set_animation_loop(ANIM, true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(COMMON_DIR)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	spr.play(ANIM)
	_place()

func _place() -> void:   # part 0: OPD offset of the frame, flip 2 (mirrored about the shot point) when dir > 0
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], dir > 0.0, 0.0)

func box_local() -> Rect2:   # the OPD box of the part 0 frame, mirrored with the sprite
	_build()
	var bs := HitCheck.frame_boxes(_sf, ANIM, 0)
	if bs.is_empty():
		return Rect2(-4, -4, 8, 8)
	var b := Rect2(bs[0].x, bs[0].y, bs[0].w, bs[0].h)
	if dir > 0.0:
		b.position.x = -(b.position.x + b.size.x)
	return b

func hit_rects() -> Array:
	if dead or not harmful or state > 1:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

# Rule 9: breakable (spec flags 0x4000010a have bit 3). The host response to a player attack is not read; the fireball pops (INFERRED).
func hurt_rect() -> Rect2:
	return box_rect()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if state <= 1:
		_pop()
	return 0.0

func on_player_hit() -> void:
	if state <= 1:
		_pop()

func _pop() -> void:   # state 2 -> 3: part 0 hidden, part 1 (FCcommon anim 2) shown once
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

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	if state >= 3:
		if _fx_done:   # state 4: removed
			dead = true
			queue_free()
		return
	if state == 2:
		_pop()
		return
	position += vel * dt   # AT-P3-3: base tick 0x824823a0 first (old v), then life, then one tile test (no sweep)
	life += dt
	if life > LIFE:   # v = 0, hit box off; the pop follows on the next update
		vel = Vector2.ZERO
		harmful = false
		state = 2
		return
	state = 1
	if _shell_tile_hit(position):
		_pop()   # tile contact: vt+0x38 -> 0x83a12018 (CONFIRMED Xenon): latch, state 2 pop, v = 0, hit box off
		return

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x83a12018): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
