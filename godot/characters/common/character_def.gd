# One playable character's data for the shared Player (roadmap M2/05, docs/CHARACTERS.md "Godot"). Soma has one too (soma.tres); Player.def is never null once the Player is in the tree.
# Movement constants are the same for all six base characters (CHARACTER_PHYSICS.md "one shared movement core"); what differs is data:
# sprite set, palette, the DLL anim id -> OPD table (animmap.json), base stats (player_default.def) and the equip slot-enable bits.
class_name CharacterDef extends Resource

@export var char_id := 1                    # character record id (Soma 1, Alucard 2, Jonathan 3, Shanoa 6, Charlotte 7)
@export var key := "Soma"                   # ItemCatalog.START_EQUIPMENT / animmap.json key
@export var sprite_dir := "res://assets/soma"
@export var bust_frame := 424               # comrade panel portrait: frame "bust up" of the sprite set = player_default.def record +0x18 (HUD.md "Portrait"; -1 = none, Fuma has no bust frame)
# Canvas-origin sprite sets (Alucard: frame pivot (32, 31)) are drawn pivot-relative plus this offset to the feet. Alucard (0, -25), CONFIRMED 2026-11-01
# (docs/characters/alucard.md "Draw"): the exe draws the body at the DLL position, his DLL body rect ends 24 px below it (vt+0x290), so the position is
# 25 px above the feet; his idle lowest pixel (pivot + 24) then sits on the box bottom (-1), as Soma's does.
# Warp painting pose (DLL vt+0x268(idx), host 0x8244a1c0, read by the warpFrame sequence 0x823abb58, CONFIRMED 2026-11-15): two OPD frames of this
# sprite set; state 4 picks idx 1 when rand(0, 100) < 21, else idx 0, and the swallowed copy shows that frame once the swirl angle passes pi/2
# (state 6); state 5 plays voice 0x51 for idx 1, 0x50 for idx 0. A skeleton player (vt+0xa8) uses SKELETON_WARP_FRAMES instead.
@export var warp_frames := Vector2i(0x17b, 0x168)
const SKELETON_WARP_FRAMES := Vector2i(0x1e, 0x15)
# Colour (palette) variants, CONFIRMED 2026-11-15 (CHARACTERS.md "Colour variants"): the host draws the body with palette row = the player's colour 0..7
# (host +0x58 -> sprite +0x54, exe 0x82449c30) for every DLL anim where vt+0x3a0(anim) is true, else row 0. vt+0x3a0 is false for the stone anims
# 0x40..0x45 in every DLL and, for Alucard, also for 0x17..0x1b and 0x102 (dllAlucard 0x83011418). Axe Armor (char id 0x10) is always colour 0 (0x8247b9d0).
@export var colour_off_ids := PackedInt32Array()
# DLL ability mask obj+0x210 (vt+0x424(m) = mask & m), ORed in by each DLL's init (CONFIRMED 2026-11-15): Soma 0x83, Alucard 0x123, Jonathan / Richter 0x41,
# Julius 0x241, Charlotte 0x10, Shanoa 4, Maria / Simon 1, Yoko / Fuma 0. Bit 2: the body afterimage trail (effect event 1) is on in normal play;
# bit 0x100: shield guard (PLAYER_SYSTEMS.md). Other bits not traced.
@export var ability_mask := 0x83
const AXE_ARMOR_ID := 0x10
const COLOURS := 8   # the character select cycles 0..7 (0x82411980)
@export var use_pivot := false
@export var sprite_origin := Vector2.ZERO
# Default body rect from the feet, standing / low posture: the DLL's vt+0x290 (PLAYER_PHYSICS.md "Hitboxes"). Hurt box and tile collision box. Soma / Charlotte
# -4,-40,4,-1 (low -16); Jonathan / Shanoa -43; Alucard -44 (his origin sits 25 px above the feet: y -19..24 there).
@export var body_box := Rect2(-4, -40, 8, 39)
@export var low_box := Rect2(-4, -16, 8, 15)
@export var weapon_char_id := 1            # weaponset rec+0x4c + 4*charId picks the weapon OPD list (DLL vt+0x240; ATTACK_AND_CANDLES.md 1d)
# player_default.def base record (COMBAT.md table, copier 0x8245d4a8): max HP +0x1c, max MP +0x1e, STR INT CON MND LCK +0x22..0x26
@export var hp := 300.0
@export var mp := 100.0
@export var str_stat := 5.0
@export var int_stat := 5.0
@export var con := 5.0
@export var mnd := 5.0
@export var lck := 5.0
@export var slot_bits := 0x7fff             # record +0x28 -> obj+0x2c8 + slot (EQUIP_RULES.md 6): Alucard / Shanoa 0x4fff
@export var spin_jump_attack := false        # the double-jump anim 0x20 deals damage through OPD box 1 (Fuma, vt+0x3e4 filter)
@export var dive_kick := true   # DLL vt+0x258 ("kick allowed", asked by the dive-kick request): Soma 0x830acc10 returns 1; Charlotte 0x831c5560 returns 0 (CHARLOTTE.md 4)
@export var slide_se2 := false   # DLL vt+0x248 returns 1: the slide Enter pushes SE 5 SE_PL_SLIDE2 instead of 4 (Soma 0x830acd18, Charlotte 0x831c7cc8) and the host lets Persephone's vacuum catch the player (0x8244b018 -> hit type 0xd = state 0x1d, not built). Charlotte 0x831c5118 = 1; Soma / Jonathan 0
@export var dive_kick_voice: int = 0   # Soma, Jonathan and Alucard use 3, Julius uses 4, every other DLL (including Fuma) returns 0.
@export var look_up_voice_time := 1.5   # state 0x21 (Up held in idle): voice variant 0xe PROVOC once after this many seconds in the state (shared helper 0x830a9a38 writes 1.5 to +0x14, Update 0x830a9ae0); Charlotte's Enter 0x831c2548 overwrites it with 5.65
@export var personal_skill_cost := 0.0      # MP paid by the RB personal skill (obj+0x2fc): always the host table value for the (kind, id) the DLL set (host init 0x82445d78 -> 0x823ca298; kind 0 -> 0): Alucard Mist 15 (row 0 o08), Charlotte Bound Spells 10 (row 1), Maria and the rest 0

static var _animmap = null

static func animmap() -> Dictionary:
	if _animmap == null:
		var f := FileAccess.open("res://assets/players/animmap.json", FileAccess.READ)
		_animmap = JSON.parse_string(f.get_as_text()) if f != null else {}
	return _animmap

# OPD anim index of a DLL anim id in this character's table, -1 when the table has no entry.
# The frame the warp painting shows for this player (alt = the 21 % pick); skeleton = co-op skeleton form (DLL vt+0xa8).
func warp_frame(alt: bool, skeleton := false) -> int:
	var f := SKELETON_WARP_FRAMES if skeleton else warp_frames
	return f.y if alt else f.x

# DLL vt+0x3a0(anim): true = the body uses the player's colour palette.
func colour_on(dll_id: int) -> bool:
	return not (dll_id >= 0x40 and dll_id <= 0x45) and not colour_off_ids.has(dll_id)

# Own OPD anim names reached only by anim ids with colour_on() false (drawn with palette row 0 when played by name).
func colour_off_opds() -> Dictionary:
	var m: Array = animmap().get(key, {}).get("map", [])
	var off := {}
	var on := {}
	for i in m.size():
		if m[i] == null or int(m[i][0]) == 255:
			continue
		var n := "a%03d" % int(m[i][0])
		if colour_on(i):
			on[n] = true
		else:
			off[n] = true
	for n in on:
		off.erase(n)
	return off

func opd_of(dll_id: int) -> int:
	var m: Array = animmap().get(key, {}).get("map", [])
	return int(m[dll_id][0]) if dll_id >= 0 and dll_id < m.size() and m[dll_id] != null else -1

# Play mode of a DLL anim id in this character's table (2 = looping, CHARACTERS.md), 0 when the table has no entry.
func mode_of(dll_id: int) -> int:
	var m: Array = animmap().get(key, {}).get("map", [])
	return int(m[dll_id][1]) if dll_id >= 0 and dll_id < m.size() and m[dll_id] != null else 0

# Player plays Soma's OPD anim names ("a%03d", PLAYER_PHYSICS.md). Each one is turned back into the DLL anim id Soma plays for it
# (the first id of Soma's table that maps to it and has an entry here) and looked up in this character's table.
# Ids with no entry here fall back to the idle anim (OPD of id 0).
func soma_remap() -> Dictionary:
	var out := {}
	if key == "Soma":
		return out
	var soma: Array = animmap().get("Soma", {}).get("map", [])
	var idle := maxi(opd_of(0), 0)
	for i in soma.size():
		if soma[i] == null:
			continue
		var n := "a%03d" % int(soma[i][0])
		if out.has(n) and out[n] != "a%03d" % idle:
			continue
		var o := opd_of(i)
		out[n] = "a%03d" % (o if o >= 0 else idle)
	# Slide: the DLL uses anim ids 0x17 / 0x18 (state 0xa). Jonathan, Charlotte and Shanoa map only 0x18 (OPD 15 "s"); without it the slide showed idle (V 2026-10-26).
	if opd_of(0x17) < 0 and opd_of(0x18) >= 0:
		out["a%03d" % int(soma[0x17][0])] = "a%03d" % opd_of(0x18)
	return out
