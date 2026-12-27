# DLL shot (type 0xb, id 100) = `dllshotRegionFire` (The_One_Who_is_Many/dll/shot, base 0x83800000, descriptor 0x838119a0; docs/enemies/DLL_Region.md "Shots"): the
# jets DLL_Region's satellites breathe. Sprites = p_com00.opd (assets/fx/common/com00): anim 7 / 9 / 11 by rand(0, 600) (< 200 / < 400 / else), scale 1 -> 2 at 0.6 / s,
# straight at 280 px/s (spec velocity); the hit box is on until its tile contact (0x83811e18: velocity 0, box off, fade 0.2 s).
# Rule 9: BREAKABLE NO (spec flags 0x40000102 bit 3 clear, no attack slot): no hurt_rect.
# Pass 3 (2026-11-13): hit square = point +- 7 x (1 + g) (g += 0.6 dt, cap 1; vt+0x434), random rotation rand(-pi, pi), anim speed 0.3 not looped; pre-update: life > 10 s or
# 200 px from the start while active -> box off + fade 0.2 s (alpha = int(timer x 5 x 255)); a tile contact stops it the same way. A player contact does nothing (vt+0x44 is blr).
class_name DllShotRegionFire extends DllShotBase
const DIR := "res://assets/fx/common/com00"
const SPEED := 280.0
const SCALE_RATE := 0.6
const FADE := 0.2
const LIFE_CAP := 10.0
const MAX_DIST := 200.0
const HALF := 7.0

var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x40000102
var state := 0                # 0 fly, 1 fade after contact
var t := 0.0
var fade_t := 0.0
var scale_f := 1.0
var anim_id := 7
var rot := 0.0
var start := Vector2.ZERO
var is_solid: Callable = Callable()
var owner_ref: WeakRef = null
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames

# spec: {pos, vel (the spec velocity, already 280 x direction), power, flags}
static func make(spec: Dictionary, p_rng: RandomNumberGenerator = null) -> DllShotRegionFire:
	var s := DllShotRegionFire.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.vel = spec.get("vel", Vector2.ZERO)
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x40000102))
	var r := p_rng if p_rng != null else RandomNumberGenerator.new()
	s.start = s.position
	s.rot = r.randf_range(-PI, PI)
	var d := r.randi_range(0, 599)
	s.anim_id = 7 if d < 200 else (9 if d < 400 else 11)
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotRegionFire:
	var s := make(rec, e.get("rng"))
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
	_sf = OpdLoader.load_object(DIR, true)
	var n := "a%03d" % anim_id
	_sf.set_animation_loop(n, false)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	spr.speed_scale = 0.3
	spr.play(n)
	_place()

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	var o: Vector2 = _sf.get_meta("offsets")[spr.animation][spr.frame]
	spr.scale = Vector2(scale_f, scale_f)
	spr.rotation = rot
	spr.position = (o * scale_f).rotated(rot)

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	var h := HALF * scale_f
	return [Rect2(position - Vector2(h, h), Vector2(h * 2.0, h * 2.0))]

## SH-G4 / SH-G5: vt+0x40 0x83811e18 is the guard contact; the player contact vt+0x44 is blr (read 2026-11-22): touching a player does nothing.
func on_guarded() -> void:
	_contact()

func _contact() -> void:   # 0x83811e18
	if state == 1:
		return
	state = 1
	vel = Vector2.ZERO
	harmful = false
	fade_t = 0.0

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	position += vel * dt   # AT-P3-3: base tick 0x824823a0 first (old v), then the DLL update (scale, life / distance), then one tile test
	t += dt
	var o = owner_ref.get_ref() if owner_ref != null else null
	if owner_ref != null and (o == null or ("removed" in o and o.removed)):
		_end()
		return
	scale_f = minf(1.0 + SCALE_RATE * t, 2.0)   # also in the fade (0x83811c80)
	_place()
	if state == 0:
		if _shell_tile_hit(position):
			_contact()
		elif t > LIFE_CAP or position.distance_to(start) > MAX_DIST:   # pre-update 0x83811bd0: the box goes off, the speed stays
			state = 1
			harmful = false
			fade_t = 0.0
	else:
		fade_t += dt
		spr.modulate.a = clampf(1.0 - fade_t / FADE, 0.0, 1.0)
		if fade_t >= FADE:
			_end()

func _end() -> void:
	dead = true
	harmful = false
	queue_free()
