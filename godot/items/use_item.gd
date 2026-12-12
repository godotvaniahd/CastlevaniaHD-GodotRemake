# Item slot use (LT, quick use 0x82448f08 -> core effect 0x8245b100, docs/USE_ITEM_EFFECTS.md). Slot 14 holds one use-item kind and
# B+0x32b8 + (char-1) the carried count; each use removes one copy from the inventory and from the count; at 0 the slot is emptied.
# Modelled (CONFIRMED order, USE_ITEM_EFFECTS.md): HP (type 0/2) and MP (type 1/2) amount, immediate when the period is 0 (the Blessed Ankh
# scale x(1 + 0.01 x stat 0x25) on a positive amount is applied), negative HP stops at 1. A period > 0 entry ticks `amount` every `period`
# for `duration` (units INFERRED: seconds). Ailments (o1c mask {0x400 poison, 0x200 curse, 0x800 stone}): type 3 cures the ones the player has, other types
# apply the ones it lacks (PlayerAilments.item, 0x8245b100). Gaps (listed in the doc): the stat buffs o1e..o26 (stat ids open), the use animation/sound/popup. A cure item with nothing to cure is not consumed (nothing applied).
class_name UseItem extends Node
var player: Node2D
var amount := 0
var period := 0.0
var left := 0.0
var _acc := 0.0
var _hp := false
var _mp := false

# LT pressed: returns true when an item was used.
static func use(p: Node2D, save: SaveData, char_id: int) -> bool:
	if SkeletonForm.is_skeleton(p):
		return false   # skeletons cannot use items (COOP.md, text 1212; 0x8245b100 refuses them)
	var id := save.equip(char_id, 14)
	var n := save.use_count(char_id)
	if id == 0 or n <= 0 or p.get("dead") == true:
		return false
	var d := ItemDef.of(id)
	if d == null or d.kind != ItemDef.KIND_USE or save.count(id) <= 0:
		return false
	var applied := apply_effect(p, d)
	if not applied:
		return false
	save.acquire(id, -1)
	save.set_use_count(char_id, n - 1)
	if n - 1 <= 0 or save.count(id) <= 0:
		save.set_equip(char_id, 14, 0)
		save.set_use_count(char_id, 0)
	return true

# Core effect 0x8245b100 minus the consume step (param3 = 0 = collect path 0x82460f40, no consume). Returns true when an effect applied.
static func apply_effect(p: Node2D, d: ItemDef) -> bool:
	var t := d.use_type()
	var amt := d.use_amount()
	var stat: Dictionary = p.get("equip_stat") if p.get("equip_stat") != null else {}
	if amt > 0 and stat.get(0x25, 0) > 0:
		amt = int(float(amt) * (1.0 + 0.01 * float(stat[0x25])))
	var applied := _apply_amount(p, d, amt, t == 0 or t == 2, t == 1 or t == 2)
	var mask := d.use_ailment_bits()
	if mask != 0 and p.get("ailments") != null and p.ailments.item(mask, t == 3):
		applied = true
	if applied:
		play_use_voice(p, d)
	return applied

## The HP / MP part of the core effect: immediate when the period is 0, else a ticking UseItem node. Returns true when something applied.
static func _apply_amount(p: Node2D, d: ItemDef, amt: int, hp_on: bool, mp_on: bool) -> bool:
	if d.use_period() == 0:
		if hp_on:
			apply_hp(p, amt)
		if mp_on:
			apply_mp(p, amt)
		return hp_on or mp_on
	if not (hp_on or mp_on):
		return false
	var u := UseItem.new()
	u.player = p
	u.amount = amt
	u.period = float(d.use_period())
	u.left = float(d.use_duration())
	u._hp = hp_on
	u._mp = mp_on
	p.add_child(u)
	return true

## GetUseVoiceID (player DLL vt+0x460; Soma 0x830a15a8): use-item row 0x3b Amanita -> 0x47 (VX_SOM_ETC2), 0x3c Beef Curry -> 0x46 (VX_SOM_ETC1), else 0.
## Other characters' maps are not read yet: silent.
const SOMA_USE_VOICE := {0x3b: 0x47, 0x3c: 0x46}

static func play_use_voice(p: Node2D, d: ItemDef) -> void:
	if p is Player and (p as Player).def != null and (p as Player).def.key == "Soma":
		SePlayer.voice(SOMA_USE_VOICE.get(d.local_index(), 0), null, p)

static func apply_hp(p: Node2D, amt: int) -> void:
	if p.hp <= 0.0:
		return
	if amt < 0:
		amt = -mini(-amt, int(p.hp) - 1)   # negative amounts stop at HP 1
	p.hp = clampf(p.hp + float(amt), 0.0, p.max_hp)

static func apply_mp(p: Node2D, amt: int) -> void:
	p.mp = clampf(p.mp + float(amt), 0.0, p.max_mp)

func _physics_process(dt: float) -> void:
	_acc += dt
	left -= dt
	while _acc >= period and period > 0.0:
		_acc -= period
		if _hp:
			apply_hp(player, amount)
		if _mp:
			apply_mp(player, amount)
	if left <= 0.0:
		queue_free()
