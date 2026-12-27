# The Witch's orb: the same object as Charlotte's Energy Flow (0x82507830(8, 0x14), docs/enemies/majo.md, CHARLOTTE.md 3c), owned by the
# enemy, so it homes on players and hurts them through stage.bones (player_damage.gd reads harmful, dead, atk, flags, hit_rects()).
# Damage = owner ATK (CONFIRMED: 0x82533878 returns +0xa8 for an enemy owner, whatever the row).
class_name EnemyEnergyFlow extends CharlotteEnergyFlow

var atk := 0.0
## Energy Flow carries the light element without the target bit.
var flags: int = 0x40000802
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 20)

static func make_enemy(facing: int, power: float, cast_point: Vector2, targets_cb: Callable) -> EnemyEnergyFlow:
	var e := EnemyEnergyFlow.new()
	e.dir = -1 if facing < 0 else 1
	e.power = power
	e.atk = power
	e.position = cast_point
	e.targets = targets_cb
	e.z_index = DrawOrder.FRONT   # 0x82507e80: layer 5, depth 25000
	return e

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED +0x90 0x82508500): the shot touched Alucard's guard region.
func on_guarded() -> void:   # +0x198 = 2: removed on the next update
	harmful = false
	dead = true
