## Soma's weapon swing (X / Y): the shared host swing (CharacterAttack) with dllSoma's tables: body anims per item type, recovery anims,
## per-stance weapon sprite offsets, the no-swing cast rows and the starting Axe. Rules and addresses: ATTACK_AND_CANDLES.md 1b-1d, 3b and
## "Code notes: SomaAttack".
class_name SomaAttack extends CharacterAttack

const WEAPON_OPD := "res://assets/fx/weapon/wp/wp08"
const AXE_FLAGS_RAW := 0x2001   # rec+8 of the Axe (row 5)
const AXE_KNOCKBACK := 200      # rec+0x0c of the Axe
const AXE_REHIT_RAW := 45       # rec+0x28 byte 0 of the Axe (0x2d): target re-hit time = byte / 59.94 s = 0.751 s
const AXE_ATK := 8.0      # weaponset.dat record 5 "Axe" rec+0x1c/0x1e (min = max = 8), rec+0x24 MP cost 0

static var _animmap = null

func _init() -> void:   # the starting Axe until setup
	char_id = PlayerOverrides.SOMA
	body_ids = [54, 55, 56]
	weapon_row = 5
	weapon_se = 31
	rehit_time = float(AXE_REHIT_RAW) / 59.94

## Attaches the swing; record fields that are missing read as the starting Axe's (row 5, SE 31, knockback, re-hit; type and flags with its OPD).
func setup(p: Node2D, dir: String, rec: Dictionary, str_stat: float, foes: Array) -> void:
	var r := {"row": 5, "o2e": 31, "o0c": AXE_KNOCKBACK, "o28": AXE_REHIT_RAW << 8}
	if dir == WEAPON_OPD:
		r["o06"] = WeaponTypes.AXE
		r["raw_flags"] = AXE_FLAGS_RAW
	r.merge(rec, true)
	super.setup(p, dir, r, str_stat, foes)

## Live game wiring: Soma's starting Axe (weaponset.dat record 5: ATK 8, cost 0) and Soma's STR 5 (player_default.json).
func setup_default(p: Node2D, st: StageObjects) -> void:
	setup(p, WEAPON_OPD, {"o1c": AXE_ATK, "o1e": AXE_ATK, "o24": 0}, 5.0, [])
	stage = st

func _load_default() -> void:
	atk_min = AXE_ATK
	atk_max = AXE_ATK
	mp_cost = 0.0
	set_weapon_type(WeaponTypes.AXE)
	weapon_row = 5
	_apply_flags(AXE_FLAGS_RAW, AXE_KNOCKBACK)
	rehit_time = float(AXE_REHIT_RAW) / 59.94
	weapon_id = 0
	weapon_se = 31
	_load_sprite(WEAPON_OPD)
	_resolve_body()
	no_swing = false

# Body swing anims of the item type: DLL ids base+0/1/2 through Soma's anim table.
func _resolve_body() -> void:
	body_ids = [54, 55, 56]
	if _animmap == null:
		var f := FileAccess.open("res://assets/players/animmap.json", FileAccess.READ)
		_animmap = JSON.parse_string(f.get_as_text()) if f != null else {}
	var m = _animmap.get("Soma", {}).get("map", [])
	var base := SomaWeaponTable.group(self)
	if m.size() > base + 2:
		for i in 3:
			if m[base + i] != null:
				body_ids[i] = int(m[base + i][0])
	var rid := SomaWeaponTable.recovery(self)
	recovery_ids = [0, 0]
	if rid != 0 and m.size() > rid + 1:
		for i in 2:
			if m[rid + i] != null:
				recovery_ids[i] = int(m[rid + i][0])

const KATANA_WAVE_ROWS := [6, 7, 10, 0x8d, 0x8e]   # Enter condition 5 < row < 8 || row == 10 || 0x8c < row < 0x8f (katana.md)
const LAEVATAIN_ROW := 0x19

var _shot_pending := false   # obj+0x28c == 0: the timed firearm push has not happened in this swing

func _on_swing_start() -> void:   # Nebula (row 0x48): the swing Enters push the chain cast object (0x830ab720(0x48, ...), snake-sword.md NEB-1)
	note_attack_started()
	_shot_pending = item_type == WeaponTypes.FIREARM and WeaponFirearm.is_firearm_row(weapon_row)
	if weapon_row == WeaponNebula.ROW:
		WeaponNebula.start(self)
	elif item_type == WeaponTypes.KATANA and weapon_row in KATANA_WAVE_ROWS:   # KA-1: the katana wave rides on every swing start (stand, crouch, air)
		var w := AlucardKatanaWave.new()
		w.setup_wave(weapon_row, player.facing if "facing" in player else 1, Callable(self, "_cast_point"), _cast_point())
		_spawn_cast(w)
	elif item_type == WeaponTypes.SWORD and weapon_row == LAEVATAIN_ROW:   # SW-1: the flame stream, never angled (vt+0x3e0 second value is 0 for Soma)
		var s := AlucardStream.new()
		s.setup_stream(weapon_row, player.facing if "facing" in player else 1, Callable(self, "_cast_point"), _cast_point(), false, false, Callable(self, "_spawn_cast"))
		_spawn_cast(s)

## Registers a cast object (katana wave, flame stream and its children) with the weapon of the running hand; WeaponCasts.hits applies its boxes every frame.
func _spawn_cast(o: Node2D) -> void:
	o.set_meta("snap", {"kind": kind, "power": power(), "flags": flags, "rehit_time": rehit_time})
	var arr := WeaponCasts.live(self)
	arr.append(o)
	set_meta("casts", arr)
	var w: Node = player.get_parent() if player.get_parent() != null else self
	w.add_child(o)

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if _shot_pending and attacking and tick / OpdLoader.TICK_RATE >= WeaponFirearm.push_time(weapon_row):   # FA-1: once per swing at the Update's state time
		_shot_pending = false
		WeaponFirearm.push(self)
	WeaponFirearm.hits(self)

func _is_no_swing() -> bool:
	return SomaWeaponTable.is_no_swing(self)

func _fire_no_swing() -> void:
	note_attack_started()
	cooldowns[kind] = SomaWeaponTable.NO_SWING_COOLDOWN[weapon_row]
	if weapon_row in SomaWeaponTable.SLASH_ROWS:
		_fire_slash(0, 0.0)
	elif weapon_row in WeaponThrown.ROWS:
		WeaponThrown.fire(self)
	elif weapon_row in WeaponCasts.ROWS:
		WeaponCasts.fire(self)

# Weapon OPD folder of an item for Soma (charId 1: rec+0x50 -> wp/wp%02x), "" = none.
func _weapon_dir(d: ItemDef) -> String:
	var n := d.soma_opd()
	return ("res://assets/fx/weapon/wp/wp%02x" % n) if n >= 0 else ""

# Weapon sprite y offset from the player origin for the stance (SomaWeaponTable.offset_y).
func weapon_offset_y() -> float:
	return SomaWeaponTable.offset_y(self)

## vt+0x3a8 GetWeaponPaletteOffsetInterval (0x830a1210): 1 for the knuckles Mach Punch 0x33, Whip Knuckle 0x35, Kaiser Knuckle 0x36, Cestus 0x38, Brass Knuckles 0x3a and 0x88.
const KNUCKLE_PALETTE_ROWS := [0x33, 0x35, 0x36, 0x38, 0x3a, 0x88]

func palette_interval() -> int:
	return 1 if weapon_row in KNUCKLE_PALETTE_ROWS else 0

## dllSoma +0x28d (SO-B2-5): set when an X attack is accepted (a swing or a no-swing weapon); the White Dragon soul reads and clears it (SomaSoulWhiteDragon.attack_flag).
func note_attack_started() -> void:
	if player != null:
		player.set_meta("weapon_attack_started", true)
