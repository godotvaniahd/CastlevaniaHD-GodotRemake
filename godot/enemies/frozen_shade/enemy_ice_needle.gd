# Frozen Shade ice needles: the same spawner / needle objects as Charlotte's Ice Needle (0x824cfba0, docs/enemies/oferia.md "Ice needles"), owned by the
# enemy, so they hurt players through stage.bones (player_damage.gd reads harmful, dead, atk, flags, hit_rects()). The spawner supplies ATK. Loading a needle applies the Frozen Shade soul row.
class_name EnemyIceNeedle extends CharlotteIceNeedle

var atk := 0.0
var flags: int:   # the needles carry the target bit 8 (0x824cff68), the spawner does not (SHOT_FLAGS.md)
	get: return 0x40000002 if spawner else 0x4000028a
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_SOUL, 40)

# Ring centre: the needle ctor 0x824cfe48 stores the spawn point (+0x168) and the owner offset (+0x170, 0 from the shade); 0x824d01c8 moves the
# centre to the owner's point + offset only when the owner is a player (handle flag bit 1). An enemy's needles circle the spawn point.
func _centre() -> Vector2:
	return centre

# Rule 9: breakable. The needle's load slot 0x824cff68 (vt+0x08, run after the spawner copied its flags into the needle) sets
# +0xb0 = 0x82533088(0, 0x28, ..) | 8, the target bit, so a player's attack hits it and it shatters as on any hit (0x824d0ce0).
func hurt_rect() -> Rect2:
	var r := hit_rects()
	return r[0] if not r.is_empty() else Rect2(Vector2(-1e9, -1e9), Vector2.ZERO)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if not spawner:
		_shatter()
	return 0.0

# A needle that hurts a player shatters (CONFIRMED: the shot's hit handler on_hit -> 0x824d0ce0, same as on any hit); player_damage.gd calls this after the hit.
func on_player_hit() -> void:
	if not spawner:
		_shatter()

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824d0ce0): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
