# Phrase wheel (Back button; class vtable 0x821f44e0, update 0x825ad908, input 0x825ad218, send / close 0x825ad338, draw 0x825acb70,
# receiver 0x82461410; docs/menus/pause.md). Nine phrases on cards: the index each frame is the HELD direction (4 + up -3 / down +3 +
# left -1 / right +1, up over down, left over right), A sends the current index (event 0x113: bubble + voice), B or the phrase button
# closes at once. No menu sounds except the open one (SE kind 7). Opening sets the player's menu mode to max(mode, 1) and saves the old
# one, which both send and close restore at once. After a send the corners flicker 15 ticks (anims 1 / 3), then the wheel is gone.
# Open scale s = 1 - (1 - min(2 t, 1))^2 over 0.5 s moves the panel, corners and cards (CONFIRMED 2026-11-22). Layout = exe 1080p x 2/3.
class_name PhraseWheel extends CanvasLayer
signal chosen(index: int)
signal closed
const TEXTS := ["Hello", "Thanks", "Oops", "Good work", "Got it", "Sorry", "All yours", "Here", "Good-bye"]   # text ids 0xc00ab 0xc00a4 0xc00a8 0xc00aa 0xc00ac 0xc00a6 0xc00a9 0xc00a5 0xc00a7
const VOICE_IDS := [0x64, 0x65, 0x67, 0x68, 0x6a, 0x66, 0x63, 0x62, 0x69]   # id 0x61 + n = Soma cue VX_SOM_CHAT_nn (dllSoma 0x83092b48)
const START_INDEX := 4
const OPEN_TIME := 0.5
const FLICKER_TIME := 15.0 / 60.0   # corner anims 1 / 3 (15 ticks)
const K := 2.0 / 3.0
const CARD_P := [Vector2(-568, -184), Vector2(-184, -248), Vector2(200, -184), Vector2(-632, -40), Vector2(-184, -40), Vector2(264, -40),
	Vector2(-568, 104), Vector2(-184, 168), Vector2(200, 104)]   # exe 1080p card offsets
const CARD_SIZE := Vector2(224.0, 53.33)
const PANEL_X0 := 197.33
const PANEL_X1 := 1082.67
const PANEL_HALF := 176.0            # 264 x 2/3
const PANEL_COLOR := Color(0, 0, 0, 192.0 / 255.0)
const ORNAMENT_POS := Vector2(442.67, 248.0)
const ORNAMENT_SIZE := Vector2(373.33, 234.67)   # teikei_card1.dds 560 x 352 x 2/3
const TEXT_PX := 38.0 * 1.2 * K      # 30.4
const RED_OFFSET := Vector2(-0.67, -0.67)
# direction pointer cells of teikei_karsol.dds (u, v, w, h) and their 1080p positions (t + (296, 276)); none for index 4
const POINTER_CELL := {0: Rect2(0, 0, 96, 96), 1: Rect2(224, 0, 96, 96), 2: Rect2(112, 0, 112, 96), 3: Rect2(0, 96, 112, 92),
	5: Rect2(112, 96, 112, 92), 6: Rect2(0, 192, 112, 84), 7: Rect2(224, 96, 96, 96), 8: Rect2(112, 192, 112, 84)}
const POINTER_T := {0: Vector2(448, 128), 1: Vector2(600, 108), 2: Vector2(744, 124), 3: Vector2(368, 208), 5: Vector2(824, 204),
	6: Vector2(432, 320), 7: Vector2(592, 320), 8: Vector2(760, 316)}
const CARD_TEX := "res://assets/ui/menu/teikei_card0.png"
const POINTER_TEX := "res://assets/ui/menu/teikei_karsol.png"   # the 8 bright arrows (cells below fit its 320 x 272)
const ORNAMENT_TEX := "res://assets/ui/menu/teikei_card1.png"   # the faint ring of 8 arrows, centred on the wheel
var index := START_INDEX
var t := 0.0                 # open clock (+0x40), capped at OPEN_TIME
var saved_mode := 0
var sent := false            # a phrase was sent: the corners flicker, then the wheel goes
var _flicker := 0.0
var font: Font = null
var canvas := Control.new()
var corner_ul: AnimatedSprite2D = null
var corner_dr: AnimatedSprite2D = null
var _card: Texture2D = null
var _pointer: Texture2D = null
var _ornament: Texture2D = null

static func voice_cue(i: int) -> String:
	return "VX_SOM_CHAT_%02d" % (VOICE_IDS[i] - 0x61)

# the wheel index of a held direction (0x825ad218): up over down, left over right
static func index_for(up: bool, down: bool, left: bool, right: bool) -> int:
	var i := START_INDEX
	if up:
		i -= 3
	elif down:
		i += 3
	if left:
		i -= 1
	elif right:
		i += 1
	return i

static func open_scale(clock: float) -> float:
	var u := 1.0 - minf(2.0 * clock, 1.0)
	return 1.0 - u * u

# card i top-left (720p) at open scale s
static func card_pos(i: int, s: float) -> Vector2:
	var pp: Vector2 = CARD_P[i]
	return Vector2(((pp.x + 184.0) * s + 776.0) * K, ((pp.y + 40.0) * s + 500.0) * K)

func _ready() -> void:
	layer = 28
	for pair in [["_card", CARD_TEX], ["_pointer", POINTER_TEX], ["_ornament", ORNAMENT_TEX]]:
		if ResourceLoader.exists(pair[1]):
			set(pair[0], load(pair[1]))
	if ResourceLoader.exists("res://assets/ui/fonts/mlscv.fnt"):
		font = load("res://assets/ui/fonts/mlscv.fnt")
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	canvas.draw.connect(_draw_wheel)
	add_child(canvas)
	if FileAccess.file_exists(PauseMenu.MENU_DIR + "/object.json"):
		corner_ul = PauseMenu.menu_sprite("a000")
		corner_dr = PauseMenu.menu_sprite("a002")
		add_child(corner_ul)
		add_child(corner_dr)
	saved_mode = GameInput.menu_mode
	GameInput.menu_mode = maxi(GameInput.menu_mode, 1)
	MenuList.sfx(MenuList.SE_POPUP)
	_apply()

func _process(dt: float) -> void:
	advance(dt, Input.is_action_pressed("menu_up"), Input.is_action_pressed("menu_down"), Input.is_action_pressed("menu_left"), Input.is_action_pressed("menu_right"))

# one frame: clock, held direction -> index (not after a send), flicker countdown
func advance(dt: float, up := false, down := false, left := false, right := false) -> void:
	if sent:
		_flicker -= dt
		if _flicker <= 0.0:
			queue_free()
			return
	else:
		index = index_for(up, down, left, right)
		t = minf(t + dt, OPEN_TIME)   # the clock stops at a send (0x825ad908: dt added only while +0x4d == 0; PS3-pause-3)
	_apply()

func scale_now() -> float:
	return open_scale(t)

func _apply() -> void:
	var s := scale_now()
	if corner_ul != null:
		corner_ul.position = Vector2(PANEL_X0, 360.0 - PANEL_HALF * s)
		corner_dr.position = Vector2(PANEL_X1, 360.0 + PANEL_HALF * s)
		corner_ul.modulate.a = s
		corner_dr.modulate.a = s
	canvas.queue_redraw()

func _restore_mode() -> void:
	GameInput.menu_mode = saved_mode

# A: send the current index (net message 0x11 / event 0x113), mode restored at once, corners flicker 15 ticks, then it closes
func send() -> void:
	if sent:
		return
	sent = true
	_flicker = FLICKER_TIME
	_restore_mode()
	if corner_ul != null:
		corner_ul.play("a001")
		corner_dr.play("a003")
	chosen.emit(index)

# B or the phrase button: closes at once, nothing sent, no sound
func close() -> void:
	if sent:
		return
	_restore_mode()
	closed.emit()
	queue_free()

func handle(action: String) -> void:
	if sent:
		return
	match action:
		"menu_ok": send()
		"menu_cancel": close()

func _unhandled_input(e: InputEvent) -> void:
	if sent:
		return
	var a := MenuInput.action_of(e)
	if a == "" and e.is_action_pressed("phrases"):   # the phrase button again closes it
		a = "menu_cancel"
	if a != "":
		handle(a)
		get_viewport().set_input_as_handled()

# The ornament and the pointer are drawn only once the wheel is fully open (task vt+0x10 0x825ada20: clock >= 0.5 s), at once, no fade (MN-pause-6)
func shows_ornament() -> bool:
	return t >= OPEN_TIME - 1e-6

func _draw_wheel() -> void:
	var s := scale_now()
	canvas.draw_rect(Rect2(Vector2(PANEL_X0, 360.0 - PANEL_HALF * s), Vector2(PANEL_X1 - PANEL_X0, 2.0 * PANEL_HALF * s)), PANEL_COLOR)
	var f: Font = font if font else ThemeDB.fallback_font
	var sc := Vector2(TEXT_PX / 38.0, TEXT_PX / 38.0)
	for i in TEXTS.size():
		var cp := card_pos(i, s)
		if _card != null:
			canvas.draw_texture_rect(_card, Rect2(cp, CARD_SIZE), false)
		var at := Vector2(cp.x + 109.33, cp.y + 32.0)   # centred on card x + 164 x 2/3, text bottom at card y + 48 x 2/3
		MenuList.draw_text(canvas, f, at, TEXTS[i], 38, Color.BLACK, sc, 0.0, true)
		if i == index:
			MenuList.draw_text(canvas, f, at + RED_OFFSET, TEXTS[i], 38, Color(1, 0, 0), sc, 0.0, true)
	if shows_ornament():
		_draw_ornament()

func _draw_ornament() -> void:
	if _ornament != null:
		canvas.draw_texture_rect(_ornament, Rect2(ORNAMENT_POS, ORNAMENT_SIZE), false)
	if _pointer != null and POINTER_CELL.has(index):
		var cell: Rect2 = POINTER_CELL[index]
		var tp: Vector2 = (POINTER_T[index] + Vector2(296, 276)) * K
		canvas.draw_texture_rect_region(_pointer, Rect2(tp, cell.size * K), cell)
