# Title scene (exe 0x824802f8; docs/menus/title-flow.md): title wall, the castle logo, the copyright and the PRESS START picture
# (`p_p_start.opd` anim 0 "j_e", pivot (974.67, 656) at 2/3 scale; it is a picture, not text 16/272). The scene fades in from black over 0.5 s
# (state 0), then Start (button 5) or A (button 13) on any pad continues (state 2 only). On the console it then signs in, picks the
# device and loads the save; here the load is SaveData.boot() (the file, or a new save written at once, SAVE.md 3).
# Pressed -> SE_SYS_OK1 (0xdd), the picture hides, SaveData.boot(), the "Loading..." NoticeBox opens (SE 0xe0); after 1.0 s the box closes
# (SE 0xd8), the music (BGM_001, id 0x1682) fades out over 1.0 s and the screen goes black over 0.5 s, then `started` (MN-title-flow-5 / -6).
# Layout = exe 1080p x 2/3.
class_name TitleScreen extends CanvasLayer
signal started
const WALL := "res://assets/ui/arc/title_base/titlewall.png"
const LOGO := "res://assets/ui/arc/title_logo_e/castlelogo_e.png"
const COPY := "res://assets/ui/arc/title_base/hd_copyright.png"
const PS_DIR := "res://assets/ui/opd_menu/p_p_start"
const FADE_IN := 0.5
const LOGO_POS := Vector2(676.0, 346.0)
const LOGO_SIZE := Vector2(593.33, 224.0)
const COPY_POS := Vector2(759.33, 666.67)
const COPY_SIZE := Vector2(430.67, 26.67)
const PRESS_AT := Vector2(974.67, 656.0)
const BOX_HOLD := 1.0      # state 14: the job is done and the timer >= 1.0 s (0x82102fdc)
const MUSIC_FADE := 1.0    # stop command 0xd with time 1.0 (0x825ccde0)
const BLACK_FADE := 0.5    # fade to black (0x825a2398)
const MUSIC_CUE := "BGM_001"   # sound id 0x1682
## ours (DECISIONS.md, M6/01 "Remap hint"): players did not find the button / key remap, so the title names where it lives
const REMAP_HINT := "Change buttons and keys: Help & Options > Settings"
var pressed := false
var _sent := false
var press_sprite: AnimatedSprite2D = null
var remap_hint: Label = null
var _t := 0.0
var _hand := -1.0            # >= 0 while the hand-over runs (box closed, music + screen fading)
var box := NoticeBox.new()
var bgm: BgmPlayer = null
var _bgm_db := 0.0
var elapsed := 0.0
var fade := ColorRect.new()

func can_press() -> bool:   # exe state 2 starts when the 0.5 s fade-in ended
	return elapsed >= FADE_IN

func _ready() -> void:
	layer = 35
	var r := Control.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(r)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.add_child(bg)
	_pic(r, WALL, Vector2.ZERO, Vector2(1280, 720))
	_pic(r, LOGO, LOGO_POS, LOGO_SIZE)
	_pic(r, COPY, COPY_POS, COPY_SIZE)
	_build_label(r)
	_build_hint(r)
	if FileAccess.file_exists(PS_DIR + "/object.json"):
		press_sprite = AnimatedSprite2D.new()
		press_sprite.sprite_frames = OpdLoader.load_object(PS_DIR)
		press_sprite.material = OpdLoader.make_material(PS_DIR)
		press_sprite.centered = false
		press_sprite.position = PRESS_AT
		press_sprite.scale = Vector2(2.0 / 3.0, 2.0 / 3.0)
		var upd := func() -> void:
			var o: Array = press_sprite.sprite_frames.get_meta("offsets")[press_sprite.animation]
			press_sprite.offset = o[mini(press_sprite.frame, o.size() - 1)]
		press_sprite.frame_changed.connect(upd)
		press_sprite.animation_changed.connect(upd)
		add_child(press_sprite)
		OpdLoader.exact_loop(press_sprite.sprite_frames, "a000")
		press_sprite.play("a000")
		upd.call()
	box.corner_bats = true
	add_child(box)
	bgm = BgmPlayer.create("")   # every frame the exe starts BGM_001 when none plays (state loop +0x78)
	add_child(bgm)
	bgm.play_named(MUSIC_CUE)
	_bgm_db = bgm.volume_db
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)   # after the PRESS START sprite: the fade covers it

# Build date and time, written to res://build_info.txt by tools/upload_web.sh at export ("dev" when the file is missing).
func _build_label(parent: Control) -> void:
	var s := "dev"
	if FileAccess.file_exists("res://build_info.txt"):
		s = FileAccess.get_file_as_string("res://build_info.txt").strip_edges()
	var l := Label.new()
	l.text = "Build " + s
	l.position = Vector2(1060, 690)
	l.size = Vector2(210, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", 16)
	l.modulate = Color(1, 1, 1, 0.6)
	parent.add_child(l)

# small line bottom-left, same style as the build label; hidden with the PRESS START picture
func _build_hint(parent: Control) -> void:
	remap_hint = Label.new()
	remap_hint.name = "RemapHint"
	remap_hint.text = REMAP_HINT
	remap_hint.position = Vector2(20, 690)
	remap_hint.size = Vector2(560, 24)
	remap_hint.add_theme_font_size_override("font_size", 16)
	remap_hint.modulate = Color(1, 1, 1, 0.75)
	parent.add_child(remap_hint)

func _pic(parent: Control, path: String, pos: Vector2, sz: Vector2) -> void:
	if not ResourceLoader.exists(path):
		return
	var t := TextureRect.new()
	t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # before size: else size is clamped to the texture's native size
	t.position = pos
	t.size = sz
	parent.add_child(t)

# Start or A on any pad (keyboard: Enter / Space / Z, our keys on the menu_ok action, and Start)
static func is_press(e: InputEvent) -> bool:
	if e is InputEventJoypadButton and e.pressed:
		return e.button_index == JOY_BUTTON_START or e.button_index == JOY_BUTTON_A
	if e is InputEventKey and e.pressed and not e.echo:
		return e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_Z]
	return false

func _unhandled_input(e: InputEvent) -> void:
	if is_press(e):
		press()

func press() -> void:
	if pressed or not can_press():
		return
	pressed = true
	SePlayer.play_cue("SE_SYS_OK1")   # SE 0xdd
	SaveData.boot()
	box.open("Loading...")   # 16/411, SE 0xe0
	if press_sprite:
		press_sprite.visible = false   # no flash anim in the exe
	if remap_hint:
		remap_hint.visible = false
	_t = 0.0

func _process(dt: float) -> void:
	advance(dt)

func advance(dt: float) -> void:
	elapsed += dt
	if _hand < 0.0:
		fade.color.a = clampf(1.0 - elapsed / FADE_IN, 0.0, 1.0)
	box.advance(dt)
	if pressed and not _sent:
		_t += dt
		if _hand < 0.0 and _t >= BOX_HOLD:   # SaveData.boot() is synchronous: the load is done
			_hand = 0.0
			box.close()
		if _hand >= 0.0:
			_hand += dt
			fade.color.a = clampf(_hand / BLACK_FADE, 0.0, 1.0)
			bgm.volume_db = lerpf(_bgm_db, -80.0, clampf(_hand / MUSIC_FADE, 0.0, 1.0))
			if _hand >= MUSIC_FADE and _hand >= BLACK_FADE:   # states 15 / 16: music stopped and the black fade done
				_sent = true
				bgm.stop_music()
				started.emit()
