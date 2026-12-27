## What every enemy shot and every damaging enemy effect object has: the fields the damage walk (PlayerDamage), the player's attacks (CharacterAttack,
## `stage.bones`) and StageObjects read. A shot adds its own movement, its boxes (`hit_rects`) and, when the player can break it, `hurt_rect()` and
## `take_player_hit()` (rule 9). The numbers behind each shot are in its enemy's doc, section "Shots".
class_name EnemyProjectile extends Node2D

var atk := 0.0                              ## power of a hit
var harmful := true                         ## its boxes count now
var dead := false                           ## finished: nobody may read it any more
var vel := Vector2.ZERO                     ## px / s
var is_solid: Callable = Callable()         ## (point) -> bool: the stage's tile test, set by StageObjects

const REHIT_COL := {ItemDef.KIND_SUBWEAPON: "o14", ItemDef.KIND_SOUL: "o2e", ItemDef.KIND_LEARNING: "o28", ItemDef.KIND_GLYPH: "o28"}

## `player_rehit` of a shot whose class takes it from its attack row: the time a hit leaves in the victim's list (PlayerDamage). Without it a shot leaves 1.0 s.
static func row_rehit(kind: int, row: int) -> float:
	var t := ItemCatalog.table(kind)
	return float(t[row].get(REHIT_COL[kind], 0)) * TargetRehit.FRAME_S if row < t.size() else PlayerDamage.REHIT

## The vertical push-out of a contact: the y offset that lifts the point `p` out of the floor (moving down) or lowers it out of the ceiling (moving up);
## 0 without vertical speed or when it is 16 px or more.
static func push_out(stage: StageHit, p: Vector2, vy: float) -> float:
	if stage == null or absf(vy) <= 1e-5:
		return 0.0
	var x := int(floor(p.x))
	var y := int(floor(p.y))
	var depth := float(stage.floor_ofs(x, y, false, true) if vy > 0.0 else stage.ceil_ofs(x, y, true))
	return depth if absf(depth) < 16.0 else 0.0

## Its attack boxes this frame, in the space of its parent.
func hit_rects() -> Array:
	return []
