# DLL shot (type 0xb, id 0x65) = `dllshotRegionHuman` (base 0x83880000, descriptor 0x838919c0; docs/enemies/DLL_Region.md "Shots"): a corpse a broken shell region drops.
# p_region.opd anim 0 `a_dwalk` (frames 104..111, boxes (-8, -14, 16 x 32) ...). Falls with gravity 588.01 px/s^2 (cap 300), walks at 30 px/s along its facing, lands,
# a wall tile contact (0x83892120: contact normal x > 0.9 or < -0.9, y < 0.1) kills it, it never turns around; any hit that carries attack flags (the slot vt+0x3c, `& 0x10` or `& 7`) sets the death state:
# a fade of 0.5 s with two puff records and SE 0x38, then removed.
# Rule 9: BREAKABLE YES (INFERRED slot meaning: vt+0x3c receives the attacker's flag struct, the only evidence): hurt_rect + take_player_hit.
# Pass 3 (2026-11-13): SE 0x128 on the first landing; death state: alpha = 255 - 510 t (0.5 s) and every 0.2 s (the first at once) 2 p_com00 anim 0 puffs at +-12 / -24..0 + SE 0x38.
# Two parts (Init 0x83891ab8): the walker (anim 0, hidden until the first landing) and a still frame (rand % 3 + 0x39) x 2 = 114 / 116 / 118 for the fall;
# struck in the air it shows the next frame (115 / 117 / 119, x speed 0), struck as walker frame 113 (x speed x -0.5). The walker stands on frames 104 / 108.
# Foot point = 8 px ahead, 16 px down (shell offset); the floor probe 4 px deeper: a rise of more than 12 px ahead or a wall ends it (rewritten 2026-12-27).
# A corpse OUTLIVES the boss (CONFIRMED 2026-11-13): its Update reads no owner pointer, and the host shot shell (0x8248faf8 / 0x82490cf0) uses the owner handle
# only for the base point, the hit credit and child spawns; it dies only by an attack or a wall contact (+0xa4 / +0xa8 are the contact normal, DLC_ENEMIES.md shell tile test; fix 2026-11-28: it used to turn around and walk forever).
class_name DllShotRegionHuman extends DllShotBase
const DIR := "res://assets/enemies_dlc/04/dll_region/region"
const GRAVITY := 588.01
const FALL_CAP := 300.0
const WALK := 30.0
const FADE := 0.5
const COM_DIR := "res://assets/fx/common/com00"
const SLOPE_K := 0.7
const FOOT := Vector2(8.0, 16.0)   # vt+0xb8 of the Init
const PROBE_DY := 4.0              # ctor +0x88
const POSES := [114, 116, 118]
const POSE_HIT := 113

var atk := 0.0
var flags := 0x40000042
var state := 0                 # 0 alive, 2 dying (fade)
var dir := 1.0
var vel := Vector2.ZERO
var fade_t := 0.0
var on_floor := false
var walk_k := 1.0              # +0x328: 0.7 after a contact with a slope cell, 1 after any other
var landed := false
var puff_t := 0.0
var puffs := 0          # puff records spawned (tests read it)
var is_solid: Callable = Callable()
var room_at: Callable = Callable()
var on_se: Callable = Callable()
var home_room := 0
var owner_ref: WeakRef = null
var pose_f := 114              # the still frame (part +0x268)
var pose: Sprite2D = null
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames

# spec: {pos, power, flags, coin}
static func make(spec: Dictionary) -> DllShotRegionHuman:
	var s := DllShotRegionHuman.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x40000042))
	s.dir = -1.0 if int(spec.get("coin", 0)) != 0 else 1.0
	s.vel = Vector2(s.dir * WALK, 0.0)
	s.pose_f = POSES[randi() % 3]
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotRegionHuman:
	var s := make(rec)
	if "is_solid" in e:
		s.is_solid = e.is_solid
	if "room_at" in e:
		s.room_at = e.room_at
		if s.room_at.is_valid():
			s.home_room = s.room_at.call(e.position)
	if "on_se" in e:
		s.on_se = e.on_se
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
	_sf = OpdLoader.load_object(DIR)
	_sf.set_animation_loop("a000", true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	spr.play("a000")
	spr.visible = false
	pose = Sprite2D.new()
	pose.centered = false
	pose.material = spr.material
	add_child(pose)
	_show_pose(pose_f)
	_place()

func _show_pose(f: int) -> void:
	pose_f = f
	var fr: Dictionary = _sf.get_meta("frames")[f]
	pose.texture = OpdLoader.held(DIR + "/" + fr.png)
	pose.flip_h = dir > 0.0
	pose.position = Vector2(-float(fr.ox) - float(fr.w) if dir > 0.0 else float(fr.ox), float(fr.oy))
	pose.visible = true
	spr.visible = false

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], dir > 0.0, 0.0)   # the art faces left

## The death fade leaves the sprite present after contact has ended.
func net_contact_vars() -> Dictionary:
	return {"harmful": harmful, "state": state, "dir": dir}

func box_local() -> Rect2:
	_build()
	var bs: Array = HitCheck.frame_boxes(_sf, "a000", spr.frame) if spr.visible else _sf.get_meta("frames")[pose_f].boxes
	if bs.is_empty():
		return Rect2()
	return Rect2(SpriteFlip.mirror_x(float(bs[0].x), float(bs[0].w), dir > 0.0, 0.0), bs[0].y, bs[0].w, bs[0].h)

func hit_rects() -> Array:
	if dead or not harmful or state != 0:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

func hurt_rect() -> Rect2:   # rule 9
	return box_rect()

func take_player_hit(_power: float, hit_flags: int, _from: Vector2, _kick := false) -> float:
	if state == 0 and ((hit_flags & 0x10) != 0 or (hit_flags & 7) != 0):
		_die()
	return 0.0

func _die() -> void:   # state 2 of 0x83891d40
	if state != 0:
		return
	_build()
	state = 2
	harmful = false
	puff_t = 0.0
	if spr.visible:
		vel = Vector2(vel.x * -0.5, 0.0)
		position.y -= PROBE_DY
		_show_pose(POSE_HIT)
	else:
		vel.x = 0.0
		_show_pose(pose_f + 1)

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

func _push(p: Vector2) -> float:   # floor probe 0x823c2d80: 0 = nothing, else the way up to the surface
	if not _solid(p):
		return 0.0
	var k := 1
	while k < 40 and _solid(p - Vector2(0.0, k)):
		k += 1
	return -float(k - 1) - fposmod(p.y, 1.0) if k > 1 or fposmod(p.y, 1.0) > 0.0 else -0.01

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	position += vel * dt   # AT-P3-3: base tick 0x824823a0 first (old v), then the DLL update
	if state == 2:
		fade_t += dt
		pose.modulate.a = clampf(1.0 - fade_t / FADE, 0.0, 1.0)   # 255 - 510 t
		puff_t -= dt
		if puff_t <= 0.0 and fade_t < FADE:   # every 0.2 s, the first at once: 2 effect records + SE 0x38
			puff_t = 0.2
			for i in 2:
				_puff(position + Vector2(randf_range(-12.0, 12.0), randf_range(-24.0, 0.0)))
			if on_se.is_valid():
				on_se.call(0x38, position)
		if fade_t >= FADE:
			dead = true
			queue_free()
		return
	if spr.visible:
		var f := int(_sf.get_meta("steps")["a000"][spr.frame]) if _sf.has_meta("steps") else 104 + spr.frame
		vel.x = 0.0 if f == 104 or f == 108 else dir * WALK * walk_k
	var foot := position + Vector2(dir * FOOT.x, FOOT.y)
	var slope := hit != null and (hit.tile_px(int(foot.x), int(foot.y)) & 0xc0) != 0   # +0x228
	if hit != null and _shell_tile_hit(foot):
		walk_k = SLOPE_K if slope else 1.0
	if on_floor:   # state 1
		var push := _push(foot + Vector2(0.0, PROBE_DY))
		if push == 0.0:
			on_floor = false
		elif push < -16.0:   # a rise ahead
			_die()
			return
		else:
			position.y += PROBE_DY + push
			vel.y = 0.0
	else:
		if vel.y < FALL_CAP:
			vel.y += GRAVITY * dt
		if _solid(foot):   # tile contact 0x83892120
			var n := host_normal(foot, vel)
			if not slope and absf(n.x) > 0.9 and n.y < 0.1:   # a slope never counts as a wall
				_die()
				return
			on_floor = true
			landed = true
			if on_se.is_valid():   # at every landing
				on_se.call(0x128, position)
			if not spr.visible:
				spr.visible = true
				pose.visible = false
	if room_at.is_valid() and room_at.call(position) != home_room:   # the room edge kills it
		_die()

func _puff(at: Vector2) -> void:   # 100-byte effect record type 0, kind 0, blend 1: p_com00 anim 0, palette 0
	puffs += 1
	var host := get_parent()
	if host == null:
		return
	DllPuff.record(host, 0, 0, at, 0, DrawOrder.SHOT)   # blend 1 = additive; an enemy-script node: the co-op world source streams it

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED vt+0x3c 0x838922d0): the shot touched Alucard's guard region.
func on_guarded() -> void:   # the other region has 0x10: state 2 (death)
	_die()
