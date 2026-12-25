## Yoko's spirits on the four B slots (B, Up+B, Side+B, Down+B; equip words 8..11): the shared cast host (CharacterSpells) with the spirit rows of the save, the cast
## pose by row (0xef Holy Flames, 0xde Blue Splash, 0xdf Holy Lightning, stand and air alike, OPD 23 / 24 / 25), the MP cost, the level from the use counter and the
## spirit damage (YOKO.md 3 / 4). The cast is pushed at the Enter (queue entry {row, type 7, 0, 0}); the host builds the objects (YokoShot). No charge, no held cast,
## no RB.
class_name YokoSpells extends CharacterSpells

const YOKO := 8
const SPIRIT_BASE := 2161             # global id of spirit row 0 (kind 10, INFERRED to be the spiritset, DLC_CHARACTERS.md)
const ROWS := 3
## Spirit row -> cast anim (DLL ids; the Enters 0x834012c8 / 0x83401518 pick by obj+0x138, other rows 0xef).
const ANIMS := [0xef, 0xde, 0xdf]
## Spirit row -> cast voice variant (vt+0x45c(7, row) 0x83401280, no chance roll): VX_YOK_WAZA11 / 12 / 13.
const CAST_VOICE := [0x1e, 0x1f, 0x20]

static var _rows: Array = []

var def: CharacterDef

func setup_yoko(p: Node2D, w: Node2D, d: CharacterDef, g: CharacterAttack, s: SaveData) -> void:
	setup(p, w, [], g)
	def = d
	save = s
	reload_slots()

func reload_slots() -> void:
	var start: Dictionary = ItemCatalog.START_EQUIPMENT["Yoko"]
	var fresh := save == null or not save.char_initialized(YOKO)
	for i in 4:
		spells[i] = start.get(8 + i, 0) if fresh else save.equip(YOKO, 8 + i)

func skill_list() -> Array:   # player_yoko.def +0x90
	return [2161, 2162, 2163]

func _base_int() -> float:
	return def.int_stat if def != null else BASE_INT

## The spiritset rows (assets/json/spiritset_named.json): kind 10 has no ItemCatalog table.
static func rows() -> Array:
	if _rows.is_empty():
		var dir := ItemCatalog.json_dir if ItemCatalog.json_dir != "" else ItemCatalog.default_json_dir()
		var f := FileAccess.open(dir.path_join("spiritset_named.json"), FileAccess.READ)
		if f != null:
			var data = JSON.parse_string(f.get_as_text())
			if data is Dictionary:
				_rows = data.get("records", [])
	return _rows

static func row_of(id: int) -> int:
	return id - SPIRIT_BASE

static func spirit(id: int) -> Dictionary:
	var r := row_of(id)
	var all := rows()
	return all[r] if r >= 0 and r < all.size() else {}

## MP cost: spiritset `o24` (8 / 12 / 15).
static func cost_of(id: int) -> float:
	return float(spirit(id).get("o24", 0))

func level_of(id: int) -> int:   # 0x823ca6d8 kind 10: the use counter
	return 1 if save == null else clampi(save.skill_level(YOKO, id), 1, 9)

func type_of(id: int) -> int:
	return maxi(level_of(id) - 1, 0)

## 0x82533878 category 6: d = o1c + (o1e - o1c) x 0.125 x type (no weapon mastery), then d + (d / 64 + 0.25) x INT (CONFIRMED formula).
func spell_damage(id: int, type := -1) -> float:
	var r := spirit(id)
	var lo := float(r.get("o1c", 0))
	var d := lo + (float(r.get("o1e", 0)) - lo) * 0.125 * float(type_of(id) if type < 0 else type)
	return d + (d / 64.0 + 0.25) * intel()

## Re-hit time: spiritset `o28` frames / 59.94 (0x82533c60 category 6, unit INFERRED).
static func rehit_of(id: int) -> float:
	return float(spirit(id).get("o28", 0)) * TargetRehit.FRAME_S

func _request(dir: int) -> bool:
	var slot := slot_for(dir)
	if slot < 0:
		return false
	var id: int = spells[slot]
	var r := row_of(id)
	if r < 0 or r >= ROWS:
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
	_resolve_anim(ANIMS[r])   # all three spirits can be cast in the air (YOKO.md 3)
	_voice(CAST_VOICE[r])
	cast_pending = {"id": id, "slot": slot}
	_push()   # pushed at the Enter (queue entry at once, YOKO.md 3)
	return true

func _voice(variant: int) -> void:   # not for a skeleton player (co-op stand-in)
	if not SkeletonForm.is_skeleton(player):
		SePlayer.voice(variant, player.position, player)

func _resolve_anim(aid: int) -> void:
	cast_opd = maxi(def.opd_of(aid), 0) if def != null else 23
	cast_ticks = 49.0
	_measure_cast()

func _push() -> Array:
	var c := cast_pending
	cast_pending = {}
	if c.is_empty():
		return []
	var id: int = c.id
	var r := row_of(id)
	var type := type_of(id)
	var n := 1
	if r == 1:
		n = YokoShot.blade_count(type)   # 0x825405d8: 4 / 5 / 6 / 7 blades by the level byte
	elif r == 2:
		n = YokoShot.bolt_count(type)    # 0x82543880: 2 / 3 / 4 / 5 bolts
	var out := []
	for i in n:
		var s := YokoShot.new()
		s.setup_spirit(r, player.facing if "facing" in player else 1, spell_damage(id), cast_origin(), n, i)
		s.follow = cast_origin            # the objects track the caster body centre (0x82448730)
		s.targets_fn = _targets
		s.shots_fn = func() -> Array: return stage.bones if stage != null else []
		s.set_meta("skill_id", id)
		_add_shot(s, int(c.slot) + 2 + 16 * i, rehit_of(id))   # one damage source per object (key INFERRED)
		out.append(s)
	return out
