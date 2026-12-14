# Godot's loot as the game itself produces it, in the columns of docs/loot/*.csv (tools/loot_compare.mjs diffs the two).
# Usage: godot --headless --path godot/godot --script res://tests/tools/loot_dump.gd -- [outdir]   (default <root>/docs/loot/godot)
# Every value comes from the game's own objects and functions: chest pool() / roll(), the gimmick classes made from set.dat,
# the candle's break -> drop wiring, StageSession.item_drop / SomaSouls.kill_drop, Shop.buy_ids, SaveData.init_character.
# Chances that cannot be read are sampled with a fixed seed (ROLLS per chest pool and character). This file only reads and calls.
extends SceneTree

const ROLLS := 40000          # chest rolls per (pool, character)
const WORDS := 2000000        # random words for the enemy roll distributions
const CANDLE_BREAKS := 60     # candle breaks per MP state
const STAGES := {"00_00": 1, "00_01": 2, "00_02": 3, "00_05": 4, "00_07": 5, "00_08": 6, "00_04": 7, "00_03": 8, "00_09": 9, "00_10": 10, "00_11": 11}
const CHARS := ["Soma", "Alucard", "Jonathan", "Julius", "Richter", "Shanoa", "Charlotte", "Yoko", "Maria", "Simon", "Fuma"]
const CHEST_TYPES := ["brown small", "green", "red-brown", "blue", "gold (boss)", "purple", "Mimic"]
const KIND := {1: "money", 2: "heart", 3: "weapon", 4: "armour", 5: "subweapon", 6: "soul", 7: "dark magic", 8: "spell", 9: "glyph", 10: "spirit",
	11: "beast", 12: "martial art", 13: "use item", 14: "special", 15: "personal skill"}
const LOOT_CLASSES := ["treasureBox", "attackBreakWall", "setItem", "searchSwitch", "piano", "survivalItem", "candle", "candleDlc", "candleRebirth"]

# A chest whose pool() is built once per character: roll() itself is the game's.
class ProbeChest extends GimmickChest:
	var cache := {}
	func pool(kind: int) -> Array:
		if not cache.has(kind):
			cache[kind] = super.pool(kind)
		return cache[kind]

var out_dir := ""
var player: Player = null
var chest_rows: Array = []
var placed_rows: Array = []
var sources: Array = []      # item_sources rows: [id, item, kind, dlc, who, source, places]
var odds_cache := {}
var placements := {}         # enemy name (lower case) -> {set short: true}

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if not args.is_empty() else ProjectSettings.globalize_path("res://").path_join("../../docs/loot/godot")
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameInput.setup()
	player = Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	player.save = SaveData.new()
	for survival in [false, true]:
		for sid in (["00_00"] if survival else STAGES.keys()):
			for hard in [false, true]:
				_dump_set(sid, hard, survival)
				print("set ", "survival" if survival else sid, " hard" if hard else "")
	_write("chests.csv", _chest_head(), chest_rows)
	_write("other_loot.csv", ["chapter", "stage", "difficulty", "source", "object", "x", "y", "item_id", "item", "how"], placed_rows)
	_enemies()
	_shop()
	_learned()
	_start_sets()
	_write("item_sources.csv", ["item_id", "item", "kind", "dlc_row", "who", "source", "places"], sources)
	print("loot dump written to ", out_dir)
	quit()

# ---- helpers
func _item_name(id: int) -> String:
	if Pickup.GOLD.has(id):
		return "%d G" % Pickup.GOLD[id]
	if id == 41:
		return "Small heart (5 MP)"
	if id == 42:
		return "Large heart (15 MP)"
	var n := String(ItemCatalog.row(id).get("name", ""))
	return n if n != "" else "item %d (no name)" % id

func _who(id: int) -> String:
	var l := []
	var no := []
	for i in CHARS.size():
		(l if GimmickChest.allowed(id, i + 1) else no).append(CHARS[i])
	if no.is_empty():
		return "all"
	if l.size() > 6:
		return "all but " + ", ".join(no)
	return ", ".join(l) if not l.is_empty() else "nobody"

func _dlc(id: int) -> String:
	return "DLC" if ItemCatalog.is_dlc(id) else ""

func _source(id: int, source: String, place: String) -> void:
	sources.append([id, _item_name(id), KIND.get(GimmickChest.category(id), ""), _dlc(id), _who(id), source, place])

func _cell(v: Variant) -> String:
	var s := str(v)
	return "\"%s\"" % s.replace("\"", "\"\"") if s.contains(",") or s.contains("\"") else s

func _write(file: String, head: Array, rows: Array) -> void:
	var f := FileAccess.open(out_dir.path_join(file), FileAccess.WRITE)
	f.store_string(",".join(head) + "\n")
	for r in rows:
		f.store_string(",".join(r.map(_cell)) + "\n")

# ---- stage sets
func _dump_set(sid: String, hard: bool, survival: bool) -> void:
	var data := StageObjects.load_data(sid, hard, survival)
	if data.is_empty():
		print("MISSING set ", sid, " hard=", hard, " survival=", survival)
		return
	var chapter: Variant = "" if survival else STAGES[sid]
	var stage := "survival" if survival else sid
	var short: String = ("Surv%s" % ("H" if hard else "N")) if survival else "%d%s" % [STAGES[sid], "H" if hard else "N"]
	_note_enemies(data, short)
	var dir := "res://assets/%s/stage%s" % ["stage00" if sid == "00_00" else "stage" + sid, sid]
	var so := StageObjects.new()
	root.add_child(so)
	so.hit = StageHit.load_bin(dir + "_hit.bin")
	so.players = [player]
	so.session = StageSession.new()
	so.session.init_players([player])
	so.data = data
	for o in data.get("objects", []):
		if o.name in LOOT_CLASSES:
			_dump_object(so, o, [chapter, stage, "Hard" if hard else "Normal"], short)
	so.session.free()
	so.free()

func _note_enemies(data: Dictionary, short: String) -> void:
	for e in data.get("enemies", []) + data.get("zones", []):
		if StageObjects.STATIC_CLASSES.has(e.name) or StageObjects.CLASSES.has(e.name):
			var k := String(e.name).to_lower()
			if not placements.has(k):
				placements[k] = {}
			placements[k][short] = true

func _placed(head: Array, o: Dictionary, source: String, id: int, at: Vector2, how: String) -> void:
	placed_rows.append(head + [source, int(o.index), int(at.x), int(at.y), id if id > 0 else "", _item_name(id) if id > 0 else "", how])

func _dump_object(so: StageObjects, o: Dictionary, head: Array, short: String) -> void:
	var at := Vector2(int(o.x), int(o.y))
	match String(o.name):
		"treasureBox":
			_dump_chest(GimmickChest.add_to(so, o), o, head)
		"attackBreakWall":
			var w := GimmickBreakWall.add_to(so, o)
			if w.item_id > 0:
				_placed(head, o, "breakable wall", w.item_id, at, "%d hits; pickup lasts %d s" % [w.hits, int(Pickup.LIFE)])
		"setItem":
			for pk in GimmickSetItem.add_to(so, o):
				_placed(head, o, "placed item", pk.id, _set_item_point(o, pk), "never expires" if pk.persistent else "expires")
		"searchSwitch":
			var s := GimmickSearchSwitch.add_to(so, o)
			if s.item > 0:
				var mode: String = ["walk in", "crouch / slide in", "slide in", "hold Up in", "double jump in", "dive kick in", "attack / slide / dive kick in"][s.mode]
				_placed(head, o, "hidden spot", s.item, s.item_pos, "%s the %dx%d box at %d, %d" % [mode, int(s.size.x), int(s.size.y), int(o.x), int(o.y)])
		"piano":
			var g := GimmickPiano.add_to(so, o)
			if g.item > 0:
				_placed(head, o, "piano puzzle", g.item, GimmickPiano.REWARD_AT, "play F3 A#3 G3 F3 D#3 F3 A#3 G3")
		"survivalItem":
			var f := GimmickSurvivalItem.add_to(so, o)
			_placed(head, o, "survival food", f.item_id, at, "first after %s s, respawn %s s" % [_num(f.first_delay), _num(f.respawn)])
		"candle", "candleDlc", "candleRebirth":
			_dump_candle(so, o, head, at)

func _num(v: float) -> String:
	return str(int(v)) if v == floorf(v) else str(v)

func _set_item_point(o: Dictionary, pk: Pickup) -> Vector2:   # the set.dat point of this pickup (the pickup itself may be lifted out of the floor)
	for e in GimmickSetItem.entries(o.params):
		if e[2] == pk.id and e[0] == int(pk.position.x):
			return Vector2(e[0], e[1])
	return pk.position

# Break the candle's own `broke` signal and see what the game drops, with MP full and with MP below max.
func _dump_candle(so: StageObjects, o: Dictionary, head: Array, at: Vector2) -> void:
	var before := so.candles.size()
	if o.name == "candle":
		so._add_candle(o)
	elif o.name == "candleDlc":
		so._add_candle_dlc(o)
	else:
		so._add_candle_rebirth(o)
	if so.candles.size() == before:
		return
	if o.name == "candleRebirth":
		_placed(head, o, "candle (rebirth)", 0, at, "see gimmicks/candleRebirth.md")
		return
	var c = so.candles.back()
	var full := _candle_drops(so, c, 1.0)
	var low := _candle_drops(so, c, 0.0)
	var money := "%s G" % "/".join(full.map(func(i): return str(Pickup.GOLD.get(i, "?%d" % i))))
	if full == [1, 2, 3]:
		money = "1 / 10 / 50 G (1/3 each)"
	var heart := "MP not full: small heart; else " if low == [0x29] else ("" if low == full else "MP not full: %s; else " % str(low))
	_placed(head, o, "candle", 0, at, heart + money + (" (candleDlc)" if o.name == "candleDlc" else ""))

func _candle_drops(so: StageObjects, c: Node2D, mp_share: float) -> Array:
	var seen := {}
	player.mp = player.max_mp * mp_share
	so.drop_rng.seed = 7
	for i in CANDLE_BREAKS:
		c.breaker = player
		c.broke.emit(c)
		var pk: Pickup = so.pickups.pop_back()
		seen[pk.id] = true
		pk.free()
	var out := seen.keys()
	out.sort()
	return out

# ---- chests
func _chest_head() -> Array:
	return ["chapter", "stage", "difficulty", "chest", "x", "y", "type", "type_name", "group_p2", "group_p3", "item_id", "item", "kind", "dlc_row", "source", "weight_per_10000"] \
		+ CHARS.map(func(c): return "pct_" + c) + CHARS.map(func(c): return "pct_%s_no_dlc_rows" % c)

# Share of ROLLS real roll() results per item for one character; entries = the real pool().
func _odds(probe: ProbeChest, kind: int) -> Dictionary:
	var pl: Array = probe.pool(kind)
	var key := "%d|%s" % [pl[1], str(pl[0])]
	if not odds_cache.has(key):
		var got := {}
		probe.rng.seed = 12345
		for i in ROLLS:
			var id := probe.roll(kind, 0.0, 0, 0)
			got[id] = got.get(id, 0) + 1
		odds_cache[key] = got
	return odds_cache[key]

func _dump_chest(c: GimmickChest, o: Dictionary, head: Array) -> void:
	var probe := ProbeChest.new()
	probe.type = c.type
	probe.p2 = c.p2
	probe.p3 = c.p3
	probe.pairs = c.pairs
	var odds: Array = []
	var weights := {}
	var grouped := {}
	var ids := {}
	for i in CHARS.size():
		var pl: Array = probe.pool(i + 1)
		for n in pl[0].size():
			var id: int = pl[0][n][0]
			if n < pl[1]:
				weights[id] = weights.get(id, {})
				weights[id][n] = pl[0][n][1]
				ids[id] = true
			else:
				grouped[id] = true
		var od := _odds(probe, i + 1)
		odds.append(od)
		for id in od:
			ids[id] = true
	for id in ids:
		var from := []
		var weight: Variant = ""
		if weights.has(id):
			from.append("weighted")
			weight = _weight_of(probe, id)
		if grouped.has(id):
			from.append("group")
		var row: Array = head + [int(o.index), int(o.x), int(o.y), c.type, CHEST_TYPES[c.type], c.p2, c.p3, id, _item_name(id), KIND.get(GimmickChest.category(id), ""), _dlc(id),
			"+".join(from) if not from.is_empty() else "fallback", weight]
		for od in odds:
			row.append(snappedf(od.get(id, 0) * 100.0 / ROLLS, 0.0001))
		for i in CHARS.size():
			row.append("")
		chest_rows.append(row)
	probe.free()

func _weight_of(probe: ProbeChest, id: int) -> int:   # the summed pool() weight of the item for the first character that has it
	for i in CHARS.size():
		var pl: Array = probe.pool(i + 1)
		var sum := 0
		for n in pl[1]:
			if pl[0][n][0] == id:
				sum += pl[0][n][1]
		if sum > 0:
			return sum
	return 0

# ---- enemies
func _item_cdf() -> Array:
	var h := []
	h.resize(1000)
	h.fill(0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in WORDS:
		h[StageSession._item_roll(rng.randi())] += 1
	var cdf := [0.0]
	for i in 1000:
		cdf.append(cdf[i] + float(h[i]) / WORDS)
	return cdf

var soul_cache := {}
func _soul_share(rate: int) -> float:
	if not soul_cache.has(rate):
		var rng := RandomNumberGenerator.new()
		rng.seed = 2
		var n := 0
		for i in WORDS:
			if SomaSouls.drop_roll(rng.randi(), rate, 0, 0):
				n += 1
		soul_cache[rate] = float(n) / WORDS
	return soul_cache[rate]

# The EnemyParam record the game gives a spawned enemy of this name ({} when the class sets none).
func _record_of(n: String, so: StageObjects) -> Dictionary:
	var sprite: String = StageObjects.SPRITE_OF.get(n, n)
	var dir := StageObjects._enemy_dir(sprite)
	var json: Variant = so._enemy_json(dir, n)
	if json == null:
		return {}
	if StageObjects.SPRITE_OF.has(n):
		json = json.duplicate(true)
		json.stats = StageObjects._param_stats(n)
	var cls: Variant = StageObjects.STATIC_CLASSES.get(n, StageObjects.CLASSES.get(n))
	var e: EnemyBase = cls.new()
	so.add_child(e)
	e.set_physics_process(false)
	e.setup(dir, json, null, false)
	var rec: Dictionary = e.stats.get("record", {})
	e.free()
	return rec

func _drop_cells(id: int, rate: int, cdf: Array) -> Array:   # id, item, per mille, pct, who
	return [id if id > 0 else "", _item_name(id) if id > 0 else "", rate, snappedf(cdf[clampi(rate, 0, 1000)] * 100.0, 0.001) if id > 0 else 0, _who(id) if id > 0 else ""]

func _enemy_row(n: String, rec: Dictionary, cdf: Array) -> Array:
	var common := maxi(StageSession._packed_item(rec, "o1c", "o1e"), 0)
	var rare := maxi(StageSession._packed_item(rec, "o20", "o22"), 0)
	var rare_rate := int(rec.get("o48", 0)) & 0xffff
	var soul_rate := int(rec.get("o2c", 0)) & 0xffff
	var key := SomaSouls.kill_drop(rec, 0, 0, 0)   # word 0 rolls 0: the soul this record drops
	var soul := SomaSouls.item_id(key) if key != 0 else 0
	var names := {}
	var stages := []
	for k in placements:
		if k == n.to_lower():
			stages = placements[k].keys()
	var rare_cells := _drop_cells(rare, rare_rate, cdf)
	rare_cells[3] = snappedf(cdf[clampi(rare_rate, 0, 1000)] * 100.0, 0.001)
	var display := String(StageObjects._param_stats(n).get("display_name", n))
	return ["", n, display, " ".join(stages), EnemyBase._s32(rec, "o04", "o06"), EnemyBase._s32(rec, "o18", "o1a")] \
		+ _drop_cells(common, int(rec.get("o46", 0)) & 0xffff, cdf) + rare_cells \
		+ [soul if soul > 0 else "", _item_name(soul) if soul > 0 else "", soul_rate if soul > 0 else 0, snappedf(_soul_share(soul_rate) * 100.0, 0.001) if soul > 0 else 0]

func _enemies() -> void:
	var cdf := _item_cdf()
	var names := {}
	for n in StageObjects.STATIC_CLASSES:
		names[n] = true
	for n in StageObjects.CLASSES:
		names[n] = true
	var so := StageObjects.new()
	root.add_child(so)
	so.session = StageSession.new()
	var rows := []
	for n in names:
		var rec := _record_of(n, so)
		if rec.is_empty():
			print("enemy without a record: ", n)
			continue
		rows.append(_enemy_row(n, rec, cdf))
	so.session.free()
	so.free()
	_write("enemy_drops.csv", ["source", "enemy_id", "enemy", "stages", "hp", "exp", "common_item_id", "common_item", "common_permille", "common_pct", "common_who",
		"rare_item_id", "rare_item", "rare_permille", "rare_pct", "rare_who", "soul_item_id", "soul", "soul_permille", "soul_pct"], rows)

# ---- shop, spells, glyphs, start sets
func _shop() -> void:
	var early := SaveData.new()
	var late := SaveData.new()
	late.set_cleared(Shop.LATE_CHAPTER, false)
	var sold := {}   # id -> from the start
	for c in CHARS.size():
		for t in Shop.TABS.size():
			for id in Shop.buy_ids(late, c + 1, t):
				sold[id] = false
			for id in Shop.buy_ids(early, c + 1, t):
				sold[id] = true
	var rows := []
	for id in sold:
		var who := []
		for c in CHARS.size():
			if id in Shop.buy_ids(late, c + 1, Shop.tab_of(id)):
				who.append(CHARS[c])
		var w := "all" if who.size() == CHARS.size() else ("all but " + ", ".join(CHARS.filter(func(x): return not x in who)) if who.size() > 6 else ", ".join(who))
		var when := "from the start" if sold[id] else "after chapter 6 Normal"
		rows.append([id, _item_name(id), KIND.get(GimmickChest.category(id), ""), Shop.price(id), when, w])
		_source(id, "shop", when)
	_write("shop.csv", ["item_id", "item", "kind", "price", "sold", "who"], rows)

# Spells an enemy attack can teach Charlotte (the shot classes and the tags the enemies set) and the glyphs Shanoa absorbs.
func _learned() -> void:
	var spells := {}
	for file in CharlotteBound.SHOT_SPELLS:
		spells[CharlotteBound.SHOT_SPELLS[file]] = file
	spells[EnemySickleMoon.LEARN_ID] = "enemy_sickle_moon.gd"
	var tag := RegEx.create_from_string("CharlotteBound\\.tag\\([^\\n]*, (1[89]\\d\\d)\\)")
	_scan_tags("res://enemies", tag, spells)
	var ids := spells.keys()
	ids.sort()
	for id in ids:
		_source(id, "Charlotte absorb", spells[id])
	var stub := GlyphStub.new()
	for kind in EnemyMazeSpell.RARITY.size():
		var n := 0
		for seed_ in 10000:
			if EnemyMazeSpell.learn_for(stub, kind, seed_) >= 0:
				n += 1
		_source(EnemyMazeSpell.ITEM_BASE + kind, "Shanoa absorb", "%s%% at LCK 0" % _num(n / 100.0))
	stub.free()

class GlyphStub extends Node:
	var lck := 0
	var lck_bonus := 0

func _scan_tags(dir: String, tag: RegEx, out: Dictionary) -> void:
	for d in DirAccess.get_directories_at(dir):
		_scan_tags(dir.path_join(d), tag, out)
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "gd":
			for m in tag.search_all(FileAccess.get_file_as_string(dir.path_join(f))):
				out[int(m.get_string(1))] = f

func _start_sets() -> void:
	for c in CHARS.size():
		var s := SaveData.new()
		s.init_character(c + 1, ItemCatalog.START_EQUIPMENT.get(CHARS[c], {}))
		var seen := {}
		for slot in SaveData.EQUIP_SLOTS:
			var id := s.equip(c + 1, slot)
			if id > 0 and not seen.has(id):
				seen[id] = true
				_source(id, "start equipment", CHARS[c])
