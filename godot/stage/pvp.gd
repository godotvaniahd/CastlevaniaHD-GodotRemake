# Survival PvP, victim side (docs/SURVIVAL.md "Player vs player damage", "Death and respawn"; exe resolver 0x8244bf10).
# The attacker's console found its attack on this console's player (PvpTarget -> PVP_HIT) and this console judges the hit: the damage gate lets a player-owned attack
# through only in Survival, the attacker's attack power goes through the normal player defence (0x82452198, CvDamage.enemy_hits_player, no Survival multiplier) and the
# normal hurt rules apply (invincibility, flinch / knockback, block, ailments: PlayerDamage.take_hit). The result is the "player event 2" report to the attacker.
class_name Pvp extends RefCounted
const NO_HIT := -1       # the hit was ignored (not Survival, victim down / invincible / blocked)
const NOT_LOCAL := -2    # a remote copy takes no damage on any console (0x8244bf10 returns -2)

# `local` = true when `victim` is the player controlled on this console. Returns {"result": 0 | NO_HIT | NOT_LOCAL, "damage": int (HP lost), "dead": bool}.
static func victim_hit(victim: Player, local: bool, power: float, flags: int, src_x: float) -> Dictionary:
	if not local:
		return {"result": NOT_LOCAL, "damage": 0, "dead": false}
	if not StageSession.survival():   # gate: a player-owned attack (flag 0x80000000) on a player is ignored unless the victim is possessed or the mode is Survival
		return {"result": NO_HIT, "damage": 0, "dead": false}
	if victim == null or victim.damage == null or victim.dead:
		return {"result": NO_HIT, "damage": 0, "dead": false}
	var dmg: PlayerDamage = victim.damage
	if dmg.invincible():
		return {"result": NO_HIT, "damage": 0, "dead": false}
	if flags & 1 != 0 and victim.ailments != null:   # AIL-6: Survival frees the stone of the victim too (0x8244bf10 flag bit 0), the hit goes on
		victim.ailments.free_by_partner(power)
	var d := CvDamage.enemy_hits_player(power, flags, victim.defense(), victim.magic_defense(), victim.max_hp, victim.elem_resist())
	var hp0 := victim.hp
	if not dmg.take_hit(d, src_x, false, flags, false):
		return {"result": NO_HIT, "damage": 0, "dead": false}
	return {"result": 0, "damage": int(round(hp0 - victim.hp)), "dead": victim.hp <= 0.0 or victim.dead}

# ---- the attacker's side of the hit report (player event 2, handler 0x824626f0 on the victim's copy; SURVIVAL.md "Hit report fields"): the same hit spark
# 0x82228d38 at the reported hit point, then (mode 2 stops here) the damage number 0x82454000 = popup at the copy's popup anchor, stacked 8 px per live popup
# (+0xb88 count x 8). INFERRED: the popup anchor (+0xb8c) = above the body centre, the popup colour.
const POPUP_STACK := 8.0
const POPUP_ANCHOR := Vector2(0.0, -24.0)
static var _popups := {}   # victim instance id -> Array of DamageNumber still alive

static func show_report(victim: Node2D, point: Variant, flags: int, mode: int, damage: int) -> DamageNumber:
	if victim == null or not is_instance_valid(victim) or victim.get_parent() == null:
		return null
	var parent := victim.get_parent()
	if point != null:
		HitSpark.spawn(parent, point, flags)
	if mode == 2:
		return null
	var key := victim.get_instance_id()
	var live: Array = (_popups.get(key, []) as Array).filter(func(n): return is_instance_valid(n))
	var anchor: Vector2 = (victim.body_rect().get_center() if victim.has_method("body_rect") else victim.position) + POPUP_ANCHOR
	var n := DamageNumber.spawn(parent, anchor + Vector2(0.0, -POPUP_STACK * live.size()), damage)
	if n != null:
		live.append(n)
	_popups[key] = live
	return n
