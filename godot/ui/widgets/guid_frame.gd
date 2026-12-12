# One frame of an OPD menu sheet (ui_guid00 / p_ui_equip0) placed at an exe point: the frame's own size x 2/3, its OPD origin (ox, oy) added, flip bit 1 = vertical
# (CONFIRMED `0x823da9f8`), bit 2 = horizontal (CONFIRMED `0x823da9f8`, mirror about the anchor as bit 1): a flipped frame extends away from the point on the mirrored side (the corner vines at the page edges).
# Palette row = the exe's `+0x54` (resist icon rows 5 / 6, tab dimming 0 / 1). Points are 1080p; the rects are 720p.
class_name GuidFrame extends RefCounted
const GUID := "res://assets/ui/opd_menu/ui_guid00"
const EQUIP := "res://assets/ui/opd_menu/p_ui_equip0"
const K := 2.0 / 3.0
const FLIP_V := 1
const FLIP_H := 2
static var _meta := {}

static func info(dir: String, frame: int) -> Dictionary:
	if not _meta.has(dir):
		var f := dir + "/object.json"
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(f)) if FileAccess.file_exists(f) else null
		_meta[dir] = d.frames if d is Dictionary else []
	var fr: Array = _meta[dir]
	return fr[frame] if frame >= 0 and frame < fr.size() else {}

# 720p rect of the frame at the 1080p point `at`
static func rect(dir: String, frame: int, at: Vector2, flip := 0) -> Rect2:
	var i := info(dir, frame)
	if i.is_empty():
		return Rect2(at * K, Vector2.ZERO)
	var w := float(i.w)
	var h := float(i.h)
	var x := at.x + float(i.ox)
	var y := at.y + float(i.oy)
	if flip & FLIP_H:
		x = at.x - float(i.ox) - w
	if flip & FLIP_V:
		y = at.y - float(i.oy) - h
	return Rect2(Vector2(x, y) * K, Vector2(w, h) * K)

static func make(parent: Node, frame: int, at: Vector2, flip := 0, row := 0, dir := GUID) -> TextureRect:
	var r := TextureRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var rc := rect(dir, frame, at, flip)
	r.position = rc.position
	r.size = rc.size
	r.flip_h = flip & FLIP_H != 0
	r.flip_v = flip & FLIP_V != 0
	var p := dir + "/frames/%03d.png" % frame
	if ResourceLoader.exists(p):
		r.texture = load(p)
		if ResourceLoader.exists(dir + "/object.json"):
			var m := OpdLoader.make_material(dir)
			m.set_shader_parameter("palette_offset", row)
			r.material = m
	parent.add_child(r)
	return r

static func set_row(r: TextureRect, row: int) -> void:
	if r.material is ShaderMaterial:
		(r.material as ShaderMaterial).set_shader_parameter("palette_offset", row)

# the 8 corner vines of the two pages (frame 0 "waku2", 288 x 344): left page (464, 144) / (1168, 144) h / (1168, 1040) hv / (464, 1040) v, right page the same shifted by 704
const VINES := [[464, 144, 0], [1168, 144, 2], [1168, 1040, 3], [464, 1040, 1], [1168, 144, 0], [1872, 144, 2], [1872, 1040, 3], [1168, 1040, 1]]
static func add_vines(parent: Node) -> Array:
	var out := []
	for v in VINES:
		out.append(make(parent, 0, Vector2(v[0], v[1]), int(v[2])))
	return out


## Book gauges share a design grid. Keep the fill continuous while snapping the art
## before scaling so fractional camera positions do not shift the frame edges.
class BookGauge:
	static func _distance(width: float, rate: float) -> float:
		return (width - 4.0) * rate

	## Both ends of the bar reserve two design pixels for the frame.
	static func fill_rect(at: Vector2, width: float, rate: float) -> Rect2:
		return Rect2((at + Vector2(2, -5)) * K, Vector2(_distance(width, rate), 9) * K)


	## Snap in design coordinates with truncation toward zero, including offscreen.
	static func track_origin(at: Vector2) -> Vector2:
		return Vector2(int(at.x), int(at.y + 6.0)) * K


	## The head follows the unrounded distance from the frame origin.
	static func head_origin(at: Vector2, width: float, rate: float) -> Vector2:
		var pivot := at + Vector2(_distance(width, rate), 1.0)
		return Vector2(int(pivot.x), int(pivot.y)) * K


	## Leave the unfilled segment transparent to show the page beneath it.
	static func draw_fill(layer: CanvasItem, at: Vector2, width: float, rate: float, color: Color) -> void:
		var rect: Rect2 = fill_rect(at, width, rate)
		if rect.size.x > 0.0:
			layer.draw_rect(rect, color)


	## Stretch the rotated track lengthwise and mirror the head about its sprite origin.
	static func draw_art(
		layer: CanvasItem, at: Vector2, width: float, rate: float, track: Texture2D, head: Texture2D
	) -> void:
		if track != null:
			layer.draw_set_transform(track_origin(at), -PI / 2.0, Vector2(1, width / 672.0) * K)
			layer.draw_texture(track, Vector2.ZERO)
		if head != null:
			var frame: Dictionary = GuidFrame.info(GuidFrame.GUID, 12)
			layer.draw_set_transform(head_origin(at, width, rate), 0.0, Vector2(-1, 1) * K)
			layer.draw_texture(head, Vector2(frame.ox, frame.oy))
		layer.draw_set_transform(Vector2.ZERO)
