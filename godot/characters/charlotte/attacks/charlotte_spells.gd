## Charlotte's spells on the four B slots (B, Up+B, Side+B, Down+B; any equipped learning spell in any slot, equip words 8..11): the shared cast host
## (CharacterSpells) with the spells of the save, the cast pose (anim 0xef stand / 0xf0 air, both OPD 18), the MP cost, the spell level from the copies held
## and the learning-spell damage. The cast is pushed at the Enter (queue entry {spell, type 5, 0, flag, 0}, CHARLOTTE.md 3); the host builds the shot.
## The shot objects are the exe's category-8 objects (CHARLOTTE.md 3a); CharlotteShot.make builds all 23. Spell charging: none in the DLL (CHARLOTTE.md 4).
class_name CharlotteSpells extends CharacterSpells

const CHARLOTTE := 7
const LEARNING_BASE := 1861           # global id of learning spell local 0 (kind 8 threshold, DATA_TABLES.md)
const FIREBALL := 1869
const RAGING_FIRE := 1865
const SPLASH_NEEDLE := 1870
const SUMMON_SKELETON := 1864
## Spells with a built shot object (CharlotteShot.BUILT; all 23 since 2026-10-31). An unbuilt one would refuse the press (last_open).
const BUILT := CharlotteShot.BUILT
const ANIM_STAND := 0xef              # Enter 0x831c16a0, request kinds 2..5
const ANIM_AIR := 0xf0                # Enter 0x831c1920
## Local spell indices that refuse an air cast (0x831c13f8 returns 0 for kind 2..5 in the air when local is 1 Summon Gunman, 3 Summon Skeleton or 0x11 Delta Spark).
const NO_AIR_LOCAL := [1, 3, 0x11]
const SKILL_COUNT := 22               # player_default.def Charlotte skill list (1861..1883 without Delta Spark)

var def: CharacterDef
var skill_ids: Array = []             # the 22 ids of mastery (set by the kit from the attack)

func setup_charlotte(p: Node2D, w: Node2D, d: CharacterDef, g: CharacterAttack, s: SaveData, ids: Array) -> void:
	setup(p, w, [], g)
	def = d
	save = s
	skill_ids = ids
	reload_slots()

func reload_slots() -> void:
	for i in 4:
		spells[i] = save.equip(CHARLOTTE, 8 + i) if save != null else 0
	if save == null or not save.char_initialized(CHARLOTTE):
		spells[0] = ItemCatalog.START_EQUIPMENT["Charlotte"].get(8, 0)

func _base_int() -> float:
	return def.int_stat if def != null else BASE_INT

static func spell_row(id: int) -> Dictionary:
	return ItemCatalog.row(id)

static func local_of(id: int) -> int:
	return id - LEARNING_BASE

## MP cost: learningset `o24` (Fireball 8, Raging Fire 15, Splash Needle 15).
static func cost_of(id: int) -> float:
	return float(spell_row(id).get("o24", 0))

func type_of(id: int) -> int:   # the ctor gets level - 1
	return maxi(level_of(id) - 1, 0)

## Mean of the spell levels over 9 (0.82451ba8 for the local player): 0 without a save.
func mastery() -> float:
	return 0.0 if skill_ids.is_empty() else held_share(skill_ids)

## 0x82533878 category 8: d = o1c + (o1e - o1c) x 0.125 x type x mastery, then d + (d / 64 + 0.25) x INT (CONFIRMED formula; the row = learningset).
func spell_damage(id: int, type := -1) -> float:
	if id == CharlotteShot.PIERCING_BEAM:   # PB-1: the object reads glyph row 3 (Nitesco), no mastery factor
		var bd := CharlottePiercingBeam.base_damage(type_of(id) if type < 0 else type)
		return bd + (bd / 64.0 + 0.25) * intel()
	var r := spell_row(id)
	var lo := float(r.get("o1c", 0))
	var d := lo + (float(r.get("o1e", 0)) - lo) * 0.125 * float(type_of(id) if type < 0 else type) * mastery()
	return d + (d / 64.0 + 0.25) * intel()

## Re-hit time: learningset `o28` frames / 59.94 (0x82533c60, INFERRED to read o28 for category 8 as for the dark magic).
static func rehit_of(id: int) -> float:
	return float(spell_row(id).get("o28", 0)) * TargetRehit.FRAME_S

func _request(dir: int) -> bool:
	var slot := slot_for(dir)
	if slot < 0:
		return false
	var id: int = spells[slot]
	if not id in BUILT:
		last_open = id
		return false
	var in_air := not _on_ground()
	if in_air and local_of(id) in NO_AIR_LOCAL:
		return false
	var cost := cost_of(id)
	if player.mp_available() < cost:
		return false
	var crouched: bool = _on_ground() and "crouching" in player and player.crouching
	if crouched and player.has_method("can_stand") and not player.can_stand():
		cast_dropped += 1
		return true
	player.spend_mp(cost)
	_start_cast()
	_resolve_anim(ANIM_AIR if cast_air else ANIM_STAND)
	cast_pending = {"id": id, "slot": slot}
	SePlayer.voice(cast_voice(id), player.position, player)   # CH-V1: the cast Enter writes the voice variant (vt+0x45c(5, local)); no chance roll
	CharlotteCastCircle.spawn(player)   # event 9
	_push()   # pushed at the Enter (Function_831CAF88 in 0x831c16a0)
	return true

## CH-V1 (CONFIRMED 2026-11-19, charlotte.md "Cast voices"): learningset local 0..22 -> variant 0x1e + local = VX_CHA_WAZA11 .. WAZA33; the DLC spells (23..25) -> 0x3c = WAZA41.
static func cast_voice(id: int) -> int:
	var l := local_of(id)
	if l >= 0 and l <= 22:
		return 0x1e + l
	return 0x3c if l >= 23 and l <= 25 else 0

func _resolve_anim(aid: int) -> void:
	cast_opd = maxi(def.opd_of(aid), 0) if def != null else 18
	cast_ticks = 28.0
	_measure_cast()


## Later shots of a holder / emitter (Ice Needle, Acidic Bubbles, Deathscythe, Summons, Splash Needle) go to the world through this bound method, so the callable is invalid
## (and the emitter stops handing shots over) once the caster's spell host is freed; a lambda stayed "valid" and called a freed `self`.
func _late_shot(s2: Node2D, id: int, key: int, rt: float) -> void:
	if not s2.has_meta("hit_flags"):
		CharlotteShot.tag(s2, id)   # CH-F1: later shots of a holder / emitter carry the row flags too
	_add_shot(s2, key, rt)

func _push() -> Array:
	var c := cast_pending
	cast_pending = {}
	if c.is_empty():
		return []
	var id: int = c.id
	var key := int(c.slot) + 2
	var rt := rehit_of(id)
	var held: Array = []
	var made := CharlotteShot.make(id, player.facing if "facing" in player else 1, spell_damage(id), cast_origin(), level_of(id),
		Callable(self, "cast_origin"), Callable(self, "_late_shot").bind(id, key, rt), held, Callable(self, "_heal"), Callable(self, "_targets"), player)
	for s in made:
		if s is ShanoaGlyphShot:
			(s as ShanoaGlyphShot).bind_feet(player)   # PB-2b
		if s is CharlotteHeal:
			wire_heal(s)
		_add_shot(s, key, rt)
	cast_held = held   # the Splash Needle holder spits until the cast state ends (mode 1 / 4 release, CHARLOTTE.md 3a)
	return made
