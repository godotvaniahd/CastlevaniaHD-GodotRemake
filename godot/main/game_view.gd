# The picture the original makes: it always draws 1920 x 1080 (0x825c7210, docs/CAMERA.md "Screen size") and the TV output scales the finished picture. Here the whole game
# (SceneFlow) lives in a SubViewport that is drawn with at least 1080 lines, laid out in our 1280 x 720 canvas units as before, and shown scaled with linear filtering.
# In a window with 1080 lines or more the SubViewport takes the window's size, so nothing is scaled. Without it a smaller window samples the pixel art below 1:1 with
# point sampling and drops rows and columns of it (camera at Actual Size).
class_name GameView extends Node

const CANVAS := Vector2i(1280, 720)
const MIN_LINES := 1080
static var current: GameView = null
var view := SubViewport.new()
var shown := TextureRect.new()

func _init() -> void:
	name = "GameView"
	current = self

## Where a node goes that must live outside the scene flow but in the game's picture and sound (SePlayer, menu effects): the tree root without a GameView (tests).
static func host(tree: SceneTree) -> Node:
	return current.view if current != null and is_instance_valid(current) and current.is_inside_tree() else tree.root

func _ready() -> void:
	view.size_2d_override = CANVAS
	view.size_2d_override_stretch = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	view.audio_listener_enable_2d = true
	view.handle_input_locally = true
	view.disable_3d = true
	add_child(view)
	shown.set_anchors_preset(Control.PRESET_FULL_RECT)
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_SCALE
	shown.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown.texture = view.get_texture()
	add_child(shown)
	get_tree().root.size_changed.connect(_fit)
	_fit()
	view.add_child(load("res://main/flow.tscn").instantiate())

func _exit_tree() -> void:
	if current == self:
		current = null

## Lines the picture is drawn with in a window of this size (the canvas keeps 16 : 9 inside it).
static func lines_for(window: Vector2i) -> int:
	return maxi(mini(window.y, int(window.x * 9.0 / 16.0)), MIN_LINES)

func _fit() -> void:
	var h := lines_for(get_tree().root.size)
	view.size = Vector2i(int(round(h * 16.0 / 9.0)), h)

func _input(e: InputEvent) -> void:
	view.push_input(e, true)
	if view.is_input_handled():
		get_viewport().set_input_as_handled()
