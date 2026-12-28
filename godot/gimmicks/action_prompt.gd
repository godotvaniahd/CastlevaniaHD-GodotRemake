# Contextual action prompt ("Open book", ...): the game's selection window (GameWindow type 1, docs/menus/window-settings.md "The game window",
# MN-window-settings-10; CONFIRMED unless tagged) with the "Confirm action" button glyph and the text. Owners set `visible` (in range) and hand
# over the player with `show_to`; the window then opens over him (mode 3, offset (20, -48) from GameWindow.head_point) and shrinks into its tail
# in 0.2 s when the prompt is hidden. The confirm button acts only while `can_confirm` (fully open). Not read: the content font (mlscv kept) and
# the content gate while the book is open (the book layer covers the window).
class_name ActionPrompt extends Node2D
const BTN_DIR := "res://assets/fx/surface/ui_btn0"
const MODE := 3
const OFFSET := Vector2(20, -48)
const GLYPH_SCALE := 1.5
const SLOT := 36.0                  # the button's place in the window: 24 px art x 1.5
const ACTION := &"interact"         # "Confirm action"
# per "Confirm action" save byte B+7 (0 A, 1 B, 2 X, 3 Y, 4 LB, 5 RB, 6 LT, 7 RT, 8 Back): ui_btn0 frame (0x825a0970)
const GLYPH_FRAMES := [0, 1, 2, 3, 7, 8, 5, 6, 11]
const GLYPH_TINTS := [0x68a838ff, 0xc81830ff, 0x3828f8ff, 0xf8c018ff]   # A B X Y; the other buttons are white
var text := "":
	set(v):
		text = v
		_apply_size()
var target: Node2D = null
var window := GameWindow.new(GameWindow.TYPE_SELECTION)
var glyph := Sprite2D.new()
var pad_mat: ShaderMaterial = null
var words := Node2D.new()

func _init(t := "") -> void:
	var layer := CanvasLayer.new()
	layer.layer = GameWindow.LAYER
	add_child(layer)
	window.mode = MODE
	window.offset = OFFSET
	layer.add_child(window)
	glyph.scale = Vector2(GLYPH_SCALE, GLYPH_SCALE)
	if FileAccess.file_exists(BTN_DIR + "/object.json"):
		pad_mat = OpdLoader.make_material(BTN_DIR)
		glyph.material = pad_mat
	window.content.add_child(glyph)
	words.draw.connect(_draw_words)
	window.content.add_child(words)
	ButtonPrompts.bus.layout_changed.connect(_apply_content)   # the other device was touched while the prompt is open
	text = t

## Show the prompt to the player `p` (opens on the next physics tick).
func show_to(p: Node2D) -> void:
	target = p
	visible = true

# One prompt slot per player (+0xb98, treasureBox.md "Prompt kinds + byte lerp", CONFIRMED 2026-12-05). Prompt kinds: 0 lever, 1 book, 2 painting, 3 mirror, 4 chest (7 a
# sixth class). Every builder: the slot holds the same kind -> refresh it (the target stays); kind 5 / 6 or empty -> a new prompt; any other kind -> no new prompt. A prompt
# lapses on the first update nobody refreshed it (a gimmick that stops asking, or `release`).
const KIND_LEVER := 0
const KIND_BOOK := 1
const KIND_PAINTING := 2
const KIND_MIRROR := 3
const KIND_CHEST := 4
const SLOT_META := "prompt_slot"   # on the player: {kind, who, frame}
const HELD_META := "prompt_players"   # on the holder: the players whose slot it claimed

## True when `who` may show / keep the prompt of `kind` for player `p` this frame (and refreshes the slot): the same kind and holder refresh it; another kind or holder is
## refused while the slot lives; a lapsed / released slot is taken over.
static func claim(p: Object, kind: int, who: Object) -> bool:
	var now := Engine.get_physics_frames()
	var s := _slot_of(p)
	if _live(s, now) and (int(s.kind) != kind or s.who != who):
		return false
	s.kind = kind
	s.who = who
	s.frame = now
	_remember(p, who)
	return true

static func _live(s: Dictionary, now: int) -> bool:   # not lapsed (refreshed last frame or now), holder alive, kind not 5 / 6 (replaceable)
	return is_instance_valid(s.who) and now - int(s.frame) <= 1 and int(s.kind) != 5 and int(s.kind) != 6

static func _slot_of(p: Object) -> Dictionary:   # the player's slot, made on first use
	if not p.has_meta(SLOT_META):
		p.set_meta(SLOT_META, {"kind": -1, "who": null, "frame": -10})
	return p.get_meta(SLOT_META) as Dictionary

static func _remember(p: Object, who: Object) -> void:
	var held: Array = who.get_meta(HELD_META, [])
	if not held.has(p):
		held.append(p)
	who.set_meta(HELD_META, held)

## `who` stopped showing its prompt: free the slots it holds.
static func release_all(who: Object) -> void:
	for p in who.get_meta(HELD_META, []):
		_free_slot(p, who)
	who.set_meta(HELD_META, [])

static func _free_slot(p: Object, who: Object) -> void:
	if is_instance_valid(p) and _slot_of(p).who == who:
		_slot_of(p).who = null

## The confirm button acts only while the window is fully open (0x825a0b90).
func can_confirm() -> bool:
	return visible and window.is_fully_open()

func _physics_process(dt: float) -> void:
	step(dt)

func step(dt: float) -> void:
	_drive(is_visible_in_tree() and is_instance_valid(target))
	var was := window.state
	window.step(dt)
	if was != window.state:
		_apply_content()

# open request while wanted (also during closing: it reopens after), close request when no longer wanted
func _drive(wanted: bool) -> void:
	if wanted:
		_follow()
	elif window.state == GameWindow.State.OPENING or window.state == GameWindow.State.OPEN:
		window.close()

func _follow() -> void:
	window.reference = GameWindow.screen_point(self, GameWindow.head_point(target))
	if window.is_closed() or window.state == GameWindow.State.CLOSING:
		window.open()

static func even_up(n: int) -> int:
	return (n + 1) & ~1

# W = max(36, even(6 + text width + 36)), H = max(18, even(max(text height, 36))) (0x825a0370; text measured at the font's native size)
static func size_for(t: String) -> Vector2i:
	var f := MenuWidgetTable.font_of(0)
	var px: int = MenuWidgetTable.NATIVE_PX[0]
	var w := 0 if t == "" else ceili(MenuList.mesh_width(f, t, px))
	var h := 0 if t == "" else ceili(f.get_height(px))
	return Vector2i(maxi(36, even_up(6 + w + 36)), maxi(18, even_up(maxi(h, 36))))

# white on a dark BG word, else black (0x8259eeb8)
static func text_color(bg: Color) -> Color:
	return Color.WHITE if (0.29891 * bg.r + 0.58661 * bg.g + 0.11448 * bg.b) * bg.a < 0.5 else Color.BLACK

static func button_code(s: SaveData) -> int:
	var c := int(s.block[SaveData.O_BUTTONS + 7])
	return c if c < GLYPH_FRAMES.size() else int(SaveData.DEFAULT_BUTTONS[7])

func _apply_size() -> void:
	window.size = size_for(text)
	window.refresh()
	_apply_content()

# glyph at (x0 + 18, ym), text left at x0 + 36 and v-centred on ym (0x825a0d68); relative to the window's top-left
func _apply_content() -> void:
	var other: Dictionary = ButtonPrompts.glyph(ACTION) if ButtonPrompts.layout != ButtonPrompts.Layout.XBOX else {}
	if other.get("texture") != null:   # keyboard, PlayStation, Nintendo: the same pictures as in the menus (ours; the exe knows the Xbox pad only), fitted into the 36 px slot
		var cell: Rect2 = other.region
		glyph.texture = other.texture
		glyph.region_enabled = true
		glyph.region_rect = cell
		glyph.material = null
		glyph.modulate = Color.WHITE
		glyph.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		glyph.scale = Vector2.ONE * minf(SLOT / cell.size.x, SLOT / cell.size.y)
	else:
		var code := button_code(SaveData.current())
		var path := "%s/frames/%03d.png" % [BTN_DIR, GLYPH_FRAMES[code]]
		glyph.texture = load(path) if ResourceLoader.exists(path) else null
		glyph.region_enabled = false
		glyph.material = pad_mat
		glyph.modulate = WindowSettings.word_color(GLYPH_TINTS[code]) if code < GLYPH_TINTS.size() else Color.WHITE
		glyph.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
		glyph.scale = Vector2(GLYPH_SCALE, GLYPH_SCALE)
	glyph.position = Vector2(18, window.size.y / 2)
	words.queue_redraw()

func _draw_words() -> void:
	if text == "":
		return
	var f := MenuWidgetTable.font_of(0)
	var px: int = MenuWidgetTable.NATIVE_PX[0]
	var top := window.size.y / 2 - ceili(f.get_height(px)) / 2
	MenuList.draw_mesh_text(words, f, Vector2(36, top + f.get_ascent(px)), text, px, text_color(window.bg))
