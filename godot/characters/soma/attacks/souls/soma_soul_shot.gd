# Soma's Skeleton soul bone (dispatcher 0x82488ae8 case 0x17 -> 0x8248bbe0 -> the enemy bone class 0x8249dc40, roadmap M1/13).
# Same class as the enemy bone (EnemyBone: bounce, fade, harmless after the first bounce). Player-owner init 0x8249dd88 (CONFIRMED):
# tier = 2 when type (level - 1) == 8, 1 when type > 4, else 0; frame 0x11 + tier; vx = sign * (60 + 5*tier),
# vy = -2 * (80 + 9.8 + 20*tier); the gravity term 0x8249dfd0 reads +0x188 = tier (EnemyBone.type here).
# Damage set by the caller (SomaSouls.soul_damage, 0x82533878 category 0 id 0x17). Enemy hit (CONFIRMED 2026-10-23): attacker callback vt+0x30 0x8249e568 -> 0x82484918 -> vt+0x80 = empty stub, so the
# bone flies on through enemies; the same enemy is hit again after o2e 25/59.94 = 0.417 s (target re-hit list, soma_soul_attack.gd).
class_name SomaSoulShot extends EnemyBone

# `power` (= atk, the soul damage) is inherited from EnemyBone since fae3837f (its deflect power +0x110); setup_soul() sets it.

static func tier_for(type: int) -> int:
	if type == 8:
		return 2
	return 1 if type > 4 else 0

static func launch_vel(facing: int, tier := 0) -> Vector2:
	return Vector2((60.0 + 5.0 * tier) * (-1.0 if facing < 0 else 1.0), -2.0 * (80.0 + 9.8 + 20.0 * tier))

## SO-P6-2: the bone ctor writes shell +0x15e = 1: a tile contact counts only after the forward room trace (ShotTilePrecheck); `pre_hit` is set by the soul host.
var pre_hit: StageHit = null
var launch_room := -1
var _pre_wrapped := false

func _physics_process(dt: float) -> void:
	if not _pre_wrapped and pre_hit != null and is_solid.is_valid():
		_pre_wrapped = true
		launch_room = pre_hit.room_px(position)   # shell first update 0x82482128
		var base: Callable = is_solid
		is_solid = func(p: Vector2) -> bool: return bool(base.call(p)) and ShotTilePrecheck.passes(pre_hit, p, vel, launch_room)
	super(dt)

## Both Soma and the skeleton form throw this bone. Only Survival adds
## the target bit so another player can burst it.
func set_bone_contact(in_survival: bool) -> void:
	var record: Dictionary = SomaSouls.row(SomaSouls.STARTING_BULLET)
	flags = CharacterSpells.set_shot_contact(self, int(record.o12), int(record.o10), 8 if in_survival else 0)

func setup_soul(level: int, p_facing: int, dmg: float) -> void:
	set_bone_contact(StageSession.survival())
	type = tier_for(level - 1)
	facing = p_facing
	vel = launch_vel(p_facing, type)
	power = dmg
	atk = dmg

# OPD boxes of frames 0x11..0x13 (skeleton.md, SO-P5-7): two boxes per tier, mirrored in x when the part is flipped (thrown right, flip 2).
const TIER_BOXES := [
	[Rect2(-6, -2, 4, 4), Rect2(2, -2, 4, 4)],
	[Rect2(-9, -3, 6, 6), Rect2(3, -3, 6, 6)],
	[Rect2(-15, -5, 12, 12), Rect2(5, -5, 12, 12)],
]

# vt+0x78 0x8249ea50: the frame boxes as quads, mirrored by the flip (vt+0x84), corners turned by the drawn angle about the position.
func shapes() -> Array:
	var out := []
	for b in TIER_BOXES[type]:
		var r: Rect2 = b
		if facing > 0:
			r = Rect2(-(r.position.x + r.size.x), r.position.y, r.size.x, r.size.y)
		var pts := PackedVector2Array()
		for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			pts.append(position + (c as Vector2).rotated(angle))
		out.append(HitQuad.new(pts))
	return out

func hit_rects() -> Array:
	if not harmful or dead:
		return []
	return shapes()

func rect() -> Rect2:
	var qs := shapes()
	return (qs[0] as HitQuad).bounds().merge((qs[1] as HitQuad).bounds())

func remove() -> void:
	_remove()
