# Notice box ("Loading...", also "Saving..." for the save popups batch): the title scene's box class (docs/menus/title-flow.md "Layout",
# 0x824802f8). Centre (640, 360) on 720p; size = max(text width + 64, 760) x max(text height + 160, 284) at 1080p with the text measured
# at scale 1.5 (x 2/3 here), the height grows from the centre line with p (+0x98) at 12 / s (1/12 s) and shrinks at 12 / s. Panel black
# alpha 192, corners = p_ui_menu0 anim 0 (top-left) / 2 (bottom-right); with `corner_bats` (the title box) also the two `ui_guid00` anim 0
# `boss_bat` sprites at the same points (0x824815a0, not faded by p). Text style 3 (mlscv), draw scale 1.5 x 2/3 = 38 px, centred, white
# (INFERRED), drawn in every non-closed state; the grow value p scales it vertically about the text top (540 - th / 2), x is not scaled
# (0x824816d0 listing: scale rows (1.5, p x 1.5, 1), translation = the text top-left). Sounds: open = SE 0xe0 SE_SYS_POPUP, close from fully open = SE 0xd8 SE_SYS_CANSEL.
class_name NoticeBox extends Control
signal closed
enum State { CLOSED, OPENING, OPEN, CLOSING }
const CENTER := Vector2(640.0, 360.0)
const MIN_SIZE := Vector2(506.67, 189.33)      # 760 x 284 at 1080p x 2/3
const RATE := 12.0
const MEASURE_SCALE := 1.5
const DRAW_PX := 38.0 * MEASURE_SCALE * 2.0 / 3.0   # 38: the text is drawn at the scale it is measured with (1.25 is the edge opacity, not a size)
const FONT := "res://assets/ui/fonts/mlscv.fnt"
var text := ""
var state := State.CLOSED
var p := 0.0
var font: Font = null
var corner_ul: AnimatedSprite2D = null
var corner_dr: AnimatedSprite2D = null
var corner_bats := false   # set before the box enters the tree
var bat_ul: AnimatedSprite2D = null
var bat_dr: AnimatedSprite2D = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if ResourceLoader.exists(FONT):
		font = load(FONT)
	if FileAccess.file_exists(PauseMenu.MENU_DIR + "/object.json"):
		corner_ul = PauseMenu.menu_sprite("a000")
		corner_dr = PauseMenu.menu_sprite("a002")
		add_child(corner_ul)
		bat_ul = _add_bat()   # each bat is drawn after the p_ui_menu0 corner of its point
		add_child(corner_dr)
		bat_dr = _add_bat()
	_apply()

func _add_bat() -> AnimatedSprite2D:
	if not corner_bats or not FileAccess.file_exists(SoloLobby.GUID_DIR + "/object.json"):
		return null
	var bat := PauseMenu.menu_sprite("a000", SoloLobby.GUID_DIR)
	add_child(bat)
	return bat

func box_size() -> Vector2:
	var f: Font = font if font else ThemeDB.fallback_font
	var tw := MenuList.text_width(f, text, 38) * MEASURE_SCALE
	var th := 38.0 * MEASURE_SCALE
	return Vector2(maxf(tw + 64.0, 760.0), maxf(th + 160.0, 284.0)) * (2.0 / 3.0)

func open(msg: String) -> void:
	text = msg
	state = State.OPENING
	SePlayer.play_cue("SE_SYS_POPUP")   # 0xe0
	_apply()

func close() -> void:
	if state == State.CLOSED or state == State.CLOSING:
		return
	if state == State.OPEN:
		SePlayer.play_cue("SE_SYS_CANSEL")   # 0xd8, only when it was fully open
	state = State.CLOSING

func is_open() -> bool:
	return state == State.OPEN

# the owner calls this every frame (the title scene drives it from its own advance)
func advance(dt: float) -> void:
	match state:
		State.OPENING:
			p = minf(p + RATE * dt, 1.0)
			if p >= 1.0 - 1e-6:
				p = 1.0
				state = State.OPEN
		State.CLOSING:
			p = maxf(p - RATE * dt, 0.0)
			if p <= 0.0:
				state = State.CLOSED
				closed.emit()
	_apply()

func rect_now() -> Rect2:
	var s := box_size()
	var h := s.y * p
	return Rect2(CENTER.x - s.x * 0.5, CENTER.y - h * 0.5, s.x, h)

func _apply() -> void:
	var r := rect_now()
	for c in [[corner_ul, r.position], [bat_ul, r.position], [corner_dr, r.end], [bat_dr, r.end]]:
		if c[0] != null:
			c[0].position = c[1]
			c[0].visible = state != State.CLOSED
	queue_redraw()

func _draw() -> void:
	if state == State.CLOSED:
		return
	var r := rect_now()
	draw_rect(r, Color(0, 0, 0, 192.0 / 255.0))
	var f: Font = font if font else ThemeDB.fallback_font
	var sc := DRAW_PX / 38.0
	MenuList.draw_text(self, f, Vector2(CENTER.x, text_baseline()), text, 38, Color.WHITE, Vector2(sc, sc * p), 0.0, true)

## Text baseline at the grow value p: the y scale runs about the text top (540 - th / 2 at 1080p, th measured at scale 1.5).
func text_baseline() -> float:
	var top := CENTER.y - 38.0 * MEASURE_SCALE * (2.0 / 3.0) * 0.5
	return top + (CENTER.y + 0.35 * DRAW_PX - top) * p
