# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/save/save_data_test.gd   (docs/SAVE.md)
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	var path := "user://test_save/savedata_test.rchd"

	# --- new save: block init 0x82224608 + Soma start equipment 0x82224dd0
	var s := SaveData.new_game()
	th.check("block size 0x3b00", s.block.size() == 0x3b00)
	th.check("defaults: buttons, volumes 100, member windows 1, last char 1", s.byte_at(0) == 2 and s.byte_at(8) == 8 and s.byte_at(0x1c) == 100 and s.byte_at(0x1e) == 100 and s.byte_at(0x25) == 1 and s.byte_at(0x32c8) == 1)
	th.check("defaults: high score -1, best time 600000", s.high_score(0) == -1 and s.high_score(63) == -1 and s.best_time(0) == 600000 and s.best_time(63) == 600000)
	th.check("Soma start: Axe x1 (two-handed), Tailcoat x1, Skeleton level 1", s.count(56) == 1 and s.count(753) == 1 and s.count(1674) == 1, "%d %d %d" % [s.count(56), s.count(753), s.count(1674)])
	th.check("Soma start slots: hands 56/56, body 753, B 1674", s.equip(1, 0) == 56 and s.equip(1, 1) == 56 and s.equip(1, 3) == 753 and s.equip(1, 8) == 1674 and s.char_initialized(1))
	th.check("byte bits: seen 0x1 and owned 0x2 set", s.item_byte(1674) == 0x13, "%x" % s.item_byte(1674))

	# --- acquire rules 0x82224b48 / cap 0x823c9800
	s.acquire(1674, 20)
	th.check("soul level caps at 9", s.count(1674) == 9)
	s.acquire(2000, 1)
	th.check("learning spell 2000 (kind 8): cap 9, +1", SaveData.cap(2000) == 9 and s.count(2000) == 1)
	th.check("caps: money 0, kind 2 0, personal skill 1, Water of Life 0, past table 0", SaveData.cap(5) == 0 and SaveData.cap(45) == 0 and SaveData.cap(8321) == 1 and SaveData.cap(2343) == 0 and SaveData.cap(8331) == 0)
	s.acquire(2343, 1)
	th.check("Water of Life: cap 0, the byte stays 0 (bits use the clamped count)", s.item_byte(2343) == 0, "%x" % s.item_byte(2343))
	s.acquire(56, -5)
	th.check("give up clamps at 0, bits kept", s.count(56) == 0 and s.owned_once(56))

	# --- gold clamp 0..99 999 999
	s.set_gold(123456)
	s.add_gold(99999999)
	th.check("gold clamps at 99 999 999", s.gold() == 99999999, str(s.gold()))
	s.add_gold(-200000000)
	th.check("gold clamps at 0", s.gold() == 0)
	s.set_gold(4321)

	# --- counters
	s.add_play_time(1, 3599990)
	s.add_play_time(1, 50)
	th.check("play time clamps at 3 599 999", s.play_time(1) == 3599999)
	for i in 3:
		s.add_kill(1)
	th.check("kills +1 each", s.kills(1) == 3 and s.kills(2) == 0)

	# --- soul slots <-> equip words 8..13, and SomaSouls levels read from the save
	var souls := SomaSouls.new()
	souls.save = s
	souls.equip_bullet(SomaSouls.SLOT_UP, 22)   # Axe Knight
	s.souls_to_save(souls)
	th.check("soul slots stored: B 1674, Up = Axe Knight item", s.equip(1, 8) == 1674 and s.equip(1, 9) == SomaSouls.item_id(22))
	souls.absorb(22)
	souls.absorb(22)
	th.check("absorb writes the save nibble", s.count(SomaSouls.item_id(22)) == 2 and souls.level_of(22) == 2)

	# --- round trip through a file
	th.check("write file", s.write_file(path))
	var r := SaveData.load_file(path)
	th.check("load file", r != null)
	if r != null:
		th.check("round trip: whole block equal", r.block == s.block)
		th.check("round trip: gold 4321", r.gold() == 4321)
		th.check("round trip: items (Skeleton 9, learning 2000 x1, Axe 0)", r.count(1674) == 9 and r.count(2000) == 1 and r.count(56) == 0)
		th.check("round trip: equipment words", r.equip(1, 0) == 56 and r.equip(1, 3) == 753 and r.equip(1, 9) == SomaSouls.item_id(22))
		th.check("round trip: counters", r.play_time(1) == 3599999 and r.kills(1) == 3)
		var back := SomaSouls.new()
		back.save = r
		r.souls_from_save(back)
		th.check("round trip: soul slots and levels in SomaSouls", back.bullet[SomaSouls.SLOT_B] == 38 and back.bullet[SomaSouls.SLOT_UP] == 22 and back.level_of(22) == 2 and back.level_of(38) == 9, str(back.bullet))
		var m := DebugInventoryModel.for_save(r)
		th.check("F4 model reads the save: bag and slots", m.count(1674) == 9 and m.bullet[1] == SomaSouls.item_id(22) and m.equipped.get(102, 0) == 753)

	# --- format: version and magic checked; a bare 0x3b00 block (original layout) is read as a block
	var bytes := s.to_bytes()
	th.check("truncated RCHD cannot masquerade as a raw block", SaveData.from_bytes(bytes.slice(0, SaveData.BLOCK_SIZE)) == null)
	# Force a backup conflict without touching any real save.
	var backup := path + ".rchd-replacing"
	var old := FileAccess.get_file_as_bytes(path)
	var other := SaveData.new_game()
	th.check("create backup conflict", DirAccess.make_dir_absolute(backup) == OK)
	th.check("failed backup refuses replacement", not other.write_file(path))
	th.check("failed replacement preserves original", FileAccess.get_file_as_bytes(path) == old)
	DirAccess.remove_absolute(backup)
	th.check("retry replaces save", other.write_file(path) and FileAccess.get_file_as_bytes(path) == other.to_bytes())
	th.check("no backup after success", not FileAccess.file_exists(backup))
	th.check("simulate interrupted replacement", DirAccess.rename_absolute(path, backup) == OK)
	var recovered := SaveData.load_file(path)
	th.check("recover previous save after interruption", recovered != null and recovered.block == other.block)
	th.check("save after recovery retires old backup", s.write_file(path) and not FileAccess.file_exists(backup))
	DirAccess.remove_absolute(path)
	th.check("deleted save stays deleted", SaveData.load_file(path) == null)
	th.check("create independent backup", other.write_file(path + ".bak"))
	th.check("ignore independent backup on load", SaveData.load_file(path) == null)
	th.check("independent backup survives replacement", s.write_file(path) and s.write_file(path) and FileAccess.get_file_as_bytes(path + ".bak") == other.to_bytes())
	DirAccess.remove_absolute(path + ".bak")
	other.block.resize(1)
	th.check("invalid block cannot replace good save", not other.write_file(path) and FileAccess.get_file_as_bytes(path) == bytes)
	th.check("header RCHD v1", bytes.slice(0, 4).get_string_from_ascii() == "RCHD" and bytes.decode_u32(4) == 1 and bytes.size() == 12 + 0x3b00)
	var bad := bytes.duplicate()
	bad.encode_u32(4, 99)
	th.check("unknown version refused", SaveData.from_bytes(bad) == null)
	th.check("garbage refused", SaveData.from_bytes(PackedByteArray([1, 2, 3])) == null)
	var raw := SaveData.from_bytes(s.block)
	th.check("raw block import: gold big-endian at +0x2474", raw != null and raw.gold() == 4321 and s.block[0x2474 + 3] == (4321 & 0xff))

	# --- Player.gold is the save's gold; pickups and chests write the save
	var p := Player.new()
	p.save = SaveData.new()
	Pickup.apply(p, 7)   # 2000 gold
	Pickup.apply(p, 1852)
	th.check("Player.gold reads the save", p.gold == 2000 and p.save.gold() == 2000)
	th.check("item pickup acquires into the save", p.save.count(1852) == 1)
	p.gold = 150000000
	th.check("Player.gold set clamps", p.save.gold() == 99999999)
	p.free()

	# --- save point: nothing is written before boot()
	th.check("save_point before boot writes nothing", not SaveData.save_point())
	DirAccess.remove_absolute(path)
	th.finish()
