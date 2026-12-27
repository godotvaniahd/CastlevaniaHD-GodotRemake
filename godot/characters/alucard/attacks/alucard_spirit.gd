# Summon Spirit (dark magic 1, global id 1852): the homing spirit Alucard's B cast pushes (roadmap M2/06, CHARACTERS.md "Alucard spells").
# Path (CONFIRMED, default.xex title update): DLL cast push (category 4) -> host 0x824881c8 table 0x821df3a0 (DLL 4 -> factory 2)
# -> factory 0x82487ef8 case 2 = 0x824886c0 -> id 1: alloc 0x1c4, ctor 0x82547580 (vtable 0x821f02c0, sprite data/opd/skill/uy/p_uy00.opd).
# - ctor: position = cast point + (0, -60) (0x821f89a0); velocity (120 * s, 0) (0x821c3110, s = -1 for facing flag != 0 = left, CONFIRMED 0x82547580);
#   life +0x174 = type * 0.125 + 2.0 s; steer factor +0x17c = 0.1; wander point +0x194 = cast point + (+-rand[128, 256), -rand[128, 256))
#   (0x825c0958; the x sign: rand(-10, 10) = -10..9, < 1 -> left (55 %), AL-I-10, CONFIRMED 0x82547580; y sign: INFERRED from the registers).
# - Update vt+0x14 0x82547bd0: life -= dt, < 0 -> removed. Velocity = 0x82534650(0.1, pos, aim, vel): normalize(lerp(dir(vel), dir(aim - pos), 0.1))
#   * |vel| (vmx128 listing: speed kept, k clamped to 0..1), once per update. Aim = the locked target's point, else the wander point.
# - Target vt+0x68 0x82547dd8: while none is locked, 0x82534460 takes the first hit of the box search 0x82533fa0(owner, -, pos, 320): squares of
#   16, 32 .. 320 px around the spirit (so the nearest by ring); a locked target is kept until it is gone. Box search size read as a half-size: INFERRED.
# - Damage: 0x82534a18 base (category 2) -> 0x82533878: d = o1c + (o1e - o1c) * 0.125 * type * mastery, then d + (d/64 + 0.25) * INT;
#   re-hit 0x82533c60 = rec+0x28 (o28 30) / 59.94 = 0.5 s. Hit response (CONFIRMED 2026-10-25): after-hit base 0x82534be0 removes it (vt+0x90) only on a partner region with flag 0x10; enemy boxes (0x82245af8) carry 0x40000008 / 9 / 1 only, so it flies through enemies.
# - The trail: spark emitter 0x825490d8 (AlucardSpiritTrail, CONFIRMED); the ribbon 0x82548090 is not drawn (CHARACTERS.md "Alucard spells").
class_name AlucardSpirit extends Node2D
const SPRITE := "res://assets/fx/skill/uy/uy00"
const SPEED := 120.0
const RISE := 60.0
const STEER := 0.1
const LIFE := 2.0
const LIFE_PER_TYPE := 0.125
const SEARCH := 320.0
const SEARCH_STEP := 16.0
const WANDER_MIN := 128.0
const WANDER_MAX := 256.0

var vel := Vector2.ZERO
var life := LIFE
var power := 0.0
var dead := false
var target: Node2D = null
var wander := Vector2.ZERO
var silent := false                   # Tetra Spirit: only the first of the four plays the cast sound (+0x180)
var is_solid := Callable()            # StageHit.point (it flies through walls; only their effect shows)
var targets: Callable = Callable()   # -> Array of enemies (CharacterSpells._targets)
var spr := StepSprite.new()

var cast_point := Vector2.ZERO   # the ripple sits at the spawn point = cast_point + (0, -RISE) (`0x82548090(+0x18c, 30, 0xffffffff, 0, 0, 16, 15)`, PS3-summon-1)

func setup_spell(type: int, facing: int, dmg: float, cast_pt: Vector2) -> void:
	cast_point = cast_pt
	position = cast_point + Vector2(0.0, -RISE)
	vel = Vector2(SPEED * (-1.0 if facing < 0 else 1.0), 0.0)
	life = type * LIFE_PER_TYPE + LIFE
	power = dmg
	wander = cast_point + Vector2(randf_range(WANDER_MIN, WANDER_MAX) * (-1.0 if randi_range(-10, 9) < 1 else 1.0), -randf_range(WANDER_MIN, WANDER_MAX))

func _ready() -> void:
	z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 30000 (0x82547a70)
	call_deferred("_start_ripple")   # AL-R1: the start ripple at the spawn point (stays there while the spirit flies off)
	if not silent:
		Player.attack_se(self, 0x183, position)   # Start 0x82547a70: SE_PL_SOUL
	if ResourceLoader.exists(SPRITE + "/object.json") or FileAccess.file_exists(SPRITE + "/object.json"):
		spr.sprite_frames = OpdLoader.load_object(SPRITE)
		spr.material = OpdLoader.make_material(SPRITE)
		spr.centered = false
		add_child(spr)
		spr.frame_changed.connect(_place)
		spr.play("a000")
		_place()
	var tr := AlucardSpiritTrail.new()
	tr.spirit = self
	get_parent().add_child.call_deferred(tr)

func _place() -> void:
	var o: Vector2 = spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame]
	SpriteFlip.place(spr, o, vel.x < 0.0)

## The steer aim (0x82547bd0 reads the target's +0xf37c / +0xf380 = the enemy aim point, shared with Charlotte's Energy Flow).
static func _aim_point(e: Node2D) -> Vector2:
	return EnemyAimPoint.of(e)

## The target search (0x82533fa0) is a region query, not the aim point: the hurt-box centre is the stand-in for its overlap test.
static func _box_centre(e: Node2D) -> Vector2:
	if e.has_method("hurt_boxes"):
		var bs: Array = e.hurt_boxes()
		if not bs.is_empty():
			return (bs[0] as Rect2).get_center()
	return e.position

static func _alive(e) -> bool:
	return is_instance_valid(e) and not e.removed and e.visible and e.hp > 0.0

# 0x82533fa0 + 0x82534460: square rings of 16 px steps up to 320, first enemy inside wins.
func find_target() -> Node2D:
	if not targets.is_valid():
		return null
	var best: Node2D = null
	var best_ring := INF
	for e in targets.call():
		if not _alive(e):
			continue
		var d := _box_centre(e) - position
		var ring := ceilf(maxf(absf(d.x), absf(d.y)) / SEARCH_STEP) * SEARCH_STEP
		if ring <= SEARCH and ring < best_ring:
			best = e
			best_ring = ring
	return best

static func steer(v: Vector2, pos: Vector2, aim: Vector2, k: float) -> Vector2:   # 0x82534650
	var spd := v.length()
	var to := (aim - pos).normalized()
	var r := v.normalized().lerp(to, clampf(k, 0.0, 1.0))
	return r.normalized() * spd if r.length() > 0.0 else v

func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	life -= dt
	if life < 0.0:
		dead = true
		queue_free()
		return
	if target != null and not _alive(target):
		target = null
	if target == null:
		target = find_target()
	vel = steer(vel, position, _aim_point(target) if target != null else wander, STEER)
	position += vel * dt
	ShotTileHit.through(self, is_solid, position)

## CC-AL-2 (0x821f02c0 +0x94 0x82548078): a flag-8 contact (enemy or candle) drops the locked target; the next update searches again, the spirit flies on.
func on_hit(_e: Node2D) -> void:
	target = null

func hit_rects() -> Array:
	if dead:
		return []
	if spr.sprite_frames != null:
		var out := []
		for b in HitCheck.frame_boxes(spr.sprite_frames, spr.animation, spr.frame):
			out.append(SpriteFlip.box(b, position, vel.x < 0.0))
		if not out.is_empty():
			return out
	return [Rect2(position - Vector2(8, 8), Vector2(16, 16))]   # uy00 frames 8..9 box (frames 10..11: 24 px)

func _start_ripple() -> void:
	if not is_inside_tree() or get_parent() == null:
		return
	var r := AlucardRipple.new()
	r.setup_ripple(cast_point + Vector2(0.0, -RISE), 30.0, 0xffffffff, false, false, 15)
	get_parent().add_child(r)
