# Lerajie's rifle shot: class "snip0" shot (ctor 0x824f1b00, vtable 0x821ed140, update 0x824f2450, path 0x824f30f0), docs/enemies/snip0.md.
# Built while Lerajie aims: a ray from the muzzle is marched in 0.5 px steps (up to 2000 px, 6 bounces) and reflected off solid tiles; the
# path shows as a pulsing pale blue sight line (alpha |sin|, phase += 180 deg/s). On release the bullet runs the path at 2000 px/s, with a
# spark and SE 0x65 at each corner (the last too); it is removed at the path end. Not breakable by the player (rule 9, snip0.md). Same interface as EnemyArrow for player_damage.gd.
# PS3-snip0-1 / -2: at the release the shot also starts a line trail (0x82235320, keep 0.5 s, new 0xb0d0ffff -> old 0xb0d0ff00) fed with the bullet every flight
# frame, and shows the enemy's own sprite frame 29 (anim 18 "cb", 8 x 8; load 0x824f1ef0 index 0x1d, the rifle is index 0x1e = frame 30 "rifle") turned by
# pi - atan2(dir) at the release and at each corner (Godot rotation = -angle, as the other effect angles).
class_name EnemyRicochetShot extends EnemyProjectile

const STEP := 0.5               # 0x82103838
const BOUNCE_JUMP := 8.0        # 0x821f8980: after a bounce the point moves 8 steps (4 px) along the new heading
const MAX_LEN := 2000.0         # 0x82103664
const BOUNCES := 6              # +0x180
const SPEED := 2000.0           # 0x821f9890
const PULSE := PI               # 0x821db888: 180 deg/s
const SE_RICOCHET := 0x65
const BOX := Rect2(-2, -2, 4, 4)   # 0x824f1fd0: +-2 px around the bullet (state 3 only)
const LINE_COLOR := Color8(0xb0, 0xd0, 0xff)
const BULLET_ANIM := "a018"      # frame 29 only
const TRAIL_KEEP := 0.5         # 0x82103d38 (0.2) + 0x821c1240 (0.3)
const TRAIL_FULL := 0.2

var flags := 0x40000002   # no target bit 8 (SHOT_FLAGS.md)
var player_rehit := 0.0   # category -1: no row (0x82533c60 returns 0; the victim list takes at least 0.25 s)
# harmful: only the moving bullet hurts
var held := true                # +0x179 = 0 until Lerajie fires
var path: Array[Vector2] = []   # +0x1a8 corner list, world space
var hit: StageHit = null   # the raw tile flag bytes (slope bits 0xc0); null = all flat
var on_sound: Callable = Callable()
var sounds: Array = []
var _seg := 1                   # +0x17c next corner
var _velocity: Vector2 = Vector2.ZERO
var _pending_corner: bool = false
var _launching: bool = false
var _phase := 0.0
var _last := Vector2.ZERO       # bullet position at the start of the frame
var _line: Line2D
var _dot: Node2D                # the bullet point (+0x2c); carries the sprite
var frames: SpriteFrames = null # the enemy's own OPD frames (set by Lerajie); null = no sprite (tests)
var bullet_material: Material = null
var _trail: LineTrail = null

func _init() -> void:
	harmful = false   # until its own code switches it on

# muzzle world position, angle in radians (0 = right, y down), facing -1 mirrors x
func aim(muzzle: Vector2, angle_deg: float, facing: int) -> void:
	position = Vector2.ZERO
	var d := Vector2(cos(deg_to_rad(angle_deg)) * float(facing), sin(deg_to_rad(angle_deg)))
	path = trace(muzzle, d)

func trace(from: Vector2, d: Vector2) -> Array[Vector2]:   # 0x824f30f0
	var out: Array[Vector2] = [from]
	var step := d * STEP
	var p := from
	var disp := Vector2.ZERO   # uStack_8c8: the sum of the steps, so the 2000 px limit is the DISPLACEMENT from the muzzle, not the path length
	var left := BOUNCES
	while left > 0:
		p += step
		disp += step
		if disp.length() > MAX_LEN:
			break
		if not _solid(p):
			continue
		# slope tile (flag & 0xc0): reflect off the raw block normal; flat tile: the corner is the stepped point inside the tile, one axis flips, the point then jumps 8 steps on
		var next := _bounce(p, step)
		if next == Vector2.ZERO:
			continue   # slope back face: no corner, no count, the point keeps crawling
		step = next
		out.append(p)
		left -= 1
		p += step * BOUNCE_JUMP
	if out.size() == 1:   # the end is only stored when there was no bounce
		out.append(p)
	return out

# 0x824f3fe0: which axis a flat tile reflects. Push-out distance out of the tile along each axis of travel (16 px tiles: leaving a tile
# you entered moving left / up costs 16 - (c & 15), moving right / down 1 + (c & 15); an axis with no motion counts 0). Reflect x when the
# way out in x is not longer than in y; but when the x push is non-zero and both tiles 16 px to the left and right of the point are solid,
# it is a floor / ceiling: reflect y. y push-out functions (0x823c29c8 / 0x823c2d80) assumed to mirror the x ones (INFERRED).
func _flip_x(p: Vector2, step: Vector2) -> bool:
	var xi := int(p.x)
	var yi := int(p.y)
	var px := 0
	var py := 0
	if absf(step.x) > 0.00001:
		px = 16 - (xi & 15) if step.x <= 0.0 else 1 + (xi & 15)
	if absf(step.y) > 0.00001:
		py = 16 - (yi & 15) if step.y <= 0.0 else 1 + (yi & 15)
	if px > 0 and _solid(Vector2(xi - 16, yi)) and _solid(Vector2(xi + 16, yi)):
		return false
	return py >= px

# GetHitBlockNormal (PS3 0x62f75c, Xenon 0x824f30f0): raw (not unit) n = (sx*mx, sy*my); K = flag >> 6 -> (mx, my) (1,0) (1,1) (2,1) (4,1);
# sx = +1 if flag & 2 else -1; sy = -1 if (flag & 2) xor (flag & 4) else +1. The grazing step-sign pre-checks (0x824f3550..0x824f37e0) are not built.
static func slope_normal(flag: int) -> Vector2:
	var mag := [Vector2(1, 0), Vector2(1, 1), Vector2(2, 1), Vector2(4, 1)][(flag >> 6) & 3] as Vector2
	var sx := 1.0 if (flag & 2) != 0 else -1.0
	var sy := -1.0 if ((flag & 2) != 0) != ((flag & 4) != 0) else 1.0
	return Vector2(sx * mag.x, sy * mag.y)

# The new step at a solid tile (ZERO = bounce dropped). Slope (PS3-snip0-3): mirror off the raw block normal, dropped on the back face; flat: one axis flips.
func _bounce(p: Vector2, step: Vector2) -> Vector2:
	var flag := _flag(p)
	if (flag & 0xc0) == 0:
		return Vector2(-step.x, step.y) if _flip_x(p, step) else Vector2(step.x, -step.y)
	var n := slope_normal(flag)
	if absf(step.angle_to(n)) <= PI * 0.5:
		return Vector2.ZERO
	return (step - 2.0 * step.dot(n) * n).normalized() * STEP

func _flag(q: Vector2) -> int:
	return hit.tile_px(int(q.x), int(q.y)) & 0xff if hit != null else 0

func _solid(q: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(q)

func _ready() -> void:
	z_index = 5
	_line = Line2D.new()
	_line.width = 1.0
	_line.default_color = LINE_COLOR
	for p in path:
		_line.add_point(p)
	add_child(_line)
	_dot = Node2D.new()
	_dot.visible = false
	add_child(_dot)
	if frames != null and frames.has_animation(BULLET_ANIM):
		var s := StepSprite.new()
		s.sprite_frames = frames
		s.material = bullet_material
		s.centered = false
		s.animation = BULLET_ANIM
		SpriteFlip.place(s, frames.get_meta("offsets")[BULLET_ANIM][0], false, 0.0)
		_dot.add_child(s)
	if not path.is_empty():
		_dot.position = path[0]

func release() -> void:   # Lerajie's fire frame: +0x179 = 1 -> state 3
	held = false
	_launching = true
	harmful = true
	_last = bullet_pos()
	_line.visible = false
	_dot.visible = true
	_turn_bullet()
	_start_trail()

# vt+0x5c (base 0x8249c260: +0x16d = 1), sent by Lerajie's 0x82487e28 on petrify and death: vt+0x14 0x824f2400 removes the shot while its
# state +0x1a0 <= 2 (held / tracing); a flying bullet (state 3) ignores it.
func stop() -> void:
	if held and not dead:
		dead = true
		harmful = false
		queue_free()

const MAX_AGE := 20.0           # vt+0x14 0x824f2400: age +0x174 += dt, > 20 s (0x820f8cdc) -> removed
var age := 0.0

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	age += dt
	if age > MAX_AGE:
		dead = true
		harmful = false
		queue_free()
		return
	if held:
		_phase += PULSE * dt
		_line.modulate.a = absf(sin(_phase))
		return
	_fly(dt)

## The release frame tests the first segment before any movement. Later
## frames integrate first. Reaching a corner arms a snap for the next update.
func _fly(dt: float) -> void:
	_last = _dot.position
	if not _launching:
		_dot.position += _velocity * dt
	_launching = false
	if _seg < path.size():
		var to: Vector2 = path[_seg]
		if _pending_corner:
			_dot.position = to
			_pending_corner = false
			_seg += 1
			_se(SE_RICOCHET, to)
			_spark(to)
			_turn_bullet()
		else:
			var dist: float = _dot.position.distance_to(to)
			var step: Vector2 = _velocity * dt
			if dist <= step.length():
				_pending_corner = true
				_velocity = step.normalized() * dist
	if _trail != null:
		_trail.feed(_dot.global_position)   # 0x82235518 every flight frame, the corner frames too
	if _seg >= path.size():
		dead = true
		harmful = false
		queue_free()

# 0x824f2450 state 2: the line trail (class 0x82235320) with the colours new 0xb0d0ffff, old 0xb0d0ff00; effect default layer. It frees itself once the shot is gone.
func _start_trail() -> void:
	if get_parent() == null:
		return
	_trail = LineTrail.new()
	_trail.setup(TRAIL_KEEP, TRAIL_FULL, Color8(0xb0, 0xd0, 0xff, 0xff), Color8(0xb0, 0xd0, 0xff, 0), DrawOrder.layer_depth(3, 14934.5))   # 0x824f2450: just behind the players
	_trail.owner_ref = weakref(self)
	get_parent().add_child.call_deferred(_trail)
	_trail.feed(_dot.global_position)

# vt+0x64(pi - atan2(dir.y, dir.x)) at the release and after every corner snap: the heading of the next segment.
func _turn_bullet() -> void:
	if _seg >= path.size():
		return
	var d: Vector2 = path[_seg] - _dot.position
	_velocity = d.normalized() * SPEED
	if d.length_squared() > 0.0:
		_dot.rotation = -(PI - atan2(d.y, d.x))

# p_com00 hit effect 0x8222d6d0 type 0 (anim 0x3f), state 5 (vt+0x38), random rotation frand(0, pi / 2), at the corner; plays once, frees itself.
func _spark(at: Vector2) -> void:
	var par := get_parent()
	if par == null:
		return
	var fx := FxSprite.spawn(par, 0x3f, at)
	if fx != null:
		fx.rotation = randf_range(0.0, PI * 0.5)

func _se(id: int, at: Vector2) -> void:
	sounds.append(id)
	if on_sound.is_valid():
		on_sound.call(id, at)
	else:
		SePlayer.enemy_play(self, id, at)

func bullet_pos() -> Vector2:
	return _dot.position if _dot != null else (path[0] if not path.is_empty() else position)

# 0x824f1fd0 registers a quad +-2 px wide swept along the bullet's step (it moves 33 px a frame): the boxes cover the segment from last frame.
func hit_rects() -> Array:
	if not harmful or dead:
		return []
	var out: Array = []
	var from := _last
	var to := bullet_pos()
	var n := maxi(1, int(ceil(from.distance_to(to) / 3.0)))
	for i in n + 1:
		out.append(Rect2(from.lerp(to, float(i) / float(n)) + BOX.position, BOX.size))
	return out
