# Staff roll credit list (exe ctor 0x8241a598, build 0x8241a9f8, merge 0x8241b3c0, picture names 0x8241b060; docs/menus/ending.md "Credit data", CONFIRMED).
# Records come from assets/json/credits.json (tools/menu_tables.mjs: the 35 base records x 0x18c at 0x821ccc98 + every DLC data/credit/creditNN_def.dat), never typed here.
# Build: sort (key unsigned, sub key, package number, id); every run of consecutive entries with the same key is merged: L name lines (1 + count of "\n" per entry),
# P = ceil(L / 11) pages. The first L mod P pages get one extra line. A single entry is never split.
class_name CreditList extends RefCounted
const PAGE_LINES := 11
const JSON_FILE := "/credits.json"
const DUMMY_STEPS := 4   # credits_dummy_l00..03, counter mod 4 after each id -1 entry

static func load_records() -> Array:
	var p := ItemCatalog.default_json_dir() + JSON_FILE
	if not FileAccess.file_exists(p):
		return []
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return d.records if d is Dictionary else []

static func line_count(names: String) -> int:
	return 1 + names.count("\n")

static func _before(a: Dictionary, b: Dictionary) -> bool:   # compare 0x8241a998
	if int(a.key) != int(b.key):
		return int(a.key) < int(b.key)
	if float(a.sub) != float(b.sub):
		return float(a.sub) < float(b.sub)
	if int(a.pkg) != int(b.pkg):
		return int(a.pkg) < int(b.pkg)
	return int(a.id) < int(b.id)

# the entries of the roll in order: {pkg, id, key, sub, role, names, left, right} (pictures are texture names, see pictures())
static func build(records: Array, japanese := false) -> Array:
	var sorted := records.duplicate(true)
	sorted.sort_custom(_before)
	var merged := _merge(sorted)
	_name_pictures(merged, japanese)
	return merged

static func _merge(sorted: Array) -> Array:
	var out: Array = []
	var i := 0
	while i < sorted.size():
		var j := i + 1
		while j < sorted.size() and int(sorted[j].key) == int(sorted[i].key):
			j += 1
		var keep := _merge_run(sorted, i, j)
		out.append_array(sorted.slice(i, i + keep))
		i = j
	return out

## Deal names into consecutive records, including the next key if needed.
## Return only the retained records of this run so each later key is processed once.
static func _merge_run(entries: Array, first: int, end: int) -> int:
	if end - first == 1:
		return 1
	var lines: PackedStringArray = []
	for i: int in range(first, end):
		lines.append_array(str(entries[i].names).split("\n"))
	var pages := ceili(float(lines.size()) / PAGE_LINES)
	@warning_ignore("integer_division")
	var each := lines.size() / pages
	var extra := lines.size() % pages
	var at := 0
	for k: int in mini(pages, entries.size() - first):
		var n := each + (1 if k < extra else 0)
		entries[first + k].names = "\n".join(lines.slice(at, at + n))
		at += n
	return mini(pages, end - first)

# left / right texture names (0x8241b060 / 0x8241acf8 / 0x8241add8): id 1 -> title_m_e (title_m_j in Japanese), id -1 -> credits_dummy_lNN cycling, else creditsNN_l0; right creditsNN_r0 (a missing file draws nothing)
static func _name_pictures(entries: Array, japanese: bool) -> void:
	var dummy := 0
	for e in entries:
		if int(e.id) == 1:
			e.left = "title_m_j" if japanese else "title_m_e"
		elif int(e.id) == -1:
			e.left = "credits_dummy_l%02d" % dummy
			dummy = (dummy + 1) % DUMMY_STEPS
		else:
			e.left = "credits%02d_l0" % int(e.id)
		e.right = "credits%02d_r0" % int(e.id)

# seconds one entry stays (0x8241c938): 239.0 / count, +2.0 on the last entry
static func duration(count: int, index: int) -> float:
	return 239.0 / float(count) + (2.0 if index == count - 1 else 0.0)
