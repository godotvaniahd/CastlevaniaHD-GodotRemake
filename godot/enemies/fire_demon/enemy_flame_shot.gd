# Fire Demon fireball: the same object as Charlotte's Flame Shot (0x824ca6a0, Fire Demon soul skill 0x27; CHARLOTTE.md "Flame Shot",
# docs/enemies/frdm.md "Fireball"), owned by the enemy, so it hurts players through stage.bones (player_damage.gd reads harmful, dead,
# atk, flags, hit_rects()). Power = owner ATK (0x82533878 enemy owner). The demon creates it held (state 0x824cafb8 with +0x16b set:
# hidden, no hit, not moving) and launches it 0.5 s later; Godot creates the node at the launch with the stored spawn point.
# Breakable (rule 9): no. Its box (0x824cadb0, fly state only) carries +0xb0 = 0x82533088(0, 0x27, ..), the attack-info builder that never
# sets bit 8 (SHOT_FLAGS.md), and no Flame Shot routine ORs it in; a player attack cannot hit it. A player hurt-box contact ends it
# (vt+0x80 0x824cad10, the same handler as a guard contact): on_player_hit.
class_name EnemyFlameShot extends CharlotteFlameShot

var atk := 0.0
## The Fire Demon soul row supplies fire damage and strong knockback.
var flags: int = 0x40020102
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_SOUL, 39)

static func launch(at: Vector2, d: int, p_atk: float) -> EnemyFlameShot:
	var f := EnemyFlameShot.new()
	f.dir = -1 if d < 0 else 1
	f.heading = Vector2(f.dir, 0.0)
	f.position = at
	f.atk = p_atk
	f.power = p_atk
	f.z_index = DrawOrder.FRONT   # layer 5 (0x824ca6a0)
	return f

func on_player_hit() -> void:   # player_damage.gd: it hit a player
	_end()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824cad08): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
