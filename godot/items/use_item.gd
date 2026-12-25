# Item slot use (LT, quick use 0x82448f08 -> core effect 0x8245b100, docs/USE_ITEM_EFFECTS.md). Slot 14 holds one use-item kind and
# B+0x32b8 + (char-1) the carried count; each use removes one copy from the inventory and from the count; at 0 the slot is emptied.
# Modelled (CONFIRMED order, USE_ITEM_EFFECTS.md): HP (type 0/2) and MP (type 1/2) amount, immediate when the period is 0 (the Blessed Ankh
# scale x(1 + 0.01 x stat 0x25) on a positive amount of type 0 / 2 is applied), negative HP stops at 1. A period > 0 entry ticks `amount` every `period`
# for `duration` seconds. A duration > 0 also adds the five signed values o1e..o26 to STR / INT / CON / MND / LCK until it ends; entries stack (0x830a80e8..0x830a81b8). Ailments (o1c mask {0x400 poison, 0x200 curse, 0x800 stone}): type 3 cures the ones the player has, other types
# apply the ones it lacks (PlayerAilments.item, 0x8245b100). What it shows: `_show` (docs/USE_ITEM_EFFECTS.md "What a used item shows"). A cure item with nothing to cure is not consumed (nothing applied).
class_name UseItem extends Node
var player: Node2D
var amount := 0
var period := 0.0
var duration := 0.0
var stats := [0, 0, 0, 0, 0]   # STR, INT, CON, MND, LCK while the entry lives
var _elapsed := 0.0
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
	if d.local_index() == ItemDef.USE_LOCAL_RESTRICTED:
		return _philosophers_stone(p, save.count(id))
	var applied := apply_effect(p, d)
	if applied:
		_show(p, d)
	if not applied:
		return false
	save.acquire(id, -1)
	save.set_use_count(char_id, n - 1)
	if n - 1 <= 0 or save.count(id) <= 0:
		save.set_equip(char_id, 14, 0)
		save.set_use_count(char_id, 0)
	return true

const SE_USE := 0xb7
const STONE_MP := 50.0   # 0x821c4524

## Philosopher's Stone (0x82449240, before the ordinary effect): 50 MP (HP - 1 with the Astral Ring) for a Heal zone at level = Stones held. Nothing is consumed.
static func _philosophers_stone(p: Node2D, held: int) -> bool:
	if not (p is Player and p.soul is CharacterSpells) or p.mp_available() < STONE_MP:
		return false
	p.spend_mp(STONE_MP)
	(p.soul as CharacterSpells).stone_heal(mini(held, 9))
	return true

## The collect path (0x82460f40 -> 0x8245b100(inv, id, 0)): used at once, and shown even when nothing applied.
static func collect(p: Node2D, d: ItemDef) -> void:
	apply_effect(p, d)
	_show(p, d)

# Core effect 0x8245b100 minus the consume step (param3 = 0 = collect path 0x82460f40, no consume). Returns true when an effect applied.
static func apply_effect(p: Node2D, d: ItemDef) -> bool:
	var t := d.use_type()
	var amt := d.use_amount()
	var stat: Dictionary = p.get("equip_stat") if p.get("equip_stat") != null else {}
	if (t == 0 or t == 2) and amt > 0 and stat.get(0x25, 0) > 0:   # a pure MP item is not scaled (0x8245b100)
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
		if hp_on and p.hp > 0.0:
			var before: float = p.hp
			apply_hp(p, amt)
			if amt > 0:
				PlayerStatusLook.healed(p, amt)
			elif before > p.hp and p.has_method("body_rect"):
				DamageNumber.spawn_player(p, int(before - p.hp), DamageNumber.ROW_PLAYER)
		if mp_on:
			apply_mp(p, amt)
			PlayerStatusLook.healed(p, amt, true)
	var ticks := d.use_period() > 0 and (hp_on or mp_on)
	var values := d.use_stat_values()
	var buffs := d.use_duration() > 0 and values.any(func(v: int) -> bool: return v != 0)
	if not (ticks or buffs):
		return hp_on or mp_on
	var u := UseItem.new()
	u.player = p
	u.amount = amt
	u.period = float(d.use_period())
	u.duration = float(d.use_duration())
	u._hp = ticks and hp_on
	u._mp = ticks and mp_on
	p.add_child(u)
	if buffs:
		u.stats = values
		add_stats(p, values)
	return true

## The end of 0x8245b100: SE 0xb7 unless the amount is negative, a text per raised stat (STR, INT, CON, MND, LCK), and the potion effect of the three potions.
static func _show(p: Node2D, d: ItemDef) -> void:
	if d.use_amount() >= 0:
		SePlayer.play(SE_USE, p.position)
	if not p.has_method("target_point") or p.get_parent() == null:
		return
	var at: Vector2 = p.target_point()
	if d.use_duration() > 0:
		var v := d.use_stat_values()
		for k in 5:
			if int(v[k]) > 0:
				GuardText.spawn(p.get_parent(), at + Vector2(0.0, 8.0 * DamageNumber.next_index(p)), 5 + k)
	if d.local_index() in PotionEffect.LOCALS:
		PotionEffect.spawn(p.get_parent(), at)

## Sum of the running entries' stat values, for a rebuild that overwrites the player's totals (DebugInventory._sync_equip).
static func timed_totals(p: Node) -> Array:
	var out := [0, 0, 0, 0, 0]
	for c in p.get_children():
		if c is UseItem:
			for i in 5:
				out[i] += int(c.stats[i])
	return out

static func add_stats(p: Node, v: Array, sign := 1.0) -> void:
	if not p is Player:
		return
	var pl := p as Player
	if pl.attack != null:
		pl.attack.strength += sign * float(v[0])
	if pl.soul != null and v[1] != 0:
		pl.soul.int_total = pl.soul.intel() + sign * float(v[1])
	pl.con_bonus += sign * float(v[2])
	pl.mnd_bonus += sign * float(v[3])
	pl.lck_bonus += sign * float(v[4])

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

# 0x830a7fb4..0x830a8050: the end is checked before the tick, and one update ticks at most once. HP below 1 clears every entry (0x830a8378).
func _physics_process(dt: float) -> void:
	_elapsed += dt
	if _elapsed >= duration - 0.0001 or player.hp < 1.0:   # the margin absorbs the rounding of summed frame times
		_end()
		return
	_acc += dt
	if period > 0.0 and _acc >= period:
		_acc -= period
		if _hp:
			apply_hp(player, amount)
		if _mp:
			apply_mp(player, amount)

func _end() -> void:
	set_physics_process(false)
	add_stats(player, stats, -1.0)
	stats = [0, 0, 0, 0, 0]
	queue_free()
