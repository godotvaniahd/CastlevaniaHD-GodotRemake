# Grimoire = the character menu (page 0x11 / lobby "Main Menu", class update 0x823edaa8; MENU_REFERENCE.md #9-#11, "Flow from the code").
# Top list: Offensive Gear, Defensive Gear, Martial Arts, Monster Compendium, Item Compendium, Controller / Sound / Window / Screen / Camera
# Settings. Left page: name, Gold, Kills, Damage Dealt, Play Time, Time Left (`--:--.--` outside a stage); right page: ATK DEF STR CON INT MND
# LCK, Status, HP, MP. Offensive Gear (0x12): X, Y, RB, Enchant, B, Up+B, Right+B, Down+B; Defensive Gear (0x13): Head, Chest, Legs, Back,
# Accessory 1, 2, Item. A on a slot opens the equipment list of that slot (LB / RB step through the 15 slot tabs, Y = Unequip, X = Sort,
# Item slot: A opens the count picker = carried count). Equipping goes through DebugInventoryModel (slot API) over the save's equip words; stats
# current -> after come from GrimoireStats. B on the top list saves only if this character's equipment changed, and never inside a stage
# (S+0xfc7), where the change waits for the Results save. Compendiums and the settings pages are other tasks (M3/06, M3/08): their rows emit
# `open_page` and play the "not allowed" sound while nothing listens. Monster / Item Compendium (M3/06) open inside it.
# Gaps: the list layout (list on the left page, positions by eye), no item icons / gauge bars, no skull scrollbar, the "Saving..." popup
# (M3/09), Status is always GOOD. Martial Arts opens MartialArtsPage (M3/12).
class_name Grimoire extends MenuFrame
const GrimoireSort := preload("res://ui/menus/grimoire_sort.gd")   # sort tables and keys, moved out in M10 P4
const GrimoireFormat := preload("res://ui/menus/grimoire_format.gd")   # fixed-width number / time texts, moved out in M10 P4
const SORT_NAME := GrimoireSort.SORT_NAME
const TYPE_NAME := GrimoireSort.TYPE_NAME
const TYPE_OF_MODE := GrimoireSort.TYPE_OF_MODE
signal closed(changed: bool)
signal open_page(id: String)
enum Mode { TOP, OFFENSIVE, DEFENSIVE, PICK }
const INK := Color(0.1, 0.07, 0.05)
const RED := Color(0.75, 0.05, 0.05)
const BLUE := Color(0.16, 0.4, 0.9)
const UP_BLUE := Color8(0x00, 0x40, 0xff)   # 0x823e8f50: value higher than now 0x0040ffff, lower 0xff0000ff, equal black (RGBA)
const DOWN_RED := Color8(0xff, 0x00, 0x00)
const OFFENSIVE_SLOTS := [0, 1, 12, 13, 8, 9, 10, 11]
const DEFENSIVE_SLOTS := [2, 3, 5, 4, 6, 7, 14]   # Legs (slot 5) before Back (slot 4) as in the capture
const TAB_ORDER := [0, 1, 12, 13, 8, 9, 10, 11, 2, 3, 5, 4, 6, 7, 14]
const SLOT_LABEL := {0: "X", 1: "Y", 12: "RB", 13: "Enchant", 8: "B", 9: "Up+B", 10: "Right+B", 11: "Down+B", 2: "Head", 3: "Chest", 4: "Back", 5: "Legs", 6: "Accessory 1", 7: "Accessory 2", 14: "Item"}
const PICK_TITLE := {0: "Attack", 1: "Attack", 12: "Personal Skill", 13: "Enchantment Soul", 8: "Hunter Skills", 9: "Hunter Skills", 10: "Hunter Skills", 11: "Hunter Skills", 2: "Head", 3: "Chest", 4: "Back", 5: "Legs", 6: "Accessories", 7: "Accessories", 14: "Item"}   # 0x823eac40 title ids (0x10026f Attack .. 0x100013 Accessories)
const TOP_PAGES := [
	{"id": "offensive", "text": "Offensive Gear", "hint": "Change your weapons and magic."},
	{"id": "defensive", "text": "Defensive Gear", "hint": "Change your armor and equipped item."},
	{"id": "martial_arts", "text": "Martial Arts", "hint": "View a list of Martial Arts you can use."},   # hints 0x823ef1a0: 0x100217 .. 0x10014d
	{"id": "monsters", "text": "Monster Compendium", "hint": "View a list of monsters you have encountered in the game."},
	{"id": "items", "text": "Item Compendium", "hint": "View a list of items you have obtained."},
	{"id": "controller", "text": "Controller Settings", "hint": "Change your button settings."},
	{"id": "sound", "text": "Sound Settings", "hint": "Change sound settings."},
	{"id": "window", "text": "Window Settings", "hint": "Change window color and transparency."},
	{"id": "screen", "text": "Screen Settings", "hint": "Change screen settings."},
	{"id": "camera", "text": "Camera Settings", "hint": "Customize zoom and transition time."},
]
const GUID_PAL := "res://assets/ui/opd_menu/ui_guid00"
const GUID_FRAMES := [15, 16, 17, 18, 19, 20, 21, 24, 25, 23, 22]   # 0x823ef3c0: grid icon k (column-wise), same icons as the shop list
const GLYPH_PX := 32.0   # the exe draws the 48 px cell at its own size = 32 px at 720p (f1 of the draw helpers is not a scale)
const PURPLE := Color8(65, 0, 126)   # 0x41007eff, STONE / CURSED / POISONED
const STATUS_BLUE := Color8(0, 72, 160)   # 0x0048a0ff, GOOD
const TRIAL_GREY := Color8(128, 128, 128)
const ARTS_GREY := Color8(96, 96, 96)
static var trial := false   # exe flag at 0x82223348()+0x4b50: rows 2..4 are refused with a popup (no trial build exists: default off, shared with the main menu trial rules)
const SELECT_HINT := "Select the equipment to change."
const SELECT_LIST := "Select from the list."
const GREEN := Color(0.1, 0.6, 0.1)
const MARTIAL_FIRST := 2221   # kind 12: items 2221..2320
const MARTIAL_LAST := 2320
var save: SaveData
var char_id := SaveData.SOMA
var model: DebugInventoryModel
var in_stage := false
var time_left: Callable = Callable()   # () -> seconds left in the stage (Hud.remaining); invalid = lobby
var mode := Mode.TOP
var pick_slot := 0
var pk_up: MenuMarker
var pk_down: MenuMarker
var pk_box: MenuMarker
var pk_top := 0
var choosing := false   # the right-page list shows the sort names instead of the items (0x823eb618, flag +0x1d8)
var sort_mode := 0   # 0 Alphabetical, 1 By Strength, 2 By Value, 3..20 By Type (weapon type TYPE_OF_MODE[m]); 0x823eb2e0
var before: Array = []
var pages := Control.new()
var picker := NumberPicker.new()   # Item tab count picker (0x823ebe60; MN-shared-8)
var _pick_id := 0
var _return_row := 0
var last_saved := false
# Look (Xenia compare 2026-10-24, V): equipment icons are the OPD frames of p_ui_equip0 (names X, Y, RB, Auto, B, UP_B, _B, Down_B, head, body,
# foot, back, ring1, ring2, Item), drawn through the OPD palette shader like the shop's icons; the portrait is g_faceNN (NN = character id - 1), the resist grid frame 60,
# the ornate description box the lower part of frame 61, the faded character art ui_charaNN. Positions measured on the Xenia capture (INFERRED).
const ICON_PAL := "res://assets/ui/opd_menu/p_ui_equip0"
const SLOT_FRAME := {0: 11, 1: 12, 12: 13, 13: 14, 8: 15, 9: 16, 10: 17, 11: 18, 2: 20, 3: 21, 5: 22, 4: 23, 6: 24, 7: 25, 14: 26}
const RIGHT_ORDER := [0, 1, 12, 13, 8, 9, 10, 11, 2, 3, 5, 4, 6, 7, 14]
const GRID_FRAME := 60
const FACE := "res://assets/ui/menu/ui_face%02d.png"   # %02d = character id - 1: the framed portrait of the book page (V Xenia compare 2026-10-26; g_faceNN is the small lobby icon)
const ART := "res://assets/ui/menu/ui_chara%02d.png"
# Widget tables of the original (MENU_REFERENCE "Equipment pages by data"): positions are 1920x1080 values; the game scales them by 2/3
# (DAT_821db770) to its 1280x720 layout, which is ours. Text y = bottom of the text line; our baseline = y * S - font descent.
const S := 2.0 / 3.0
# widget tables of the three pages (tools/menu_tables.mjs, docs/menus/equipment-pages.md "Exe data"): [table, row widgets, first info widget, first right-summary widget, name widget]
const PAGE_TABLE := {Mode.OFFENSIVE: "equip_offensive", Mode.DEFENSIVE: "equip_defensive", Mode.PICK: "equip_list"}
const SLOT_ROWS := {Mode.OFFENSIVE: 8, Mode.DEFENSIVE: 7}   # slot row widgets 2.. (x 624): Offensive pitch 64 with the B group 10 lower, Defensive pitch 72
const INFO_W := {Mode.OFFENSIVE: 20, Mode.DEFENSIVE: 18, Mode.PICK: 38}   # info box: label 0 +2, value 0 +3, label 1 +4, value 1 +5 (x 536 / 626 / 806 / 896, Defensive 906)
const NAME_W := {Mode.OFFENSIVE: 18, Mode.DEFENSIVE: 16, Mode.PICK: 36}   # item name; the description is +1
const SUMMARY_W := {Mode.OFFENSIVE: 28, Mode.DEFENSIVE: 26}   # right page: 15 equipped names, pitch 48
# list page: ATK.. labels 1..7, current 8..14, new 15..21, resist grid 22..32 (row-wise), item box name 33 / x 34 / count 35, title 46, Items 47, Qty. 48, rows 49.., quantities 62.., sort label 73, legend 74 / 75, Sort 76, Unequip 77
const ROW_ICON_DY := 35.0   # Offensive slot icon top = row text y - 35 (0x823f46a8: x 544, y 240 + 64 k / 512 + 64 k); Defensive icons are drawn in frame 61
const GEAR_FRAME := {Mode.OFFENSIVE: [7, Vector2(480, 488)], Mode.DEFENSIVE: [61, Vector2(480, 256)]}   # page art "key_soma" / "boug" drawn at (464, 144) + OPD origin (16, 344) / (16, 112)
const EXP_BAR := Rect2(659, 557, 360, 4)   # 0x823f48e8: fill quad x 659 .. 659 + 360 * fraction, y 557 + 64 * row, height 4, colour 0x009132ff
const BODY_FONT := "res://assets/ui/fonts/arrab.fnt"   # widget font style 1 = arrab (0x82370628), scale 1.5 x 2/3 = its native 32 px
const BODY := 32
const EXP_GREEN := Color8(0x00, 0x91, 0x32)
const ART_AT := Vector2(778.67, 96.0)
const ICON_Y := [240.0, 304.0, 368.0, 432.0, 512.0, 576.0, 640.0, 704.0]   # 0x823f46a8: Offensive left slot icons (the B group is 8 lower than row y - 35)
var gear_right: TextureRect   # frame 3 / 5 beside the right page icons
var pick_frame: TextureRect   # list page: frame 60
var lb_rb: Array = []         # list page: LB / RB frames of ui_guid00
var top_frames: Array = []   # TOP: p_ui_equip0 frames 0 / 1
var top_grid: Array = []     # TOP: ui_guid00 grid icons
var slot_icons_r: Array = []   # right page column, RIGHT_ORDER
var slot_icons_l: Array = []   # left page rows (one per list row)
var grid_icons: Array = []
var face: TextureRect
var art: TextureRect
var desc_frame: TextureRect
var _arrows: Array = []   # stat-change arrow sprites (frames 58 / 59)
var _arrow_n := 0
var body_font: Font = null
var _icons: Dictionary = {}   # item id -> icon sheet tile (AtlasTexture)
var gear_frame: TextureRect   # Offensive / Defensive left-page art (frame 7 / 61)
var tab_icons: Dictionary = {}   # PICK: slot -> tab icon (top bar, LB / RB step through them)
var item_frame: TextureRect
var compendium: MenuFrame = null   # open Monster / Item Compendium (child layer)

static func create(p_save: SaveData, p_in_stage := false, p_time_left := Callable(), p_char := SaveData.SOMA) -> Grimoire:
	var g := Grimoire.new()
	g.save = p_save
	g.char_id = p_char
	g.in_stage = p_in_stage
	g.time_left = p_time_left
	g.model = DebugInventoryModel.for_save(p_save, p_char)
	g.before = g._snap()
	return g

# the 31 values the exe compares (0x823ef520 / 0x823ef5d0): 15 equip words, carried count and the 15 sort-choice bytes
func _snap() -> Array:
	var a := model.snapshot()
	for s in 15:
		a.append(save.sort_choice(char_id, s))
	return a

func _ready() -> void:
	super()
	layer = 31
	pages.set_anchors_preset(Control.PRESET_FULL_RECT)
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages.draw.connect(_draw_pages)
	ButtonPrompts.bind_redraw(pages)
	pk_up = MenuMarker.make(MenuMarker.UP, Vector2(1000, 186.67), pages)   # equipment list pair (bobbing) + item box marker (static down_0), MN-equipment-pages-8
	pk_down = MenuMarker.make(MenuMarker.DOWN, Vector2(1000, 565.33), pages)
	pk_box = MenuMarker.make(MenuMarker.DOWN, Vector2(514.67, 494), pages, false)
	for m in [pk_up, pk_down, pk_box]:
		m.enabled = false
	root.add_child(pages)
	picker.finished.connect(_on_count_picked)
	picker.changed.connect(func(_v): _picker_owned())
	root.add_child(picker)
	art = TextureRect.new()
	var ap := ART % (char_id - 1)
	art.texture = load(ap) if ResourceLoader.exists(ap) else null
	art.position = ART_AT   # ui_charaNN at (778.67, 96), own size x 2/3, white: its transparency is in the file (MN-equipment-pages-1)
	art.scale = Vector2(S, S)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(art)
	root.move_child(art, list.get_index())   # under the list and the text
	for k in RIGHT_ORDER.size():
		slot_icons_r.append(_icon(SLOT_FRAME[RIGHT_ORDER[k]], Vector2(1232, 240 + 48.0 * k) * S, Vector2(64, 48) * S))   # 0x823f47c8: x 1232, y 240 + 48 k (rows past 8 INFERRED same pitch)
	gear_frame = _icon(-1, Vector2.ZERO, Vector2.ZERO)
	gear_right = _icon(3, Vector2(821.33, 416), Vector2.ZERO)   # frame 3 (Offensive) / 5 (Defensive) "waku2_soma" / "waku3_soma" at (1232, 624) x 2/3, 42.67 x 224
	pick_frame = _icon(60, Vector2(320, 330.67), Vector2.ZERO)   # list: frame 60 "status" at (480, 496) x 2/3, own size (grid icons + item / description boxes)
	pick_frame.size = (pick_frame.texture.get_size() if pick_frame.texture else Vector2.ZERO) * S
	lb_rb.append(_guid_icon(3, Vector2(309.33, 96), Vector2(64, 32)))   # 0x823e9f50: ui_guid00 frames 3 / 4 at (464, 144) / (1872, 144) with their OPD origins (0 / -90)
	lb_rb.append(_guid_icon(4, Vector2(1248.0 - 60.0, 96), Vector2(64, 32)))
	for fr in [[0, Vector2(334, 330.67)], [1, Vector2(820, 473.33)]]:   # 0x823ee0e0: "waku_menu" / "waku1_soma" at their exe points (OPD origin applied), own size x 2/3
		var tf := _icon(fr[0], fr[1], Vector2.ZERO)
		tf.size = (tf.texture.get_size() if tf.texture else Vector2.ZERO) * S
		top_frames.append(tf)
	for k in 11:   # 0x823ef3c0: ui_guid00 frames at (832 + 96 (k / 3), 341.33 + 32 (k % 3)), 32 x 32
		top_grid.append(_guid_icon(GUID_FRAMES[k], Vector2(832 + 96.0 * (k / 3), 341.33 + 32.0 * (k % 3))))
	for k in 8:
		slot_icons_l.append(_icon(11, Vector2.ZERO, Vector2(64, 48) * S))
	for k in 11:   # list page: the same ui_guid00 icons as the top page covering the cells baked into frame 60 (V 2026-11-28 "icons doubled": the old 30 px cut sat half an icon off that frame's own icons)
		grid_icons.append(_guid_icon(GUID_FRAMES[k], _grid_pos(k)))
	face = TextureRect.new()
	var fp := FACE % (char_id - 1)
	face.texture = load(fp) if ResourceLoader.exists(fp) else null
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # before the size: otherwise the 320x240 texture keeps its own minimum size
	face.position = Vector2(821.33, 165.33)
	face.size = Vector2(213.33, 160)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(face)
	desc_frame = _icon(-1, Vector2(322, 525), Vector2(420, 122))
	var dat := AtlasTexture.new()
	var dp := ICON_PAL + "/frames/061.png"
	dat.atlas = load(dp) if ResourceLoader.exists(dp) else null
	dat.region = Rect2(0, 520, 616, 205)
	desc_frame.texture = dat if dat.atlas else null
	for k in TAB_ORDER.size():
		tab_icons[TAB_ORDER[k]] = _icon(SLOT_FRAME[TAB_ORDER[k]], Vector2.ZERO, Vector2(30, 24))
	item_frame = _icon(-1, Vector2(322, 435), Vector2(420, 56))   # item box: name and owned count (PICK)
	item_frame.texture = desc_frame.texture
	root.move_child(pages, root.get_child_count() - 1)
	list.confirmed.connect(_on_confirm)
	list.tab.connect(_on_tab)
	list.button.connect(_on_button)
	list.refused.connect(_on_refused)
	back.connect(_on_back)
	if ResourceLoader.exists(BODY_FONT):
		body_font = load(BODY_FONT)
		list.font = body_font
	_enter(Mode.TOP)

func _icon(frame: int, pos: Vector2, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.position = pos
	r.size = sz
	var path := ICON_PAL + "/frames/%03d.png" % frame
	if frame >= 0 and ResourceLoader.exists(path):
		r.texture = load(path)
	if ResourceLoader.exists(ICON_PAL + "/object.json"):
		r.material = OpdLoader.make_material(ICON_PAL)
	root.add_child(r)
	return r

func _guid_icon(frame: int, pos: Vector2, sz := Vector2(32, 32)) -> TextureRect:
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.position = pos
	r.size = sz
	var p := GUID_PAL + "/frames/%03d.png" % frame
	if ResourceLoader.exists(p):
		r.texture = load(p)
	if ResourceLoader.exists(GUID_PAL + "/object.json"):
		r.material = OpdLoader.make_material(GUID_PAL)
	root.add_child(r)
	return r

func has_enchant() -> bool:   # the Enchant row exists only for character 1 = Soma (flag +0xe0 = player byte 0xfc1 == 1, 0x823f3010; the list's tab 3 the same, 0x823ea810; CONFIRMED)
	return char_id == SaveData.SOMA

# 1080p text y of slot row k on the Offensive / Defensive page
func row_text_y(k: int) -> float:
	return _slot_ys(mode)[clampi(k, 0, int(SLOT_ROWS[mode]) - 1)]

func _table(m := mode) -> MenuWidgetTable:
	return MenuWidgetTable.load_page(PAGE_TABLE[m])

# 1080p text bottoms of the slot rows of page m (widgets 2..)
func _slot_ys(m: int) -> Array:
	var tb := _table(m)
	var ys := []
	for k in int(SLOT_ROWS[m]):
		ys.append(float(tb.at(2 + k).y))
	return ys

# draw widget i of the current page's table (720p overrides x / y; right-aligned widgets end at x)
func _tw(i: int, txt: String, col := INK, x := NAN, y := NAN) -> void:
	_table().draw(pages, i, txt, col, x, y)

# MenuList top for a first row whose text bottom is y (1080p): MenuList puts the baseline at row centre + 0.35 * size
func _row_top(y: float, size: int, row_h: float) -> float:
	var f: Font = body_font if body_font else (font if font else ThemeDB.fallback_font)
	return _bl(f, y, size) - size * 0.35 - row_h * 0.5

# our baseline for a text widget whose 1080p bottom is y
# arrab text with the exe's per-widget tracking t (units 0.001 x 24 px at 1080p, x 2/3): left at x, or right-aligned so that x is the right edge (MN-equipment-pages-9)
static func track_px(t: float) -> float:   # arrab: t x 0.001 x 24 px at 1080p, x 2/3 (-100 = -1.6, -50 = -0.8)
	return t * 0.001 * 24.0 * S

func _bl(f: Font, y: float, size: int) -> float:
	return y * S   # the exe y is the text bottom = our baseline (Results / Shop; docs/menus/grimoire-top.md)

# record +0x28 slot-enable bits (bit k = slot k; player_default record, CONFIRMED in equipment-pages.md): Soma 0x7fff, Alucard / Shanoa 0x4fff, the others 0x4ffc (X, Y, RB, Enchant off)
static func slot_bits_of(char: int) -> int:   # record slot-enable bits (CharacterDef.slot_bits: Soma 0x7fff, Alucard / Shanoa 0x4fff, others 0x4ffc)
	var d := CharacterRegistry.kit(char).player_def()
	return d.slot_bits if d != null else 0x4ffc

func slot_enabled(slot: int) -> bool:
	return (slot_bits_of(char_id) >> slot) & 1 == 1

func tab_slots() -> Array:
	return TAB_ORDER.filter(func(s): return slot_enabled(s))

# resist / bonus grid cell k (column-wise, 3 per column): right page on the main page, left page in the equipment list (Xenia 2026-10-30)
func _grid_pos(k: int) -> Vector2:
	if mode == Mode.PICK:
		return Vector2(330.67 + 96.0 * (k / 3), 330.67 + 32.0 * (k % 3))   # exactly over the icon cells baked into frame 60 (frame offset (16 + 144 c, 48 r) x 2/3, 32 x 32)
	return Vector2(826 + 105.0 * (k / 3), 340 + 34.0 * (k % 3))

func _set_deco() -> void:
	var top := mode == Mode.TOP
	var pick := mode == Mode.PICK
	var slots := mode == Mode.OFFENSIVE or mode == Mode.DEFENSIVE
	face.visible = top or pick
	face.position = Vector2(320, 154.67) if pick else Vector2(821.33, 165.33)
	face.size = Vector2(213.33, 160)
	for k in grid_icons.size():
		grid_icons[k].visible = pick
		grid_icons[k].position = _grid_pos(k)
	for t in top_frames:
		t.visible = top
	for t in top_grid:
		t.visible = top
	art.visible = slots
	desc_frame.visible = false   # replaced by frame 60 (pick_frame)
	pick_frame.visible = pick
	for t in lb_rb:
		t.visible = pick
	gear_right.visible = slots
	if slots:
		var rp := ICON_PAL + "/frames/%03d.png" % (3 if mode == Mode.OFFENSIVE else 5)
		gear_right.texture = load(rp) if ResourceLoader.exists(rp) else null
		gear_right.size = (gear_right.texture.get_size() if gear_right.texture else Vector2.ZERO) * S
	gear_frame.visible = slots
	if slots:
		var gf: Array = GEAR_FRAME[mode]
		var gp := ICON_PAL + "/frames/%03d.png" % gf[0]
		gear_frame.texture = load(gp) if ResourceLoader.exists(gp) else null
		gear_frame.position = gf[1] * S
		gear_frame.size = (gear_frame.texture.get_size() if gear_frame.texture else Vector2.ZERO) * S
	item_frame.visible = false
	var tabs := tab_slots()
	for s in tab_icons:   # 0x823ea810: x 373.33 + 42.67 t (t < 8) / 885.33 + 42.67 (t - 8), y 106.67, 42.67 x 32; the dim frame (+51) for every tab but the current one
		var ic: TextureRect = tab_icons[s]
		ic.visible = pick and s in tabs
		if ic.visible:
			var t := TAB_ORDER.find(s)
			ic.position = Vector2(373.33 + 42.67 * t, 106.67) if t < 8 else Vector2(885.33 + 42.67 * (t - 8), 106.67)
			ic.size = Vector2(42.67, 32)
			var tp := ICON_PAL + "/frames/%03d.png" % (SLOT_FRAME[s] + (0 if s == pick_slot else 51))
			ic.texture = load(tp) if ResourceLoader.exists(tp) else null
	for k in slot_icons_r.size():   # 8 icons only (X Y RB Enchant B Up+B Right+B Down+B); the defensive icons are frame 3 / 5
		slot_icons_r[k].visible = slots and k < 8
	var rows: Array = []
	if slots:
		rows = OFFENSIVE_SLOTS if mode == Mode.OFFENSIVE else DEFENSIVE_SLOTS
	for k in slot_icons_l.size():
		slot_icons_l[k].visible = mode == Mode.OFFENSIVE and k < rows.size() and (rows[k] != 13 or has_enchant())   # Defensive: the icons are part of frame 61
		if k < rows.size():
			slot_icons_l[k].texture = load(ICON_PAL + "/frames/%03d.png" % SLOT_FRAME[rows[k]])
			slot_icons_l[k].position = Vector2(544, ICON_Y[k]) * S
	for k in slot_icons_r.size():
		if RIGHT_ORDER[k] == 13 and not has_enchant():
			slot_icons_r[k].visible = false   # the Enchant icon only for Soma (row and text stay)

# ---- state
static func martial_arts(s: SaveData, char: int) -> Array:   # owned martial arts this character may equip (0x823ed898, 0x823c98b0)
	var out := []
	for id in range(MARTIAL_FIRST, MARTIAL_LAST + 1):
		if s.count(id) > 0:
			var d := ItemDef.of(id)
			if d != null and d.can_equip(char):
				out.append(id)
	return out

func _enter(m: Mode, row := 0) -> void:
	mode = m
	set_page_pictures("", "equip_R0" if m == Mode.PICK else "")   # +0x2a4: the list's right picture holds the black header strip (shared-widgets.md 6)
	_set_deco()
	pages.queue_redraw()
	match m:
		Mode.TOP:
			set_buttons([])   # the A / B glyph cells and their labels are drawn with the widgets (_draw_top)
			list.cancel_page_se = not in_stage   # B: kind 0, then kind 6 when the page leaves; closing the book in a stage plays no kind 6
			list.pen_x = 28.0   # pen at (346.67, row bottom - 8.67)
			list.pen_dy = 2.53
			var rows_t := MenuWidgetTable.load_page("grimoire_top")   # widgets 12..21: x 362.67 (text_x 44), bottoms 365.33 + 29.33 k
			list.row_h = rows_t.pos(13).y - rows_t.pos(12).y
			list.position = Vector2(rows_t.pos(12).x - list.text_x, rows_t.pos(12).y - 0.35 * BODY - list.row_h * 0.5)
			list.size = Vector2(380, 300)
			list.font_size = BODY
			list.tracking = rows_t.tracking(12)
			list.red_offset = Vector2(-0.67, -0.67)
			list.visible_rows = 10
			var rows := []
			for e in TOP_PAGES:
				var r: Dictionary = e.duplicate()
				if e.id == "martial_arts":
					r["enabled"] = not martial_arts(save, char_id).is_empty()
					r["dcolor"] = ARTS_GREY
				if trial:
					if rows.size() >= 2 and rows.size() <= 4:
						r["refuse"] = true
					if rows.size() == 3 or rows.size() == 4:
						r["red"] = TRIAL_GREY
				rows.append(r)
			set_rows(rows)
		Mode.OFFENSIVE, Mode.DEFENSIVE:
			set_buttons([])   # A / B glyph cells + labels are drawn by _draw_legend
			_plain_list()
			var tb := _table(m)
			list.tracking = tb.tracking(2)
			list.pen_x = 350.0 - (tb.pos(2).x - 44)   # pen at (350, row bottom - 11.33)
			list.pen_dy = BODY * 0.35 - 11.33
			var ys := _slot_ys(m)
			list.row_h = (ys[1] - ys[0]) * S
			list.position = Vector2(tb.pos(2).x - 44, _row_top(ys[0], BODY, list.row_h))   # MenuList draws the text at x 44
			list.size = Vector2(340, (ys[ys.size() - 1] - ys[0]) * S + list.row_h)
			list.font_size = BODY
			list.visible_rows = ys.size()
			_slot_rows()
		Mode.PICK:
			_plain_list()
			list.tracking = _table(m).tracking(49)
			set_buttons([])   # A / B / X / Y cells + labels are drawn by _draw_legend
			list.wrap_fresh_only = true   # the wrap past either end only on a fresh press
			list.tab_se = 2               # a tab change plays kind 2
			list.check_page_se = false    # A equips and stays in the list: kind 4 only
			list.pen_dy = BODY * 0.35 - 9.33   # pen at (820, row bottom - 9.33)
			list.row_h = 48 * S   # 0x823e9c50 widgets 49..59: 11 rows at x 1256, y 362 + 48 k; Qty. right-aligned at 1704 (62..72)
			list.position = Vector2(_table(m).pos(49).x - 44, _row_top(float(_table(m).at(49).y), BODY, list.row_h))
			list.pen_x = 820.0 - list.position.x
			list.size = Vector2(423.33, list.row_h * 11)   # the bone scroll bar sits at x 1198.67 (list x + size - 18), y 210, length 358
			list.bone_y = 210.0 - list.position.y
			list.bone_len = 358.0
			list.font_size = BODY
			list.visible_rows = 11
			_pick_rows()
			pk_top = list.top
	if m == Mode.TOP or m == Mode.OFFENSIVE or m == Mode.DEFENSIVE:
		list.index = clampi(row, 0, list.rows.size() - 1)
		if not list.is_enabled(list.index):
			list.index = list._step(list.index, 1, true)
		list._scroll()
		list._place_pen()
		_on_moved(list.index)

# the TOP page list tuning is undone for the other modes
func _plain_list() -> void:
	list.wrap_fresh_only = false
	list.tab_se = MenuList.SE_PAGE
	list.check_page_se = true
	list.bone_len = -1.0
	list.bone_y = 0.0
	list.cancel_page_se = true
	list.pen_dy = 0.0
	list.tracking = 0.0
	list.red_offset = Vector2.ZERO

func slot_text(slot: int) -> String:
	var id := model.word(slot)
	return _name(id) if id != 0 else ""   # names only: the carried count shows in the list's item box (MN-equipment-pages-3)

func _slot_rows() -> void:
	var rows := []
	var slots: Array = OFFENSIVE_SLOTS if mode == Mode.OFFENSIVE else DEFENSIVE_SLOTS
	for k in slots.size():
		var s: int = slots[k]
		var row := {"text": slot_text(s), "slot": s, "hint": SELECT_HINT, "enabled": slot_enabled(s), "dcolor": INK}   # disabled rows still show the equipped name, the cursor skips them
		if k > 0:
			var gap := (row_text_y(k) - row_text_y(k - 1)) * S - list.row_h   # the B group sits 10 (1080p) lower
			if gap > 0.01:
				row["gap"] = gap
		rows.append(row)
	set_rows(rows)

# Sort modes the list offers for the current tab (0x823eb...: list build, tab index = TAB_ORDER position): Alphabetical always,
# By Strength except Accessory 1 / 2 / Item, By Value always, By Type only on X / Y for characters 1..2 (Soma, Alucard), one per weapon type present

func sort_modes(ids: Array) -> Array:
	var tab := TAB_ORDER.find(pick_slot)
	var out := [0]
	if tab < 12:
		out.append(1)
	out.append(2)
	if tab < 2 and (char_id == 1 or char_id == 2):
		for m in range(3, 21):
			if ids.any(func(id): return ItemCatalog.kind(id) == ItemDef.KIND_WEAPON and ItemDef.of(id).weapon_type() == TYPE_OF_MODE[m]):
				out.append(m)
	return out

static func sort_name(m: int) -> String:   # chooser row text (0x823e0b50)
	return GrimoireSort.sort_name(m)

func sort_label() -> String:
	return SORT_NAME[sort_mode] if sort_mode < 3 else "By Type"

# sort keys (stable over id order, 0x823e0788): names by raw bytes ascending (0x823e0a10); strength descending (0x823e0638): weapons
# |ATK o1c| + 10000 (shields, type 14: o20 alone), armour DEF o3c, subweapon o0a, soul o22, dark magic / learning o1c; value descending
# = shop price (0x823c9c98); type ascending (0x823e0590): weapon type, souls 0x673 + class group of o0c, others their kind's first id
static func sort_key(m: int, id: int) -> int:
	return GrimoireSort.sort_key(m, id)

func _sorted(ids: Array) -> Array:
	var out := ids.duplicate()
	out.sort()
	var keyed := []
	for k in out.size():
		keyed.append([out[k], k])
	if sort_mode == 0:
		keyed.sort_custom(func(a, b): return _name(a[0]) < _name(b[0]) if _name(a[0]) != _name(b[0]) else a[1] < b[1])   # String < = code point order (case-sensitive like the byte compare)
	else:
		var asc := sort_mode >= 3
		keyed.sort_custom(func(a, b):
			var ka := sort_key(sort_mode, a[0])
			var kb := sort_key(sort_mode, b[0])
			if ka != kb:
				return ka < kb if asc else ka > kb
			return a[1] < b[1])
	return keyed.map(func(e): return e[0])

func _pick_ids() -> Array:
	var ids := model.candidates(pick_slot)
	var cur := model.word(pick_slot)
	if cur != 0 and cur not in ids:
		ids.append(cur)
	return ids

func _pick_rows(select_id := -1) -> void:
	choosing = false
	var ids := _pick_ids()
	var cur := model.word(pick_slot)
	if sort_mode not in sort_modes(ids):
		sort_mode = 0
	ids = _sorted(ids)
	var rows := []
	var sel := 0
	for id in ids:
		var avail := model.available(id)
		var q := "×%2d" % maxi(avail, 0)   # 0x823eab10: "×" (0xf0001) + `% 2d` (format 0x821e83d8) of owned - in use elsewhere, every kind (souls too), left-aligned
		var row := {"text": _name(id), "qty": q, "value": id, "refuse": not (avail > 0 or id == cur), "hint": SELECT_LIST}   # never greyed or skipped: A refuses with kind 3 (MN-equipment-pages-5)
		if id == cur:
			row["color"] = GREEN   # the item equipped in this slot (0x823ea968, widget 61 green)
		rows.append(row)
		if id == (select_id if select_id >= 0 else cur):
			sel = rows.size() - 1
	set_rows(rows)
	if not rows.is_empty():
		list.index = sel
		list._scroll()
		list._place_pen()
		_on_moved(sel)
	else:
		hint_label.text = SELECT_LIST

func _name(id: int) -> String:
	var d := ItemDef.of(id)
	return d.item_name if d != null else "#%d" % id

func current_slot_id() -> int:   # candidate under the cursor in the equipment list, else 0
	if mode != Mode.PICK or choosing or list.rows.is_empty():
		return 0
	return int(list.current().get("value", 0))

func _on_moved(i: int) -> void:
	if mode == Mode.PICK:
		hint_label.text = SELECT_LIST
		if list.top != pk_top:   # a scroll pulses the marker of that side (0.5 s)
			(pk_up if list.top < pk_top else pk_down).pulse()
			pk_top = list.top
	else:
		super(i)
	pages.queue_redraw()

func _on_confirm(i: int) -> void:
	match mode:
		Mode.TOP:
			var id: String = list.rows[i].id
			if id == "offensive":
				_return_row = i
				_enter(Mode.OFFENSIVE)
			elif id == "defensive":
				_return_row = i
				_enter(Mode.DEFENSIVE)
			elif id == "monsters" or id == "items":
				_open_compendium(id)
			elif id == "martial_arts":
				_open_martial_arts()
			elif id == "controller":
				_open_controller_settings()
			elif id == "sound":
				_open_sound_settings()
			elif id == "camera":
				_open_settings_page(CameraSettings.create(save, in_stage))
			elif id == "window":
				_open_settings_page(WindowSettings.create(save, in_stage))
			elif id == "screen":
				_open_settings_page(ScreenSettings.create(save, in_stage))
			elif open_page.get_connections().is_empty():
				MenuList.sfx(MenuList.SE_NG)   # screen not built yet (M3/06, M3/08)
			else:
				open_page.emit(id)
		Mode.OFFENSIVE, Mode.DEFENSIVE:
			_return_row = i
			open_slot(int(list.rows[i].slot))
		Mode.PICK:
			if choosing:
				choose_sort(int(list.rows[i].sort))
			elif pick_slot == 14 and current_slot_id() != 0 and save.count(current_slot_id()) >= 2:
				open_count_picker()   # Item tab with owned >= 2: the count picker (pen check -1)
			else:
				equip_current()

# Monster / Item Compendium: a second MenuFrame on top; B closes it and returns to this list.
func _open_compendium(id: String) -> void:
	var c: MenuFrame = MonsterCompendium.create(save, char_id) if id == "monsters" else ItemCompendium.create(save, char_id)
	list.set_active(false)
	c.closed.connect(func():
		compendium = null
		list.set_active(true))
	compendium = c
	add_child(c)

# Martial Arts page (M3/12): a MenuFrame on top; B closes it and returns to this list.
func _open_martial_arts() -> void:
	var c := MartialArtsPage.create(save, char_id)
	list.set_active(false)
	c.closed.connect(func():
		compendium = null
		list.set_active(true))
	compendium = c
	add_child(c)

# Controller Settings (page 0x17, M3/17): a MenuFrame on top; Done closes it and returns to this list (it saves itself, never in a stage).
func _open_controller_settings() -> void:
	var c := ControllerSettings.create(save, in_stage)
	list.set_active(false)
	c.closed.connect(func(_changed):
		compendium = null
		list.set_active(true))
	compendium = c
	add_child(c)

# Sound Settings (page 0x15): a MenuFrame on top; Done / B closes it (it saves itself when changed, never in a stage).
func _open_sound_settings() -> void:
	var c := SoundSettings.create(save, in_stage)
	list.set_active(false)
	c.closed.connect(func(_changed):
		compendium = null
		list.set_active(true))
	compendium = c
	add_child(c)

# Camera / Window / Screen Settings (pages 0x3a / 0x16 / 0x39): a MenuFrame on top, as Sound Settings
func _open_settings_page(c: MenuFrame) -> void:
	list.set_active(false)
	c.closed.connect(func(_changed):
		compendium = null
		list.set_active(true))
	compendium = c
	add_child(c)

func open_slot(slot: int) -> void:
	pick_slot = slot
	sort_mode = save.sort_choice(char_id, slot)   # checked against the tab's modes in _pick_rows
	_enter(Mode.PICK)

# A in the equipment list: puts the highlighted item into the tab's slot (refused: "not allowed" sound)
func equip_current() -> bool:
	var id := current_slot_id()
	if id == 0:
		return false
	if model.equip_slot(id, pick_slot):
		list.pen_check_hold(2.0)   # the pen holds the check and resets after 2.0 s (pen +0x14)
		_pick_rows(id)
		pages.queue_redraw()
		return true
	MenuList.sfx(MenuList.SE_NG)
	return false

func unequip_current() -> bool:
	if model.unequip_slot(pick_slot):
		MenuList.sfx(MenuList.SE_OK)   # kind 4
		_pick_rows()
		pages.queue_redraw()
		return true
	return false

func _on_back() -> void:
	match mode:
		Mode.TOP:
			close()
		Mode.OFFENSIVE, Mode.DEFENSIVE:
			_enter(Mode.TOP, _return_row)
		Mode.PICK:
			if choosing:   # B leaves the chooser, sort unchanged (INFERRED)
				choosing = false
				_pick_rows()
				return
			var off := pick_slot in OFFENSIVE_SLOTS
			_enter(Mode.OFFENSIVE if off else Mode.DEFENSIVE, (OFFENSIVE_SLOTS if off else DEFENSIVE_SLOTS).find(pick_slot))

func _on_tab(dir: int) -> void:
	if mode != Mode.PICK or choosing or picker.open:
		return
	var tabs := tab_slots()
	var i := tabs.find(pick_slot)
	pick_slot = tabs[(i + dir + tabs.size()) % tabs.size()]
	sort_mode = save.sort_choice(char_id, pick_slot)
	_set_deco()
	_pick_rows()
	pages.queue_redraw()

func _on_button(action: String) -> void:
	if mode != Mode.PICK or picker.open:
		return
	if action == "menu_lt" or action == "menu_rt":   # LT / RT: the cursor +-10 rows (also in the chooser), kind 1 when the row changed
		_move_rows(-10 if action == "menu_lt" else 10)
		return
	if choosing:
		return
	if action == "menu_y":
		if not unequip_current():
			MenuList.sfx(MenuList.SE_NG)
	elif action == "menu_x":
		open_sort_chooser()

# X: the list shows this tab's sort names (current one green, cursor on it); A picks one (0x823eb618 / 0x823eb730)
func open_sort_chooser() -> void:
	var modes := sort_modes(_pick_ids())
	var rows := []
	for m in modes:
		var row := {"text": sort_name(m), "sort": m, "hint": SELECT_LIST}
		if m == sort_mode:
			row["color"] = GREEN
		rows.append(row)
	choosing = true
	set_rows(rows)
	list.index = maxi(modes.find(sort_mode), 0)
	list._scroll()
	list._place_pen()
	pages.queue_redraw()

# A in the chooser: keep the choice in the save (per character and slot), re-sort; By Type puts the cursor on the first weapon of
# that type, the others on the equipped item (0x823eb2e0)
func choose_sort(m: int) -> void:
	sort_mode = m
	save.set_sort_choice(char_id, pick_slot, m)
	choosing = false
	var sel := model.word(pick_slot)
	if m >= 3:
		for id in _sorted(_pick_ids()):
			if ItemCatalog.kind(id) == ItemDef.KIND_WEAPON and ItemDef.of(id).weapon_type() == TYPE_OF_MODE[m]:
				sel = id
				break
	_pick_rows(sel)

# A on the Item tab with owned >= 2: the number picker (0x823ebe60): range 1..min(owned, carry cap, 9) (ItemDef.carry_cap), start 1, title = item name, "x% 2d" = owned - value at +(546, 109).
# Result 0 = SE kind 0; 1..9 = carried count = value, equip the cursor item, SE kind 4.
func picker_max(id: int) -> int:
	return clampi(mini(save.count(id), ItemDef.carry_cap(id)), 1, 9)

func open_count_picker() -> void:
	_pick_id = current_slot_id()
	list.set_active(false)
	picker.open_picker(1, picker_max(_pick_id), _name(_pick_id), "OK")
	root.move_child(picker, root.get_child_count() - 1)
	_picker_owned()

func _picker_owned() -> void:
	picker.literals = [{"text": "×%2d" % (save.count(_pick_id) - picker.value), "x": 546.0, "align": 0}]
	picker.queue_redraw()

func _on_count_picked(v: int) -> void:
	list.set_active(true)
	if v == 0:
		MenuList.sfx(MenuList.SE_CANCEL)
		return
	if equip_current():
		model.set_use_count(v)
		_pick_rows(_pick_id)
		MenuList.sfx(MenuList.SE_OK)
		pages.queue_redraw()

# B on the top list: save only if this character's equipment changed, and never inside a stage (S+0xfc7: the book fountain's changes are
# written at the next Results save).
func close() -> void:
	var changed := _snap() != before
	last_saved = false
	if changed and not in_stage:
		last_saved = await SaveMessage.save(self)   # "Saving…" popup, 1.0 s gauge, then the write (0x823dbcc0)
	closed.emit(changed)
	queue_free()

# ---- pages
# Time Left `%2d:%02d.%02d` of the seconds left x 100, clamped to 599 999 (0x823ee6e0)
static func format_left(sec: float) -> String:
	return GrimoireFormat.format_left(sec)

static func fmt8(v: int) -> String:   # Gold / Kills / Damage `% 8d`, 0..99 999 999
	return GrimoireFormat.fmt8(v)

static func fmt_play(sec: int) -> String:   # Play Time `%3d:%02d:%02d`, clamp 3 599 999 s
	return GrimoireFormat.fmt_play(sec)

static func fmt_hpmp(cur: int, mx: int) -> String:   # `% 4d/% 4d`
	return GrimoireFormat.fmt_hpmp(cur, mx)

func time_left_text() -> String:
	return format_left(float(time_left.call())) if time_left.is_valid() else "--:--.--"

func _draw_pages() -> void:
	pk_up.enabled = false
	pk_down.enabled = false
	pk_box.enabled = false
	for r in _arrows:
		r.visible = false
	_arrow_n = 0
	var f: Font = body_font if body_font else (font if font else ThemeDB.fallback_font)
	var cur := GrimoireStats.compute(save, char_id)
	match mode:
		Mode.TOP:
			_draw_top(f, cur)
		Mode.OFFENSIVE, Mode.DEFENSIVE:
			_tw(1, _table().text(1))   # title, widget 1 (style 0)
			if mode == Mode.OFFENSIVE:   # B group: the box and the 8-segment bars are in frame 7; the code only draws the green fill
				for k in 4:
					_exp_bar(k, exp_fraction(8 + k))
			var slot := int(list.current().get("slot", 0)) if not list.rows.is_empty() else 0
			_desc_box(f, model.word(slot), slot)
			if model.word(slot) != 0:
				_item_icon(model.word(slot), Vector2(520, 795))   # cursor slot item icon at (346.67, 530), 32 x 32
			_right_summary(f)
			_draw_legend(false)
		Mode.PICK:
			var id := current_slot_id()
			var aft := cur
			if id != 0:
				aft = GrimoireStats.compute(save, char_id, _words_for(pick_slot, id))
			_pick_page(f, id, cur, aft)

# ---- TOP page widgets (0x823ee488; table `grimoire_top` = the exe widget table, x of 32..56 from the static init 0x828041c8, docs/menus/grimoire-top.md).
# Each dictionary is widget `i` of the table with the page's text / colour (720p values: x / y / sx / sy / tracking come from MenuWidgetTable).
func _w(key: String, text: String, i: int, col := INK) -> Dictionary:
	var tb := MenuWidgetTable.load_page("grimoire_top")
	var p := tb.pos(i)
	var sc := tb.scale_of(i)
	return {"key": key, "text": text, "style": int(tb.at(i).style), "x": p.x, "y": p.y, "sx": sc.x, "sy": sc.y, "align": int(tb.at(i).align), "track": tb.tracking(i), "col": col}

# the live player in a stage (HP / MP are current / max there), else null
func _live_player() -> Object:
	if in_stage and is_instance_valid(PlayerAilments.local) and PlayerAilments.local.player != null:
		return PlayerAilments.local.player
	return null

# HP / MP shown as [cur, max]: the live player's current values in a stage (clamped 0..max, max 0..9999), else the save character's maximum (the lobby value
# outside a stage 0x8245d9a0(char) returns current = max, CONFIRMED)
func hp_mp(cur: Dictionary) -> Array:
	var p := _live_player()
	if p != null:
		var mh := clampi(floori(float(p.max_hp)), 0, 9999)   # the exe floors (FUN_82755180), PS3-grimoire-top-1
		var mm := clampi(floori(float(p.max_mp)), 0, 9999)
		return [clampi(floori(float(p.hp)), 0, mh), mh, clampi(floori(float(p.mp)), 0, mm), mm]
	return [clampi(int(cur.HP), 0, 9999), clampi(int(cur.HP), 0, 9999), clampi(int(cur.MP), 0, 9999), clampi(int(cur.MP), 0, 9999)]

func top_widgets(cur: Dictionary) -> Array:
	var w: Array = []
	w.append(_w("name", SoloLobby.char_name(char_id), 1))
	var lines := [["Gold", fmt8(save.gold())], ["Kills", fmt8(save.kills(char_id))], ["Damage Dealt", fmt8(save.damage_dealt(char_id))],
		["Play Time", fmt_play(save.play_time(char_id))], ["Time Left", time_left_text()]]
	for k in lines.size():
		w.append(_w("l%d" % k, lines[k][0], 2 + k))
		w.append(_w("v%d" % k, lines[k][1], 7 + k))
	for k in GrimoireStats.ORDER.size():
		var n: String = GrimoireStats.ORDER[k]
		w.append(_w("s%d" % k, n, 32 + k))
		w.append(_w("sv%d" % k, "%d" % clampi(int(cur[n]), 0, 999), 39 + k))
	var rv := _resist_sum()
	for k in 11:   # widget 46 + 4 r + c: r = k % 3, c = k / 3
		w.append(_w("g%d" % k, "%+d" % clampi(rv[k], -999, 999), 46 + 4 * (k % 3) + k / 3))
	var ail: PlayerAilments = PlayerAilments.local if is_instance_valid(PlayerAilments.local) else null
	var st := PlayerAilments.status_text(ail)
	w.append(_w("status", "Status", 57))
	w.append(_w("status_text", st, 58, STATUS_BLUE if st == PlayerAilments.GOOD else PURPLE))
	var hm := hp_mp(cur)
	w.append(_w("hp", "HP / Max", 59))
	w.append(_w("mp", "MP / Max", 60))
	w.append(_w("hp_v", fmt_hpmp(hm[0], hm[1]), 61))
	w.append(_w("mp_v", fmt_hpmp(hm[2], hm[3]), 62))
	w.append(_w("ok", "OK", 63))
	w.append(_w("back", "Back", 64))
	return w

func top_widget(cur: Dictionary, key: String) -> Dictionary:
	for t in top_widgets(cur):
		if t.key == key:
			return t
	return {}

# A / B glyph cells (ranktex_0 (0, 32)-(48, 80) / (48, 32)-(96, 80)) at (600, 977) / (840, 977) x 2/3, 32 x 32
const GLYPH_A_AT := Vector2(400, 651.33)
const GLYPH_B_AT := Vector2(560, 651.33)

func _draw_top(_f: Font, cur: Dictionary) -> void:
	for t in top_widgets(cur):
		var f: Font = font if t.style == 0 else (body_font if body_font else font)
		if f == null:
			f = ThemeDB.fallback_font
		var at := Vector2(t.x, t.y)
		var sc := Vector2(t.sx, t.sy)
		var px := 38 if t.style == 0 else 32
		if t.align == 2:
			at.x -= MenuList.text_width(f, t.text, px, sc.x, t.track) - t.track
		MenuList.draw_text(pages, f, at, t.text, px, t.col, sc, t.track)
	ButtonPrompts.draw_glyph(pages, &"menu_ok", Rect2(GLYPH_A_AT, Vector2(GLYPH_PX, GLYPH_PX)))
	ButtonPrompts.draw_glyph(pages, &"menu_cancel", Rect2(GLYPH_B_AT, Vector2(GLYPH_PX, GLYPH_PX)))

# trial: rows 2..4 are refused (kind 3 played by the list) and the lobby popup 0x100122 opens (kind 3 only, no popup sound)
func _on_refused(_i: int) -> void:
	var p := MenuPopup.new()
	p.message = "Not available in the trial."
	p.under = list
	p.ok_only = true
	p.lobby_type = LobbyPopup.TYPE_BACK   # kind 3 (grimoire-top.md)
	p.open_se = -1
	MenuPopup.attach(p, self)

# resist / bonus columns of the equipped armour (the shop's columns: guard o14..o28)
func _resist_sum(words := {}) -> Array:
	var out := []
	out.resize(11)
	out.fill(0)
	for s in range(2, 8):
		var id: int = words.get(s, model.word(s))
		if id != 0:
			var rv := Shop.resist_values(id)
			for k in 11:
				out[k] += int(rv[k])
	return out

# ATK..LCK: current value and the value after equipping, both columns on every row, blue up / red down triangle where it differs (Xenia 2026-10-30)
func _stat_table(f: Font, cur: Dictionary, aft: Dictionary) -> void:
	for k in GrimoireStats.ORDER.size():
		var n: String = GrimoireStats.ORDER[k]
		_tw(1 + k, n)   # 0x823e9c50 widgets 1..7 (x 808), current 8..14 right-aligned at 975, new 15..21 at 1078
		_tw(8 + k, str(cur[n]))
		var col := INK
		if aft[n] != cur[n]:
			var up: bool = aft[n] > cur[n]
			col = UP_BLUE if up else DOWN_RED
			_arrow(Vector2(1005, 254 + 40.0 * k), up, col)   # p_ui_equip0 frame 58 "up" / 59 "down" (16 x 32, origin bottom centre) at (1015 - 10, 252 + 40 k + 2)
		_tw(15 + k, str(aft[n]), col)

# 16 x 16 icon sheet tile of an item (Pickup.icon_texture, the same sheets and fields), top-left at the 1080p point, drawn 32 x 32 (size INFERRED from the HUD icon)
func _item_icon(id: int, at: Vector2) -> void:
	if not _icons.has(id):   # keep the texture alive: the canvas only holds its RID until the next redraw
		_icons[id] = Pickup.icon_texture(id)
	var t: Texture2D = _icons[id]
	if t != null:
		pages.draw_texture_rect(t, Rect2(at * S, Vector2(32, 32)), false)   # the exe draws the 48 px cell at its own size = 32 px at 720p

# up / down arrow: p_ui_equip0 frame 58 "up" / 59 "down", 16 x 32 (1080p), origin at the bottom centre = `foot`; a pool of
# palette-shaded sprites (the page's _draw cannot apply the OPD palette shader), reset each redraw
func _arrow(foot: Vector2, up: bool, _col: Color) -> void:
	if _arrow_n >= _arrows.size():
		_arrows.append(_icon(58, Vector2.ZERO, Vector2(16, 32) * S))
		root.move_child(_arrows[-1], pages.get_index())
	var r: TextureRect = _arrows[_arrow_n]
	_arrow_n += 1
	var tp := ICON_PAL + "/frames/%03d.png" % (58 if up else 59)
	r.texture = load(tp) if ResourceLoader.exists(tp) else null
	r.position = (foot - Vector2(8, 32)) * S
	r.visible = true

# Equipment list screen (Xenia 2026-10-30): left page = tab bar, portrait, stats, bonus grid, item box (name, owned count) and description box;
# right page = black header strip with the slot title, "Items" / "Qty.", the list (MenuList), sort label.
func _pick_page(f: Font, id: int, cur: Dictionary, aft: Dictionary) -> void:
	_stat_table(f, cur, aft)
	var rv := _resist_sum()   # 0x823e8f50: totals with the candidate equipped (equip word swapped in and back), coloured against the current totals
	var rn := _resist_sum(_words_for(pick_slot, id)) if id != 0 else rv
	for k in 11:   # widgets 22..32 (table row-wise: x 620 / 764 / 908 / 1052 per row, y 538 / 586 / 634): "%+d" (-999..999) right-aligned, value k column-wise like the icons
		var col := UP_BLUE if rn[k] > rv[k] else DOWN_RED if rn[k] < rv[k] else INK
		_tw(22 + (k % 3) * 4 + k / 3, "%+d" % clampi(rn[k], -999, 999), col)
	_draw_quantities(f)
	_draw_legend(true)
	pk_up.enabled = list.top > 0   # list pair 0x823db980(1)
	pk_down.enabled = list.rows.size() > list.visible_rows and list.top < list.rows.size() - list.visible_rows
	var eq := model.word(pick_slot)   # item box = the item equipped in this slot (0x823eb128), the description box below = the cursor item
	if eq != 0:
		_item_icon(eq, Vector2(520, 670))   # icon sheet tile (0x823c9448), 0x823e8f50
		_tw(33, _name(eq))   # widget 33
		var n := model.use_count() if pick_slot == 14 else 1   # Item tab: carried count (save +0x42cf + char), red at 9
		_tw(34, "×")   # widget 34 (text 0xf0001)
		_tw(35, str(n), DOWN_RED if n >= 9 else INK)   # widget 35
	if id != 0:
		_item_icon(id, Vector2(520, 795))
		pk_box.enabled = true   # item box marker 0x823db828(1) at (514.67, 494)
	_desc_box(f, id, pick_slot)
	_tw(46, PICK_TITLE[pick_slot], Color.WHITE)   # widget 46 (white)
	_tw(47, _table().text(47))   # widget 47, text 0x100250
	_tw(48, _table().text(48))   # widget 48 right-aligned, 0x10019f
	_tw(73, sort_label(), Color.WHITE)   # widget 73, left-aligned, white on the picture's lower black strip

# quantity column (0x823eab10): "×" + `% 2d`, left-aligned at x 1136 (1704 x 2/3), in the row colour
func _draw_quantities(f: Font) -> void:
	if choosing:
		return
	for k in list.visible_rows:
		var i := list.top + k
		if i >= list.rows.size():
			break
		var r: Dictionary = list.rows[i]
		var col := INK
		if i == list.index and list.active:
			col = RED
		elif r.has("color"):
			col = r.color
		var y := list.position.y + list.row_y(i) + list.row_h * 0.5 + list.font_size * 0.35
		_tw(62, str(r.get("qty", "")), col, NAN, y)   # widgets 62..72: x 1704, y = the list row

# Level / EXP fill of B-group row k (0x823f48e8): a green quad over the bar printed in frame 7, width 360 * fraction (1080p)
func _exp_bar(k: int, frac: float) -> void:
	if frac > 0.0:
		pages.draw_rect(Rect2(Vector2(EXP_BAR.position.x, EXP_BAR.position.y + 64.0 * k) * S, Vector2(EXP_BAR.size.x * frac, EXP_BAR.size.y) * S), EXP_GREEN)

# Fill of the B-group bar for the item in `slot` (0x823f48e8): item kinds 6..8 (souls) = (level - 1) / 8 with level = copies owned;
# kinds 5, 9, 10, 11 = 0x823e5050: (level - 1 + progress inside the level) / 8, 1 at level 9, counter = SaveData.use_counter.
func exp_fraction(slot: int) -> float:
	var id := model.word(slot)
	if id == 0:
		return 0.0
	var kind := ItemCatalog.kind(id)
	if kind >= ItemDef.KIND_SOUL and kind <= ItemDef.KIND_LEARNING:
		return clampi(model.count(id) - 1, 0, 8) / 8.0
	if kind == ItemDef.KIND_SUBWEAPON or (kind >= 9 and kind <= 11):
		return level_progress(save.use_counter(char_id, id))
	return 0.0

# 0x823e5050 for a use counter: level L (thresholds 0, 16, 64, ... 32768, 99999) -> (L - 1 + (counter - thr[L]) / (thr[L+1] - thr[L])) / 8; level 9 -> 1
static func level_progress(counter: int) -> float:
	var prev := 0
	var lv := 1
	for t in SaveData.LEVEL_THRESHOLDS:
		if counter < t:
			return (lv - 1 + float(counter - prev) / float(t - prev)) / 8.0
		prev = t
		lv += 1
	return 1.0

# Info box of an item (0x823e4ab0 kinds; docs/menus/equipment-pages.md): the entries of the box under the description, read from the item's own fields:
# weapons "HP" o18 / "MP" o1a, guards o38 / o3a (each part only when non-zero, |value| coloured blue > 0 / red < 0 with the up / down arrow), subweapons and kinds 9..11
# "LV. n", use items "HP%+d" / "MP%+d" (+ "/TIME" when o14 > 0), an MP cost adds "MP n". Entry = {part (0 left x 536 / 1 right x 806), label, value (int or null), text}.
# Souls: "HP%+d" / "MP%+d" only for class 3 stat 0x29 / 0x2a (ItemDef.soul_hp_mp_value; no shipped soul has one).
func info_entries(id: int, slot: int) -> Array:
	var out: Array = []
	var d := ItemDef.of(id) if id != 0 else null
	if d == null:
		return out
	match d.kind:
		ItemDef.KIND_WEAPON, ItemDef.KIND_GUARD:
			var h := d._f("o18") if d.kind == ItemDef.KIND_WEAPON else d._f("o38")
			var m := d._f("o1a") if d.kind == ItemDef.KIND_WEAPON else d._f("o3a")
			if h != 0:
				out.append({"part": 0, "label": "HP", "value": h})
			if m != 0:
				out.append({"part": 1, "label": "MP", "value": m})
		ItemDef.KIND_SOUL:   # 0x823e4e58 (MN-equipment-pages-11): a line only for class 3 souls with stat 0x29 / 0x2a
			var sv: Variant = d.soul_hp_mp_value(save.count(id))
			if sv != null:
				var hp := d.soul_enchant_stat() == 0x29
				out.append({"part": 0 if hp else 1, "label": "%s%+d" % ["HP" if hp else "MP", int(sv)], "value": null})
		ItemDef.KIND_SUBWEAPON, 9, 10, 11:
			var lv := save.subweapon_level(char_id, id)
			if lv > 0:
				out.append({"part": 0, "label": "LV. %d" % lv, "value": null})
		ItemDef.KIND_USE:
			var t := "/TIME" if d.use_period() > 0 else ""
			var a := d.use_amount()
			var ty := d.use_type()
			if ty == 0 or ty == 2:
				out.append({"part": 0, "label": "HP%+d%s" % [a, t], "value": null})
			if ty == 1 or ty == 2:
				out.append({"part": 0 if ty == 1 else 1, "label": "MP%+d%s" % [a, t], "value": null})
	if d.mp_cost() > 0:
		out.append({"part": 1, "label": "MP %d" % d.mp_cost(), "value": null})
	return out

# Description box: item name (widget 36), description (x 504, y 876), the info entries (y 960; names x 536 / 806, values x 626 / 896, Defensive second value x 906)
func _desc_box(f: Font, id: int, slot: int) -> void:
	var d := ItemDef.of(id) if id != 0 else null
	if d == null:
		return
	var nw: int = NAME_W[mode]
	_tw(nw, d.item_name)   # widget 36 / gear page 16..18
	var pitch := f.get_height(BODY) + 2.0   # explicit line breaks of the description, pitch = font height + 2 like draw_multiline_string
	var lines := d.desc.split("
")
	for k in lines.size():
		_tw(nw + 1, lines[k], INK, NAN, _table().pos(nw + 1).y + pitch * k)   # widget 37
	var iw: int = INFO_W[mode]
	for e in info_entries(id, slot):
		var lw := iw + 2 if e.part == 0 else iw + 4   # label widgets x 536 / 806; value widgets x 626 / 896 (Defensive page 906)
		_tw(lw, e.label, INK)
		if e.value != null:
			var v: int = e.value
			var col := UP_BLUE if v > 0 else DOWN_RED
			_arrow(Vector2(float(_table().at(lw + 1).x) - 10.0, 962), v > 0, col)   # frame 58 / 59 at (value x - 10, 960 + 2)
			_tw(lw + 1, "%d" % absi(v), col)

# A / B glyph cells with "OK" / "Back"; the list page adds X "Sort" (offered when the list is not empty, chooser closed) and Y "Unequip" (chooser closed)
func _draw_legend(list_page: bool) -> void:
	var f: Font = font if font else ThemeDB.fallback_font
	var ay := 650.67 if list_page else 651.33
	var ok_w := 74 if list_page else (_table().count() - 2)   # legend widgets: OK, Back (the list page also Sort 76, Unequip 77)
	ButtonPrompts.draw_glyph(pages, &"menu_ok", Rect2(Vector2(400, ay), Vector2(GLYPH_PX, GLYPH_PX)))
	ButtonPrompts.draw_glyph(pages, &"menu_cancel", Rect2(Vector2(560, ay), Vector2(GLYPH_PX, GLYPH_PX)))
	_tw(ok_w, _table().text(ok_w))
	_tw(ok_w + 1, _table().text(ok_w + 1))
	if list_page and not choosing:
		if not list.rows.is_empty():
			ButtonPrompts.draw_glyph(pages, &"menu_x", Rect2(Vector2(844, 616.67), Vector2(GLYPH_PX, GLYPH_PX)))
			_tw(76, _table().text(76))
		ButtonPrompts.draw_glyph(pages, &"menu_y", Rect2(Vector2(844, 584.67), Vector2(GLYPH_PX, GLYPH_PX)))
		_tw(77, _table().text(77))

# LT / RT: the cursor and the window move 10 rows (0x823e8500); kind 1 when the row changed
func _move_rows(d: int) -> void:
	var n := list.rows.size()
	if n == 0:
		return
	var old := list.index
	list.index = clampi(old + d, 0, n - 1)
	(pk_up if d < 0 else pk_down).pulse()   # LT / RT pulse the marker of that side
	if d < 0:
		list.top = maxi(list.top + d, 0)
	else:
		list.top = mini(list.top + d, maxi(n - list.visible_rows, 0))
	list._scroll()
	list._place_pen()
	list.queue_redraw()
	if list.index != old:
		MenuList.sfx(MenuList.SE_MOVE)
		_on_moved(list.index)


# stats with the slot emptied when it holds `id` (a two-hander empties both hands), else the current ones
func cur_without(slot: int, id: int) -> Dictionary:
	if model.word(slot) != id:
		return GrimoireStats.compute(save, char_id)
	var w := {slot: 0}
	if slot <= 1 and model.word(0) == model.word(1):
		w = {0: 0, 1: 0}
	return GrimoireStats.compute(save, char_id, w)

# right page: equipped name beside each slot icon (blank when empty)
func _right_summary(f: Font) -> void:
	for k in RIGHT_ORDER.size():
		var id := model.word(RIGHT_ORDER[k])
		if id != 0:
			_tw(int(SUMMARY_W[mode]) + k, slot_text(RIGHT_ORDER[k]))   # widgets 28..42 (26..40 Defensive)

# equip words with `id` placed in `slot` (a two-hander fills both hands; a one-hander replaces a two-hander in the other hand)
func _words_for(slot: int, id: int) -> Dictionary:
	var w := {slot: id}
	var d := ItemDef.of(id)
	if slot <= 1 and d != null and d.weapon_two_handed():
		w = {0: id, 1: id}
	elif slot <= 1:
		var other := 1 - slot
		var od := ItemDef.of(model.word(other)) if model.word(other) != 0 else null
		if od != null and od.weapon_two_handed():
			w[other] = 0
	return w
