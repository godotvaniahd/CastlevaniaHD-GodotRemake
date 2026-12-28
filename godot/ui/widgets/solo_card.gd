# The player's own card beside the book (exe card manager [0x8291d950], kind 1 `0x823ff438` with the solo flag S+0xfc6; docs/menus/shared-widgets.md "Player card").
# Switched on by the solo lobby (`0x82401300(1)`) and off by the main menu and the ending (`0x82401300(0)`), so it stays over Shop, Grimoire, settings and Results.
# From mem_card.png: member strip (0, 288, 336 x 144); the two lions (0, 784, 240 x 48) at card + (92, 83) over the online badges. The character's own sprite in the
# chosen colour, animation record +0x296, at card + (53, 120 + 1.5 x record +0x28c), scale 1.5; profile name at (12, 8); short name centred at (209, 76), size 1.0.
# All values are 1080-line units = x 2/3 here.
class_name SoloCard extends Control

const SHEET := "res://assets/ui/menu/mem_card.png"
const K := 2.0 / 3.0
const CARD_ANIM := {1: 1, 2: 9, 3: 1, 4: 33, 5: 30, 6: 1, 7: 1, 8: 1, 9: 1, 10: 1, 11: 2}   # record +0x296 (player_default.def / player_*.def +0x1a)
const FEET := {2: -24.0, 5: -24.0, 9: -22.0}   # record +0x28c, 1 for the others
const INK := Color(0.1, 0.07, 0.05)
static var shown := false   # the exe's card kind: 1 = this card, 0 = the lion crest

var char_id := 0
var color := -1
var sprite: AnimatedSprite2D = null
var font: Font = null
var _sheet: Texture2D = null
var _tags: Texture2D = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(224, 96)
	_sheet = load(SHEET) if ResourceLoader.exists(SHEET) else null
	_tags = load(ResultsScreen.TAG_SHEET) if ResourceLoader.exists(ResultsScreen.TAG_SHEET) else null
	font = load("res://assets/ui/fonts/mlscv.fnt") if ResourceLoader.exists("res://assets/ui/fonts/mlscv.fnt") else null
	refresh()

func _process(_dt: float) -> void:   # the lobby changes character and colour under it
	if char_id != SaveData.sel_char or color != SaveData.current().char_color(SaveData.sel_char):
		refresh()

func refresh() -> void:
	char_id = SaveData.sel_char
	color = SaveData.current().char_color(char_id)
	if sprite != null:
		sprite.queue_free()
		sprite = null
	var d := SoloLobby.char_def(char_id)
	var dir := d.sprite_dir if d != null else "res://assets/soma"
	if FileAccess.file_exists(dir + "/object.json"):
		var anim := "a%03d" % int(CARD_ANIM.get(char_id, 0))
		var sf: SpriteFrames = OpdLoader.load_object(dir, d != null and d.use_pivot, Vector2.ZERO, [anim])
		sprite = AnimatedSprite2D.new()
		sprite.sprite_frames = sf
		sprite.material = OpdLoader.make_material(dir)
		(sprite.material as ShaderMaterial).set_shader_parameter("palette_offset", color % 8)
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.position = Vector2(53.0 * K, float(FEET.get(char_id, 1.0)) + 80.0)
		sprite.frame_changed.connect(_offset)
		add_child(sprite)
		OpdLoader.exact_loop(sf, anim if sf.has_animation(anim) else "a000")
		sprite.play(anim if sf.has_animation(anim) else "a000")
		_offset()
	queue_redraw()

func _offset() -> void:
	var o: Array = sprite.sprite_frames.get_meta("offsets")[sprite.animation]
	sprite.offset = o[mini(sprite.frame, o.size() - 1)]

func short_name() -> String:
	return str(SoloLobby.char_info(char_id).get("short", SoloLobby.char_name(char_id)))

func _draw() -> void:
	if _sheet != null:
		draw_texture_rect_region(_sheet, Rect2(0, 0, 224, 96), Rect2(0, 288, 336, 144))
		draw_texture_rect_region(_sheet, Rect2(Vector2(92, 83) * K, Vector2(160, 32)), Rect2(0, 784, 240, 48))
	var f: Font = font if font else ThemeDB.fallback_font
	if _tags != null:
		ResultsScreen.draw_tag(self, _tags, OnlineConfig.player_name(), Vector2(12, 8) * K)
	MenuList.draw_mesh_text(self, f, Vector2(209, 76) * K, short_name(), 38, INK, Vector2(K, K), true)   # 0x823fed60 -> 0x82370bf0, size 1.0
