# Harpy feathers: the same blade object as Charlotte's Featherblades (0x824d6d88, vtable 0x821ec2e8; CHARLOTTE.md "Featherblades",
# docs/enemies/harpy.md "Feathers"), made by the Harpy's vt+0x6c with n = 3, index i, owner flag 0 (enemy). Owned by the enemy, so it hurts
# players through stage.bones (harmful, dead, atk, flags, hit_rects()). Power = owner ATK (CONFIRMED: 0x82533878 returns +0xa8 for an enemy owner, whatever the row).
class_name EnemyFeatherblade extends CharlotteFeatherblades

var atk := 0.0
## Featherblades use the Harpy soul row for piercing damage.
var flags: int = 0x40000082
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_SOUL, 32)

func on_player_hit() -> void:   # 0x824d77e0 via the hit handler 0x824d7780: hit off, fade
	on_hit(null)

static func make(at: Vector2, base: float, i: int, n: int, d: float, p_atk: float) -> EnemyFeatherblade:
	var b := EnemyFeatherblade.new()
	b.dir = -1 if d < 0.0 else 1
	b.position = at
	var a := CharlotteFeatherblades.angle_of(base, i, n)
	b.heading = Vector2(cos(a), sin(a))
	b.atk = p_atk
	b.power = p_atk
	b.z_index = DrawOrder.FRONT   # layer 5 (0x824d6f60)
	if i == 0 and n % 2 == 1:
		SePlayer.play(SE, at)   # 0x3e SE_EN_HARPIE_AURABIRD for the middle blade
	return b

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824d77e0): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
