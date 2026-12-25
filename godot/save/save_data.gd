# Save data (docs/SAVE.md). One object mirrors the original's 0x3b00-byte save block: the block at save object
# 0x82223348() + 0x1018 is what the game writes to `save:\savedata.dat` (0x8259cc08) and reads back (0x8259cf98).
# Offsets below are relative to that block (B = save object + 0x1018), big-endian like the Xbox 360, so the bytes of
# an original block keep their meaning. The item byte table (B+0x3e8 = save +0x1400) and gold (B+0x2474 = save +0x348c)
# are the source of truth for owned items, soul levels and money; Player.gold, SomaSouls and the F4 model read and write them.
#   SaveData.boot()          # main scene: load user:// file, or create + write a new save (title-screen create, 0x824802f8)
#   var s := SaveData.current()
#   s.acquire(1674, 1)       # 0x82224b48: count / soul level nibble +1, capped by 0x823c9800
#   SaveData.write_current() # results Next, F4 close (stand-ins for the original save points, SAVE.md "When")
class_name SaveData extends RefCounted

const BLOCK_SIZE := 0x3b00
const FORMAT_VERSION := 1
const MAGIC := "RCHD"
const DEFAULT_PATH := "user://save/savedata.rchd"
const CHARS := 16                 # per-character arrays have 16 entries, index = character id - 1 (0x82477d00 clamps to 15)
const EQUIP_SLOTS := 15
const ITEM_COUNT := 0x208b        # item ids 0..8330 (kind 16 starts at 8331)

# Block layout (B offsets; init 0x82224608, copies 0x82477d00 / 0x82478148 / 0x82478540).
const O_BUTTONS := 0x00           # 9 bytes, button map (defaults 0x821d471c; Controller Settings 0x823e6eb0)
const O_VIBRATION := 0x09         # Controller Settings vibration toggle, 0 disables rumble
const O_WINDOW_COLORS := 0x0c     # 4 x u32 RGBA (defaults 0x821d4764; Window Settings 0x823f5108)
const O_VOLUMES := 0x1c           # Music, SFX, Voices in menu order, 0-100 each, default 100
const O_OPT_1F := 0x1f            # byte, options screen 0x823f0158 (meaning OPEN)
const O_CAMERA := 0x20            # 5 bytes {3, 0, 2, 0xff, 3}: 0x20 slot 0 (Full Screen, never edited), 0x21..0x23 slots 1..3 (signed: 0 Actual, 1 2x, 2 3x, -1 Off), 0x24 transition 1..10 (Camera Settings 0x3a, CONFIRMED)
const O_MEMBER_WINDOWS := 0x25    # byte, show / hide member windows (0x82427ea0, text 358), default 1
const O_EQUIP := 0x28             # 16 chars x 15 u32 global item ids (0x82224948; EQUIP_RULES.md slots)
const O_ITEMS := 0x3e8            # 0x208b bytes = save +0x1400: high nibble count / level, bit 0x1 seen, bit 0x2 owned once
const O_GOLD := 0x2474            # u32 = save +0x348c
const O_PLAY_TIME := 0x2478       # 16 x u32 seconds per character (0x825950b0, clamp 3 599 999)
const O_KILLS := 0x24b8           # 16 x u32 per character (0x82224ae8, +1 per kill, clamp 999 999)
const O_DAMAGE := 0x24f8          # 16 x u32, Grimoire Damage Dealt per character, capped at 99,999,999
const O_SLOT_BYTES := 0x2538      # 16 x 15 bytes per character and slot: equipment-list sort choice (0x823eb730; Grimoire.sort_modes)
const O_CHAR_INIT := 0x2628       # 16 bytes: start equipment given (0x82224dd0)
const O_CHAR_WORDS := 0x2638      # 16 x 50 u32 per character: use counters (subweapons: JONATHAN.md 4)
const O_USE_COUNT := 0x32b8       # 16 bytes: carried count of the slot-14 use item, <= owned count (0x82224dd0)
const O_LAST_CHAR := 0x32c8       # byte: last character id (1 full game, 2 trial; 0x822244b0)
const O_CHAR_COLOR := 0x32c9      # 16 bytes: colour variant per character id (save +0x42e0 + id -> +0xfc2)
const O_HIGH_SCORE := 0x32dc      # 64 x s32, highest total per chapter and difficulty, -1 = none
const O_BEST_TIME := 0x33dc       # 64 x u32, fastest clear per chapter and difficulty in centiseconds, 600000 = none
const O_BGM_SLOTS := 0x34d0       # Music Settings: u32 FNV-1 cue hash at + chapter x 12 + slot x 4 (chapters 1..32 -> 0x34dc.., slot 0 stage / 1 boss / 2 extra; 0 = own cue)
const O_BGM_FLAGS := 0x3659       # Music Settings: flag byte at + chapter x 3 + slot (chapter 1 at 0x365c); a slot word counts only while its flag is set (0x823f27a8)
const O_CLEARED := 0x36bc         # 32 x 2 bytes: chapter cleared flag, index (chapter - 1) * 2 + hard (0x82479998 state 12)
const O_LAST_STAGE := 0x36fc      # byte: last chapter chosen (0x822244b0)
const O_MONSTER_KILLS := 0x3700   # 256 u32 kill counter per EnemyParam index (0x82246df0 / 0x82285218, clamp 999 999; Monster Compendium)

const GOLD_MAX := 99999999
const PLAY_TIME_MAX := 3599999
const KILLS_MAX := 999999
const SOMA := 1                   # character id (SomaSouls.SOMA_CHAR)

const DEFAULT_BUTTONS := [2, 3, 5, 1, 0, 6, 4, 7, 8]                         # 0x821d471c
const DEFAULT_WINDOW_COLORS := [0xffb300ff, 0x0033ff99, 0x0066ffff, 0xffffffff]  # 0x821d4764
const DEFAULT_CAMERA := [3, 0, 2, 0xff, 3]                                     # B+0x20..0x24
# Item ranges whose start-equipment grant sets the count to 4 instead of +1 (0x82224c80, non-hand slots).
const START_FOUR := [[0x620, 0x622], [0x871, 0x873], [0x8a3, 0x8a5], [0x8a7, 0x8a7]]
const WATER_OF_LIFE := 2321 + 22  # use item local 22: cap 0 (0x823ca478)

var block := PackedByteArray()

static var path := DEFAULT_PATH
static var _current: SaveData = null

func _init() -> void:
	reset()

# ---- singleton and file moments
static func current() -> SaveData:
	if _current == null:
		_current = new_game()
	return _current

static func set_current(s: SaveData) -> void:
	_current = s

# Boot (Press Start, 0x824802f8): load the file; none -> a new save is created and written at once.
static func boot() -> SaveData:
	WebSave.request_persistent_storage()   # web only; no-op elsewhere
	var s := load_file(path)
	if s == null:
		s = new_game()
		save_exists = s.write_file(path)
	else:
		save_exists = true
	_current = s
	_booted = true
	Controls.apply_pad(s)   # the loaded button map drives the pad from now on (Controller Settings, M3/17)
	var last := s.block[O_LAST_CHAR]   # V 2026-10-26: the last picked character stays selected (0x32c8, read at boot by 0x822244b0)
	if last >= 1 and last <= CHARS:
		sel_char = last
	return s

# Import (web Import Save, WebSave): the same loader as the boot load; refused (false) for a bad file or a failed write, the
# current save and the file on disk untouched.
static func import_bytes(b: PackedByteArray) -> bool:
	var s := from_bytes(b)
	if s == null or not s.write_file(path):
		return false
	_current = s
	save_exists = true
	Controls.apply_pad(s)
	var last := s.block[O_LAST_CHAR]   # the imported save's last character, as boot() picks it (its start equipment is set)
	if last >= 1 and last <= CHARS:
		sel_char = last
	return true

static func write_current() -> bool:
	return current().write_file(path)

# Reset Save (ours, QoL, V 2026-12-08; Help & Options > Settings, all builds): wipe to a fresh new game and persist, the
# same current/pad/write path as import_bytes. Returns whether the file was written (the in-memory save is reset either way).
# The selected character goes back to the fresh save's last character (Soma), as boot() does: the one picked before
# has no start-equipment flag in the fresh block, and the lobby would otherwise send it into a stage with nothing equipped.
static func reset_save() -> bool:
	var s := new_game()
	_current = s
	save_exists = true
	sel_char = s.block[O_LAST_CHAR]
	Controls.apply_pad(s)
	return s.write_file(path)

# A save moment (results Next, F4 close): writes the current save, but only after boot() (headless tests never touch user://).
static var _booted := false
static var save_exists := false   # S+0x4b18: set after a successful load or write; 0 -> the next save point asks "Create save data now?" (SaveMessage)
static func save_point() -> bool:
	if not _booted:
		return false
	var ok := write_current()
	if ok:
		save_exists = true
	return ok

# New save: block init 0x82224608, then Soma's start equipment (0x82224dd0 runs on character select; Soma is the only one).
static func new_game() -> SaveData:
	var s := SaveData.new()
	s.init_character(SOMA, ItemCatalog.START_EQUIPMENT["Soma"])
	return s

# ---- block init (0x82224608)
func reset() -> void:
	block = PackedByteArray()
	block.resize(BLOCK_SIZE)
	block.fill(0)
	for i in DEFAULT_BUTTONS.size():
		block[O_BUTTONS + i] = DEFAULT_BUTTONS[i]
	for i in 4:
		_w32(O_WINDOW_COLORS + 4 * i, DEFAULT_WINDOW_COLORS[i])
	for i in 3:
		block[O_VOLUMES + i] = 100
	for i in DEFAULT_CAMERA.size():
		block[O_CAMERA + i] = DEFAULT_CAMERA[i]
	block[O_MEMBER_WINDOWS] = 1
	block[O_LAST_CHAR] = 1            # 2 in the trial build
	for i in 64:
		_w32(O_HIGH_SCORE + 4 * i, 0xffffffff)
		_w32(O_BEST_TIME + 4 * i, 600000)
	block[O_LAST_STAGE] = 1

# ---- file format: "RCHD", u32 version, u32 block size, block (big-endian fields). A bare 0x3b00-byte file is read as
# an original block (INFERRED: the original file is the raw block, 0x8259cc08 writes 0x3b00 bytes from save +0x1018).
func to_bytes() -> PackedByteArray:
	var out := MAGIC.to_ascii_buffer()
	var head := PackedByteArray()
	head.resize(8)
	head.encode_u32(0, FORMAT_VERSION)
	head.encode_u32(4, BLOCK_SIZE)
	out.append_array(head)
	out.append_array(block)
	return out

static func from_bytes(b: PackedByteArray) -> SaveData:
	var s := SaveData.new()
	# A truncated RCHD file can be exactly the size of a raw block.
	if b.size() == BLOCK_SIZE and b.slice(0, 4) != MAGIC.to_ascii_buffer():
		s.block = b.duplicate()
		return s
	if b.size() < 12 or b.slice(0, 4).get_string_from_ascii() != MAGIC:
		return null
	var ver := b.decode_u32(4)
	var size := b.decode_u32(8)
	if ver != FORMAT_VERSION or size != BLOCK_SIZE or b.size() < 12 + size:
		return null   # unknown version: refused, never half-read
	s.block = b.slice(12, 12 + size)
	return s

func write_file(p: String) -> bool:
	if block.size() != BLOCK_SIZE:
		return false
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	var tmp := p + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var bytes := to_bytes()
	var stored := f.store_buffer(bytes)
	f.flush()
	var complete := stored and f.get_error() == OK and f.get_length() == bytes.size()
	f.close()
	if not complete:
		DirAccess.remove_absolute(tmp)
		return false
	# Reserve a transaction-specific name so a user's .bak is never consumed.
	var backup := p + ".rchd-replacing"
	var replacing := FileAccess.file_exists(p)
	var archive := replacing and load_file(p) == null
	if archive:
		backup = "%s.unreadable-%d" % [p, int(Time.get_unix_time_from_system())]
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(tmp)
			return false
	if replacing and DirAccess.rename_absolute(p, backup) != OK:
		DirAccess.remove_absolute(tmp)
		return false
	if DirAccess.rename_absolute(tmp, p) != OK:
		if replacing:
			DirAccess.rename_absolute(backup, p)
		return false
	# Recovery may have loaded the previous file while the main path was absent.
	if FileAccess.file_exists(p + ".rchd-replacing"):
		DirAccess.remove_absolute(p + ".rchd-replacing")
	return true

static func load_file(p: String) -> SaveData:
	# A process exit between the two renames leaves only the previous save.
	if not FileAccess.file_exists(p) and FileAccess.file_exists(p + ".rchd-replacing"):
		return from_bytes(FileAccess.get_file_as_bytes(p + ".rchd-replacing"))
	if not FileAccess.file_exists(p):
		return null
	return from_bytes(FileAccess.get_file_as_bytes(p))

# ---- big-endian helpers
func _r32(o: int) -> int:
	return (block[o] << 24) | (block[o + 1] << 16) | (block[o + 2] << 8) | block[o + 3]

func _w32(o: int, v: int) -> void:
	v &= 0xffffffff
	block[o] = (v >> 24) & 0xff
	block[o + 1] = (v >> 16) & 0xff
	block[o + 2] = (v >> 8) & 0xff
	block[o + 3] = v & 0xff

func _s32(o: int) -> int:
	var v := _r32(o)
	return v - 0x100000000 if v >= 0x80000000 else v

static func _ci(char_id: int) -> int:   # per-character index: id - 1, clamped to 0..15 like 0x82477d00
	return clampi(char_id - 1, 0, CHARS - 1)

# ---- gold (save +0x348c)
func gold() -> int:
	return _s32(O_GOLD)

func set_gold(v: int) -> void:
	_w32(O_GOLD, clampi(v, 0, GOLD_MAX))

func add_gold(v: int) -> void:
	set_gold(gold() + v)

# ---- item bytes (save +0x1400 + id)
func item_byte(id: int) -> int:
	return block[O_ITEMS + id] if id >= 0 and id < ITEM_COUNT else 0

func count(id: int) -> int:   # high nibble: copies held, or the soul level
	return item_byte(id) >> 4

## Item Compendium bit 0x1 without a count: a hidden treasure is used on touch (0x82460f40 with kind 14), never stored.
func mark_seen(id: int) -> void:
	if id >= 0 and id < ITEM_COUNT:
		block[O_ITEMS + id] |= 1

func seen(id: int) -> bool:   # Item Compendium bit 0x1 persists once the old or new count is positive.
	return item_byte(id) & 1 != 0

func owned_once(id: int) -> bool:   # bit 0x2: first time the count went above 0 (300 of them -> achievement 9)
	return item_byte(id) & 2 != 0

# Count cap 0x823c9800 by kind (ItemCatalog.kind): kinds 0..2 (empty, money, kind 2) 0; kind 13 (use items) 9 except
# Water of Life (local 22, 0x823ca478) 0; kind 15 (personal skills) 1; every other kind 9; ids past the table 0.
static func cap(id: int) -> int:
	if id < 0 or id >= ITEM_COUNT:
		return 0
	var k := ItemCatalog.kind(id)
	if k <= 2:
		return 0
	if k == 13:
		return 0 if id == WATER_OF_LIFE else 9
	if k == 15:
		return 1
	return 9

# Acquire / give up (0x82224b48): count = clamp(old + delta, 0, cap); bit 0x1 when old or new > 0; bit 0x2 when it
# goes from 0 to above 0. Low bits are never cleared.
func acquire(id: int, delta: int) -> void:
	if id < 0 or id >= ITEM_COUNT:
		return
	var o := O_ITEMS + id
	var old := block[o] >> 4
	var n := clampi(old + delta, 0, cap(id))
	block[o] = (n << 4) | (block[o] & 0xf)
	if old != 0 or n > 0:
		block[o] |= 1
	if old == 0 and n > 0:
		block[o] |= 2

func set_count(id: int, n: int) -> void:
	acquire(id, n - count(id))

# Owned ids, one entry per copy, ascending id (what the debug bag shows).
func owned_list() -> Array:
	var out := []
	for id in ITEM_COUNT:
		var n := block[O_ITEMS + id] >> 4
		for i in n:
			out.append(id)
	return out

# ---- equipment (B+0x28 + (char-1)*0x3c + slot*4)
func equip(char_id: int, slot: int) -> int:
	if slot < 0 or slot >= EQUIP_SLOTS:
		return 0
	return _r32(O_EQUIP + _ci(char_id) * EQUIP_SLOTS * 4 + slot * 4)

func set_equip(char_id: int, slot: int, id: int) -> void:
	if slot >= 0 and slot < EQUIP_SLOTS:
		_w32(O_EQUIP + _ci(char_id) * EQUIP_SLOTS * 4 + slot * 4, id)

func char_initialized(char_id: int) -> bool:
	return block[O_CHAR_INIT + _ci(char_id)] != 0

# Start equipment (0x82224dd0 first pass, per slot 0x82224c80): each slot's item is acquired once, unless the slots
# already filled with it cover the count (a two-hander in both hands counts once: hands skip when the item is
# two-handed and already owned); the START_FOUR ranges outside the hands are set to 4. Then the flag is set.
# Every call (main menu for all characters, colour confirm, new game) then runs the second pass: an equipped item that is not owned any more (sold, used up while another character was played)
# leaves its slot: 0x822248a8 (Bare Knuckles in a hand, else empty) when the slot's record bit is set, else the start item again; the carried use items are cut to the owned count.
const BARE_KNUCKLES := 172
func init_character(char_id: int, start: Dictionary) -> void:
	block[O_ITEMS + BARE_KNUCKLES] = (block[O_ITEMS + BARE_KNUCKLES] & 0xf) | 0x20   # always two: one per hand
	if not char_initialized(char_id):
		for slot in EQUIP_SLOTS:
			_start_slot(char_id, slot, start)
		block[O_CHAR_INIT + _ci(char_id)] = 1
	var row: Array = ItemCatalog.START_CHARACTERS.get(char_id, ["", 0])
	for slot in EQUIP_SLOTS:
		var held := count(equip(char_id, slot))
		if slot == 14 and held < use_count(char_id):
			block[O_USE_COUNT + _ci(char_id)] = held
		if held != 0:
			continue
		if (int(row[1]) >> slot) & 1 == 0:
			_start_slot(char_id, slot, start)
		else:
			set_equip(char_id, slot, BARE_KNUCKLES if slot <= 1 else 0)

## Main menu init 0x8243dd10: init_character for every character of the player table.
func init_all_characters() -> void:
	for id in ItemCatalog.START_CHARACTERS:
		init_character(id, ItemCatalog.START_EQUIPMENT[ItemCatalog.START_CHARACTERS[id][0]])

func _start_slot(char_id: int, slot: int, start: Dictionary) -> void:   # 0x82224c80
	var id: int = start.get(slot, 0)
	if id != 0:
		var held := count(id)
		if held <= _slots_holding(char_id, slot, id):
			var delta := 1
			if slot == 0 or slot == 1:
				var d := ItemDef.of(id)
				if d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_two_handed() and held != 0:
					delta = 0
			elif _start_four(id):
				delta = 4 - held
			if delta != 0:
				acquire(id, delta)
	set_equip(char_id, slot, id)

# 0x82224f48: how many of the character's slots in the same group already hold the item (hands 0/1, accessories 6/7,
# bullets 8..11; slot 14 returns the carried use count).
func _slots_holding(char_id: int, slot: int, id: int) -> int:
	var group := [slot]
	if slot <= 1:
		group = [0, 1]
	elif slot == 6 or slot == 7:
		group = [6, 7]
	elif slot >= 8 and slot <= 11:
		group = [8, 9, 10, 11]
	elif slot == 14:
		return use_count(char_id) if equip(char_id, 14) == id else 0
	var n := 0
	for s in group:
		if equip(char_id, s) == id:
			n += 1
	return n

static func _start_four(id: int) -> bool:
	for r in START_FOUR:
		if id >= r[0] and id <= r[1]:
			return true
	return false

# Sort chosen in the equipment list of `slot` (0 Alphabetical, 1 By Strength, 2 By Value, 3..20 By Type; save +0x3550 + (char - 1) * 15 + slot, 0x823eb730)
func sort_choice(char_id: int, slot: int) -> int:
	return block[O_SLOT_BYTES + _ci(char_id) * 15 + clampi(slot, 0, 14)]

func set_sort_choice(char_id: int, slot: int, m: int) -> void:
	block[O_SLOT_BYTES + _ci(char_id) * 15 + clampi(slot, 0, 14)] = m & 0xff

func use_count(char_id: int) -> int:
	return block[O_USE_COUNT + _ci(char_id)]

# Carried count of the slot-14 use item, never above the owned count (0x82224dd0 clamps it).
func set_use_count(char_id: int, n: int) -> void:
	block[O_USE_COUNT + _ci(char_id)] = clampi(n, 0, count(equip(char_id, 14)))

# ---- subweapon use counters (B + 0x2638 + 4 x ((char id - 1) x 50 + local id), JONATHAN.md 4 "Levels"): points per shot hit, cap 99999
const SUBWEAPON_BASE := 1551      # global id of subweapon 0 (Knife); local id = id - this
const WORDS_PER_CHAR := 50
const COUNTER_MAX := 99999
const LEVEL_THRESHOLDS := [16, 64, 256, 1024, 4096, 16384, 32768, 99999]   # 0x821d48c0

# Use counter of any counter kind (subweapon 5, glyph-type kinds 9..11): the same 50 words per character, indexed by the item's
# local index inside its kind (0x823e5050 reads B + 0x2638 + 4 x ((char - 1) x 50 + local) for kinds 5, 9, 10, 11)
func use_counter(char_id: int, id: int) -> int:
	var k := ItemCatalog.kind(id)
	if k < 1:
		return 0
	var local: int = id - ItemCatalog.THRESHOLDS[k - 1]
	if local < 0 or local >= WORDS_PER_CHAR:
		return 0
	return _r32(O_CHAR_WORDS + 4 * (_ci(char_id) * WORDS_PER_CHAR + local))

## 0x8245d008: points of a hit on the counter of a kind 5, 9, 10 or 11 item (subweapon, glyph, spirit, beast).
func add_use_points(char_id: int, id: int, points: int) -> void:
	var k := ItemCatalog.kind(id)
	var local: int = id - ItemCatalog.THRESHOLDS[k - 1] if k >= 1 else -1
	if local >= 0 and local < WORDS_PER_CHAR:
		_w32(O_CHAR_WORDS + 4 * (_ci(char_id) * WORDS_PER_CHAR + local), clampi(use_counter(char_id, id) + points, 0, COUNTER_MAX))

## Level 0..9 of a skill (0x823ca6d8): 0 while not owned; subweapons, glyphs, spirits and beasts (kinds 5, 9, 10, 11) by the use counter, souls, dark magic and
## learned spells (6, 7, 8) by the copies held.
func skill_level(char_id: int, id: int) -> int:
	var n := count(id)
	var k := ItemCatalog.kind(id)
	if n <= 0 or k < 5 or k > 11:
		return 0
	if k >= 6 and k <= 8:
		return mini(n, 9)
	var c := use_counter(char_id, id)
	var lv := 1
	for t in LEVEL_THRESHOLDS:
		if c >= t:
			lv += 1
	return lv

func subweapon_counter(char_id: int, id: int) -> int:
	var local := id - SUBWEAPON_BASE
	if local < 0 or local >= WORDS_PER_CHAR:
		return 0
	return _r32(O_CHAR_WORDS + 4 * (_ci(char_id) * WORDS_PER_CHAR + local))

func set_subweapon_counter(char_id: int, id: int, v: int) -> void:
	var local := id - SUBWEAPON_BASE
	if local >= 0 and local < WORDS_PER_CHAR:
		_w32(O_CHAR_WORDS + 4 * (_ci(char_id) * WORDS_PER_CHAR + local), clampi(v, 0, COUNTER_MAX))

func add_subweapon_points(char_id: int, id: int, points: int) -> void:
	set_subweapon_counter(char_id, id, subweapon_counter(char_id, id) + points)

# Glyph use counters (Shanoa, docs/SHANOA.md 4): the same u32 table, local id = id - 2061 (kind-local index; 0x823ca6d8 handles kinds 5, 9, 10, 11 alike, FACTS.md)
const GLYPH_BASE := 2061
func glyph_counter(char_id: int, id: int) -> int:
	var local := id - GLYPH_BASE
	if local < 0 or local >= WORDS_PER_CHAR:
		return 0
	return _r32(O_CHAR_WORDS + 4 * (_ci(char_id) * WORDS_PER_CHAR + local))

func add_glyph_points(char_id: int, id: int, points: int) -> void:
	var local := id - GLYPH_BASE
	if local >= 0 and local < WORDS_PER_CHAR:
		var o := O_CHAR_WORDS + 4 * (_ci(char_id) * WORDS_PER_CHAR + local)
		_w32(o, clampi(_r32(o) + points, 0, COUNTER_MAX))

## Level 1..9 of a glyph from its use counter; 0 while the glyph is not owned.
func glyph_level(char_id: int, id: int) -> int:
	if count(id) <= 0:
		return 0
	var c := glyph_counter(char_id, id)
	var lv := 1
	for t in LEVEL_THRESHOLDS:
		if c >= t:
			lv += 1
	return lv

## Level 1..9 of a subweapon from the use counter (0x823ca6d8): 1 + the thresholds the counter has reached; 0 while the subweapon is not owned.
func subweapon_level(char_id: int, id: int) -> int:
	if count(id) <= 0:
		return 0
	var c := subweapon_counter(char_id, id)
	var lv := 1
	for t in LEVEL_THRESHOLDS:
		if c >= t:
			lv += 1
	return lv

# ---- per-character counters
func play_time(char_id: int) -> int:
	return _r32(O_PLAY_TIME + 4 * _ci(char_id))

func add_play_time(char_id: int, seconds: int) -> void:   # 0x825950b0: whole seconds, clamp 0..3 599 999
	var o := O_PLAY_TIME + 4 * _ci(char_id)
	_w32(o, clampi(_r32(o) + seconds, 0, PLAY_TIME_MAX))

func kills(char_id: int) -> int:
	return _r32(O_KILLS + 4 * _ci(char_id))

func add_kill(char_id: int) -> void:   # 0x82224ae8: +1, clamp 999 999 (the 10 000-kill achievement check is not modelled)
	var o := O_KILLS + 4 * _ci(char_id)
	_w32(o, mini(_r32(o) + 1, KILLS_MAX))

# Monster Compendium counters (B+0x3700 + index*4): +1 per dead enemy of that EnemyParam index, clamp 999 999; the compendium row shows ??? while 0.
func monster_kills(index: int) -> int:
	return _r32(O_MONSTER_KILLS + 4 * index) if index >= 0 and index < 256 else 0

func add_monster_kill(index: int) -> void:
	if index >= 0 and index < 256:
		var o := O_MONSTER_KILLS + 4 * index
		_w32(o, mini(_r32(o) + 1, KILLS_MAX))

func damage_dealt(char_id: int) -> int:
	return _r32(O_DAMAGE + 4 * _ci(char_id))

const DAMAGE_MAX := 99999999

func add_damage(char_id: int, v: int) -> void:   # 0x82248e90: += the hit's damage number, clamp 99 999 999
	var o := O_DAMAGE + 4 * _ci(char_id)
	_w32(o, clampi(_r32(o) + v, 0, DAMAGE_MAX))

# Soma's hit on an enemy (single player: the local character).
static var damage_hook := Callable()   # (damage) -> void; Survival: the damage number is also Kill Score (StageSession)
static func record_damage(v: int) -> void:
	current().add_damage(sel_char, v)
	if damage_hook.is_valid():
		damage_hook.call(v)

func char_color(char_id: int) -> int:
	return block[O_CHAR_COLOR + _ci(char_id)]

func set_char_color(char_id: int, v: int) -> void:
	block[O_CHAR_COLOR + _ci(char_id)] = v & 0xff

# ---- options and records (raw accessors; menus are M3)
# Camera Settings (page 0x3a, docs/menus/camera-settings.md): slot i 0..3 (0 = Full Screen, fixed), signed; transition 1..10 (x 0.1 s)
func camera_slot(i: int) -> int:
	var v := int(block[O_CAMERA + clampi(i, 0, 3)])
	return v - 256 if v >= 128 else v

func set_camera_slot(i: int, v: int) -> void:
	block[O_CAMERA + clampi(i, 1, 3)] = v & 0xff

func camera_transition() -> int:
	return int(block[O_CAMERA + 4])

func set_camera_transition(v: int) -> void:
	block[O_CAMERA + 4] = clampi(v, 1, 10)

# Music Settings slots (sound-settings.md MN-sound-settings-6): chapter 1..32, slot 0 stage / 1 boss / 2 extra
func bgm_slot(chapter: int, slot: int) -> int:
	return _r32(O_BGM_SLOTS + chapter * 12 + slot * 4)

func set_bgm_slot(chapter: int, slot: int, h: int) -> void:
	_w32(O_BGM_SLOTS + chapter * 12 + slot * 4, h)

func bgm_flag(chapter: int, slot: int) -> bool:
	return block[O_BGM_FLAGS + chapter * 3 + slot] != 0

func set_bgm_flag(chapter: int, slot: int, on: bool) -> void:
	block[O_BGM_FLAGS + chapter * 3 + slot] = int(on)

# Window colours (Window Settings, M3/08): 0 selection frame, 1 selection BG, 2 display frame, 3 display BG. RGBA, alpha = transparency.
func window_color(i: int) -> Color:
	var v := _r32(O_WINDOW_COLORS + 4 * clampi(i, 0, 3))
	return Color8((v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff)

# Member Windows (Screen Settings 0x39): B+0x25, default 1 (on)
func member_windows() -> bool:
	return block[O_MEMBER_WINDOWS] != 0

func set_member_windows(on: bool) -> void:
	block[O_MEMBER_WINDOWS] = int(on)

func byte_at(o: int) -> int:
	return block[o]

func set_byte_at(o: int, v: int) -> void:
	block[o] = v & 0xff

func high_score(i: int) -> int:
	return _s32(O_HIGH_SCORE + 4 * i)

func best_time(i: int) -> int:
	return _r32(O_BEST_TIME + 4 * i)

# ---- chapter records (M3/03; 0x82479998 states 12 / 18, unlock walk 0x824073a0). chapter 1..CHAPTERS, hard 0 / 1.
const CHAPTERS := 11   # 1-6 base game, 7-11 DLC stages (stage def index field, docs/DLC.md)
const BASE_CHAPTERS := 6
static var sel_chapter := 1       # lobby choice handed to the stage (the original copies it to save +0xfc4 / the menu record)
static var sel_hard := false
static var sel_char := SOMA

static func rec_index(chapter: int, hard: bool) -> int:
	return (chapter - 1) * 2 + int(hard)

func cleared(chapter: int, hard: bool) -> bool:
	return block[O_CLEARED + rec_index(chapter, hard)] != 0

func set_cleared(chapter: int, hard: bool, on := true) -> void:
	block[O_CLEARED + rec_index(chapter, hard)] = int(on)

# TEMPORARY (V 2026-10-26): chapters 2-6 are empty debug maps (StageObjects.EMPTY_STAGES), so every chapter is listed. Set false (or remove) when the real chapters land.
static var debug_open_all := true

# chapter 1 always; chapters 2-6 once the previous one is cleared on the same difficulty
func chapter_open(chapter: int, hard: bool) -> bool:
	if debug_open_all and chapter >= 1 and chapter <= CHAPTERS:
		return true
	return chapter == 1 or (chapter > 1 and chapter <= CHAPTERS and cleared(chapter - 1, hard))

func open_chapters(hard: bool) -> Array:
	var r := []
	for c in range(1, CHAPTERS + 1):
		if chapter_open(c, hard):
			r.append(c)
	return r

# Hard (LB / RB on Select a Chapter) needs Chapter 6 cleared on Normal (0x82414380)
func hard_unlocked() -> bool:
	return cleared(BASE_CHAPTERS, false)

# Stage end: High Score for results 1 / -1 / -2 (not -3 Exit Game; a lost host leaves no result), Best Time and the clear flag only on a clear (result 1).
# total = Results Total Score, time_cs = clear time in 1/100 s (clamped 599 999).
func record_result(chapter: int, hard: bool, code: int, total: int, time_cs: int) -> void:
	if code == -3 or code == 0:
		return
	var i := rec_index(chapter, hard)
	if total > high_score(i):
		_w32(O_HIGH_SCORE + 4 * i, total)
	if code == 1:
		var t := clampi(time_cs, 0, 599999)
		if t < best_time(i):
			_w32(O_BEST_TIME + 4 * i, t)
		set_cleared(chapter, hard)

# ---- Soma's soul slots <-> equip words 8..13 (bullets B / Up / Side / Down, 12 RB, 13 enchant)
func souls_from_save(souls: SomaSouls, char_id := SOMA) -> void:
	for i in SomaSouls.SLOT_COUNT:
		souls.bullet[i] = _soulset(equip(char_id, 8 + i))
	souls.guardian = _soulset(equip(char_id, 12))
	souls.enchant = _soulset(equip(char_id, 13))

func souls_to_save(souls: SomaSouls, char_id := SOMA) -> void:
	for i in SomaSouls.SLOT_COUNT:
		set_equip(char_id, 8 + i, SomaSouls.item_id(souls.bullet[i]) if souls.bullet[i] != 0 else 0)
	set_equip(char_id, 12, SomaSouls.item_id(souls.guardian) if souls.guardian != 0 else 0)
	set_equip(char_id, 13, SomaSouls.item_id(souls.enchant) if souls.enchant != 0 else 0)

static func _soulset(id: int) -> int:
	if id == 0 or ItemCatalog.kind(id) != ItemDef.KIND_SOUL:
		return 0
	return SomaSouls.key_of_item(id)
