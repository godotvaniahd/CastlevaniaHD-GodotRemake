# The game's own window (exe class 0x8259ef68, docs/menus/window-settings.md "The game window", MN-window-settings-9; CONFIRMED unless tagged):
# 25 parts of p_ui_win0 laid out in 1080p screen px (never scaled by the camera zoom), BG parts tinted with the BG word, frame parts with the
# frame word (both from the options, re-read on each open), a tail pointing at a reference point, and a 0.2 s open / close that scales the whole
# window about the tail tip. The node draws in 1080p units (its own scale is 2/3) and lives in a screen-space CanvasLayer (`LAYER`); owners put
# their content under `content`, whose origin is the window's top-left and which shows only while the window is fully open.
class_name GameWindow extends Node2D
const FRAMES_DIR := "res://assets/fx/surface/ui_win0"
const K := 2.0 / 3.0
const TYPE_DISPLAY := 0                  # speech bubble
const TYPE_SELECTION := 1                # RT action prompt
const OPEN_TIME := 0.2                   # 0x82103d38 / 0x82902968
const MARGIN := 8                        # 0x821c0328; vertical too with the HD layout flag [0x8291d94e] (V's captures), else 128
const RIGHT := 1912                      # 0x821df9c0
const BOTTOM := 1080
const MIN_SIZE := Vector2i(36, 18)       # 0x8259fec0
const LAYER := 10                        # ours: above the world canvas, below the stage splash, the menus and the HUD
const PARTS := 25
enum State { CLOSED, OPENING, OPEN, CLOSING }
# part -> frame (0x82103d4c), type 0 display / 1 selection
const FRAMES := [
	[10, 11, 12, 13, 14, 14, 15, 16, 17, 17, 14, 17, 20, 0, 1, 2, 3, 4, 4, 5, 6, 7, 7, 4, 7],
	[31, 32, 33, 34, 35, 35, 36, 37, 38, 38, 35, 38, 41, 21, 22, 23, 24, 25, 25, 26, 27, 28, 28, 25, 28]]
# tail frames per type: [BG L, BG R, frame L, frame R] (0x82103d80 / 82 below, 0x82103d88 / 8a on top)
const TAIL_BELOW := [[18, 19, 8, 9], [39, 40, 29, 30]]
const TAIL_ABOVE := [[44, 45, 42, 43], [48, 49, 46, 47]]

var type := TYPE_SELECTION
var size := MIN_SIZE
var mode := 0                            # 0: `offset` is the top-left; 1..8: offset from `reference`
var offset := Vector2.ZERO
var reference := Vector2.ZERO            # 1080p screen px; the tail points at it
var state: State = State.CLOSED
var open_t := -1.0
var close_t := -1.0
var bg := Color.WHITE
var edge := Color.WHITE
var content := Node2D.new()
var _origins: Array = []                  # frame -> [origin, size] from object.json
var _tex := {}                           # frame -> texture, held while drawn (a dropped texture draws as a white square)
var _open_req := false
var _close_req := false

func _init(t := TYPE_SELECTION) -> void:
	type = t
	scale = Vector2(K, K)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if FileAccess.file_exists(FRAMES_DIR + "/object.json"):
		material = OpdLoader.make_material(FRAMES_DIR)
	content.visible = false
	add_child(content)
	read_colors()

# display words 3 / 2, selection words 1 / 0 (SaveData.window_color)
func read_colors() -> void:
	var s := SaveData.current()
	bg = s.window_color(1 if type == TYPE_SELECTION else 3)
	edge = s.window_color(0 if type == TYPE_SELECTION else 2)

func open() -> void:
	_open_req = true

func close() -> void:
	_close_req = true

func is_fully_open() -> bool:
	return state == State.OPEN

func is_closed() -> bool:
	return state == State.CLOSED

# 0x8259f058
func step(dt: float) -> void:
	match state:
		State.CLOSED:
			_close_req = false
			if not _open_req:   # closed and staying closed: nothing to lay out or draw (20 to 44 closed prompts per stage did both every frame, M6/01)
				return
			_open_req = false
			state = State.OPENING
			open_t = 0.0
			close_t = -1.0
			read_colors()
		State.OPENING:
			_open_req = false
			open_t += dt
			if open_t >= OPEN_TIME - 1e-6:
				open_t = OPEN_TIME
				state = State.OPEN
		State.OPEN:
			if _close_req:
				_close_req = false
				state = State.CLOSING
				close_t = 0.0
		State.CLOSING:
			close_t += dt
			if close_t >= OPEN_TIME - 1e-6:
				state = State.CLOSED
				open_t = -1.0
				close_t = OPEN_TIME
	refresh()

func refresh() -> void:
	content.visible = state == State.OPEN
	content.position = Vector2(current_layout().pos)
	queue_redraw()

# ---- layout (0x8259f928) -----------------------------------------------------------------------------------------------
# top-left for the placement mode, then the screen clamp
static func place(wh: Vector2i, m: int, off: Vector2, ref: Vector2) -> Vector2i:
	var at := off
	if m != 0:
		var hw := wh.x / 2
		var hh := wh.y / 2
		var anchors := {1: Vector2i.ZERO, 2: Vector2i(wh.x, 0), 3: Vector2i(0, wh.y), 4: wh,
			5: Vector2i(hw, 0), 6: Vector2i(hw, wh.y), 7: Vector2i(0, hh), 8: Vector2i(wh.x, hh)}
		at = ref + off - Vector2(anchors.get(m, Vector2i.ZERO))
	var p := Vector2i(floori(at.x), floori(at.y))
	p.x = maxi(p.x, MARGIN)
	if p.x + wh.x > RIGHT:
		p.x = maxi(RIGHT - wh.x, MARGIN)
	p.y = maxi(p.y, MARGIN)
	if p.y + wh.y > BOTTOM - MARGIN:
		p.y = maxi(BOTTOM - MARGIN - wh.y, MARGIN)
	return p

# {pos, below, right, n, l, r, m0, m1, m2}: the tail side and the segment lengths
static func layout(wh: Vector2i, m: int, off: Vector2, ref: Vector2) -> Dictionary:
	var p := place(wh, m, off, ref)
	var below := p.y + wh.y / 2 <= ref.y
	var right := p.x + wh.x / 2 <= ref.x
	var d := absf(ref.y - (p.y + wh.y if below else p.y))
	var target := ref.x - d if right else ref.x + d
	var span := float(wh.x - 32)
	var t := clampf((target - (p.x + 16)) / span, 0.0, 1.0) if span >= 1e-5 else 0.5
	var n := floori(floorf(span / 2.0) * t)
	var l := n / 8.0
	var r := span / 16.0 - l
	var m0 := 8 + n
	var m2 := 2 * m0
	return {"pos": p, "below": below, "right": right, "n": n, "l": l, "r": r, "m0": m0, "m1": m2 + int(8.0 * r) + 8, "m2": m2}

func current_layout() -> Dictionary:
	return layout(size, mode, offset, reference)

# the 25 part -> frame indices
static func frames_for(t: int, below: bool, right: bool) -> Array:
	var out: Array = FRAMES[t].duplicate()
	var tail: Array = TAIL_BELOW[t] if below else TAIL_ABOVE[t]
	var slot := 11 if below else 10
	out[slot] = tail[1 if right else 0]
	out[slot + 13] = tail[3 if right else 2]
	return out

# the 25 part points and scales (1 = one 16 px tile): [point, scale]; parts 13..24 repeat 0..11
static func part_geometry(wh: Vector2i, lay: Dictionary) -> Array:
	var x0: int = lay.pos.x
	var y0: int = lay.pos.y
	var x1 := x0 + wh.x
	var y1 := y0 + wh.y
	var xm := x0 + wh.x / 2
	var ym := y0 + wh.y / 2
	var one := Vector2.ONE
	var seg_l := Vector2(lay.l, 1.0)
	var seg_r := Vector2(lay.r, 1.0)
	var side := Vector2(1.0, (wh.y - 16) / 16.0)
	var edge_parts := [[Vector2i(x0, y0), one], [Vector2i(x1, y0), one], [Vector2i(x0, y1), one], [Vector2i(x1, y1), one],
		[Vector2i(x0 + lay.m0, y0), seg_l], [Vector2i(x0 + lay.m1, y0), seg_r], [Vector2i(x0, ym), side], [Vector2i(x1, ym), side],
		[Vector2i(x0 + lay.m0, y1), seg_l], [Vector2i(x0 + lay.m1, y1), seg_r], [Vector2i(x0 + lay.m2, y0), one], [Vector2i(x0 + lay.m2, y1), one]]
	var centre := [Vector2i(xm, ym), Vector2((wh.x - 16) / 16.0, (wh.y - 16) / 16.0)]
	return edge_parts + [centre] + edge_parts

# ---- draw (0x8259f290) -------------------------------------------------------------------------------------------------
# s = floor(16 f) / 16
static func open_scale(p_open_t: float, p_close_t: float, closing: bool) -> float:
	var f := (OPEN_TIME - p_close_t) / OPEN_TIME if closing else p_open_t / OPEN_TIME
	return floorf(16.0 * clampf(f, 0.0, 1.0) + 1e-4) / 16.0

func current_scale() -> float:
	return 0.0 if state == State.CLOSED else open_scale(open_t, close_t, state == State.CLOSING)

# the tail tip: the point the window grows out of
static func pivot_of(wh: Vector2i, lay: Dictionary) -> Vector2:
	var y: int = lay.pos.y + wh.y + 16 if lay.below else lay.pos.y - 16
	return Vector2(lay.pos.x + lay.m2, y)

func _frame_info() -> Array:
	if _origins.is_empty() and FileAccess.file_exists(FRAMES_DIR + "/object.json"):
		for f in JSON.parse_string(FileAccess.get_file_as_string(FRAMES_DIR + "/object.json")).frames:
			_origins.append([Vector2(f.ox, f.oy), Vector2(f.w, f.h)])
	return _origins

func _draw() -> void:
	var s := current_scale()
	var info := _frame_info()
	if s <= 0.0 or info.is_empty():
		return
	var lay := current_layout()
	var pivot := pivot_of(size, lay)
	var frames := frames_for(type, lay.below, lay.right)
	var geo := part_geometry(size, lay)
	for k in PARTS:   # BG parts 0..12 first, the frame parts above them
		var id: int = frames[k]
		var tex := _frame(id)
		if tex == null:
			continue
		var at := (pivot + (Vector2(geo[k][0]) - pivot) * s).floor()
		var sc: Vector2 = geo[k][1] * s
		draw_texture_rect(tex, Rect2(at + info[id][0] * sc, info[id][1] * sc), false, bg if k < 13 else edge)

func _frame(id: int) -> Texture2D:
	if not _tex.has(id):
		var path := "%s/frames/%03d.png" % [FRAMES_DIR, id]
		_tex[id] = load(path) if ResourceLoader.exists(path) else null
	return _tex[id]

# world point -> 1080p screen px (0x825a0128 -> 0x82472f08: laid out after the projection)
static func screen_point(item: CanvasItem, world: Vector2) -> Vector2:
	var vp := item.get_viewport()
	var vs := vp.get_visible_rect().size
	return (vp.get_canvas_transform() * world) * Vector2(1920.0 / maxf(vs.x, 1.0), 1080.0 / maxf(vs.y, 1.0))

# The players' window reference (0x8244eef0 / 0x8244f000; MN-window-settings-14): feet + (posture rect centre x, posture rect bottom - 36), the
# rect +0x980..+0x98c = Player.col_box (its bottom is -1 in every posture, so 37 px above the feet). Stand-in targets use the default body box.
static func head_point(p: Node2D) -> Vector2:
	var r: Rect2 = (p as Player).col_box() if p is Player else Player.BODY_BOX
	return p.global_position + Vector2(r.get_center().x, r.end.y - 36.0)
