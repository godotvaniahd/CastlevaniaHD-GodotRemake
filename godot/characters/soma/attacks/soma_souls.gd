# Soma's soul slots and soul rules (roadmap M1/13, 38, 61; FACTS.md soul lines). Pure model + formulas, no scene.
# Attack node (B / Down+B / Left-Right+B / Up+B fire, MP cost, shots): soma_soul_attack.gd.
# Slots: 4 bullet slots = equip indices 8 (B), 9 (Held Up+B), 10 (Left/Right+B), 11 (Held Down+B) = soul kinds 2..5 (CONFIRMED, exe 0x82450c88;
# Up/Down corrected 2026-10-23, held 0x4 -> 9, 0x8 -> 11, M1/38; EQUIPMENT.md slot list agrees).
# Enchant slot: passive, one soul, equip index 13 (CONFIRMED, M1/38). RB: index 12, holds a guardian soul (`guardian`); driver: soma_guardian.gd.
# Soul damage (player owner) and slot refusal reasons: soul_damage, refuse_reason (2026-10-23, CONFIRMED code).
class_name SomaSouls extends RefCounted

const SLOT_B := 0
const SLOT_UP := 1      # array index = equip index 9 - 8
const SLOT_SIDE := 2
const SLOT_DOWN := 3    # equip index 11 - 8
const SLOT_COUNT := 4
const SOMA_CHAR := 1               # 1-based character id for the equip mask (EQUIP_RULES.md section 4)
const STARTING_BULLET := 38        # Skeleton soul, soulset id 38 (CONFIRMED: MP 12, V-OBSERVED B "Throw bones.")
const SOUL_ITEM_BASE := 0x673      # soul object id = EnemyParam u16 @0x26 + 1651 (CONFIRMED); soulset row = record index (CONFIRMED: 1674 -> id 38, 1678 -> id 42)
const TYPE_ENCHANT := 22           # soulset o30 (CONFIRMED)
const ENCHANT_CLASS_STAT_UP := 3   # soulset o0c (INFERRED from descs, CONFIRMED on the Minotaur/Imp/Bone Pillar rows)
const ENCHANT_CLASS_STAT_UP_ALT := 4   # soulset o0c 4: stat up, ids 0x2b / 0x2c (CONFIRMED, roadmap M1/61)
const ENCHANT_CLASS_RESIST := 6    # soulset o0c 6: resist array S+0x30.. (11 floats = Damage resist[0..10]); k = stat id - 0x2f
# k -> offset, CONFIRMED from the switch in 0x8245ede8 (2026-10-24): k 8 writes +0x54 (resist[9]) and k 9 writes +0x50 (resist[8]).
# Zombie (id 0x37, k 8) -> +0x54 = poison resist, Ectoplasm (k 9) -> +0x50 = curse resist (S+0x50 / 54 / 58 -> P+0xcc.., FACTS "Enchant classes"; SO-P2, Player.apply_equip).
const RESIST_OFFSET := [0x30, 0x34, 0x38, 0x3c, 0x40, 0x44, 0x48, 0x4c, 0x54, 0x50, 0x58]
# Equip word of the enchant soul (CONFIRMED, roadmap M1/38): slot class 0x823c96c8 for a soul = 0xc / 0xd / 8 by 0x8246ec70(soulset o0c);
# o0c 3, 4, 6, 7, 8, 11 (every type-22 enchant row) -> 2 -> 0xd; equip setter 0x8245a400 only takes word == class (0x8245a328).
const ENCHANT_EQUIP_INDEX := 13
const MAX_LEVEL := 9               # nibble cap 0x823c9800 (soul kind 6 = 9) and 0x823ca6d8 cap (CONFIRMED)
# enchant stat id (soulset o0e) -> Soma stat block offset, class 3 (FACTS, 0x8245ede8; CONFIRMED for 36..42, names INFERRED)
const ENCHANT_OFFSET := {36: 0x1c, 37: 0x20, 38: 0x24, 39: 0x28, 40: 0x2c, 41: 0x08, 42: 0x0c}
# class 4: stat id 0x2b -> +0x60, 0x2c -> +0x64 (CONFIRMED offsets, roadmap M1/61)
const ENCHANT_OFFSET_ALT := {43: 0x60, 44: 0x64}
# class 7 (Succubus) -> S+0x70 = P+0xb6c heal per damaging hit; class 8 (Mimic) -> S+0x74 = P+0xb70 coins per hurt (SO-P3 / SO-P4)
const ENCHANT_CLASS_HEAL := 7
const ENCHANT_CLASS_COINS := 8
const OFF_HP_REGEN := 0x60
const OFF_MP_REGEN := 0x64
const OFF_SUCCUBUS := 0x70
const OFF_COINS := 0x74
const OFF_POISON_RESIST := 0x54
const OFF_CURSE_RESIST := 0x50
const FRACTIONAL_OFFSETS := [0x60, 0x64, 0x70]   # values kept as floats (regen 0.2 steps, Succubus 1.5, R. The Creature 2.25)

# DLC soulset rows (locals 0x35..0x59, soulset_dlc_named.json): their stored id is a per-package text index that collides with the base ids
# (DLC_IDS.md "Record id field"), so a DLC soul is held under the key DLC_KEY + local index (SO-D0). Every accessor below takes either kind of key.
const DLC_KEY := 0x1000

static var _rows := {}
static var _table: Array = []

# soulset rows (soulset_named.json through ItemCatalog, kind 6; record index = global id - 1651).
static func table() -> Array:
	if _table.is_empty():
		_table = ItemCatalog.table(ItemDef.KIND_SOUL)
	return _table

# Keyed by the record's stored soul id; base rows only: a DLC record's first u32 is a per-package text index, not a soul id
# (DLC_IDS.md "Record id field"), and DLC 'R. Phantom Bat' (stored 14) used to replace Gergoth (14).
static func row(id: int) -> Dictionary:
	if id >= DLC_KEY:
		var t := table()
		var i := id - DLC_KEY
		return t[i] if i >= ItemCatalog.base_count(ItemDef.KIND_SOUL) and i < t.size() else {}
	if _rows.is_empty():
		var t := table()
		for i in mini(ItemCatalog.base_count(ItemDef.KIND_SOUL), t.size()):
			_rows[int(t[i].id)] = t[i]
	return _rows.get(id, {})

## Columns of a soul row (SOULS.md): effect class, stat id of an enchant soul, ATK at level 1 and at the cap, MP cost, re-hit frames, type (bullet / enchant / guardian), cap.
const COL_CLASS := "o0c"
const COL_STAT := "o0e"
const COL_ATK := "o22"
const COL_ATK_CAP := "o24"
const COL_MP := "o2a"
const COL_REHIT := "o2e"
const COL_TYPE := "o30"
const COL_CAP := "o34"

static func _f(r: Dictionary, k: String) -> int:
	return int(r.get(k, 0))

# Soul level = high nibble of save byte 0x1400 + item id, capped at 9, 0 when not held (0x823ca6d8, CONFIRMED).
# `nibble` is that high nibble (the model stores it directly, not the whole byte).
static func level_for(nibble: int) -> int:
	return clampi(nibble, 0, MAX_LEVEL)

# value = min + (max - min) * (e - 1) / (cap - 1), min o22, max o24, cap o34 (0x8245ede8, CONFIRMED).
# e = effective level for the cap (0x823cace0, CONFIRMED): cap 9 -> L, cap 3 -> 1..4 / 5..8 / 9 -> 1 / 2 / 3, cap 5 -> (L-1)/2 + 1.
# Other caps (cap 1) give min. Integer division: exact for the modelled rows (cap 9 and the cap 3 class 4 rows).
static func effective_level(level: int, cap: int) -> int:
	var lv := clampi(level, 1, MAX_LEVEL)
	if cap == 9:
		return lv
	if cap == 3:
		return (lv - 1) / 4 + 1
	if cap == 5:
		return (lv - 1) / 2 + 1
	return 0

# Float form of the same value (0x8245ede8 divides as floats): The Creature / Treant 1..3, R. The Creature 2..4, Succubus 1 / 1.5 / 2.
static func scaled_f(r: Dictionary, level: int) -> float:
	var lo := float(_f(r, COL_ATK))
	var cap := _f(r, COL_CAP)
	var e := effective_level(level, cap)
	if cap <= 1 or e <= 0:
		return lo
	return lo + (float(_f(r, COL_ATK_CAP)) - lo) * float(e - 1) / float(cap - 1)

static func scaled(r: Dictionary, level: int) -> int:
	var lo := _f(r, COL_ATK)
	var hi := _f(r, COL_ATK_CAP)
	var cap := _f(r, COL_CAP)
	var e := effective_level(level, cap)
	if cap <= 1 or e <= 0:
		return lo
	return lo + (hi - lo) * (e - 1) / (cap - 1)

# Soul drop roll (0x82243248, CONFIRMED): one RNG word, roll = ((b2 + b1) * b0) % 1000, b0 lowest byte.
# Drops when roll < adj(rate + LCK); adj applied once per Soul Eater Ring: x = trunc((x + 5) * 1.5) (reading of "T times", INFERRED).
static func drop_roll(word: int, rate: int, lck: int, rings: int) -> bool:
	var b0 := word & 0xff
	var b1 := (word >> 8) & 0xff
	var b2 := (word >> 16) & 0xff
	var roll := ((b2 + b1) * b0) % 1000
	var x := rate + lck
	for i in rings:
		x = int((x + 5) * 1.5)
	return roll < x

# Kill result: soul key (soulset id, or DLC_KEY + local for a DLC row) of the soul that drops, or 0. rec = EnemyParam record (o24/o26 soul u32, o2c rate, per mille).
# The gate (killer is Soma, alive, not a skeleton) is the caller's.
static func kill_drop(rec: Dictionary, word: int, lck: int, rings: int) -> int:
	if EnemyBase._s32(rec, "o24", "o26") == 0:
		return 0
	var rate := _f(rec, "o2c")
	if rate == 0 or not drop_roll(word, rate, lck, rings):
		return 0
	return key_of_item(SOUL_ITEM_BASE + _f(rec, "o26"))   # a DLC row's stored id is a text index that collides with base souls

# Equip slot of a soul by its effect class o0c (0x8246ec70 -> 0x823c96c8, CONFIRMED, roadmap M1/38):
# 3, 4, 6, 7, 8, 11, 12 -> enchant (word 13); 5, 9, 10, 13, 14 -> RB (word 12); every other class -> bullet words 8..11.
const SLOT_KIND_BULLET := 8
const SLOT_KIND_RB := 12
const SLOT_KIND_ENCHANT := 13
const CLASS_ENCHANT := [3, 4, 6, 7, 8, 11, 12]
const CLASS_RB := [5, 9, 10, 13, 14]
const RB_DRIVER_CLASSES := [5, 9, 14]   # the RB driver 0x824501d0 acts only on these (CONFIRMED)
const SLOT_KIND_NAMES := {8: "bullet", 12: "guardian (RB)", 13: "enchant"}

# Soul drop colour kind (0x8246ec70, CONFIRMED): enchant classes -> 2, RB classes -> 1, bullets -> 0 (SoulDrop palettes, table 0x821de128).
static func drop_kind(id: int) -> int:
	var cls := _f(row(id), COL_CLASS)
	if cls in CLASS_ENCHANT:
		return 2
	if cls in CLASS_RB:
		return 1
	return 0

# Breakable-wall reveal (0x8237ba10): a soul of class 0x0b (Peeping Eye) in equip word 13 (enchant) or 12 (RB); words 6 / 7 hold no souls for Soma.
const CLASS_REVEAL := 11
func reveals_walls() -> bool:
	for id in [enchant, guardian]:
		if id != 0 and _f(row(id), COL_CLASS) == CLASS_REVEAL:
			return true
	return false

static func slot_kind(id: int) -> int:
	var cls := _f(row(id), COL_CLASS)
	if cls in CLASS_ENCHANT:
		return SLOT_KIND_ENCHANT
	if cls in CLASS_RB:
		return SLOT_KIND_RB
	return SLOT_KIND_BULLET

# Why a soul cannot go into a slot of `want` (SLOT_KIND_*), or "" when it can. The equip gate 0x8245a328 takes only
# word == slot class, so a wrong-type soul is refused (CONFIRMED); the equip mask o0a bit 0 refuses souls Soma cannot use.
static func refuse_reason(id: int, want: int) -> String:
	var r := row(id)
	if r.is_empty():
		return "not a soul"
	var name := str(r.get("name", "soul %d" % id))
	var d := ItemDef.of(item_id(id))
	if d == null or not d.can_equip(SOMA_CHAR):
		return "Soma cannot equip %s" % name
	var k := slot_kind(id)
	if k != want:
		return "%s is a %s soul, not a %s soul" % [name, SLOT_KIND_NAMES[k], SLOT_KIND_NAMES[want]]
	return ""

# Local soul index = soulset record position = the effect dispatcher's switch value (0x82488ae8, CONFIRMED: 0x17 = Skeleton).
static func local_index(id: int) -> int:
	if id >= DLC_KEY:
		return id - DLC_KEY if not row(id).is_empty() else -1
	var t := table()
	for i in t.size():
		if int(t[i].id) == id:
			return i
	return -1

# Soul damage, player owner (0x82533878 category 0, CONFIRMED 2026-10-23):
# d = o22 + (o24 - o22) * 0.125 * (level - 1) * mastery, then d + (d/64 + 0.25) * INT (vt+0x2c8 base + vt+0x310 bonus).
# mastery = 0x82451ba8: sum of min(level, 9) over Soma's soul list (player_default ids) / (count * 9), local player only.
const DMG_LEVEL_K := 0.125         # 0x821dc450
static var _soma_list: Array = []

static func soma_soul_list() -> Array:   # soulset ids of player_default Soma "ids" (global soul item ids; +0x31c list INFERRED to be this one)
	if _soma_list.is_empty():
		var dir := ItemCatalog.json_dir if ItemCatalog.json_dir != "" else ItemCatalog.default_json_dir()
		var path := dir.path_join("player_default.json")
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data != null:
			var t := table()
			for gid in data.chars[0].ids:
				var i := int(gid) - SOUL_ITEM_BASE
				if i >= 0 and i < t.size():
					_soma_list.append(int(t[i].id))
	return _soma_list

func mastery() -> float:
	var list := soma_soul_list()
	if list.is_empty():
		return 0.0
	var sum := 0
	for id in list:
		sum += level_of(id)
	return minf(float(sum), list.size() * 9.0) / (list.size() * 9.0)

func soul_damage(id: int, intel: float) -> float:
	var r := row(id)
	var lo := float(_f(r, COL_ATK))
	var d := lo + (float(_f(r, COL_ATK_CAP)) - lo) * DMG_LEVEL_K * float(fire_level(id) - 1) * mastery()
	return d + (d / 64.0 + 0.25) * intel

# The same formula for an explicit soulset record (local index) and type: the Persephone vacuum reads Brauner's row (local 5) at type = tier (SO-E6).
func soul_damage_at(local: int, type: int, intel: float) -> float:
	var t := table()
	var r: Dictionary = t[local] if local >= 0 and local < t.size() else {}
	var lo := float(_f(r, COL_ATK))
	var d := lo + (float(_f(r, COL_ATK_CAP)) - lo) * DMG_LEVEL_K * float(type) * mastery()
	return d + (d / 64.0 + 0.25) * intel

# Re-hit time of the soul's shots (0x82533c60 category 0: soulset u16 +0x2e * 1/59.94 s, CONFIRMED 2026-10-23). It rides the hit record
# (+0x1c) into the target's re-hit list (0x8224e4e8 / 0x8224aea0): keyed by the shot's +0x9f byte (= bullet slot kind 2..5) | channel,
# clamped by rehit_clamp. Skeleton 25 -> 0.417 s, Axe Knight 25, Sniper 15, Spittle Bone 32, Une 30, Fleaman 30, Merman 1 (one frame).
const FRAME_S := TargetRehit.FRAME_S   # 0x821d4848 = 1/59.94
static func rehit_time(id: int) -> float:
	return float(_f(row(id), COL_REHIT)) * FRAME_S

# 0x8224e4e8 clamp of the record time t: t < 0 -> 0.25; 0 <= t < 2 -> t; t > 2 -> 2.0; t == 2 -> 0.25 (CONFIRMED branch order).
static func rehit_clamp(t: float) -> float:
	return TargetRehit.clamp_time(t)

# Level the soul fires at: the save nibble, at least 1 (a held soul has level >= 1; the debug bag can hold a level-0 soul).
func fire_level(id: int) -> int:
	return maxi(level_of(id), 1)

# Model state.
var bullet: Array = [0, 0, 0, 0]   # soulset ids in SLOT_B, SLOT_UP, SLOT_SIDE, SLOT_DOWN (0 = empty)
var enchant := 0                   # soulset id in the enchant slot (0 = empty)
var guardian := 0                  # soulset id in the RB slot, equip word 12 (0 = empty; Soma starts empty, CONFIRMED)
var save: SaveData = SaveData.new()   # soul levels live in the save item bytes (0x1400 + item id, high nibble; CONFIRMED). main.gd sets SaveData.current()
var absorbed := {}                 # test override only: soulset id -> level nibble, read before the save byte (docs/SAVE.md)

func _init() -> void:
	bullet[SLOT_B] = STARTING_BULLET

func bullet_count() -> int:
	var n := 0
	for id in bullet:
		if id != 0:
			n += 1
	return n

# Which bullet slot fires for a pressed direction (0x82450c88). Empty direction slot: B fires only when B is the one equipped bullet soul.
# Returns -1 when nothing fires.
func bullet_slot_for(dir: int) -> int:
	if bullet[dir] != 0:
		return dir
	if bullet[SLOT_B] != 0 and bullet_count() == 1:
		return SLOT_B
	return -1

# Equip a bullet soul into a slot (0 clears it). Refused (false, nothing changes) for a non-bullet soul or one Soma cannot equip (mask o0a bit 0).
func equip_bullet(slot: int, id: int) -> bool:
	if slot < 0 or slot >= SLOT_COUNT or (id != 0 and not _soul_fits(id, ItemDef.SOUL_BULLET)):
		return false
	bullet[slot] = id
	return true

# Equip the enchant soul (0 clears it). Refused for a non-enchant soul or one Soma cannot equip. Slot index: OPEN (ENCHANT_EQUIP_INDEX).
func equip_enchant(id: int) -> bool:
	if id != 0 and not _soul_fits(id, ItemDef.SOUL_ENCHANT):
		return false
	enchant = id
	return true

# Equip the RB soul (0 clears it). Refused for a soul whose slot class is not RB (refuse_reason). The RB driver is soma_guardian.gd (0x824501d0).
func equip_guardian(id: int) -> bool:
	if id != 0 and refuse_reason(id, SLOT_KIND_RB) != "":
		return false
	guardian = id
	return true

# Soul key of a global soul item id: the stored soulset id for a base row, DLC_KEY + local for a DLC row (0 when the row is empty).
static func key_of_item(gid: int) -> int:
	var i := gid - SOUL_ITEM_BASE
	var t := table()
	if i < 0 or i >= t.size() or t[i].is_empty():
		return 0
	return int(t[i].id) if i < ItemCatalog.base_count(ItemDef.KIND_SOUL) else DLC_KEY + i

# Global item id of a soulset id (SOUL_ITEM_BASE + record index, CONFIRMED: 1674 -> 38, 1678 -> 42), or 0 when there is no such soul.
static func item_id(soul_id: int) -> int:
	if soul_id >= DLC_KEY:
		return SOUL_ITEM_BASE + soul_id - DLC_KEY if not row(soul_id).is_empty() else 0
	var t := table()
	for i in t.size():
		if int(t[i].id) == soul_id:
			return SOUL_ITEM_BASE + i
	return 0

static func _soul_fits(id: int, want_type: int) -> bool:
	var d := ItemDef.of(item_id(id))
	return d != null and d.kind == ItemDef.KIND_SOUL and d.soul_type() == want_type and d.can_equip(SOMA_CHAR)

func bullet_cost(id: int) -> float:
	return float(_f(row(id), COL_MP))

func level_of(id: int) -> int:
	return level_for(int(absorbed[id]) if absorbed.has(id) else save.count(item_id(id)))

func bullet_atk(id: int) -> int:
	return scaled(row(id), level_of(id))

# Pick-up (0x82460f40 event 0x104 -> 0x82459050 count 1 -> 0x82224b48): nibble + 1, clamped to 0..9 (CONFIRMED).
func absorb(id: int) -> void:
	save.acquire(item_id(id), 1)

# Passive enchant contribution while equipped: stat block offset -> amount (empty when no enchant soul).
# Classes 3, 4 and 6 are modelled; class 11 (Peeping Eye) has no stat (it reveals breakable walls: reveals_walls). Classes 7, 8 (S+0x70 / +0x74) and 12 (flag +0x78) are written by 0x8245ede8 but their readers are not traced (no chapter 1 soul).
func enchant_stats() -> Dictionary:
	var out := {}
	if enchant == 0:
		return out
	var r := row(enchant)
	if _f(r, COL_TYPE) != TYPE_ENCHANT:
		return out
	var cls := _f(r, COL_CLASS)
	var sid := _f(r, COL_STAT)
	var off := -1
	if cls == ENCHANT_CLASS_STAT_UP:
		off = ENCHANT_OFFSET.get(sid, -1)
	elif cls == ENCHANT_CLASS_STAT_UP_ALT:
		off = ENCHANT_OFFSET_ALT.get(sid, -1)
	elif cls == ENCHANT_CLASS_RESIST and sid - 0x2f >= 0 and sid - 0x2f < RESIST_OFFSET.size():
		off = RESIST_OFFSET[sid - 0x2f]
	elif cls == ENCHANT_CLASS_HEAL:
		off = OFF_SUCCUBUS
	elif cls == ENCHANT_CLASS_COINS:
		off = OFF_COINS
	if off >= 0:
		out[off] = scaled_f(r, level_of(enchant)) if off in FRACTIONAL_OFFSETS else scaled(r, level_of(enchant))
	return out
