# DLL shot (type 0xb, id 7) = `dllshotFcDraMaku` (Origins/dll/shot, base 0x85680000, descriptor 0x85691968, Init 0x85691ac8, Update 0x85691c70; docs/enemies/DLL_FcDracula.md
# "Shots"): the ring shots of Dracula's spiral emitter. FCcommon OPD anim 0 `hitmark`. Init: direction = unit(spec velocity), speed starts 50, cap = |spec velocity|, tile contact
# enabled when word 8 bit 31 is clear. Update: speed += 400 x dt up to the cap, life 3.0 s then removed; a tile contact removes it.
# Rule 9: BREAKABLE NO (flags 0x40021002 bit 3 clear, no player-hit slot, CONFIRMED).
# Hit box = the host's frame-box walk (0x824844b8, plain mode) of `hitmark`; a player contact does nothing (vt+0x44 is blr).
class_name DllShotFcDraMaku extends DllShotBase
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const ANIM := "a000"
const LIFE := 3.0
const START_SPEED := 50.0
const ACCEL := 400.0

var vel := Vector2.ZERO
var dir := Vector2.DOWN
var speed := START_SPEED
var cap := 0.0
var atk := 0.0
var flags := 0x40021002
var player_rehit := 0.2   # launch record +0x2c, 0x8bf01d8c
var tiles := true
var life := 0.0
var is_solid: Callable = Callable()
var owner_ref: WeakRef = null
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames

# spec: {pos, vel, power, flags, word8}
static func make(spec: Dictionary) -> DllShotFcDraMaku:
	var s := DllShotFcDraMaku.new()
	s.position = spec.get("pos", Vector2.ZERO)
	var v: Vector2 = spec.get("vel", Vector2.ZERO)
	s.cap = v.length()
	s.dir = v.normalized() if v.length() > 0.0 else Vector2.DOWN
	s.vel = s.dir * START_SPEED
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x40021002))
	s.tiles = (int(spec.get("word8", 0)) & 0x80000000) == 0
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotFcDraMaku:
	var s := make(rec)
	if "is_solid" in e:
		s.is_solid = e.is_solid
	s.owner_ref = weakref(e)
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		cb.call(s)
	elif e.get_parent() != null:
		e.get_parent().add_child(s)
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

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], false, 0.0)

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	_build()
	var bs := HitCheck.frame_boxes(_sf, ANIM, spr.frame)
	var b := Rect2(-4, -4, 8, 8) if bs.is_empty() else Rect2(bs[0].x, bs[0].y, bs[0].w, bs[0].h)
	return [Rect2(position + b.position, b.size)]

# SH-G5: vt+0x44 is blr (0x85699ce8) and vt+0x40 is empty: touching a player or the guard does nothing.

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	var o = owner_ref.get_ref() if owner_ref != null else null
	if owner_ref != null and (o == null or ("removed" in o and o.removed)):
		_end()
		return
	position += vel * dt   # AT-P3-3: base tick first (old v), then life / speed, then one tile test
	life += dt
	if life > LIFE:
		_end()
		return
	speed = minf(speed + ACCEL * dt, cap)
	vel = dir * speed
	if tiles and _shell_tile_hit(position):
		_end()

func _end() -> void:
	dead = true
	harmful = false
	queue_free()
