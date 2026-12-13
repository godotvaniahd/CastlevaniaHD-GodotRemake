# Layout of the four multiplayer lobby pages from the exe widget tables (assets/json/menus/lobby_*.json via MenuWidgetTable; docs/menus/multiplayer-lobby.md
# "Exe data"): 0xe host waiting, 0xf client waiting, 0xc host Preparations, 0xd client Preparations. Keys: "host_wait", "client_wait", "host_prep", "client_prep".
# One spec per page: the table, the widget index of every part (title, mode line, status line, banner, left / right rows, legend texts), the page pictures
# and the legend cells. Row text and its red copy (1, 1) up-left, the pen at the black row - (20, 19), the legend cells at the legend text - (54, 37).
class_name LobbyLayout extends RefCounted
const K := MenuWidgetTable.K
const COPY := Vector2(-1.0, -1.0) * K          # the red copy widgets sit 1 px up-left of the black ones (1080p)
const PEN := Vector2(20.0, 19.0)               # pen nib = black row - (20, 19) (0x820f8cdc, 0x821bfb94)
const GREY := Color8(0x60, 0x60, 0x60)         # 0x606060ff: a row that is out of play
const CELL_TO_CENTRE := Vector2(36.0, 15.0)    # MenuFrame glyph centre = legend text - (36, 15) at 1080p (cell top-left = text - (54, 37), 48 px own size)
const PIC_L := Vector2(464.0, 144.0)
const PIC_R := Vector2(1168.0, 144.0)
const TITLE_LINE_PITCH := 60.2                 # 1080p: banner title line step = mlscv line 43 x 1.4 (0x82637810, 0x82637198); the block is bottom-anchored
const SPECS := {
	"host_prep": {"table": "lobby_host_prep", "title": 1, "mode": 2, "status": -1, "diff": 3, "chapter": 4, "name": 5,
		"left": [6, 7, 8, 9], "right": [11, 12, 13, 14], "ok": 16, "back": 17, "search": 18, "pics": ["robby_host_L0", "robby_host_R0"], "legend": "prep"},
	"client_prep": {"table": "lobby_client_prep", "title": 1, "mode": 2, "status": 3, "diff": 4, "chapter": 5, "name": 6,
		"left": [7, 8, 9, 10], "right": [12, 13, 14, 15], "ok": 17, "back": 18, "search": -1, "pics": ["robby_child_L0", "robby_child_R0"], "legend": "prep"},
	"host_wait": {"table": "lobby_host_wait", "title": 1, "mode": 2, "status": 3, "diff": 4, "chapter": 5, "name": 6,
		"left": [7, 8, 9], "right": [11, 12], "ok": 14, "back": 15, "search": -1, "pics": ["robby_host_L0", "create1_r0"], "legend": "wait"},
	"client_wait": {"table": "lobby_client_wait", "title": 1, "mode": 2, "status": -1, "diff": -1, "chapter": -1, "name": -1,
		"left": [3, 4], "right": [6, 7], "ok": 9, "back": 10, "search": -1, "pics": ["mach_ed_L0", "create1_r0"], "legend": "wait"},
}

static func key_of(host: bool, prep: bool) -> String:
	return ("host_" if host else "client_") + ("prep" if prep else "wait")

static func table(key: String) -> MenuWidgetTable:
	return MenuWidgetTable.load_page(SPECS[key].table)

# the table's fixed text of a left / right row (GameText through the table), "" past the list
static func row_text(key: String, side: String, i: int) -> String:
	var ws: Array = SPECS[key][side]
	return table(key).text(int(ws[i])) if i >= 0 and i < ws.size() else ""

# the page pictures as MenuFrame._set_art wants them: [files], [720p top-left]
static func pictures(key: String) -> Array:
	return [SPECS[key].pics, [PIC_L * K, PIC_R * K]]

# Row pitch of a list (1080p) and the list rect so MenuList's pen lands on the exe's pen position (black row - (20, 19)); the owner draws the rows.
static func place_list(list: MenuList, key: String, side: String, count: int) -> void:
	var ws: Array = SPECS[key][side]
	var t := table(key)
	var y0 := float(t.at(int(ws[0])).y)
	var pitch := float(t.at(int(ws[1])).y) - y0 if ws.size() > 1 else 70.0
	list.row_h = pitch * K
	list.text_dy = 0.0
	list.pen_dy = 0.0
	list.pen_x = 0.0
	list.draw_enabled = false
	list.visible_rows = maxi(count, 1)
	list.position = Vector2((float(t.at(int(ws[0])).x) - PEN.x) * K, (y0 - PEN.y) * K - list.row_h * 0.5)
	list.size = Vector2(420, maxf(count, 1.0) * list.row_h)

# page head: "Multiplayer", the mode line (`mode_text`) and the status line (`status` = "" hides it)
static func draw_head(c: CanvasItem, key: String, mode_text: String, status: String) -> void:
	var t := table(key)
	var s: Dictionary = SPECS[key]
	t.draw(c, int(s.title), t.text(int(s.title)), MenuWidgetTable.INK)
	t.draw(c, int(s.mode), mode_text, MenuWidgetTable.INK)
	if int(s.status) >= 0 and status != "":
		t.draw(c, int(s.status), status, MenuWidgetTable.INK)

# banner: difficulty, "Chapter N" and the chapter title (the last line on the widget's y, y + 20 with 2+ lines); "" parts are skipped
static func draw_banner(c: CanvasItem, key: String, diff: String, chapter: String, title: String) -> void:
	var s: Dictionary = SPECS[key]
	if int(s.diff) < 0:
		return
	var t := table(key)
	t.draw(c, int(s.diff), diff, MenuWidgetTable.INK)
	t.draw(c, int(s.chapter), chapter, MenuWidgetTable.INK)
	for line in title_lines(key, title):
		t.draw(c, int(s.name), line.text, MenuWidgetTable.INK, NAN, line.y)

# the banner title as {text, y}, y = the line's text bottom (720p)
static func title_lines(key: String, title: String) -> Array:
	return stack_title(title, table(key).pos(int(SPECS[key].name)).y)

# the same block on any chapter title widget (lobby banners, chapter page 0x24): `bottom` = the widget's y (720p); y + 20 (1080p) with 2+ lines
static func stack_title(title: String, bottom: float) -> Array:
	var lines := title.split("\n")
	if lines.size() > 1:
		bottom += 20.0 * K
	var out := []
	for k in lines.size():
		out.append({"text": lines[k], "y": bottom - (lines.size() - 1 - k) * TITLE_LINE_PITCH * K})
	return out

# the rows of one list ({text, grey, copy, ...}): black text (grey where the row says so), the red copy on the cursor row in the row's `copy` colour
static func draw_rows(c: CanvasItem, key: String, side: String, rows: Array, cursor: int, copy_on: bool) -> void:
	var t := table(key)
	var ws: Array = SPECS[key][side]
	for i in mini(rows.size(), ws.size()):
		var w := int(ws[i])
		var txt := str(rows[i].text)
		t.draw(c, w, txt, GREY if bool(rows[i].grey) else MenuWidgetTable.INK)
		if copy_on and i == cursor:
			var p := t.pos(w)
			t.draw(c, w, txt, rows[i].copy, p.x + COPY.x, p.y + COPY.y)

# which legend cells are up: {"a", "b", "x"} (cells of 0x828fb298 / 0x828fb0f8 / 0x828fb628 / 0x828fb4b8)
static func legend_state(key: String, host: bool, popup: bool, focus_right: bool, ready: bool) -> Dictionary:
	if SPECS[key].legend == "prep":
		return {"a": not popup, "b": ready or focus_right, "x": host and not ready and not focus_right}
	return {"a": not popup, "b": focus_right, "x": false}

# the glyph cells for MenuFrame.set_buttons (text "" = the label is drawn by draw_legend_text): centre = legend text - (36, 15)
static func legend_cells(key: String, st: Dictionary) -> Array:
	var s: Dictionary = SPECS[key]
	var t := table(key)
	var out := []
	if st.a:
		out.append(["A", "", t.pos(int(s.ok)) - CELL_TO_CENTRE * K])
	if st.b:
		out.append(["B", "", t.pos(int(s.back)) - CELL_TO_CENTRE * K])
	if st.x:
		out.append(["X", "", t.pos(int(s.back)) - CELL_TO_CENTRE * K])
	return out

# legend labels ("OK", "Back", "Search for more members"; grey when the team is full)
static func draw_legend_text(c: CanvasItem, key: String, st: Dictionary, full: bool) -> void:
	var s: Dictionary = SPECS[key]
	var t := table(key)
	if st.a:
		t.draw(c, int(s.ok), t.text(int(s.ok)), MenuWidgetTable.INK)
	if st.b:
		t.draw(c, int(s.back), t.text(int(s.back)), MenuWidgetTable.INK)
	if st.x:
		t.draw(c, int(s.search), t.text(int(s.search)), GREY if full else MenuWidgetTable.INK)
