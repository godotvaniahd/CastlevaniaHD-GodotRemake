# Moldy Corpse spore: the same burst object as Charlotte's Poison Spores (0x824dac28, docs/enemies/matan0.md "Spores"), owned by the enemy,
# so it hurts players through stage.bones (player_damage.gd reads harmful, dead, atk, flags, hit_rects()).
# Damage = owner ATK (0x82533878(8, 0xf, owner) returns +0xa8 for an enemy owner); flags 0x82533088(8, 0xf): poison (below).
class_name EnemyMoldSpore extends CharlottePoisonSpores

var atk := 0.0
var flags := 0x40004002   # no target bit 8 (SHOT_FLAGS.md); 0x4000 = poison: 0x82533088(8, 0xf) maps the Poison Spores row mask o0c 0x400 (decompile 0x82533088 tail; SHOT_FLAGS.md row said plain 0x40000001)
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 15)

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824dc360): the shot touched Alucard's guard region.
## AL-P3-2 (shield.md "Route order"): the velocity the guard route leaves: knock x unit(vel) while knock > 0 and vel != 0, else reversed.
static func guard_velocity(vel: Vector2, knock: float) -> Vector2:
	if knock > 0.0 and vel != Vector2.ZERO:
		return vel.normalized() * knock
	return -vel

func on_guarded(knock := 0.0) -> void:   # vt+0x84 0x824dc360: new velocity, hit off
	vel = guard_velocity(vel, knock)
	on_hit(null)

func on_guarded_second() -> void:
	on_guarded(0.0)
