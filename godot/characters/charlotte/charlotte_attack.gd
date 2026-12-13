## Charlotte's weapon swing (X): the shared host swing (CharacterAttack) with dllCharlotte's data (CHARLOTTE.md 2): the Book of Binding in hand 1 (weaponset
## row 122, hand 2 is disabled for her: slot mask 0x4ffc), the body anims 0x49 stand / 0x4a crouch / 0x4b air with the recoveries 0x4d / 0x4e, the book sprite
## set (three sets wp79 / wp76 / wpa0 chosen by her spell levels) and the weapon ATK that grows with the learned spells (weapon skill kind 1, COMBAT.md).
class_name CharlotteAttack extends CharacterAttack

const BOOK_ID := 173                  # global item id of weaponset row 122 Book of Binding (START_EQUIPMENT hand 0)
const MAX_LEVEL := 9
## Body anims (DLL ids): stand, crouch, air, stand recovery, crouch recovery (Enters 0x831c16a0 / 0x831c17c8 / 0x831c1920; the air one has no recovery).
const ANIMS := [0x49, 0x4a, 0x4b, 0x4d, 0x4e]
const CROUCH_Y := 20.0                # state 0x18 Enter stores 20.0 in the state field +0x28 (stand and air Enters store 0): the crouch weapon offset
const CHAIN_FROM := 20                # spell level sum from which the second book set is used (the Simon whip-set rule 0x8244d4e8, CONFIRMED to apply, tome.md)

var def: CharacterDef
var save: SaveData = null
var skill_ids: Array = []             # player_default.def skill list: the 22 learning spells
var set_index := 0                    # book sprite set in use (0..2)

func setup_charlotte(p: Node2D, st: StageObjects, d: CharacterDef, s: SaveData) -> void:
	def = d
	save = s
	skill_ids = _read_skill_ids()
	setup(p, "", {}, d.str_stat, [])
	stage = st
	set_default_weapon()

func _read_skill_ids() -> Array:
	var dir := ItemCatalog.json_dir if ItemCatalog.json_dir != "" else ItemCatalog.default_json_dir()
	var f := FileAccess.open(dir.path_join("player_default.json"), FileAccess.READ)
	if f != null:
		var data = JSON.parse_string(f.get_as_text())
		if data != null:
			for c in data.chars:
				if str(c.name) == def.key:
					return c.ids.duplicate()
	return []

func _load_default() -> void:   # hand 1 empty -> the Book of Binding
	var d := ItemDef.of(BOOK_ID)
	if d == null:
		return
	hand_defs[0] = d
	_load_hand(0)

func set_default_weapon() -> void:
	cancel()
	hand_defs[0] = ItemDef.of(BOOK_ID)
	hand_defs[1] = null
	_load_hand(0)

## Hand 2 does nothing for Charlotte (slot 1 is disabled in her record, EQUIP_RULES.md 6).
func set_hands(d0: ItemDef, _d1: ItemDef) -> void:
	super.set_hands(d0, null)

func request(req_kind := 0) -> bool:
	if req_kind != 0:
		return false
	return super.request(req_kind)

## The n-th book set of the weapon's list (rec+0x4c + 4 x 7: bytes 0x79, 0x76, 0xa0 for the Book of Binding), n from the spell level sum.
func _weapon_dir(d: ItemDef) -> String:
	var at := 0x4c + 4 * (def.weapon_char_id if def != null else 7)
	var v: int = (int(d.row.get("o%02x" % at, -1)) & 0xffff) << 16 | (int(d.row.get("o%02x" % (at + 2), -1)) & 0xffff)
	var sets: Array = []
	for i in 4:
		var b := (v >> (8 * i)) & 0xff
		if b != 0xff:
			sets.append(b)
	if sets.is_empty():
		return ""
	set_index = mini(book_level(), sets.size() - 1)
	var dir := "res://assets/fx/weapon/wp/wp%02x" % sets[set_index]
	return dir if FileAccess.file_exists(dir + "/object.json") else ""

## Sum of the spell levels (copies held, cap 9) over the skill list.
func level_sum() -> int:
	if save == null:
		return 0
	var n := 0
	for id in skill_ids:
		n += mini(save.count(int(id)), MAX_LEVEL)
	return n

## Book set 0 / 1 / 2: sum < 20 -> 0, all spells at 9 -> 2, else 1 (the Simon rule, INFERRED for Charlotte).
func book_level() -> int:
	var sum := level_sum()
	if sum < CHAIN_FROM:
		return 0
	return 2 if not skill_ids.is_empty() and sum >= skill_ids.size() * MAX_LEVEL else 1

func _opd(aid: int) -> int:
	return maxi(def.opd_of(aid), 0) if def != null else 0

func _resolve_body() -> void:
	for i in 3:
		body_ids[i] = _opd(ANIMS[i])
	recovery_ids = [_opd(ANIMS[3]), _opd(ANIMS[4])]

func _on_swing_start() -> void:
	if kind == 0 and hand_defs[0] != null and book_level() != _loaded_level():
		_load_sprite(_weapon_dir(hand_defs[0]))   # a spell was learned since the set was loaded
	body_ticks = _measure_body()
	if sf != null:
		_show()

## Each book colour occupies two consecutive rows.
func palette_interval() -> int:
	return 2

func _loaded_level() -> int:
	return set_index

func body_names() -> Array:   # every swing and recovery anim: they play once
	var out := []
	for a in ANIMS:
		if def != null and def.opd_of(a) >= 0:
			out.append("a%03d" % _opd(a))
	return out

func weapon_offset_y() -> float:   # state 0x18 only
	return CROUCH_Y if crouch and not air else 0.0

## Mean of the spell levels over 9 (0 for a spell not learned): the weapon ATK mastery (COMBAT.md 0x8245d178, skill kind 1).
func mastery() -> float:
	if skill_ids.is_empty():
		return 0.0
	return float(level_sum()) / (skill_ids.size() * MAX_LEVEL)

func power() -> float:
	return _atk(atk_min, atk_max)

func hand_power(k: int) -> float:
	if k != 0:
		return 0.0
	return power()

func _atk(lo: float, hi: float) -> float:
	var w := lo + (hi - lo) * mastery()
	return w + (w / 64.0 + 0.25) * strength
