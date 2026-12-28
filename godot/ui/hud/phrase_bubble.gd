# The player's speech bubble (player+0xb9c): the game's display window (GameWindow type 0, docs/menus/window-settings.md "The game window" and
# "Speech bubble content", MN-window-settings-11 / -12 / -13; CONFIRMED), one per player, up to 3 lines (phrases and item pick-up lines) each kept
# 2.2 s (0x821dfc28), mode 4, offset (-20, -48) from GameWindow.head_point. Text is mlscv at its native size, line height 43 per text line
# (0x825a1c80), no side margin. Text colour white or black by the BG word (0x8259eeb8). The window closes (0.2 s into its tail) when the last
# line expires. Not wired: the content gate while the book is open (book state 4..6; the book layer covers the window).
class_name PhraseBubble extends Node2D
const LIFE := 2.2
const MAX_LINES := 3
const ICON := 48                       # item icon cell of a line (0x825a1ac8)
const LINE_METRIC := 43                # mlscv line metric per text line (0x82370bf0)
const EASE := 0.1                      # size change (0x825a1e58 / 0x825a2070)
const MODE := 4
const OFFSET := Vector2(-20, -48)
var target: Node2D
var lines: Array = []                  # oldest first: {text: String, icon: Texture2D, t: float (time lived), pos: Vector2 (screen), snap: bool}
var window := GameWindow.new(GameWindow.TYPE_DISPLAY)
var words := Node2D.new()
var _target := Vector2.ZERO            # raw target size (0x825a1c80)
var _start := Vector2.ZERO             # ease start size
var _timer := 0.0                      # > 0 grow, < 0 shrink, runs toward 0
var _shrinking := false

static func show_for(p: Node2D, text: String, icon: Texture2D = null) -> PhraseBubble:
	var b := of(p)
	if b == null:
		b = PhraseBubble.new()
		b.target = p
		(p.get_parent() if p.get_parent() != null else p).add_child(b)
	b.add_line(text, icon)
	return b

# The bubble of player `p`, or null.
static func of(p: Node) -> PhraseBubble:
	var host: Node = p.get_parent() if p.get_parent() != null else p
	var found := host.get_children().filter(func(o): return o is PhraseBubble and o.target == p and not o.is_queued_for_deletion())
	return found[0] if not found.is_empty() else null

# Item pick-up line (message 0x104, handler 0x82460f40): the item name + its icon, "%dG" for money, nothing for unnamed ids (hearts).
static func item_text(id: int) -> String:
	var d := ItemDef.of(id)
	var named: String = "" if Pickup.HEART_MP.has(id) or d == null else d.item_name
	return "%dG" % Pickup.GOLD[id] if Pickup.GOLD.has(id) else named

static func show_item(p: Node, id: int) -> PhraseBubble:
	var txt := item_text(id)
	if txt == "" or not (p is Node2D) or not p.is_inside_tree():
		return null
	return show_for(p, txt, null if Pickup.GOLD.has(id) else Pickup.icon_texture(id))

func _init() -> void:
	var layer := CanvasLayer.new()
	layer.layer = GameWindow.LAYER
	add_child(layer)
	window.mode = MODE
	window.offset = OFFSET
	layer.add_child(window)
	words.draw.connect(_draw_words)
	window.content.add_child(words)

func add_line(text: String, icon: Texture2D = null) -> void:
	var old_n := lines.size()
	var old_w := _target.x
	lines.append({"text": text, "icon": icon, "t": 0.0, "pos": Vector2.ZERO, "snap": true})
	if lines.size() > MAX_LINES:
		lines.pop_front()
	_measure(old_n, old_w)

# ---- measure (0x825a1c80) ----------------------------------------------------------------------------------------------
static func text_size(t: String) -> Vector2i:
	var f := MenuWidgetTable.font_of(0)
	var px: int = MenuWidgetTable.NATIVE_PX[0]
	var rows := t.split("\n")
	var w := 0
	for r in rows:
		w = maxi(w, ceili(MenuList.mesh_width(f, r, px)))
	return Vector2i(w, LINE_METRIC * rows.size())

static func line_height(line: Dictionary) -> int:
	var h := text_size(line.text).y
	return maxi(h, ICON) if line.icon != null else h

static func line_width(line: Dictionary) -> int:
	var w := text_size(line.text).x
	return w + ICON if line.icon != null else w

# raw target: width = 6 + widest line, height = the sum of the line heights
static func target_of(ls: Array) -> Vector2i:
	var w := 0
	var h := 0
	for l in ls:
		w = maxi(w, line_width(l))
		h += line_height(l)
	return Vector2i(6 + w, h)

# the drawn window size: max(36 / 18, truncated, rounded up to even)
static func size_of(ls: Array) -> Vector2i:
	return fit(Vector2(target_of(ls)))

static func fit(s: Vector2) -> Vector2i:
	return Vector2i(maxi(GameWindow.MIN_SIZE.x, ActionPrompt.even_up(int(s.x))), maxi(GameWindow.MIN_SIZE.y, ActionPrompt.even_up(int(s.y))))

func _measure(old_n: int, old_w: float) -> void:
	var t := Vector2(target_of(lines))
	var d := signi(lines.size() - old_n)   # more lines grow, fewer shrink; the same count: wider grows, narrower shrinks
	if d == 0:
		d = signi(int(t.x - old_w))
	_timer = EASE * d if d != 0 else _timer
	_shrinking = _shrinking or d < 0
	_target = t
	_first_line(old_n)

# the first line of an empty bubble starts at its full size and sends the open request
func _first_line(old_n: int) -> void:
	if old_n == 0 and lines.size() == 1:
		_start = _target
		window.open()

# ---- update (0x825a2258) -----------------------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	step(dt)

func step(dt: float) -> void:
	if is_instance_valid(target):
		_advance(dt)
	else:
		queue_free()

func _advance(dt: float) -> void:
	_expire(dt)
	if lines.is_empty():
		_wind_down()
	else:
		_keep_open()
		_ease(dt)
	window.reference = GameWindow.screen_point(self, GameWindow.head_point(target))
	window.step(dt)
	_place()

func _age(dt: float) -> void:
	for l in lines:
		l.t += dt

func _expire(dt: float) -> void:
	var old_n := lines.size()
	var old_w := _target.x
	_age(dt)
	lines = lines.filter(func(l): return l.t < LIFE - 1e-6)
	if lines.size() != old_n:
		_changed(old_n, old_w)

# the line count fell: none left wipes the state (timer 0, count 0), else measure again
func _changed(old_n: int, old_w: float) -> void:
	if lines.is_empty():
		_timer = 0.0
		_shrinking = false
		_target = Vector2.ZERO
		return
	_measure(old_n, old_w)

# the last line is gone: the window keeps its size while it shrinks into the tail, then the node goes
func _wind_down() -> void:
	if window.is_closed():
		queue_free()
	else:
		window.close()

func _keep_open() -> void:
	if window.is_closed() or window.state == GameWindow.State.CLOSING:
		window.open()

# 0x825a2070: linear from the start size to the target in 0.1 s; a change during an ease keeps the old start
func _ease(dt: float) -> void:
	if _timer == 0.0:
		_start = _target
		_shrinking = false
		return
	_timer = move_toward(_timer, 0.0, dt)
	var f := clampf(absf(_timer) * 10.0, 0.0, 1.0)
	window.size = fit(_target + (_start - _target) * f)

# ---- line placement (0x825a1e58) ---------------------------------------------------------------------------------------
func _place() -> void:
	var lay := window.current_layout()
	var g := clampf((_timer + EASE) * 10.0, 0.0, 1.0) if _shrinking else 1.0
	var y: float = lay.pos.y
	for l in lines:
		var ix := ICON if l.icon != null else 0
		var rh := line_height(l)
		var at := Vector2(lay.pos.x + ix, y + rh * 0.5)
		y += rh
		l.pos = at if l.snap else l.pos + (at - l.pos) * g   # a freshly written line snaps, else it follows (glides while shrinking)
		l.snap = false
	words.queue_redraw()

# ---- draw (0x825a1388) -------------------------------------------------------------------------------------------------
func _draw_words() -> void:
	var origin := Vector2(window.current_layout().pos)
	for k in lines.size() - (1 if _timer > 0.0 else 0):   # a grow runs: the newest line waits
		_draw_line(lines[k], origin)

# 48 x 48 square from (x0, yc - 24), left of the text start (0x8223c9e0)
func _draw_icon(icon: Texture2D, at: Vector2) -> void:
	if icon != null:
		words.draw_texture_rect(icon, Rect2(at.x - ICON, at.y - ICON / 2, ICON, ICON), false)

func _draw_line(l: Dictionary, origin: Vector2) -> void:
	var f := MenuWidgetTable.font_of(0)
	var px: int = MenuWidgetTable.NATIVE_PX[0]
	var at := (l.pos as Vector2).floor() - origin
	_draw_icon(l.icon, at)
	var rows: PackedStringArray = (l.text as String).split("\n")
	var top := at.y - LINE_METRIC * rows.size() / 2.0
	for i in rows.size():
		MenuList.draw_mesh_text(words, f, Vector2(at.x, floorf(top) + LINE_METRIC * i + f.get_ascent(px)), rows[i], px, ActionPrompt.text_color(window.bg))
