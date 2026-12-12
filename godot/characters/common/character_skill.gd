## A character's RB personal skill that can own the player for a while (Alucard's Mist form). Player calls update() first every frame
## and skips its own movement while it returns true; PlayerDamage refuses hits while invulnerable(). ARCHITECTURE.md "CharacterSkill".
class_name CharacterSkill extends Node

## The player this skill drives (set by the subclass setup).
var player: Player

## One frame of the skill: true = the skill moved the player this frame (Player skips its own update).
func update(dt: float) -> bool:
	return _skill_update(dt)

## A reaction still owns the frame after its movement and exit checks. Magnes can interrupt it here.
func after_hurt_update() -> void:
	pass

## The skill runs (its state owns the player).
func busy() -> bool:
	return false

## Hits are refused while this is true.
func invulnerable() -> bool:
	return false

## The skill takes the player's steering input (walk, jump, crouch, back-dash) without owning the frame: the player's own physics keep running.
func rooted() -> bool:
	return false

## The skill's state uses the low body rect (Richter's Sliding Kick 0x28: vt+0x290 0x83371590 returns the low rect for state 0x28, characters/richter.md 3).
func low_posture() -> bool:
	return false

## Body anim (the character's OPD anim name) the player plays while the skill is active, "" = the player picks its own.
func pose() -> String:
	return ""

## Share of the damage taken that the skill absorbs (0 = none, 0.5 = half).
func damage_factor() -> float:
	return 0.0

## A hit of this type throws the player into the hurt state although the skill absorbs damage (only asked while damage_factor() > 0).
func flinches(_hit_type: int) -> bool:
	return true

## A hit was absorbed while damage_factor() > 0 (no hurt state): the skill pushes / holds the player as its state does (Belmont Guard: knock-back types 5 / 6 / 9 / 10).
func on_guarded_hit(_hit_type: int) -> void:
	pass

## An enemy shot that reaches the player while the skill runs is eaten (true = no damage, PlayerDamage skips it): Charlotte's Bound Spells.
func absorbs(_shot: Node) -> bool:
	return false

## Virtual: the skill's frame (input, state, movement). Return true while the skill owns the frame.
func _skill_update(_dt: float) -> bool:
	return false
