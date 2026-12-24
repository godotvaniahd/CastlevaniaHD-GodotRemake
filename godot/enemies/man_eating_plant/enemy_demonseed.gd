# Man-eating Plant seeds: the same spawner / seed objects as Charlotte's Demonseed (spawner 0x824f9d60, docs/enemies/syoku.md "Shots"), owned by
# the enemy, so they hurt players through stage.bones (player_damage.gd reads harmful, dead, atk, flags, hit_rects()). Damage = owner ATK (CONFIRMED 2026-11-07: spawner +0x110 = 0x82533878(0, 0x16, owner, kind), owner +0xa8 for an enemy owner).
# Breakable by the player's attacks: the seed's hurt box (vt+0x80 / +0x84, 0x824fa588 -> 0x824fa478) makes any contact burst it (CharlotteDemonseed header).
class_name EnemyDemonseed extends CharlotteDemonseed

var atk := 0.0
## Demonseed children inherit blunt damage and the target bit from the spawner.
var flags: int = 0x40000049
var room_at: Callable = Callable()   # stage room id at a point (0x823c3150)
var room0 := -999                    # +0x15f: launch room (shot driver 0x82482128, first update)

# The contact check 0x82482ac0 treats a point in another room like a solid tile: the seed's tile-contact slot bursts it. The seed class has no timer, so the
# 10 s cull of the shared Charlotte class is off once a room callback is wired (read 2026-11-15).
func step(dt: float) -> void:
	if room_at.is_valid():
		cull = INF
	super(dt)
	if dead or not room_at.is_valid():
		return
	var r: int = room_at.call(position)
	if room0 == -999:
		room0 = r
	elif r != room0:
		_burst()

func hurt_rect() -> Rect2:
	return Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	_burst()
	return 0.0

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824fa588): the shot touched Alucard's guard region.
func on_guarded() -> void:
	take_player_hit(0.0, 0, Vector2.ZERO)

## The shot hurt a player (message 2, 0x824fa588): it bursts.
func on_player_hit() -> void:
	on_guarded()
