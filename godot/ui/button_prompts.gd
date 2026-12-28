# `ButtonPrompts` (docs/roadmap/M3/15-Button-Prompts.md, docs/menus/shared-widgets.md "Button prompts"): the one owner of every on-screen button glyph.
# A static class, not an Autoload: headless `--script` tests compile a script before autoloads exist ("Identifier not found"), so the service lives behind a class_name;
# the signal sits on `ButtonPrompts.bus` (`ButtonPrompts.bus.layout_changed`).
# A screen asks for the glyph of an input ACTION ("menu_ok", "menu_x", ...); the action is resolved to a pad button through the live InputMap (a remap follows),
# the pad button to a ranktex_0 cell (CELL) or a convsym character (FONT) through the table of the current layout. XBOX uses the original art; PLAYSTATION /
# NINTENDO / KEYBOARD use our own generated glyphs (`PromptArt`, DECISIONS.md: not in the game files). The layout is AUTO (follows the last device used,
# `note_event`) or a manual override (`set_override`, saved in user://button_prompts.cfg). Screens redraw on `layout_changed` (bind_redraw).
class_name ButtonPrompts

class Bus extends RefCounted:
	signal layout_changed

static var bus := Bus.new()
enum Layout { XBOX, PLAYSTATION, KEYBOARD, NINTENDO }
enum Style { CELL, FONT }
const RANKTEX := "res://assets/ui/menu/ranktex_0.png"
const CONVSYM := "res://assets/ui/fonts/convsym.fnt"
# ranktex_0 cells (48 x 48, row v 32): A, B, X, Y; LB / RB in the top row (80 x 32). LT / RT / Back have no cell (only the convsym font has them).
const XBOX_CELLS := {"A": Rect2(0, 32, 48, 48), "B": Rect2(48, 32, 48, 48), "X": Rect2(96, 32, 48, 48), "Y": Rect2(144, 32, 48, 48),
	"LB": Rect2(0, 0, 80, 32), "RB": Rect2(80, 0, 80, 32)}   # LB / RB: the exe's source rects (0x828fbc98 / 0x828fbca8, CONFIRMED)
# convsym character per pad button (the exe button code 0 A, 1 B, 2 X, 3 Y, 4 LB, 5 RB, 6 LT, 7 RT, 8 Back)
const XBOX_CHARS := {"A": "A", "B": "B", "X": "X", "Y": "Y", "LB": "_", "RB": "`", "LT": "]", "RT": "^", "Back": "<"}
const BUTTON_CODES := ["A", "B", "X", "Y", "LB", "RB", "LT", "RT", "Back"]
# default pad button of the menu actions, used only while the action is not in the InputMap at all (a screen built before MenuInput.setup, a test)
const DEFAULT_BUTTON := {"menu_ok": "A", "menu_cancel": "B", "menu_x": "X", "menu_y": "Y", "menu_lb": "LB", "menu_rb": "RB", "menu_lt": "LT", "menu_rt": "RT"}
# legend letter of the menu screens -> its menu action
const MENU_ACTION := {"A": &"menu_ok", "B": &"menu_cancel", "X": &"menu_x", "Y": &"menu_y", "LB": &"menu_lb", "RB": &"menu_rb", "LT": &"menu_lt", "RT": &"menu_rt"}
const JOY_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start"}

const AUTO := -1   # override value: follow the last device used
const OVERRIDE_NAMES := {AUTO: "Auto", Layout.XBOX: "Xbox", Layout.PLAYSTATION: "PlayStation", Layout.NINTENDO: "Nintendo", Layout.KEYBOARD: "Keyboard"}
const SETTINGS_PATH := "user://button_prompts.cfg"   # ours (not the exe save): the manual override
const SONY_VENDOR := 0x054C
const NINTENDO_VENDOR := 0x057E
const SONY_NAMES := ["playstation", "dualsense", "dualshock", "ps4", "ps5"]
const NINTENDO_NAMES := ["nintendo", "switch", "pro controller", "joy-con"]
# default key of the menu actions while the action is not in the InputMap (tests)
const DEFAULT_KEY := {"menu_ok": "ENTER", "menu_cancel": "ESC", "menu_x": "C", "menu_y": "V", "menu_lb": "Q", "menu_rb": "E", "menu_lt": "PGUP", "menu_rt": "PGDN"}
const KEY_ABBREV := {"ESCAPE": "ESC", "BACKSPACE": "BKSP", "PAGE UP": "PGUP", "PAGE DOWN": "PGDN", "KP ENTER": "ENTER", "APOSTROPHE": "'", "BRACKETLEFT": "[", "BRACKETRIGHT": "]",
	"BACKSLASH": "\\", "QUOTELEFT": "`", "SEMICOLON": ";", "COMMA": ",", "PERIOD": ".", "SLASH": "/", "EQUAL": "=", "MINUS": "-", "INSERT": "INS", "DELETE": "DEL", "CAPSLOCK": "CAPS",
	"LEFT": "<", "RIGHT": ">", "UP": "^", "DOWN": "v", "CONTROL": "CTRL"}
const PUA := 0xE000   # command strings of non-Xbox layouts carry button code c as the private-use character PUA + c (draw_font_text draws the glyph)

static var layout: int = Layout.XBOX   # the effective layout
static var override := AUTO            # manual setting (AUTO or a Layout)
static var auto_layout: int = Layout.XBOX   # follows the last device used
static var settings_path := SETTINGS_PATH
static var pad_info_fn := Callable()   # tests: (device) -> {vendor: int, name: String}
static var _tex: Texture2D = null
static var _font: Font = null
static var _gen := {}                  # generated glyph textures by spec key

static func set_layout(l: int) -> void:
	if l == layout:
		return
	layout = l
	bus.layout_changed.emit()

static func _recompute() -> void:
	set_layout(override if override != AUTO else auto_layout)

# manual setting (Help & Options will show it: Auto / Xbox / PlayStation / Nintendo / Keyboard); saved at once
static func set_override(o: int) -> void:
	override = o if OVERRIDE_NAMES.has(o) else AUTO
	_save_settings()
	_recompute()

static func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(settings_path) == OK:
		var o := int(c.get_value("prompts", "layout", AUTO))
		override = o if OVERRIDE_NAMES.has(o) else AUTO
	_recompute()

static func _save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("prompts", "layout", override)
	c.save(settings_path)   # best effort

# layout of a pad from its USB vendor id and name (anything unknown = XBOX)
static func layout_for_pad_info(vendor: int, pad_name: String) -> int:
	var n := pad_name.to_lower()
	if vendor == SONY_VENDOR or SONY_NAMES.any(func(k): return n.contains(k)):
		return Layout.PLAYSTATION
	if vendor == NINTENDO_VENDOR or NINTENDO_NAMES.any(func(k): return n.contains(k)):
		return Layout.NINTENDO
	return Layout.XBOX

static func pad_layout(device: int) -> int:
	if pad_info_fn.is_valid():
		var d: Dictionary = pad_info_fn.call(device)
		return layout_for_pad_info(int(d.get("vendor", 0)), String(d.get("name", "")))
	var info := Input.get_joy_info(device)
	var v := str(info.get("vendor_id", "0"))
	var vendor := v.hex_to_int() if v.begins_with("0x") else v.to_int()
	if vendor == 0:   # web pads: the vendor sits in the guid <OS><vendor><product> (WebPadFallback)
		vendor = WebPadFallback.vendor_from_guid(Input.get_joy_guid(device))
	return layout_for_pad_info(vendor, Input.get_joy_name(device))

# every input event passes here (the Watcher node): a key press -> KEYBOARD, pad input (stick noise below the dead zone ignored) -> by the pad
static func note_event(e: InputEvent) -> void:
	var l := -1
	if e is InputEventKey and e.pressed and not e.echo:
		l = Layout.KEYBOARD
	elif e is InputEventJoypadButton and e.pressed:
		l = pad_layout(e.device)
	elif e is InputEventJoypadMotion and absf(e.axis_value) > GameInput.LSTICK_DZ:
		l = pad_layout(e.device)
	if l >= 0 and l != auto_layout:
		auto_layout = l
		_recompute()

# the node that feeds note_event (added once by SceneFlow)
class Watcher extends Node:
	func _input(e: InputEvent) -> void:
		ButtonPrompts.note_event(e)

# pad button name ("A", "B", "X", "Y", "LB", "RB", "LT", "RT", "Back", "Start") the action is bound to, "" when none
static func button_of(action: StringName) -> String:
	if not InputMap.has_action(action):
		return DEFAULT_BUTTON.get(String(action), "")
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and JOY_NAMES.has(e.button_index):
			return JOY_NAMES[e.button_index]
		if e is InputEventJoypadMotion and e.axis == JOY_AXIS_TRIGGER_LEFT:
			return "LT"
		if e is InputEventJoypadMotion and e.axis == JOY_AXIS_TRIGGER_RIGHT:
			return "RT"
	return ""

# name drawn on the keycap of a key event ("ENTER", "Z", "<" for the left arrow ...)
static func key_name(e: InputEventKey) -> String:
	var kc: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	var lab: int = DisplayServer.keyboard_get_label_from_physical(kc) if (e.physical_keycode != 0 and DisplayServer.get_name() != "headless" and not OS.has_feature("web")) else kc   # web: not supported by its display server (console error per call)
	var n := OS.get_keycode_string(lab if lab != 0 else kc).to_upper()
	return String(KEY_ABBREV.get(n, n))

# keycap label of the first keyboard event of an action ("" when none)
static func key_of(action: StringName) -> String:
	if not InputMap.has_action(action):
		return DEFAULT_KEY.get(String(action), "")
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return key_name(e)
	return ""

# keycap label for a pad button name: the key of the first game / menu action bound to that pad button (martial arts commands, text swap)
static func key_of_button(button: String) -> String:
	var acts: Array = GameInput.PLAYER_ACTIONS + [&"pause", &"phrases"] + MenuInput.ACTIONS
	for a in acts:
		if InputMap.has_action(a) and button_of(a) == button:
			var k := key_of(a)
			if k != "":
				return k
	return ""

static func _cells() -> Dictionary:
	return XBOX_CELLS

static func _chars() -> Dictionary:
	return XBOX_CHARS

static func _ranktex() -> Texture2D:
	if _tex == null and ResourceLoader.exists(RANKTEX):
		_tex = load(RANKTEX)
	return _tex

static func convsym() -> Font:
	if _font == null and ResourceLoader.exists(CONVSYM):
		_font = load(CONVSYM)
	return _font

# spec of our own art for a pad button in the PLAYSTATION / NINTENDO layout ({} = none)
static func _spec(l: int, button: String) -> Dictionary:
	if l == Layout.PLAYSTATION:
		match button:
			"A": return {"kind": "circle", "sym": "cross", "color": Color(0.25, 0.45, 0.9)}
			"B": return {"kind": "circle", "sym": "circle", "color": Color(0.85, 0.25, 0.25)}
			"X": return {"kind": "circle", "sym": "square", "color": Color(0.8, 0.4, 0.7)}
			"Y": return {"kind": "circle", "sym": "triangle", "color": Color(0.2, 0.65, 0.4)}
			"LB": return {"kind": "pill", "label": "L1"}
			"RB": return {"kind": "pill", "label": "R1"}
			"LT": return {"kind": "pill", "label": "L2"}
			"RT": return {"kind": "pill", "label": "R2"}
			"Start": return {"kind": "pill", "label": "OPTIONS"}
			"Back": return {"kind": "pill", "label": "CREATE"}
	elif l == Layout.NINTENDO:
		var grey := Color(0.3, 0.3, 0.34)
		match button:   # labelled by physical position: Godot's A is the bottom button, which Nintendo labels B
			"A": return {"kind": "circle", "label": "B", "color": grey}
			"B": return {"kind": "circle", "label": "A", "color": grey}
			"X": return {"kind": "circle", "label": "Y", "color": grey}
			"Y": return {"kind": "circle", "label": "X", "color": grey}
			"LB": return {"kind": "pill", "label": "L"}
			"RB": return {"kind": "pill", "label": "R"}
			"LT": return {"kind": "pill", "label": "ZL"}
			"RT": return {"kind": "pill", "label": "ZR"}
			"Start": return {"kind": "circle", "label": "+", "color": grey}
			"Back": return {"kind": "circle", "label": "-", "color": grey}
	return {}

# the label of a pad button in a layout, for text ("OPTIONS", "R2", "ZL", "B", "Cross" ...); "" when none
static func label_of(l: int, button: String) -> String:
	var sp := _spec(l, button)
	if sp.is_empty():
		return ""
	return String(sp.get("label", {"cross": "Cross", "circle": "Circle", "square": "Square", "triangle": "Triangle"}.get(sp.get("sym", ""), "")))

static func _texture_of(spec: Dictionary, white: bool) -> Dictionary:
	var key := "%s|%s|%s|%s|%s" % [spec.get("kind", ""), spec.get("sym", ""), spec.get("label", ""), spec.get("color", ""), white]
	if not _gen.has(key):
		var img := PromptArt.render(spec, white)
		_gen[key] = ImageTexture.create_from_image(img) if img != null else null
	var t: Texture2D = _gen[key]
	return {"texture": t, "region": Rect2(Vector2.ZERO, t.get_size()) if t != null else Rect2(), "font": null, "char": ""}

# {texture, region, font, char} of a pad button; empty texture / char when the layout has none for it. `key` = keycap label (KEYBOARD)
static func glyph_for_button(button: String, style: int = Style.CELL, key := "") -> Dictionary:
	if layout == Layout.XBOX:
		if style == Style.FONT:
			return {"texture": null, "region": Rect2(), "font": convsym(), "char": _chars().get(button, "")}
		var r: Rect2 = _cells().get(button, Rect2())
		return {"texture": _ranktex() if r.size != Vector2.ZERO else null, "region": r, "font": null, "char": ""}
	var spec := {}
	if layout == Layout.KEYBOARD:
		var k := key if key != "" else key_of_button(button)
		if k != "":
			spec = {"kind": "key", "label": k}
	else:
		spec = _spec(layout, button)
	if spec.is_empty():
		return {"texture": null, "region": Rect2(), "font": null, "char": ""}
	return _texture_of(spec, style == Style.FONT)

static func glyph(action: StringName, style: int = Style.CELL) -> Dictionary:
	if layout == Layout.KEYBOARD:
		var k := key_of(action)
		return glyph_for_button(button_of(action), style, k) if k != "" else {"texture": null, "region": Rect2(), "font": null, "char": ""}
	return glyph_for_button(button_of(action), style)

# convsym string for an action ("" when it has none; non-Xbox layouts have no font character, use glyph())
static func glyph_char(action: StringName) -> String:
	return String(glyph(action, Style.FONT).char)

# convsym character of an exe button code (0 A .. 8 Back, the save's button map); " " when the code is out of range.
# Non-Xbox layouts: the private-use character PUA + code when the layout has a glyph for it (draw_font_text), else " ".
static func code_char(code: int) -> String:
	if code < 0 or code >= BUTTON_CODES.size():
		return " "
	if layout != Layout.XBOX:
		return String.chr(PUA + code) if glyph_for_button(BUTTON_CODES[code], Style.FONT).texture != null else " "
	return String(_chars().get(BUTTON_CODES[code], " "))

# draw the CELL glyph of `action` into `rect` on `canvas` (returns false when there is nothing to draw). The rect is the 48 px cell size: a wider cell
# (LB / RB, labels, keycaps) keeps the rect's scale (rect.x / 48) and is centred in it - but a keycap wider than the rect ends where the rect ends (ENTER lay over the O of "OK" that
# follows it, 2026-12-28), unless `centred`.
static func draw_glyph(canvas: CanvasItem, action: StringName, rect: Rect2, tint := Color.WHITE, centred := false) -> bool:
	var g := glyph(action)
	if g.texture == null:
		return false
	var k := rect.size.x / 48.0
	var sz: Vector2 = g.region.size * k
	canvas.draw_texture_rect_region(g.texture, Rect2(glyph_corner(rect, sz, centred), sz), g.region, tint)
	return true

static func glyph_corner(rect: Rect2, sz: Vector2, centred := false) -> Vector2:
	var at := rect.position + (rect.size - sz) * 0.5
	if layout == Layout.KEYBOARD and sz.x > rect.size.x and not centred:
		at.x = rect.end.x - sz.x
	return at

# like MenuList.draw_text for a convsym string, with the private-use characters of code_char drawn as glyph textures
static func draw_font_text(c: CanvasItem, f: Font, at: Vector2, txt: String, px: int, col: Color, scale := Vector2.ONE, track := 0.0) -> void:
	c.draw_set_transform(at, 0.0, scale)
	var x := 0.0
	var adv := f.get_string_size("A", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	for k in txt.length():
		var code := txt.unicode_at(k) - PUA
		if code >= 0 and code < BUTTON_CODES.size():
			var g := glyph_for_button(BUTTON_CODES[code], Style.FONT)
			if g.texture != null:
				var h := f.get_ascent(px) * 1.25
				var w: float = h * g.region.size.x / g.region.size.y
				c.draw_texture_rect_region(g.texture, Rect2(Vector2(x, -h * 0.92), Vector2(w, h)), g.region, col)
				x += maxf(adv, w) + track / scale.x
			continue
		c.draw_string(f, Vector2(x, 0), txt[k], HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
		x += f.get_string_size(txt[k], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + track / scale.x
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# make `canvas` redraw whenever the layout changes (the connection dies with the canvas)
static func bind_redraw(canvas: CanvasItem) -> void:
	if not bus.layout_changed.is_connected(canvas.queue_redraw):
		bus.layout_changed.connect(canvas.queue_redraw)

# ---- text swap (English button words in the game text) ----------------------------------------------------------------
const SWAP_PATTERN := "\\b(START|RT|LT|LB|RB)\\b|\\bD-pad\\b|^[ABXY](?=:)"
const WORD_BUTTON := {"START": "Start", "RT": "RT", "LT": "LT", "LB": "LB", "RB": "RB", "A": "A", "B": "B", "X": "X", "Y": "Y"}
# keyboard: the game action a button word stands for (RT = contextual action, LT = item, LB = back-dash, RB = guardian)
const WORD_ACTION := {"START": &"pause", "RT": &"interact", "LT": &"item", "LB": &"backdash", "RB": &"guardian", "A": &"menu_ok", "B": &"menu_cancel", "X": &"menu_x", "Y": &"menu_y"}
static var _swap_re: RegEx = null

# the button words of a game text for the current layout (XBOX: unchanged)
static func swap_text(s: String) -> String:
	if layout == Layout.XBOX or s == "":
		return s
	if _swap_re == null:
		_swap_re = RegEx.new()
		_swap_re.compile(SWAP_PATTERN)
	var ms := _swap_re.search_all(s)
	for i in range(ms.size() - 1, -1, -1):
		var r := _swap_word(ms[i].get_string())
		if r != "":
			s = s.substr(0, ms[i].get_start()) + r + s.substr(ms[i].get_end())
	return s

static func _swap_word(w: String) -> String:
	if w == "D-pad":
		return "arrow keys" if layout == Layout.KEYBOARD else ""
	if layout == Layout.KEYBOARD:
		return key_of(WORD_ACTION.get(w, &""))
	return label_of(layout, String(WORD_BUTTON.get(w, "")))

# ---- Help & Options controller picture ---------------------------------------------------------------------------------
const CONTROLLER_PICTURES := {Layout.XBOX: "res://assets/ui/menu/controller.png"}   # only the Xbox picture exists; other layouts fall back to it (no new pictures drawn)

static func controller_picture() -> Texture2D:
	var path: String = CONTROLLER_PICTURES.get(layout, CONTROLLER_PICTURES[Layout.XBOX])
	return load(path) if ResourceLoader.exists(path) else null
