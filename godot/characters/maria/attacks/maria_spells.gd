## Maria's casts: the Doves on X (kind 0, requested by MariaAttack) and the beasts / Hymn on the four B slots (equip words 8..11, kinds 2..5): the shared cast host
## (CharacterSpells) with the beast4set rows (MARIA.md 3 / 5). Poses: Doves 0x49 stand / 0x4a crouch / 0x4b air, beasts 0xef stand / 0xf0 air, Hymn 0xde (OPD 37), not
## castable in the air. The cast is pushed at the Enter (queue entry at once); the host objects are not traced: MariaShot is a placeholder (INFERRED). No charge, no
## held cast. A crouch cast of a beast stands up in the game (MARIA.md 3); here the pose plays and the crouch flag is left to Player (gap).
## The host objects are traced (2026-10-29, MARIA.md 2 / 3): MariaDoves, MariaQingLong, MariaZhuQue (two birds), MariaBaiHu, MariaHymn (seven MariaHymnNote). The Hymn cast
## state lasts 4.727 s (a jump press cancels it, as a state change request does in the DLL).
class_name MariaSpells extends CharacterSpells

const MARIA := 9
const BEAST_BASE := 2211              # global id of beast4set row 0 (kind 11, INFERRED to be beast4set, DLC_CHARACTERS.md); row 3 Xuan Wu is the RB, row 4 Hymn
const ROWS := 5
const HYMN := 4
const XUAN_WU := 3
const KEY_DOVES := 1                  # re-hit key of the X hand (kind 0); the B slots use slot + 2
const DOVES_REHIT := 20.0             # weapon row 77 o28 first byte 0x14 frames (0x8246c910: byte x 1 frame; the second byte 0xff = none)
const ANIM_DOVES := [0x49, 0x4a, 0x4b]
const ANIM_BEAST := [0xef, 0xf0]
const ANIM_HYMN := 0xde
const ZHU_QUE := 1
const HYMN_SECONDS := 4.727          # 0x83482150, the DLL's Hymn state length (update 0x834915d0)
const AXE_ID := 1552                 # sub-weapon record 1 (global 1551 + 1): Zhu Que's ctor passes category 1, id 1 to the damage base (MARIA.md 5)

static var _rows: Array = []

var def: CharacterDef
var attack: MariaAttack = null
var hymn_cast := false

func setup_maria(p: Node2D, w: Node2D, d: CharacterDef, g: CharacterAttack, s: SaveData) -> void:
	setup(p, w, [], g)
	def = d
	save = s
	attack = g as MariaAttack
	reload_slots()

func reload_slots() -> void:
	var start: Dictionary = ItemCatalog.START_EQUIPMENT["Maria"]
	var fresh := save == null or not save.char_initialized(MARIA)
	for i in 4:
		spells[i] = start.get(8 + i, 0) if fresh else save.equip(MARIA, 8 + i)

func skill_list() -> Array:   # player_maria.def +0x90 (Xuan Wu 2214 is not in it)
	return [2211, 2212, 2213, 2215]

func _base_int() -> float:
	return def.int_stat if def != null else BASE_INT

## The beast4set rows (assets/json/beast4set_named.json): kind 11 has no ItemCatalog table.
static func rows() -> Array:
	if _rows.is_empty():
		var dir := ItemCatalog.json_dir if ItemCatalog.json_dir != "" else ItemCatalog.default_json_dir()
		var f := FileAccess.open(dir.path_join("beast4set_named.json"), FileAccess.READ)
		if f != null:
			var data = JSON.parse_string(f.get_as_text())
			if data is Dictionary:
				_rows = data.get("records", [])
	return _rows

static func row_of(id: int) -> int:
	return id - BEAST_BASE

static func beast(id: int) -> Dictionary:
	var r := row_of(id)
	var all := rows()
	return all[r] if r >= 0 and r < all.size() else {}

## MP cost: beast4set `o24` (10 for the four casts, 0 for Xuan Wu).
static func cost_of(id: int) -> float:
	return float(beast(id).get("o24", 0))

func level_of(id: int) -> int:   # 0x823ca6d8 kind 11: the use counter
	return 1 if save == null else clampi(save.skill_level(MARIA, id), 1, 9)

func type_of(id: int) -> int:
	return maxi(level_of(id) - 1, 0)

## 0x82533878 category 7: d = o1c + (o1e - o1c) x 0.125 x type (no weapon mastery), then d + (d / 64 + 0.25) x INT (CONFIRMED formula).
func spell_damage(id: int, type := -1) -> float:
	var t := float(type_of(id) if type < 0 else type)
	var d: float
	if row_of(id) == ZHU_QUE:
		# Zhu Que's birds register category 1 id 1 (the Axe record): o0a + (o0c - o0a) x 0.125 x type, no Brilliant Mail modelled here (CONFIRMED code, V to confirm in play)
		var a := ItemCatalog.row(AXE_ID)
		var alo := float(a.get("o0a", 0))
		d = alo + (float(a.get("o0c", 0)) - alo) * 0.125 * t
	else:
		var r := beast(id)
		var lo := float(r.get("o1c", 0))
		d = lo + (float(r.get("o1e", 0)) - lo) * 0.125 * t
	return d + (d / 64.0 + 0.25) * intel()

## Re-hit time: beast4set `o28` frames / 59.94 (0x82533c60 category 7, unit INFERRED).
static func rehit_of(id: int) -> float:
	if row_of(id) == ZHU_QUE:
		return float(ItemCatalog.row(AXE_ID).get("o14", 0)) * TargetRehit.FRAME_S   # category 1: subweaponset o14 (Axe 25 f)
	return float(beast(id).get("o28", 0)) * TargetRehit.FRAME_S

## Doves damage: the weapon's ATK (row 77, 1 / 38, grown by her four beasts, WeaponGrowth) plus the STR term.
func doves_damage() -> float:
	return attack.power() if attack != null else 1.0 + (1.0 / 64.0 + 0.25) * def.str_stat

## X press (kind 0): same gate as a B cast; the weapon row's MP cost is read from the swing host (0 for the Doves).
func request_doves() -> bool:
	if casting or (gate != null and gate.attacking):
		return false
	if gate != null and not gate.state_accepts():
		return false
	if attack != null and attack.cooldowns[0] > 0.0:
		return false
	var cost := 0.0 if attack == null else attack.mp_cost
	if player.mp_available() < cost:
		return false
	player.spend_mp(cost)
	var crouched: bool = _on_ground() and "crouching" in player and player.crouching
	_start_cast()
	hymn_cast = false
	_resolve_anim(ANIM_DOVES[2 if cast_air else (1 if crouched else 0)])
	cast_pending = {"id": -1, "slot": -1}
	_push()
	return true

func _request(dir: int) -> bool:
	var slot := slot_for(dir)
	if slot < 0:
		return false
	var id: int = spells[slot]
	var r := row_of(id)
	if r < 0 or r >= ROWS or r == XUAN_WU:
		return false
	var cost := cost_of(id)
	if player.mp_available() < cost:
		return false
	if r == HYMN and not _on_ground():
		return false   # the air Enter calls the state exit instead of pushing (MARIA.md 3)
	player.spend_mp(cost)
	_start_cast()
	_resolve_anim(ANIM_HYMN if r == HYMN else ANIM_BEAST[1 if cast_air else 0])
	hymn_cast = r == HYMN
	cast_pending = {"id": id, "slot": slot}
	_push()   # pushed at the Enter
	return true

func _resolve_anim(aid: int) -> void:
	cast_opd = maxi(def.opd_of(aid), 0) if def != null else 19
	cast_ticks = 19.0
	_measure_cast()

## A jump press during the Hymn is a state change request: the DLL cancels the voice and the state ends (0x834915d0).
func _cast_step(dt: float) -> void:
	if casting and hymn_cast and InputMap.has_action("jump") and GameInput.just("jump"):
		_end()
		return
	super._cast_step(dt)

func animation_completes_cast() -> bool:
	return not hymn_cast

func body_animation_loops() -> bool:   # 0xde SING: animmap mode 2, repeats for the whole state
	return hymn_cast

# dllMaria 0x834915d0 ends Hymn by state time, independently of its SING clip.
func _cast_finished() -> bool:
	return cast_t >= HYMN_SECONDS if hymn_cast else super._cast_finished()

func _end() -> void:
	super._end()
	hymn_cast = false

## The beast cast point: the feet + (0, 5.5) (MEASURED from the Zhu Que cast anchor and the Hymn note spawn height; Qing Long and Bai Hu use the same point, INFERRED).
func cast_origin() -> Vector2:
	return player.position + Vector2(0.0, MariaShot.CAST_DY - MariaShot.HOST_UP)

func _hooks(s: MariaShot, key: int, rt: float, id := -1) -> void:
	s.thrower = player
	if id >= 0:
		s.set_meta("skill_id", id)
	s.add_shot = Callable(self, "_late_add").bind(key, rt, id)   # a bound method: invalid once the caster's host is freed (a lambda stayed valid and called a freed self)

func _late_add(c: Node2D, key: int, rt: float, id := -1) -> void:
	if id >= 0:
		c.set_meta("skill_id", id)
	_add_shot(c, key, rt)

func _push() -> Array:
	var c := cast_pending
	cast_pending = {}
	if c.is_empty():
		return []
	var facing: int = player.facing if "facing" in player else 1
	var out: Array = []
	if int(c.id) < 0:
		var d := MariaDoves.new()
		d.setup_doves(facing, doves_damage(), player.position + MariaDoves.ANCHOR)
		_hooks(d, KEY_DOVES, DOVES_REHIT * TargetRehit.FRAME_S)
		_add_shot(d, KEY_DOVES, DOVES_REHIT * TargetRehit.FRAME_S)
		Player.attack_se(self, attack.weapon_se if attack != null else 66, d.position)
		out.append(d)
		return out
	var id: int = c.id
	var r := row_of(id)
	var key := int(c.slot) + 2
	var rt := rehit_of(id)
	var dmg := spell_damage(id)
	var t := type_of(id)
	var at := cast_origin()
	match r:
		0:
			var q := MariaQingLong.new()
			q.setup_qing_long(facing, t, dmg, at)
			_hooks(q, key, rt, id)
			_add_shot(q, key, rt)
			out.append(q)
		ZHU_QUE:
			for f in [1, 0]:
				var b := MariaZhuQue.new()
				b.setup_bird(f, t, dmg, at)
				_hooks(b, key, rt, id)
				_add_shot(b, key, rt)
				out.append(b)
		2:
			var h := MariaBaiHu.new()
			h.setup_bai_hu(facing, t, dmg, at)
			_hooks(h, key, rt, id)
			_add_shot(h, key, rt)
			out.append(h)
		_:
			var m := MariaHymn.new()
			m.setup_hymn(facing, t, dmg, at)
			_hooks(m, key, rt, id)
			_add_shot(m, key, rt)
			out.append(m)
	return out
