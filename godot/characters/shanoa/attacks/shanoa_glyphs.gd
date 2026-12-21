## Shanoa's glyph casts on the four B slots (B, Up+B, Side+B, Down+B; any equipped glyph in any slot, equip words 8..11): the shared cast host
## (CharacterSpells) with the glyphs of the save, the cast pose (anim 0x49 stand / 0x4b air, states 0x17 / 0x19 with request kind 2..5), the MP cost and the
## glyph level from the use counter. The cast is pushed at the Enter (queue entry {row, type 6, 0, 0}); the host objects are ShanoaGlyphShot (SHANOA.md 3a). Model and gaps:
## SHANOA.md 3 (the glyph equip / cost reading is INFERRED, roadmap "Questions for V").
class_name ShanoaGlyphs extends CharacterSpells

const SHANOA := 6
const IGNIS := 2061
const GRANDO := 2062
const FULGUR := 2063
const NITESCO := 2064
const MAGNES := 2065
const BUILT := [IGNIS, GRANDO, FULGUR, NITESCO, 2066, 2067, 2068]   # + the DLC glyphs Globus, Acerbatus, Luminatio (ShanoaDlcShot)
const ANIM_STAND := 0x49    # Enter 0x83251680, request kinds 2..5 (the crouch Enter rewrites itself to the stand state)
const ANIM_AIR := 0x4b      # Enter 0x83251ba0

var def: CharacterDef
var glyphs: Array = [0, 0, 0, 0]      # global item ids in equip words 8..11 (B, Up, Side, Down)
var script_level := -1                # tests: fixed glyph level instead of the save's counter

func setup_shanoa(p: Node2D, w: Node2D, d: CharacterDef, g: CharacterAttack, s: SaveData) -> void:
	setup(p, w, [], g)
	def = d
	save = s
	reload_slots()

func reload_slots() -> void:
	for i in 4:
		glyphs[i] = save.equip(SHANOA, 8 + i) if save != null else 0
	if save == null or not save.char_initialized(SHANOA):
		glyphs[0] = ItemCatalog.START_EQUIPMENT["Shanoa"].get(8, 0)

func _base_int() -> float:
	return def.int_stat if def != null else BASE_INT

func slot_for(dir: int) -> int:   # 0x82450c88
	if glyphs[dir] != 0:
		return dir
	var n := 0
	for g in glyphs:
		if g != 0:
			n += 1
	return SLOT_B if n == 1 and glyphs[SLOT_B] != 0 else -1

static func glyph_row(id: int) -> Dictionary:
	return ItemCatalog.row(id)

## MP cost: glyphset `o24` (the table is laid out like darkmagicset, whose `o24` is the cost: Hellfire 10; every base glyph 15, Magnes 0).
static func cost_of(id: int) -> float:
	return float(glyph_row(id).get("o24", 0))

## Level 1..9 from the glyph's use counter (SaveData.glyph_level); a start glyph never acquired counts as level 1.
func level_of(id: int) -> int:
	if script_level > 0:
		return script_level
	if save == null:
		return 1
	return clampi(save.glyph_level(SHANOA, id), 1, 9)

## o1c + (o1e - o1c) x 0.125 x (level - 1), then + (d / 64 + 0.25) x INT (the spell / subweapon shot formula; the glyph category of 0x82533878 is not traced, INFERRED).
func glyph_damage(id: int) -> float:
	var r := glyph_row(id)
	var lo := float(r.get("o1c", 0))
	var d := lo + (float(r.get("o1e", 0)) - lo) * 0.125 * float(level_of(id) - 1)
	return d + (d / 64.0 + 0.25) * intel()

## Re-hit time: glyphset `o28` frames / 59.94 (Ignis 1, Grando 1, Fulgur 6, Nitesco 30).
static func rehit_of(id: int) -> float:
	return float(glyph_row(id).get("o28", 0)) * TargetRehit.FRAME_S

func _request(dir: int) -> bool:
	var slot := slot_for(dir)
	if slot < 0:
		return false
	var id: int = glyphs[slot]
	if not id in BUILT:
		last_open = id
		return false
	var cost := cost_of(id)
	if player.mp_available() < cost:
		return false
	player.spend_mp(cost)
	var crouched: bool = _on_ground() and "crouching" in player and player.crouching
	if crouched and player.has_method("can_stand") and not player.can_stand():
		cast_dropped += 1
		return true
	_start_cast()
	_resolve_anim(ANIM_AIR if cast_air else ANIM_STAND)
	if randf() < 0.3 and id >= IGNIS and id <= NITESCO:   # SH-V1: cast voice VX_SHA_WAZA13..16 (variants 0x20..0x23) with the shared 30 % roll
		SePlayer.voice(0x20 + id - IGNIS, player.position, player)
	cast_pending = {"id": id, "slot": slot}
	_push()   # pushed at the Enter (Function_8325AC90 at 0x83251680 / 0x83251ba0, SHANOA.md 3)
	return true

func _resolve_anim(aid: int) -> void:
	cast_opd = maxi(def.opd_of(aid), 0) if def != null else 38
	cast_ticks = 38.0
	_measure_cast()

## Both native and DLL glyphs register the magnitude on the shot. Only Grando
## adds a target bit after the shared builder returns.
static func _set_contact(shot: Node2D, id: int) -> void:
	var row: Dictionary = glyph_row(id)
	var attributes: int = int(row.o0c)
	var blow: int = int(row.o08)
	var flags: int = 0x80000002 | ((attributes & 0xff) << 5) | ((attributes & 0xe00) << 4) | ((attributes & 0x1000) << 11)
	if blow < 0:
		flags |= 0x20000
	if id == GRANDO:
		flags |= 8
	shot.set_meta("glyph", id)
	shot.set_meta("hit_flags", flags)
	shot.set_meta("knock_speed", float(absi(blow)))

func _push() -> Array:
	var c := cast_pending
	cast_pending = {}
	if c.is_empty():
		return []
	var id: int = c.id
	var out := []
	if ShanoaDlcShot.is_dlc(id):   # Globus / Acerbatus / Luminatio: DLL shots with their own sprites
		var fc: int = player.facing if "facing" in player else 1
		for s in ShanoaDlcShot.make_cast(id, fc, glyph_damage(id), cast_origin(), level_of(id) - 1):
			_set_contact(s, id)
			_add_shot(s, int(c.slot) + 2 + 16 * s.index, rehit_of(id))
			out.append(s)
		return out
	var n := ShanoaGlyphShot.object_count(id)
	for i in n:
		var s := ShanoaGlyphShot.new()
		s.setup_glyph(id, player.facing if "facing" in player else 1, glyph_damage(id), cast_origin(), n, i, level_of(id) - 1)
		s.follow = cast_origin            # Nitesco's beam tracks the caster body centre (0x8250c730)
		s.hit = stage.hit if stage != null else null
		s.targets_fn = _targets           # Fulgur picks the nearest enemy within 256 px
		s.bind_feet(player)               # PB-2b: Nitesco's origin takes the feet point in the crouch states
		_set_contact(s, id)
		_add_shot(s, int(c.slot) + 2 + 16 * i, rehit_of(id))   # one damage source per object (key INFERRED)
		out.append(s)
	return out

func _on_shot_hit(s: Node2D, _e: Node2D) -> void:   # every enemy hit adds use-counter points to the glyph (SH-U1, as the subweapons)
	if save != null and s.has_meta("glyph"):
		save.add_glyph_points(SHANOA, int(s.get_meta("glyph")), hit_points())

## SH-U1: use-counter points of one enemy hit (0x8245d008): max(1, int(F0 x int(1 + Master Rings))).
func hit_points() -> int:
	var ring := float(player.equip_stat.get(0x0c, 0)) if "equip_stat" in player else 0.0
	var f0 := 1.0
	if stage != null and stage.data.has("statScale"):
		f0 = float(stage.data["statScale"].get("normal", [1.0])[0])
	return maxi(1, int(f0 * float(int(1.0 + ring))))
