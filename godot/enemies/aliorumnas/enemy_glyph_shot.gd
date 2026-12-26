# Aliorumnas glyph shots: the same objects as Shanoa's Ignis / Grando / Fulgur (0x824dd590 / 0x824d3e10 / 0x824fe520, SHANOA.md 3a),
# owned by the enemy (docs/enemies/maze.md "Cast"), so they hurt players through stage.bones (player_damage.gd reads harmful, dead, atk,
# flags, hit_rects()). The glyph load replaces the spawn flags. Damage = owner ATK.
# Fulgur's target search (0x82533fa0 with an enemy owner) picks among the players.
class_name EnemyGlyphShot extends ShanoaGlyphShot

## Ignis, Grando, Fulgur and Nova Skeleton's Nitesco. Only Grando is strong and breakable.
const GLYPH_FLAGS: Array[int] = [0x40000102, 0x4002020a, 0x40000402, 0x40000902]

var atk: float = 0.0
var flags: int:
	get: return GLYPH_FLAGS[kind]
var player_rehit: float:
	get: return EnemyProjectile.row_rehit(ItemDef.KIND_GLYPH, kind)
var harmful := true

# Rule 9: only Grando is breakable. Its init 0x824d4070 sets the hit flags +0xb0 = 0x82533088(3, 1, ..) | 8 (the target bit), so a
# player's attack hits it and its after-hit slot 0x824d5e10 shatters it (state 3); Ignis (0x824dd6f8) and Fulgur (0x824fe740) set no 8.
func hurt_rect() -> Rect2:
	var r := hit_rects() if kind == 1 else []
	return r[0] if not r.is_empty() else Rect2(Vector2(-1e9, -1e9), Vector2.ZERO)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	if kind == 1:
		on_hit(null)
	return 0.0

# Nitesco init 0x8250c350: the beam length is 60 + 7.5 x type, but a non-player owner (owner object flag bit 1 clear) uses 0x821c4464 = 100 instead.
func _beam_len() -> float:
	return 100.0

func _target_ok(e: Node2D) -> bool:
	return e != null and is_instance_valid(e)

# The players have no enemy fields (removed, hurt_boxes): the search meets their body region.
func _search_boxes(e: Node2D) -> Array:
	return [e.body_rect()] if e.has_method("body_rect") else [Rect2(e.position + Vector2(-4, -39), Vector2(8, 39))]

func _dying(e: Node2D) -> bool:
	return e.get("dead") == true

func _target_point(e: Node2D) -> Vector2:
	return e.position + Vector2(0, -24)   # player body centre (INFERRED)

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED Grando 0x824d5e10 / Ignis 0x824de518; Fulgur: empty slot): the shot touched Alucard's guard region.
func on_guarded() -> void:
	if kind == 0 or kind == 1:
		on_hit(null)

## The shot hurt a player (message 2, 0x824de398 / 0x824d7780): Ignis ends, Grando shatters; Fulgur and Nitesco have empty slots.
func on_player_hit() -> void:
	on_guarded()
