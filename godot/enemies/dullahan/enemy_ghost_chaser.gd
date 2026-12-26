# Dullahan ghost head: the same object as Charlotte's Ghost Chaser (vtable 0x821ec108, CHARLOTTE.md "Ghost Chaser", docs/enemies/dula00.md),
# made by the Dullahan's driver 0x82301d60 through 0x824d1708(0, 0x33, owner, point, facing left, 0, 0) when its head spits (head state 0xe).
# Owned by the enemy, so it hurts players through stage.bones (player_damage.gd reads harmful, dead, atk, flags, hit_rects()) and steers at
# players. The exe call adds no cast offset (Charlotte's wrapper 0x8248d3a0 adds (25 dir, 0)): it starts at the spit point.
# Power = owner ATK and flags 0x40023001 (CONFIRMED 2026-11-22: exe 0x40023002 = soulset row 51: element 0x1000 + curse 0x2000 + 0x20000;
# 0x20000 on an enemy-side hit = strong knock-back, resolver 0x8244c6f8; PLAYER_AILMENTS.md 3b, AIL-5). Not breakable.
class_name EnemyGhostChaser extends CharlotteGhostChaser

var atk := 0.0
var flags := 0x40023002
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_SOUL, 51)
var knock_strong := true

static func launch(at: Vector2, d: int, p_atk: float, players_cb: Callable) -> EnemyGhostChaser:
	var g := EnemyGhostChaser.new()
	g.dir = -1 if d < 0 else 1
	g.position = at
	g.start = at
	g.atk = p_atk
	g.power = p_atk
	g.targets = players_cb
	g.z_index = DrawOrder.FRONT   # native init 0x824d1ba8 explicitly selects layer 5
	return g

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED +0x90 0x824d3060): the shot touched Alucard's guard region.
func on_guarded() -> void:   # state < 6: the state-6 dissolve
	_on_solid()
