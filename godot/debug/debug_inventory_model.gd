# Debug inventory model (docs/DEBUG_INVENTORY.md). Debug tool, not part of the original game's design.
# A view of the save (docs/SAVE.md): the bag is the save's item counts (byte 0x1400 + id, high nibble; one entry per copy),
# and every equip change is written to the character's 15 equip words (EQUIP_RULES.md section 2). Soul slots hold
# global ids here and are turned into soulset ids by apply_to(). No scene: the debug menu and the headless tests use it.
class_name DebugInventoryModel extends RefCounted

const SOUL_KIND := 6
const GUARD_KIND := 4
const ACCESSORY_CLASS := 5
const WEAPON_KIND := 3
const HAND2_KEY := 200   # `equipped` key of the second hand (Y, equip word 1) when it holds its own one-handed weapon; a two-hander sits under WEAPON_KIND only
const USE_KIND := 13
const BARE_KNUCKLES := 172   # global id (weapon 121): an empty hand's word when the hand's slot-enable bit is set (0x822248a8, EQUIP_RULES.md 5)
const CLASS_BULLET := 8    # words 8..11
const CLASS_RB := 12

# Slot class of the kinds 5 and 7..15 (0x823c96c8, EQUIP_RULES.md 3): subweapon, dark magic, learning spell, spirit = B; a glyph or beast = B, except local 4 (Magnes) and local 3 (Xuan Wu) = RB;
# martial arts local 2 (Spin Kick) and 10 (Guard) = RB; personal skill = RB; -1 = not one of these. Souls have their own rule (SomaSouls.slot_kind).
static func slot_class(d: ItemDef) -> int:
	match d.kind:
		5, 7, 8, 10:
			return CLASS_BULLET
		9:
			return CLASS_RB if d.local_index() == 4 else CLASS_BULLET
		11:
			return CLASS_RB if d.local_index() == 3 else CLASS_BULLET
		12:
			return CLASS_RB if d.local_index() in [2, 10] else -1
		15:
			return CLASS_RB
	return -1

var save: SaveData
var char_id := SaveData.SOMA
var bag: Array:                    # owned global item ids, one per copy, ascending (from the save)
	get: return save.owned_list()
var equipped := {}                 # slot key -> global id (non-soul items; see slot_key)
var bullet: Array = [0, 0, 0, 0]   # soul global ids in SomaSouls.SLOT_B..SLOT_DOWN (0 = empty)
var enchant := 0                   # soul global id in the enchant slot (0 = empty)
var guardian := 0                  # soul global id in the RB slot (0 = empty)
var refusal := ""                  # why the last equip() of a soul was refused ("" = accepted)

# Soma on a fresh save: the save's start equipment (SaveData.init_character: Axe in both hands once, Tailcoat, Skeleton on B).
static func for_soma() -> DebugInventoryModel:
	return for_save(SaveData.new_game())

# A model over an existing save (main.gd: SaveData.current()).
static func for_save(s: SaveData, p_char := SaveData.SOMA) -> DebugInventoryModel:
	var m := DebugInventoryModel.new()
	m.save = s
	m.char_id = p_char
	m._load()
	return m

# Save equip words -> slot keys: hands 0/1 -> weapon (3), 2..5 -> armour class 1..4 (101..104), 6/7 -> 105/106,
# 8..11 bullets, 12 RB, 13 enchant (INFERRED), 14 use item (13).
func _load() -> void:
	equipped.clear()
	var w := save.equip(char_id, 0)
	var w2 := save.equip(char_id, 1)
	if w != 0:
		equipped[WEAPON_KIND] = w
	if w2 != 0 and not (w2 == w and _two_handed(w2)):
		equipped[HAND2_KEY] = w2   # a two-hander in both words is one entry (WEAPON_KIND); the same one-hander twice needs two copies
	for s in range(2, 6):
		if save.equip(char_id, s) != 0:
			equipped[99 + s] = save.equip(char_id, s)
	for s in [6, 7]:
		if save.equip(char_id, s) != 0:
			equipped[99 + s] = save.equip(char_id, s)
	if save.equip(char_id, 14) != 0:
		equipped[USE_KIND] = save.equip(char_id, 14)
	for i in SomaSouls.SLOT_COUNT:
		bullet[i] = save.equip(char_id, 8 + i)
	guardian = save.equip(char_id, 12)
	enchant = save.equip(char_id, 13)

# The value of an emptied hand (0x822248a8): Bare Knuckles when the hand's record +0x28 bit is set, else 0. (The exe tests the bit of the
# current player object, not of the character argument; the menus only edit the current player, so the character's own bits are used.)
func hand_fallback(h: int) -> int:
	var kit = CharacterRegistry.kit(char_id)
	var d: CharacterDef = kit.player_def() if kit != null else null
	var bits := d.slot_bits if d != null else 0x4ffc
	return BARE_KNUCKLES if h <= 1 and (bits >> h) & 1 == 1 else 0

# Model -> save equip words (the debug-only keys with no original slot, like a subweapon of kind 5, are not saved). An empty hand is written
# as its fallback (unequip 0x82224a50 and the two-hander reset write 0x822248a8, never a bare 0).
func _store() -> void:
	var w: int = equipped.get(WEAPON_KIND, 0)
	var d := ItemDef.of(w) if w != 0 else null
	save.set_equip(char_id, 0, w if w != 0 else hand_fallback(0))
	var w2: int = w if d != null and d.weapon_two_handed() else equipped.get(HAND2_KEY, 0)
	save.set_equip(char_id, 1, w2 if w2 != 0 else hand_fallback(1))
	for s in range(2, 8):
		save.set_equip(char_id, s, equipped.get(99 + s, 0))
	for i in SomaSouls.SLOT_COUNT:
		save.set_equip(char_id, 8 + i, bullet[i])
	save.set_equip(char_id, 12, guardian)
	save.set_equip(char_id, 13, enchant)
	var u: int = equipped.get(USE_KIND, 0)
	var keep := save.equip(char_id, 14) == u and u != 0   # same item: keep the chosen carried count (0x82224dd0 clamps it to the owned count)
	var n := save.use_count(char_id) if keep else (save.count(u) if u != 0 else 0)
	save.set_equip(char_id, 14, u)
	save.set_use_count(char_id, n)

# Adds one copy (save acquire +1). Refused for kinds outside 1..15 and when the count is at the game's cap
# (0x823c9800: 9 for most kinds, 0 for money and kind 2, 1 for personal skills).
func add(id: int) -> bool:
	var k := ItemCatalog.kind(id)
	if k < 1 or k > 15 or save.count(id) >= SaveData.cap(id):
		return false
	save.acquire(id, 1)
	return true

func count(id: int) -> int:
	return save.count(id)

# Removes one copy. The last copy also takes the item off (equipped slot cleared). A soul copy is a soul level.
func remove(id: int) -> bool:
	if save.count(id) <= 0:
		return false
	save.acquire(id, -1)
	if save.count(id) == 0:
		unequip(id)
	_store()
	return true

func _two_handed(id: int) -> bool:
	var d := ItemDef.of(id)
	return d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_two_handed()

# Weapon in hand 1 (X) / hand 2 (Y). A two-hander fills both (EQUIP_RULES.md 5).
func hand(h: int) -> int:
	var w: int = equipped.get(WEAPON_KIND, 0)
	if h == 0:
		return w
	return w if _two_handed(w) else equipped.get(HAND2_KEY, 0)

# Equips an owned weapon in hand `h` (0 = X, 1 = Y), EQUIP_RULES.md 5: the other hand is reset when it holds a two-hander, a two-hander takes
# both hands. One copy per hand: the same one-hander in both hands needs two copies. Returns false when refused.
func equip_hand(id: int, h: int) -> bool:
	if ItemCatalog.kind(id) != WEAPON_KIND or save.count(id) <= 0 or not ItemDef.of(id).can_equip(1):
		return false
	var in_hands := (1 if equipped.get(WEAPON_KIND, 0) == id else 0) + (1 if equipped.get(HAND2_KEY, 0) == id else 0)
	if equipped.get(WEAPON_KIND, 0) == id and _two_handed(id):
		in_hands = 1
	var mine: int = hand(h)
	if mine == id:
		return false
	if in_hands >= save.count(id) and not _two_handed(id):
		return false
	if _two_handed(id):
		equipped[WEAPON_KIND] = id
		equipped.erase(HAND2_KEY)
	elif h == 0:
		equipped[WEAPON_KIND] = id
	else:
		if _two_handed(equipped.get(WEAPON_KIND, 0)):
			equipped.erase(WEAPON_KIND)
		equipped[HAND2_KEY] = id
	_store()
	return true

func is_equipped(id: int) -> bool:
	return id in equipped.values() or id in bullet or id == enchant or id == guardian

# Key of the equip slot an armour / non-soul item takes. Weapons, subweapons, use items: one per kind.
# Armour (kind 4): one per guard class (100 + o0c); accessories (class 5) take 105, then 106, then replace 105.
func slot_key(id: int) -> int:
	var k := ItemCatalog.kind(id)
	if k != GUARD_KIND:
		return k
	var d := ItemDef.of(id)
	if d == null:
		return k
	var cls := d.guard_class()
	if cls != ACCESSORY_CLASS:
		return 100 + cls
	return 106 if equipped.has(105) and not equipped.has(106) else 105

# The equipped non-soul rows (for the stat fold).
func equipped_defs() -> Array:
	var out := []
	for id in equipped.values():
		out.append(ItemDef.of(id))
	return out

# Equips an owned item. Weapons and other non-soul kinds replace the one equipped in their slot (slot_key).
# A soul goes to the slot of its class (SomaSouls.slot_kind, the game's equip gate): enchant, RB (guardian) or a bullet
# slot. Bullet souls: `slot` 0..3 (B, Up, Side, Down), -1 = B; the soul there is replaced. `slot` >= 0 asks for a bullet
# slot, so a guardian or enchant soul is refused. A refused soul leaves the reason in `refusal`.
func equip(id: int, slot := -1) -> bool:
	if save.count(id) <= 0 or is_equipped(id):
		return false
	var k := ItemCatalog.kind(id)
	if k == WEAPON_KIND:
		return equip_hand(id, 0)   # equip mask o36 bit 0 clear: not Soma's weapon (Alucard Sword ...), the game refuses it (EQUIP_RULES.md 4)
	var cls := slot_class(ItemDef.of(id)) if ItemDef.of(id) != null else -1
	if cls == CLASS_RB:   # Magnes, Xuan Wu, the two RB martial arts
		refusal = slot_refusal(id, CLASS_RB) if slot < 0 else "not a bullet item"
		if refusal != "":
			return false
		guardian = id
		_store()
		return true
	if cls == CLASS_BULLET:   # Alucard's dark magic etc.: a bullet word (B when no slot is given)
		refusal = slot_refusal(id, 8 + maxi(slot, 0))
		if refusal != "":
			return false
		bullet[clampi(maxi(slot, 0), 0, SomaSouls.SLOT_COUNT - 1)] = id
		_store()
		return true
	if k != SOUL_KIND:
		equipped[slot_key(id)] = id
		_store()
		return true
	var sid := _soulset_id(id)
	if sid == 0:
		refusal = "not a soul"
		return false
	var own := SomaSouls.slot_kind(sid)
	var want := SomaSouls.SLOT_KIND_BULLET if slot >= 0 else own
	refusal = SomaSouls.refuse_reason(sid, want)
	if refusal != "":
		return false
	if own == SomaSouls.SLOT_KIND_ENCHANT:
		enchant = id
	elif own == SomaSouls.SLOT_KIND_RB:
		guardian = id
	else:
		bullet[clampi(slot, 0, SomaSouls.SLOT_COUNT - 1)] = id
	_store()
	return true

# Clears every slot that holds the item. Returns false when it was not equipped.
func unequip(id: int) -> bool:
	var hit := false
	for k in equipped.keys():
		if equipped[k] == id:
			equipped.erase(k)
			hit = true
	for i in bullet.size():
		if bullet[i] == id:
			bullet[i] = 0
			hit = true
	if enchant == id:
		enchant = 0
		hit = true
	if guardian == id:
		guardian = 0
		hit = true
	if hit:
		_store()
	return hit

# Writes the soul slots into a live SomaSouls (soulset ids) and points it at this save (soul levels).
func apply_to(souls: SomaSouls) -> void:
	for i in SomaSouls.SLOT_COUNT:
		souls.bullet[i] = _soulset_id(bullet[i])
	souls.enchant = _soulset_id(enchant)
	souls.guardian = _soulset_id(guardian)
	souls.save = save

# The key SomaSouls holds a soul under. Not the row's `id`: the DLC rows repeat the base souls' numbers there (R. Zombie = 13 = Astarte), which made 6 DLC
# souls fire a base soul and kept the other 31 out of every slot until 2026-12-26.
static func _soulset_id(id: int) -> int:
	return SomaSouls.key_of_item(id)

# ---- Grimoire slot API (M3/05; EQUIP_RULES.md 2-5). Slots are the 15 equip words: 0 X, 1 Y, 2 head, 3 chest, 4 back (cape), 5 legs,
# 6/7 accessories, 8..11 bullet souls, 12 RB, 13 enchant, 14 Item.
const ARMOUR_CLASS := {2: 1, 3: 2, 4: 3, 5: 4}   # guard o0c per slot (CONFIRMED rows: 1 head, 2 body, 3 cloaks, 4 shoes / leggings, 5 rings)

func word(slot: int) -> int:
	return save.equip(char_id, slot)

# Why `id` cannot go to `slot` for this character ("" = it can). Equip mask per kind (ItemDef.can_equip, EQUIP_RULES.md 4) + slot class (section 3).
func slot_refusal(id: int, slot: int) -> String:
	var d := ItemDef.of(id)
	if d == null:
		return "not an item"
	if not d.can_equip(char_id):
		return "%s cannot be equipped by this character" % d.item_name
	match slot:
		0, 1:
			return "" if d.kind == WEAPON_KIND else "not a weapon"
		2, 3, 4, 5:
			return "" if d.kind == GUARD_KIND and d.guard_class() == ARMOUR_CLASS[slot] else "wrong armour slot"
		6, 7:
			return "" if d.kind == GUARD_KIND and d.guard_class() == ACCESSORY_CLASS else "not an accessory"
		8, 9, 10, 11, 12, 13:
			if d.kind != SOUL_KIND:
				return "" if slot_class(d) == (CLASS_BULLET if slot <= 11 else slot) else "wrong slot"
			var sid := _soulset_id(id)
			var want := SomaSouls.SLOT_KIND_ENCHANT if slot == 13 else (SomaSouls.SLOT_KIND_RB if slot == 12 else SomaSouls.SLOT_KIND_BULLET)
			return SomaSouls.refuse_reason(sid, want)
		14:
			return "" if d.kind == USE_KIND else "not a use item"
	return "no such slot"

# Owned items that may go to `slot` (distinct ids, ascending).
func candidates(slot: int) -> Array:
	var out := []
	for id in bag:
		if id not in out and slot_refusal(id, slot) == "":
			out.append(id)
	return out

# Copies of `id` not worn (0x823e8500: owned 0x82459238 - 0x82224f48): owned - slots that hold it (a two-hander in both hands counts once). The same for every kind: a soul or spell owned
# twice can sit on two buttons, one owned once has to be taken off first.
func available(id: int) -> int:
	var worn := 0
	var seen_hand := false
	for s in range(0, 14):
		if word(s) == id:
			if s <= 1 and _two_handed(id):
				if seen_hand:
					continue
				seen_hand = true
			worn += 1
	if word(14) == id:
		worn += save.use_count(char_id)
	return save.count(id) - worn

func equip_slot(id: int, slot: int) -> bool:
	refusal = slot_refusal(id, slot)
	if refusal == "" and save.count(id) <= 0:
		refusal = "not owned"
	if refusal != "":
		return false
	if word(slot) == id:
		return true
	match slot:
		0, 1:
			if available(id) <= 0 and not _two_handed(id):
				refusal = "no spare copy"
				return false
			return equip_hand(id, slot)
		2, 3, 4, 5, 6, 7:
			if available(id) <= 0:
				refusal = "no spare copy"
				return false
			equipped[99 + slot] = id
			_store()
			return true
		8, 9, 10, 11, 12, 13:   # 0x82224948 writes this slot only
			if available(id) <= 0:
				refusal = "no spare copy"
				return false
			if slot == 12:
				guardian = id
			elif slot == 13:
				enchant = id
			else:
				bullet[slot - 8] = id
			_store()
			return true
		14:
			equipped[USE_KIND] = id
			_store()
			return true
	return false

func unequip_slot(slot: int) -> bool:
	if word(slot) == 0 or (slot <= 1 and word(slot) == hand_fallback(slot)):   # nothing to take off (an emptied hand already holds its fallback)
		return false
	match slot:
		0, 1:
			if _two_handed(word(slot)):
				equipped.erase(WEAPON_KIND)
			elif slot == 0:
				equipped.erase(WEAPON_KIND)
			else:
				equipped.erase(HAND2_KEY)
		2, 3, 4, 5, 6, 7:
			equipped.erase(99 + slot)
		8, 9, 10, 11:
			bullet[slot - 8] = 0
		12:
			guardian = 0
		13:
			enchant = 0
		14:
			equipped.erase(USE_KIND)
	_store()
	return true

func use_count() -> int:
	return save.use_count(char_id)

func set_use_count(n: int) -> void:
	save.set_use_count(char_id, n)

# The 15 equip words + the carried use count: compared when the Grimoire closes (B saves only if this changed, 0x823edaa8).
func snapshot() -> Array:
	var out := []
	for s in SaveData.EQUIP_SLOTS:
		out.append(word(s))
	out.append(use_count())
	return out

# Re-read the equip words from the save (after the use item changed them behind the model's back).
func reload() -> void:
	_load()
