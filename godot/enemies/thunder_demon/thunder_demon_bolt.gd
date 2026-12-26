# Thunder Demon shot (docs/enemies/thdm.md "Shots"): the same object as Charlotte's Thunderbolt (ctor 0x824fd480, vtable 0x821ed868, skill/ram/p_ram05,
# CHARLOTTE.md 3c), made by the demon's Aux 0x8235f470 and owned by the enemy, so it hurts players through stage.bones (player_damage.gd reads
# harmful, dead, atk, flags, hit_rects()). CONFIRMED (decompile of 0x8235f470, 0x824fd480, setup 0x824fd638, update 0x824fd988):
# - made at the approach entry (+0xf45c) with type 0 (+0x9e = 0, so the duration +0x3cc = 0.1 x 0 + 0.5 = 0.5 s), direction (facing, 0); an enemy owner sets
#   the hold byte +0x3d4, so the update stays in state 0 (parts hidden by the setup, no box) and only raises +0x3d5;
# - the release (+0xf45d, shoot state) writes the start +0x39c = body point + (4 facing, 0) (the same aux shape as frdm.md's fireball), the direction
#   +0x394 = (facing, 0), the speed +0x3b0 = 150 (0x821c4468) and, with +0x3d5 set, state 1: from there Charlotte's states run (parts shown, SE 0x81,
#   anim 0, ball anim 1 once it ends after 0.1 s; speed 150 minus 100 / (2 x 0.5) per s (the rate uses the constant 100 0x821c4464, not +0x3b0);
#   SE 0x7f every 10 frames; anim 2 after the duration, speed x 30 dt per frame, fade, removed);
# - damage = owner ATK (0x82533878 enemy owner, frdm.md), flags +0xb0 = 0x82533088(8, 0xd, ..): learning row 13 o0c = 32 -> element bit 5 = 0x400.
# Godot makes the node at the release (equivalent: the held object draws and hits nothing).
# Breakable (rule 9): NO. The only +0xb0 write of the class is the setup's 0x82533088 (scan of 0x824fd3e8..0x824fe390: one `stw r3,0xb0`), which never
# yields bit 8 (SHOT_FLAGS.md), so a player attack passes through it.
class_name ThunderDemonBolt extends CharlotteThunderbolt

const ENEMY_SPEED := 150.0          # 0x821c4468 (+0x3b0 at the release)
const FLAGS := 0x40000402           # shot bit 2 | element 0x400 (row 13 o0c 32)

var atk := 0.0
var flags := FLAGS
var player_rehit := EnemyProjectile.row_rehit(ItemDef.KIND_LEARNING, 13)

static func launch(at: Vector2, d: int, p_atk: float) -> ThunderDemonBolt:
	var b := ThunderDemonBolt.new()
	b.dir = -1 if d < 0 else 1
	b.power = p_atk
	b.atk = p_atk
	b.dur = DUR                     # type 0
	b.speed = ENEMY_SPEED
	b.position = at
	b.z_index = DrawOrder.FRONT   # layer 5 (0x824fd7c0)
	return b

# After-hit vt+0x30 0x824fe3b8: when the contact filter 0x8224fdd0 accepts the partner (a player is type 2), vt+0x84 0x824fe418 in the fly state 3
# writes x velocity x -0.5 (0x821f8a20; overwritten by state 4's own velocity on the next update) and goes to state 4 (anim 2, no box, fade, removed).
func on_player_hit() -> void:   # player_damage.gd: it hit a player
	if state != 3:
		return
	state = 4
	t = 0.0
	frames = 0
	_set_anim(2)

## SH-G3 (shield.md "Shot guard reaction", CONFIRMED 0x824fe418): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
