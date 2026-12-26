## What every enemy shot and every damaging enemy effect object has: the fields the damage walk (PlayerDamage), the player's attacks (CharacterAttack,
## `stage.bones`) and StageObjects read. A shot adds its own movement, its boxes (`hit_rects`) and, when the player can break it, `hurt_rect()` and
## `take_player_hit()` (rule 9). The numbers behind each shot are in its enemy's doc, section "Shots".
class_name EnemyProjectile extends Node2D

var atk := 0.0                              ## power of a hit
var harmful := true                         ## its boxes count now
var dead := false                           ## finished: nobody may read it any more
var vel := Vector2.ZERO                     ## px / s
var is_solid: Callable = Callable()         ## (point) -> bool: the stage's tile test, set by StageObjects

## Its attack boxes this frame, in the space of its parent.
func hit_rects() -> Array:
	return []
