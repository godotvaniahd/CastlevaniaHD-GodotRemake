# DLL shot (type 0, id 0x50) = `dllshotSoulFumaFugubara` (The_Legend_of_Fuma/dll/shot, base 0x84f00000; docs/DLC_ENEMIES.md "Shot (0, 0x50)", docs/enemies/DLL_FuFugubara.md "Shots").
# Single mode, one sprite list (`data/enemy/DLL_fumacom/p_fumacom.opd`). Vtable 0x84f01d68: Init vt+0x10 0x84f11ac0, Update vt+0x24 0x84f11c30, tile contact vt+0x38 = leaf (ignored),
# player contact / attack vt+0x40 / 0x44 / 0x48 = 0x84f11f60 (one handler), descriptor vt+0x60 0x84f119d0 (type 0, id 0x50, flags 0x42, floats 10.0 / 1.0).
# Init: dir = -1 when the spec facing flag is set, else +1; part 0 = vt+0x2cc(2, 1, 0): fumacom anim 2 ("siromaru", one 12-tick frame) looping, flip 2 (mirrored) when dir >= 0; vt+0x19c(1) = hit box on;
# wall probes (-2, 0) and (2, 0) on; v = 0.
# Update (dt = 1 / 60 clamped by the host), state at +0x318, timer +0x320 (life = 3.0 + byte +0x204 x 0.25 s; the byte is 0 for the Fugubara record, INFERRED):
#   0: -> 1, ground probe (dir x 0, 4) on.
#   1 fall: vy += 640 dt (host integrates the position); while vy < 0 nothing; once the ground probe (x, y + 4) finds ground: y = ground surface - 4, vx = vy = 0, wall probes off for one
#      update, probe (0, 12), state 2.
#   2 crawl: vx = dir x 80 along the floor. Wall probe on the motion side (right for dir >= 0, left otherwise) -> burst. Ground probe (x, y + 12) finds nothing -> v.x = 0, state 1 (falls
#      off ledges); else y = surface - 4 (follows slopes, steps).
#   burst (any of: wall, life over, player contact / attack slot): v = 0, vt+0x19c(0) = hit box off, pending flag; the next update -> state 3: part hidden, probes off; then state 4 -> removed (vt+0x158).
#   Life: timer > 3.0 s (+ 0.25 s per soul rank for Soma's soul) in states < 3 -> burst. The spec int word 14 (5) is the draw layer, NOT a life (host 0x82485f88; PS3-dll-ryukotsu-1).
# Player contact (vt+0x40) and attack (vt+0x48) run the same burst handler; the descriptor flags 0x42 / record flags 0x40000042 have bit 3 clear, so the host never routes an attack to it:
# NOT BREAKABLE by the player's attacks (CLAUDE.md rule 9), it only bursts on contact. StageHit supplies signed directional probe results. INFERRED:
# the hit box = box 0 of the shown frame, the pending flag clears one update later.
class_name DllShotFumaFugubara extends DllShotBase
const DIR_LIST := "res://assets/enemies_dlc/03/dll_fumacom/fumacom"
const GRAVITY := 640.0        # UNK 0x84f01cf4
const SPEED := 80.0           # UNK 0x84f01cf8
const LIFE := 3.0             # 3.0 + byte +0x204 x 0.25 (UNK 0x84f01cfc / 0x84f01d00)
const PROBE_FALL := 4.0       # 0x84f01d0c
const PROBE_WALK := 12.0      # 0x84f01d30
const SIT := 4.0              # position = surface - 4 (0x84f01d0c)
const WALL_X := 2.0           # 0x84f01d04 / 0x84f01d34
const ANIM_MOVE := "a002"

var state := 0
var timer := 0.0
var life_s := LIFE            # 3 + 0.25 rank s (rank = soul level - 1 for the player soul, SO-B2-D1b)
var dir := 1.0
var vel := Vector2.ZERO
var atk := 0.0
var power := 0.0            # player mode (Soma's Kung Fugu soul): the hit power the soul host reads
var flags := 0x40000042
var player_rehit := 0.0   # launch record +0x2c, 0x88e81cd4
var burst_flag := false     # +0x329
var pending := false        # +0xca
var wall_probes := true     # bytes +0x232 / +0x233
var probe_y := PROBE_FALL
var is_solid: Callable = Callable()
var spawn_shot: Callable = Callable()
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames = null
var _mirror := false

# spec: {pos, vel, flags, power, face_left}
static func make(spec: Dictionary) -> DllShotFumaFugubara:
	var s := DllShotFumaFugubara.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.flags = int(spec.get("flags", 0x40000042))
	s.atk = float(spec.get("power", 0.0))
	s.dir = -1.0 if bool(spec.get("face_left", false)) else 1.0   # Init 0x84f11ac0: [+0x21c] == 0 -> +1 else -1
	s._mirror = s.dir >= 0.0                                       # part flip 2
	s.vel = Vector2.ZERO
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotFumaFugubara:
	var s := make(rec)
	if "is_solid" in e:
		s.is_solid = e.is_solid
	if "hit" in e:
		s.hit = e.hit
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		s.spawn_shot = cb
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
	_sf = OpdLoader.load_object(DIR_LIST)
	_sf.set_animation_loop(ANIM_MOVE, true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR_LIST)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	spr.play(ANIM_MOVE)
	_place()

func _place() -> void:
	if spr == null or _sf == null:
		return
	var o: Vector2 = _sf.get_meta("offsets")[spr.animation][spr.frame]
	var tex := _sf.get_frame_texture(spr.animation, spr.frame)
	var w := float(tex.get_width()) if tex else 0.0
	spr.flip_h = _mirror
	spr.position = Vector2(-(o.x + w) if _mirror else o.x, o.y)

func box_local() -> Rect2:
	_build()
	var bs := HitCheck.frame_boxes(_sf, spr.animation, spr.frame)
	if bs.is_empty():
		return Rect2()
	var b = bs[0]
	var r := Rect2(float(b.x), float(b.y), float(b.w), float(b.h))
	if _mirror:
		r.position.x = -(r.position.x + r.size.x)
	return r

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	var b := box_local()
	if b.size == Vector2.ZERO:
		return []
	return [Rect2(position + b.position, b.size)]

func on_player_hit() -> void:   # vt+0x40 / 0x44 / 0x48 = 0x84f11f60
	_burst()

func on_hit(_e: Node2D) -> void:   # the soul host: its attack hit a body -> the same burst handler (SO-D2)
	_burst()

## Soma's Kung Fugu soul: the same object from the cast point (offset 0), life 3 s, power = soul damage, flags 0x80000042.
static func make_player(at: Vector2, facing: int, dmg: float, level := 1) -> DllShotFumaFugubara:
	var s := make({"pos": at, "power": dmg, "flags": 0x80000042, "face_left": facing < 0})
	s.power = dmg
	s.life_s = LIFE + 0.25 * float(maxi(level - 1, 0))
	return s

func _burst() -> void:
	if burst_flag:
		return
	burst_flag = true
	pending = true
	vel = Vector2.ZERO
	harmful = false

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and bool(is_solid.call(p))

func _surface(probe: Vector2) -> float:   # NAN: no ground at the probe; else the probe y plus its signed correction
	if hit != null:
		var correction: int = hit.floor_ofs(int(probe.x), int(probe.y), false, true)
		return probe.y + correction if correction != 0 else NAN
	if not _solid(probe):
		return NAN
	var y := probe.y
	var n := 0
	while n < 16 and _solid(Vector2(probe.x, y - 1.0)):
		y -= 1.0
		n += 1
	return y

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	_move(dt)   # DLC shot frame order (souls pass 7): the base tick 0x824823a0 moves by the previous update's v BEFORE the DLL update
	_update(dt)

func _update(dt: float) -> void:   # 0x84f11c30
	timer += dt
	if timer > life_s and state < 3 and not burst_flag:
		_burst()
	if pending and state < 3:
		pending = false
		state = 3
	match state:
		0:
			state = 1
			probe_y = PROBE_FALL
		1:
			vel.y += dt * GRAVITY
			vel = shell_cap(vel)
			if vel.y < 0.0:
				return
			var s := _surface(position + Vector2(0.0, probe_y))
			if is_nan(s):
				return
			position.y = s - SIT
			vel = Vector2.ZERO
			wall_probes = false
			probe_y = PROBE_WALK
			state = 2
		2:
			vel.x = dir * SPEED
			if wall_probes and not burst_flag:
				var wp := position + Vector2(dir * WALL_X, 0.0)
				var wall: bool = _solid(wp) if hit == null else (
					hit.edge_r(int(wp.x), int(wp.y), true) != 0 if dir >= 0.0 else hit.edge_l(int(wp.x), int(wp.y), true) != 0)
				if wall:
					_burst()
					return
			var s2 := _surface(position + Vector2(0.0, probe_y))
			if is_nan(s2):
				vel.x = 0.0
				probe_y = PROBE_FALL
				state = 1
			else:
				position.y = s2 - SIT
			if not wall_probes:
				wall_probes = true
		3:
			vel = Vector2.ZERO
			if spr != null:
				spr.visible = false
			wall_probes = false
			harmful = false
			state = 4
		_:
			_remove()   # vt+0x158

func _move(dt: float) -> void:
	if vel == Vector2.ZERO:
		return
	if hit != null:
		position += vel * dt
		return
	var steps := maxi(1, int(ceil(absf(vel.y) * dt / 3.0)))
	var d := vel * dt / float(steps)
	for i in steps:
		position += d
		if state == 1 and vel.y > 0.0 and not is_nan(_surface(position + Vector2(0.0, probe_y))):
			break


## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x84f11f60): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
