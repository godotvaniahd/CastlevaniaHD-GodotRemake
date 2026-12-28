# Shared menu frame: dark background, the book (left and right page, placed as in the results screen), a top-bar hint, the
# bottom button hints, and the main MenuList on the right page. Every M3 screen is a MenuFrame filled with rows and page content.
# Look is from MENU_REFERENCE.md "Shared frame": the wooden border, the six player cards and the page paper texture are not drawn
# yet (gap; the page line art is res://assets/ui/menu/left_page00.png / right_page00.png). Font: menu text style 0 = mlscv
# (exe 0x82370628, English build); the bottom button legend size is placed by eye.
class_name MenuFrame extends CanvasLayer
signal back
const PAGE_L := Vector2(313, 89)
const PAGE_R := Vector2(781, 89)
const PAGE_SCALE := 0.665   # Xenia capture: pages x 245-975 of 1000 (V compare 2026-10-24)
const WALL := "res://assets/ui/menu/wallTest2.png"   # border + red book cover, 1920x1080
const CARD := "res://assets/ui/menu/mem_card.png"   # top 134 px = the lion-crest card
const CARD_X := 64.0
const CARD_Y0 := 128.0
const CARD_PITCH := 96.0
const CARD_SIZE := Vector2(224, 96)   # 336 x 144 x 2/3
const BUTTON_COLORS := {"A": Color(0.3, 0.65, 0.2), "B": Color(0.8, 0.12, 0.1), "X": Color(0.2, 0.4, 0.8), "Y": Color(0.9, 0.7, 0.1)}
var root := Control.new()
var list := MenuList.new()
var hint_label := Label.new()
# Frame hint style (0x823dc740 / 0x823dc8b8, docs/menus/shared-widgets.md section 2): white, 1 px black outline, mlscv 38 px scaled 0.8333 x 0.9333 (31.67 x 35.47),
# Every page centres the hint at x 640 and anchors its last baseline at y 58 or 68.
const HINT_SCALE := Vector2(1.25, 1.4) / 1.5
const HINT_BASELINE := [58.0, 68.0]
const HINT_PITCH := 40.0   # unscaled line pitch (37.33 px on screen)
# Book background fade (0x82417bb0 from the book draw 0x82417850; book state +0x394, CONFIRMED 2026-11-28 from the update 0x824172f8: 3 closed, 4 opening,
# 5 open, 6 closing): wallTest2 alpha = 255 x clamp(4 tau, 0, 1), tau = time since the open (4), 0.25 (5), 0.25 - time since the close (6): a 0.25 s fade
const WALL_FADE := 0.25
# Book close (state 6, 0x824176f4, CONFIRMED): entered from state 5 when the page asks for page 1 (0x82417a60 returns 0), on the close flag +0x396 or when
# the owner player's vt+0x9c says so; for 0.25 s each page is placed at (1168 - 208 f, 144 - 144 f) (1080p; at rest the spine top (1168, 144)) with
# scale 1 + f x 4 / 11 and alpha 255 (1 - f), f = clamp(4 tau, 0, 1), while the wall fades out; then 0x82417208 (pad repeat back to 20 ms) and
# state 2 -> 3. Opening (state 4) only fades the wall in; 0x82416fc8 (repeat 100 ms) runs when it ends.
const CLOSE_FROM := Vector2(1168, 144) / 1.5
const CLOSE_TO := Vector2(960, 0) / 1.5
const CLOSE_GROW := 4.0 / 11.0   # 0x821e01f8
var default_idx := [0, 0]   # this page's default left / right picture (DefaultPages); the next page reads it as "previous"
var wall: TextureRect = null
var _wall_tween: Tween = null
var _hint_seen := ""
var buttons := Control.new()   # legend: coloured circle + text, stacked at the bottom of the right page
var legend: Array = [["A", "OK"], ["B", "Back"]]
var legend_layout := "row_left"
var legend_glyphs := true   # legend entries are the real ranktex cells (ButtonPrompts); cell = text position - (36, 24.67), 32 px (Results rule, INFERRED for the screens whose doc gives only the text position)
var legend_size := 30   # legend text px (main menu 25.33, MN-main-menu-1)
var font: Font = null
var solo_card: SoloCard = null
var static_cards: Array = []   # the six crest textures (the online lobby hides them and draws its own LobbyCards)
# Book (MN-shared-1 / 3): the page content (`root`) is rendered into its own target (`vp`) and shown only through the two curled half-page meshes of `book`
# (shared-widgets.md section 1); wall, background and crests are the book's backdrop, drawn below it. Frames link like the exe's page factory 0x82417e48.
static var _stack: Array = []   # live frames, oldest first

# the book is open (some frame lives): the pad hold repeat runs at 100 ms instead of 20 ms (MenuInput.rate_ms, 0x82416fc8 / 0x82417208)
static func book_open() -> bool:
	return _stack.any(func(f): return is_instance_valid(f))
var vp := SubViewport.new()
var backdrop := Control.new()
var book := BookView.new()
var turn_back := false           # opened by a backward turn (default forward)
var leave_forward := false          # the page below shows by a forward turn when this one ends (the search / join / create riffle pages, MN-team-search-select-9); default backward
var _linked_from := false        # a newer frame took this page's picture and leaves (its exit then turns nothing back)

func _ready() -> void:
	layer = 30
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	vp.size = Vector2i(1280, 720)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # project default is nearest (pixel-art game); menu art and the bitmap font are smooth in the original
	vp.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.12, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(bg)
	_tex(WALL, Vector2.ZERO, Vector2(1280, 720))
	if backdrop.get_child_count() > 1 and backdrop.get_child(backdrop.get_child_count() - 1) is TextureRect:
		wall = backdrop.get_child(backdrop.get_child_count() - 1)
	for i in 6:   # six player cards; empty ones show the lion crest (MENU_REFERENCE "Shared frame")
		_tex(CARD, Vector2(CARD_X, CARD_Y0 + CARD_PITCH * i), CARD_SIZE, Rect2(0, 0, 336, 144))
		if backdrop.get_child_count() > 0 and backdrop.get_child(backdrop.get_child_count() - 1) is TextureRect:
			static_cards.append(backdrop.get_child(backdrop.get_child_count() - 1))
	if SoloCard.shown:   # the player's card in the first slot, on every page above the solo lobby
		solo_card = SoloCard.new()
		solo_card.position = Vector2(CARD_X, CARD_Y0)
		backdrop.add_child(solo_card)
		if not static_cards.is_empty():
			static_cards.pop_front().queue_free()
	if ResourceLoader.exists("res://assets/ui/fonts/mlscv.fnt"):
		font = load("res://assets/ui/fonts/mlscv.fnt")
	default_idx = DefaultPages.next_pair(_previous_frame_pair(), randi(), randi())
	_page(PAGE_PIC_FILE % DefaultPages.name_of(0, default_idx[0]), PAGE_L)
	_page(PAGE_PIC_FILE % DefaultPages.name_of(1, default_idx[1]), PAGE_R)
	hint_label.add_theme_color_override("font_color", Color.WHITE)
	hint_label.add_theme_color_override("font_outline_color", Color.BLACK)
	hint_label.add_theme_constant_override("outline_size", 1)
	hint_label.add_theme_font_size_override("font_size", 38)
	if font:
		hint_label.add_theme_font_override("font", font)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hint_label.scale = HINT_SCALE
	root.add_child(hint_label)
	hint_label.minimum_size_changed.connect(layout_hint)   # a new text may change the line count
	layout_hint()
	buttons.draw.connect(_draw_buttons)
	ButtonPrompts.bind_redraw(buttons)
	root.add_child(buttons)
	list.position = Vector2(798, 99)
	list.size = Vector2(420, 520)
	list.font = font
	list.moved.connect(_on_moved)
	list.cancelled.connect(func(): back.emit())
	root.add_child(list)
	book.base_tex = vp.get_texture()
	add_child(book)
	_open_book()
	tree_exiting.connect(_leave_book)

# the book owns the input of its page: the page's widgets live in the sub viewport, so key / pad events are pushed into it (unhandled ones fall through to the frame)
func _input(e: InputEvent) -> void:
	if e is InputEventMouse:
		return
	if has_popup():   # the flat popup above the book takes the input (its list listens in the main viewport); the page gets none
		return
	vp.push_input(e, false)
	# push_input can run a handler that closes this frame (confirm / back -> go() / queue_free) within the call, after
	# which get_viewport() is null -- guard it, else "set_input_as_handled on a null value" floods. (V 2026-12-08)
	if vp.is_input_handled():
		var mv := get_viewport()
		if mv != null:
			mv.set_input_as_handled()

func has_popup() -> bool:
	for c in get_children():
		if (c is MenuPopup or (c is LobbyPopup and c.shown)) and not c.is_queued_for_deletion():
			return true
	return false

# the newest live frame (the page this one follows), null when the book was closed
func _newest_other() -> MenuFrame:
	for i in range(_stack.size() - 1, -1, -1):
		if is_instance_valid(_stack[i]) and _stack[i] != self:
			return _stack[i]
	return null

func _previous_frame_pair() -> Array:   # the book keeps the last pair (+0x51a / +0x51b); a fresh book starts at 0, ctor 0x82416d10
	var prev := _newest_other()
	return prev.default_idx if prev != null else [0, 0]

# ---- page change (factory 0x82417e48): link to the newest live frame (a stacked page stays, a replaced one is only queued for deletion)
func _open_book() -> void:
	var prev: MenuFrame = null
	for i in range(_stack.size() - 1, -1, -1):
		if is_instance_valid(_stack[i]):
			prev = _stack[i]
			break
	_stack = _stack.filter(func(f): return is_instance_valid(f))
	_stack.append(self)
	# A page REPLACEMENT (go(): the old frame is freed) links to and turns from the frame it replaces -- book.open then
	# reuses that frame's page leaves, which is safe because it is gone. An OVERLAY (_open: a frame added as a child of a
	# still-live frame -- compendiums, the Settings sub-page) must NOT: reusing the parent's leaves mutates them, blanking
	# the parent's page (right half) AND the overlay's own. Open fresh over the live parent instead. (V 2026-12-08)
	if prev == null or prev.is_ancestor_of(self):
		if prev != null:
			layer = prev.layer + 1   # an overlay draws on top of the live parent (same CanvasLayer order is unreliable)
		book.open(vp.get_texture(), null, turn_back)
		if prev == null:
			wall_fade(true)
		return
	prev._linked_from = true
	book.open(vp.get_texture(), prev.book.snapshot(prev._grab()), turn_back)

func _leave_book() -> void:
	_stack.erase(self)
	if _linked_from:
		return
	var below: MenuFrame = null
	for i in range(_stack.size() - 1, -1, -1):
		if is_instance_valid(_stack[i]):
			below = _stack[i]
			break
	if below == null:
		_close_book()
		return
	if below.is_queued_for_deletion():
		return
	below._linked_from = false
	below.book.open(below.vp.get_texture(), book.snapshot(_grab()), not leave_forward)

# An in-place page change (the exe makes a new page object linked to the old one, factory 0x82417e48): `begin_turn` takes the picture of the old content,
# the owner swaps the content, `end_turn` turns the book from the old picture to the new one (forward or backward).
func begin_turn() -> Dictionary:
	return book.snapshot(_grab())

func end_turn(snap: Dictionary, backward: bool) -> void:
	book.open(vp.get_texture(), snap, backward)

## A sub-page of the exe that is a mode of this frame: `swap` builds the new content, the book turns forward into a sub-page (next page param 0), backward out of it (param 1).
func turn_page(backward: bool, swap: Callable) -> void:
	var snap := begin_turn()
	swap.call()
	end_turn(snap, backward)

# picture of this page for a neighbour's turn (the live target is gone with the frame); null without a renderer
func _grab() -> Texture2D:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return null
	var img := vp.get_texture().get_image()
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)

# Wall / card texture (optionally a source region) on the root
func _tex(path: String, pos: Vector2, sz: Vector2, region := Rect2()) -> void:
	if not ResourceLoader.exists(path):
		return
	var t := TextureRect.new()
	var tex: Texture2D = load(path)
	if region.size != Vector2.ZERO:
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = region
		tex = at
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.position = pos
	t.size = sz
	backdrop.add_child(t)

# legend: [[letter, text], ...] drawn as coloured circles with the text beside them, bottom of the right page (Xenia: A OK, B Exit Game)
# layout: "" = row on the left page (default for every two-page screen),  "stack" = stacked on the right page (main menu only), "row_right" / "row_left" = side by side along the bottom of that page (Xenia lobby /
# chapter select); with three or more hints the default is a row on the left page so every hint fits on the book.
func set_buttons(l: Array, layout := "") -> void:
	legend = l
	legend_layout = layout if layout != "" else "row_left"
	buttons.queue_redraw()

func _draw_buttons() -> void:
	var f: Font = font if font else ThemeDB.fallback_font
	for i in legend.size():
		var c := Vector2(864, 622 + 33 * i)
		if legend_layout != "stack":
			var x0 := 416.0 if legend_layout == "row_left" else 883.0
			c = Vector2(x0 + 167.0 * (i % 3), 664 + 33 * (i / 3))
		if legend[i].size() > 2:   # [key, label, centre]: a screen with its own placement (Select Character: Y Next on the right page)
			c = legend[i][2]
		if legend_glyphs:
			ButtonPrompts.draw_glyph(buttons, ButtonPrompts.MENU_ACTION.get(legend[i][0], &""), Rect2(c + Vector2(-12, -14.67), Vector2(32, 32)))
		buttons.draw_string(f, c + Vector2(24, 10), legend[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, legend_size, Color(0.1, 0.07, 0.05))

func _page(path: String, pos: Vector2) -> void:
	if not ResourceLoader.exists(path):
		return
	var t := TextureRect.new()
	t.texture = load(path)
	t.position = pos
	t.scale = Vector2(PAGE_SCALE, PAGE_SCALE)
	root.add_child(t)

# rows: [{text, enabled, hint, value}]. The top-bar hint follows the cursor row's `hint`.
func set_rows(rows: Array) -> void:
	list.set_rows(rows)
	_on_moved(list.index)

# page pictures of a page (book +0x78 / +0x7c; docs/menus/shared-widgets.md section 6): left at (464, 144), right at (1168, 144) 1080p, own size x 2/3, below the page's widgets
const PIC_L := Vector2(309.33, 96.0)
const PIC_R := Vector2(778.67, 96.0)
const PAGE_PIC_FILE := "res://assets/ui/menu/%s.png"
var pic_l: TextureRect = null
var pic_r: TextureRect = null

func set_page_pictures(left_name: String, right_name: String, right_at := PIC_R) -> void:
	for k in 2:
		var n := left_name if k == 0 else right_name
		var t: TextureRect = pic_l if k == 0 else pic_r
		if t != null:
			t.queue_free()
			t = null
		if n != "" and ResourceLoader.exists(PAGE_PIC_FILE % n):
			t = TextureRect.new()
			t.texture = load(PAGE_PIC_FILE % n)
			t.position = PIC_L if k == 0 else right_at
			t.scale = Vector2(2.0 / 3.0, 2.0 / 3.0)
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(t)
			root.move_child(t, list.get_index())
		if k == 0:
			pic_l = t
		else:
			pic_r = t

static func wall_alpha(state: int, t: float) -> float:   # 0..1 of the exe's 0..255; t = the state's time
	var tau := t if state == 4 else (WALL_FADE if state == 5 else WALL_FADE - t)
	return clampf(4.0 * tau, 0.0, 1.0)

# pages' anchor (720p), scale and alpha at time t of the close
static func close_pose(t: float) -> Array:
	var f := clampf(4.0 * t, 0.0, 1.0)
	return [CLOSE_FROM.lerp(CLOSE_TO, f), 1.0 + CLOSE_GROW * f, 1.0 - f]

# the last page leaves: the book closes over whatever is below (the stage, the title) with the page's last picture
func _close_book() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var fx := BookClose.new()
	fx.layer = layer
	fx.wall_tex = wall.texture if wall != null else null
	fx.page_tex = _grab()
	GameView.host(tree).add_child.call_deferred(fx)

class BookClose extends CanvasLayer:
	var t := 0.0
	var wall_tex: Texture2D = null
	var page_tex: Texture2D = null
	var wall_rect := TextureRect.new()
	var pages := Node2D.new()
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _ready() -> void:
		add_child(wall_rect)   # always in the tree (_pose sets its alpha; without a wall texture it would be an orphan)
		if wall_tex != null:
			wall_rect.texture = wall_tex
			wall_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			wall_rect.size = Vector2(1280, 720)
			wall_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if page_tex != null:
			var s := Sprite2D.new()
			s.texture = page_tex
			s.centered = false
			s.position = -MenuFrame.CLOSE_FROM
			pages.add_child(s)
		add_child(pages)
		_pose()
	func _pose() -> void:
		var p := MenuFrame.close_pose(t)
		pages.position = p[0]
		pages.scale = Vector2.ONE * p[1]
		pages.modulate.a = p[2]
		wall_rect.modulate.a = MenuFrame.wall_alpha(6, t)
	func _process(dt: float) -> void:
		t += dt
		if t >= MenuFrame.WALL_FADE:
			queue_free()
			return
		_pose()

# fade the wall in (opening) or out (closing) over 0.25 s
func wall_fade(opening: bool) -> void:
	if wall == null:
		return
	if _wall_tween != null:
		_wall_tween.kill()
	wall.modulate.a = wall_alpha(4 if opening else 6, 0.0)
	_wall_tween = create_tween()
	_wall_tween.tween_property(wall, "modulate:a", 1.0 if opening else 0.0, WALL_FADE)

## Keep the last baseline fixed as the label scales. The font has four pixels below it.
func layout_hint() -> void:
	_hint_seen = hint_label.text
	var lines := hint_label.text.count("\n") + 1
	var h := 48.0 + HINT_PITCH * (lines - 1)
	var f: Font = hint_label.get_theme_font("font")
	hint_label.add_theme_constant_override("line_spacing", int(round(HINT_PITCH - f.get_height(38))))
	hint_label.size = Vector2(1280, h)
	var baseline := h - f.get_descent(38)
	hint_label.pivot_offset = Vector2(640, baseline)
	hint_label.position = Vector2(0, HINT_BASELINE[1 if lines > 1 else 0] - baseline)

func _on_moved(i: int) -> void:
	hint_label.text = str(list.rows[i].get("hint", "")) if i < list.rows.size() else ""
