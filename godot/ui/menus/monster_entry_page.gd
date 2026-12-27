# Monster Compendium entry spread 0x1a (`0x823f82a0`; docs/menus/monster-compendium.md "Entry page"): two monsters (even index on the left page, the next on the right, +736 at 1080p),
# each with No., name, picture in the `mado` frame, Score / Kills / Soul / Items, resist icons, soul icons, stars (no Gambler Glasses) or the drop percentages, description;
# "Back" with its B glyph, LB / RB arrows when a known spread lies that way. Texts come from the exe table (monster_entry.json) and MonsterEntry.fields.
# B = kind 0 + 6 and `leave` (the owner riffles back to the list); LB / RB `step` the spread after the 0.15 s page time guard (the owner plays kind 6 and re-opens the page).
class_name MonsterEntryPage extends MenuFrame
signal leave(left: int)
signal step(dir: int)
const PAGE := "monster_entry"
const K := MenuWidgetTable.K
const SHIFT := 14               # widget index of the right monster = left + 14
const DX := 736.0               # 1080p x of the right monster
const GUARD := 0.15             # page time before LB / RB act
const PIC_DIR := "res://assets/ui/dictionary/enemy_%03d.png"
const W_NO := 1
const W_NAME := 2
const W_SOUL_RATE := 8
const W_COMMON := 10
const W_RARE := 11
const W_COMMON_RATE := 12
const W_RARE_RATE := 13
const W_DESC := 14
const W_BACK := 29
const CENTRE_X := 800.0
const BACK_X := 827.0 * K
const BACK_GLYPH_Y := 650.67
const DESC_FIRST := 875.0 * K
const DESC_PITCH := 40.0 * K
const STAR_X := 1062.0
const STAR_STEP := 26.0
const STAR_Y := {"soul": 664.0, "common": 755.0, "rare": 794.0}
const MADO_AT := Vector2(608.0, 272.0)
const PIC_AT := Vector2(405.33, 181.33)
const PIC_SIZE := Vector2(256.0, 181.33)
const RESIST_AT := Vector2(544.0, 544.0)
const SOUL_ICON_AT := Vector2(640.0, 661.0)
const SOUL_SLOTS := 9
const FRAME_MADO := 1
const FRAME_STAR := 2
const FRAME_LB := 3
const FRAME_RB := 4
const FRAME_SOUL_GREY := 35
var save: SaveData
var ctx: MonsterEntry.Ctx
var entries: Array = []
var left := 0
var table: MenuWidgetTable
var pages := Control.new()
var art := Control.new()
var age := 0.0
var prev_left := -1
var next_left := -1
var _fields: Array = []   # per monster: MonsterEntry.fields() or {}
var _pics := {}

static func create(owner: MonsterCompendium, p_left: int) -> MonsterEntryPage:
	var p := MonsterEntryPage.new()
	p.save = owner.save
	p.ctx = owner.ctx
	p.entries = owner.entries
	p.left = p_left
	return p

# even index of the nearest known entry in direction dir from the spread starting at `from`: RB (dir > 0) at >= from + 2, LB (dir < 0) below from; -1 when none
static func neighbour(p_entries: Array, p_save: SaveData, from: int, dir: int) -> int:
	if dir > 0:
		for i in range(from + 2, p_entries.size()):
			if MonsterEntry.known(p_save, p_entries[i]):
				return i - (i % 2)
	else:
		for i in range(from - 1, -1, -1):
			if MonsterEntry.known(p_save, p_entries[i]):
				return i - (i % 2)
	return -1

func _init() -> void:
	list.use_pen = false
	list.draw_enabled = false

func _ready() -> void:
	super()
	layer = 32
	table = MenuWidgetTable.load_page(PAGE)
	hint_label.text = table.text(0)
	prev_left = neighbour(entries, save, left, -1)
	next_left = neighbour(entries, save, left, 1)
	for m in 2:
		var idx := left + m
		_fields.append(MonsterEntry.fields(ctx, entries[idx]) if idx < entries.size() else {})
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(art)
	root.move_child(art, list.get_index())
	GuidFrame.add_vines(art)
	_build_art()
	pages.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages.draw.connect(_draw_pages)
	ButtonPrompts.bind_redraw(pages)
	root.add_child(pages)
	set_buttons([])
	list.check_on_confirm = false   # B = kind 0 only, kind 6 follows below
	list.tab_se = -1
	list.set_rows([{"text": "", "enabled": true}])
	list.tab.connect(_on_tab)
	back.connect(_on_back)

func _process(dt: float) -> void:
	age += dt

func _on_tab(dir: int) -> void:
	if age < GUARD:
		return
	if (dir < 0 and prev_left >= 0) or (dir > 0 and next_left >= 0):
		step.emit(dir)

func _on_back() -> void:
	MenuList.sfx(MenuList.SE_PAGE)   # kind 0 was played by the list
	list.set_active(false)   # the back riffle is the page now: no second B, LB or RB here while it runs
	leave.emit(left)

# ---- picture / icons (sprites with the OPD palette)
func _pic(rec: Dictionary) -> Texture2D:
	var n := ((int(rec.o00) & 0xffff) << 16) | (int(rec.o02) & 0xffff)
	if not _pics.has(n):
		_pics[n] = load(PIC_DIR % n) if ResourceLoader.exists(PIC_DIR % n) else null
	return _pics[n]

func _build_art() -> void:
	for m in 2:
		var fl: Dictionary = _fields[m]
		if fl.is_empty():
			continue
		var dx := DX * m
		var pic := TextureRect.new()
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.position = PIC_AT + Vector2(DX * K * m, 0)
		pic.size = PIC_SIZE
		if fl.known:
			pic.texture = _pic(entries[left + m])
		art.add_child(pic)
		GuidFrame.make(art, FRAME_MADO, MADO_AT + Vector2(dx, 0))
		if fl.known:
			_build_known(m, fl, dx)
	if prev_left >= 0:
		GuidFrame.make(art, FRAME_LB, Vector2(464, 144))
	if next_left >= 0:
		GuidFrame.make(art, FRAME_RB, Vector2(1872, 144))

func _build_known(m: int, fl: Dictionary, dx: float) -> void:
	var rows := MonsterEntry.resist_rows(entries[left + m])
	for k in rows.size():
		GuidFrame.make(art, MonsterEntry.RESIST_FRAMES[k], RESIST_AT + Vector2(dx + 48.0 * k, 0), 0, int(rows[k]))
	if int(fl.soul_id) != 0 and (int(fl.soul_id) >= ItemCatalog.THRESHOLDS[ItemDef.KIND_SOUL - 1] and int(fl.soul_id) < ItemCatalog.THRESHOLDS[ItemDef.KIND_SOUL]):
		var lit := mini(int(fl.soul_count), SOUL_SLOTS)
		for k in SOUL_SLOTS:
			GuidFrame.make(art, MonsterEntry.soul_frame(int(fl.soul_id)) if k < lit else FRAME_SOUL_GREY, SOUL_ICON_AT + Vector2(dx + 34.0 * k, 0))
	if not ctx.gambler:   # no Gambler Glasses: stars instead of the percentages
		_stars(int(fl.soul_stars), STAR_Y.soul, dx)
		_stars(int(fl.common.stars), STAR_Y.common, dx)
		_stars(int(fl.rare.stars), STAR_Y.rare, dx)

func _stars(n: int, y: float, dx: float) -> void:
	for j in maxi(n, 0):
		GuidFrame.make(art, FRAME_STAR, Vector2(STAR_X + dx - STAR_STEP * j, y))

# ---- texts
func _draw_pages() -> void:
	for m in 2:
		if not _fields[m].is_empty():
			_draw_monster(m, _fields[m])
	table.draw(pages, W_BACK, table.text(W_BACK), MenuWidgetTable.INK, BACK_X)
	var bw := table.width(W_BACK, table.text(W_BACK))
	ButtonPrompts.draw_glyph(pages, &"menu_cancel", Rect2(Vector2(BACK_X - bw * 0.5 - 36.0, BACK_GLYPH_Y), Vector2(32, 32)))

func _draw_monster(m: int, fl: Dictionary) -> void:
	var b := SHIFT * m
	var ink := MenuWidgetTable.INK
	var cx := (CENTRE_X + DX * m) * K
	table.draw(pages, b + W_NO, fl.no, ink, cx)
	table.draw(pages, b + W_NAME, fl.name, ink, cx)
	for w in [3, 5, 7, 9]:   # Score / Kills / Soul / Items
		table.draw(pages, b + w, table.text(b + w), ink)
	table.draw(pages, b + 4, fl.score, ink)
	table.draw(pages, b + 6, fl.kills, ink)
	table.draw(pages, b + W_COMMON, fl.common.name, ink)
	table.draw(pages, b + W_RARE, fl.rare.name, ink)
	if fl.known and ctx.gambler:   # the percentages; without the glasses the stars stand in for widgets 8 / 12 / 13
		table.draw(pages, b + W_SOUL_RATE, fl.soul, ink)
		table.draw(pages, b + W_COMMON_RATE, fl.common.rate, ink)
		table.draw(pages, b + W_RARE_RATE, fl.rare.rate, ink)
	var lines: PackedStringArray = str(fl.desc).split("\n")
	for k in lines.size():
		table.draw(pages, b + W_DESC, lines[k], ink, NAN, DESC_FIRST + DESC_PITCH * k)
