# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/ui/shared_widgets_test.gd
# MN-shared-5..11 (docs/menus/shared-widgets.md sections 2..7): frame hint style, MenuMarker, BoneScroll, NumberPicker (+ its Shop / Item tab users), page picture files,
# biography art placement, book wall fade.
extends SceneTree
var th := TestHarness.new(self)

func _eq(name: String, got, want) -> void:
	th.check_eq(name, _q(got), _q(want))

func _q(v):
	if v is float:
		return snappedf(v, 0.01)
	if v is Vector2:
		return Vector2(snappedf(v.x, 0.01), snappedf(v.y, 0.01))
	if v is Array:
		return v.map(_q)
	return v

func _id(kind: int, name: String) -> int:
	var t := ItemCatalog.table(kind)
	for i in t.size():
		if t[i].name == name:
			return ItemCatalog.THRESHOLDS[kind - 1] + i
	return -1

func _init() -> void:
	await th.setup()
	MenuInput.setup()
	await _hint()
	await _markers()
	_bone()
	await _picker()
	await _pictures()
	await _fade()
	th.finish()

# MN-shared-5
func _hint() -> void:
	var f := MenuFrame.new()
	root.add_child(f)
	await process_frame
	var h := f.hint_label
	h.text = "One line"
	f.layout_hint()
	_eq("hint white, black 1 px outline", [h.get_theme_color("font_color"), h.get_theme_color("font_outline_color"), h.get_theme_constant("outline_size")], [Color.WHITE, Color.BLACK, 1])
	_eq("hint scale 0.8333 x 0.9333 of 38 px", [h.get_theme_font_size("font_size"), h.scale], [38, Vector2(0.8333, 0.9333)])
	_eq("1 line: centre 640, last baseline 58", [h.position.x + h.size.x * 0.5, (h.get_transform() * Vector2(0, h.size.y - 4.0)).y], [640.0, 58.0])
	h.text = "Line one\nLine two"
	f.layout_hint()
	_eq("2 lines: last baseline 68", (h.get_transform() * Vector2(0, h.size.y - 4.0)).y, 68.0)
	f.queue_free()
	await process_frame

# MN-shared-6
func _markers() -> void:
	_eq("anim id per kind (static / bobbing)", [MenuMarker.anim_id(0, false), MenuMarker.anim_id(0, true), MenuMarker.anim_id(1, false), MenuMarker.anim_id(1, true), MenuMarker.anim_id(2, false), MenuMarker.anim_id(2, true), MenuMarker.anim_id(3, false), MenuMarker.anim_id(3, true)], [13, 14, 15, 16, 9, 10, 11, 12])
	var m := MenuMarker.make(MenuMarker.UP, Vector2(100, 50), root)
	var pen_s := MenuList.make_pen(root)
	_eq("arrows and pens have their own size in 1080-line space = x 2/3 here (captures: arrow 16, nib 32 px of 720)", [m.sprite.scale.is_equal_approx(Vector2.ONE * 2.0 / 3.0), pen_s.scale.is_equal_approx(Vector2.ONE * 2.0 / 3.0)], [true, true])
	pen_s.queue_free()
	await process_frame
	m.set_process(false)
	_eq("sprite plays up_1 (a014)", String(m.sprite.animation), "a014")
	m.pulse()
	var rows := []
	for i in 30:
		m.step(1.0 / 60.0)
		rows.append(m.row)
	_eq("pulse rows: floor(14 t) even -> 2, odd -> 0", rows.slice(0, 8), [0, 2, 2, 2, 2, 0, 0, 0])
	for i in 3:
		m.step(1.0 / 60.0)
	_eq("pulse over after 0.5 s: row 0", [m.row, m.pulse_t], [0, 0.0])
	m.enabled = false
	_eq("disabled marker hides its sprite", m.sprite.visible, false)
	m.queue_free()

# MN-shared-7
func _bone() -> void:
	var r := BoneScroll.metrics(537.0, 20, 11, 9)
	_eq("count 20, V 11, top 9, L 537 -> T 295.35, o 241.65", [r.shown, r.thumb, r.offset], [true, 295.35, 241.65])
	_eq("hidden when count <= V", BoneScroll.metrics(537.0, 11, 11, 0).shown, false)
	_eq("minimum thumb 32", BoneScroll.metrics(100.0, 1000, 10, 0).thumb, 32.0)
	var b := BoneScroll.new()
	root.add_child(b)
	b.layout(358.0, 20, 11, 9)
	_eq("node at 720p: track 358 long, shown", [b.track.size.y, b.visible], [358.0, true])
	_eq("skull centred at (x + 8) x 2/3, y + o + T / 2", b.skull.position + b.skull.size * 0.5, Vector2(8.0 * 2.0 / 3.0, b.offset + b.thumb * 0.5))
	_eq("top cap at (x - 3, o - 16) x 2/3", b.top_cap.position, Vector2(-2.0, b.offset - 16.0 * 2.0 / 3.0))
	b.layout(358.0, 5, 11, 0)
	_eq("bar hidden when the list fits", b.visible, false)
	b.queue_free()

# MN-shared-8
func _picker() -> void:
	var p := NumberPicker.new()
	root.add_child(p)
	await process_frame
	var got := []
	p.finished.connect(func(v): got.append(v))
	p.open_picker(1, 5, "Potion")
	MenuList.record = true
	MenuList.recorded.clear()
	p.handle("menu_up")
	p.handle("menu_up")
	_eq("up +1 per press", p.value, 3)
	p.handle("menu_down")
	_eq("down -1", p.value, 2)
	p.handle("menu_right")
	_eq("right = max, red", [p.value, p.value_color()], [5, Color(1, 0, 0)])
	p.handle("menu_up")
	_eq("up at max changes nothing", p.value, 5)
	p.handle("menu_left")
	_eq("left = min, black", [p.value, p.value_color()], [1, Color(0, 0, 0)])
	p.handle("menu_down")
	_eq("down at min changes nothing", p.value, 1)
	_eq("SE kind 2 per change only (5 changes)", MenuList.recorded, [2, 2, 2, 2, 2])
	_eq("markers: up while value < max, down while value > min", [p.up_marker.enabled, p.down_marker.enabled], [true, false])
	p.handle("menu_up")
	_eq("down marker on once above min", p.down_marker.enabled, true)
	p.handle("menu_ok")
	_eq("A = value, picker closed", [got, p.open], [[2], false])
	p.open_picker(1, 9, "x")
	p.handle("menu_right")
	p.handle("menu_cancel")
	_eq("B = 0", got, [2, 0])
	_eq("defaults: top-left (1136, 432), text OK", [p.origin, p.button_text], [Vector2(1136, 432), "OK"])
	MenuList.record = false
	p.queue_free()
	# Shop Buy popup
	var s := SaveData.new_game()
	s.set_gold(99999)
	var potion := _id(13, "Potion")
	var sh := Shop.create(s, 1)
	root.add_child(sh)
	await process_frame
	sh.selling = false
	sh._open_qty(potion)
	_eq("shop popup is the picker: max 9, A text Buy, title = item", [sh.picker.open, sh.picker.max_v, sh.picker.button_text, sh.picker.title], [true, 9, "Buy", "Potion"])
	sh.qty_input("menu_up")
	_eq("total 2 x 200 right-aligned at +600, G at +607", sh.picker.literals, [{"text": "400", "x": 600.0, "align": 1}, {"text": "G", "x": 607.0, "align": 0}])
	sh.qty_input("menu_right")
	_eq("Right = max 9", sh.qty, 9)
	sh.qty_input("menu_cancel")
	_eq("B closes with no trade", [sh.qty_open, s.count(potion)], [false, 0])
	sh.queue_free()
	# equipment Item tab
	var s2 := SaveData.new_game()
	s2.acquire(potion, 3)
	var ge := Grimoire.create(s2, false)
	root.add_child(ge)
	await process_frame
	ge.open_slot(14)
	var idx := 0
	for i in ge.list.rows.size():
		if int(ge.list.rows[i].value) == potion:
			idx = i
	ge.list.index = idx
	ge._on_confirm(idx)
	_eq("Item tab A with owned 3: picker 1..3", [ge.picker.open, ge.picker.min_v, ge.picker.max_v], [true, 1, 3])
	ge.picker.handle("menu_up")
	_eq("remaining owned - value at +546", ge.picker.literals, [{"text": "×%2d" % 1, "x": 546.0, "align": 0}])
	ge.picker.handle("menu_ok")
	_eq("A: carried count 2, Potion equipped", [ge.model.word(14), ge.model.use_count()], [potion, 2])
	ge.queue_free()

# MN-shared-9 / 10
func _pictures() -> void:
	var s := SaveData.new_game()
	var ma := MartialArtsPage.create(s, SaveData.SOMA)
	root.add_child(ma)
	await process_frame
	_eq("Martial Arts left / right = marshall_L0 / marshall_R0 at (464, 144) / (1168, 144)", [ma.pic_l.texture.resource_path.get_file(), ma.pic_r.texture.resource_path.get_file(), ma.pic_l.position, ma.pic_r.position], ["marshall_L0.png", "marshall_R0.png", Vector2(309.33, 96), Vector2(778.67, 96)])
	ma.queue_free()
	var r := ResultsScreen.new()
	r.values = [1, 2, 3, 4, 5, 6]
	root.add_child(r)
	r.set_process(false)
	_eq("Results solo: result_l0 + s_result_r0", r._pages_tex.map(func(t): return t.resource_path.get_file()), ["result_l0.png", "s_result_r0.png"])
	r.queue_free()
	var r2 := ResultsScreen.new()
	r2.values = [1, 2, 3, 4, 5, 6]
	r2.online = true
	r2.members = [{"name": "a", "total": 1}]
	root.add_child(r2)
	r2.set_process(false)
	_eq("Results online: result_r0", r2._pages_tex.map(func(t): return t.resource_path.get_file()), ["result_l0.png", "result_r0.png"])
	r2.queue_free()
	var sh := Shop.create(s, 1)
	root.add_child(sh)
	await process_frame
	_eq("shop top pages shop1_l0 / shop1_r0", [sh.art_l.texture.resource_path.get_file(), sh.art_r.texture.resource_path.get_file()], ["shop1_l0.png", "shop1_r0.png"])
	sh.queue_free()
	SaveData.sel_chapter = 1
	SaveData.sel_char = SaveData.SOMA
	var lob := SoloLobby.new()
	root.add_child(lob)
	await process_frame
	lob._enter(SoloLobby.Mode.CHARS)
	lob._sel_art(SaveData.SOMA)
	_eq("biography: ui_charaF_L0 (464, 144) / ui_charaF_R0 (1168, 244)", [lob.art[0].texture.resource_path.get_file(), lob.art[1].texture.resource_path.get_file(), lob.art[0].position, lob.art[1].position], ["ui_charaF_L0.png", "ui_charaF_R0.png", Vector2(309.33, 96), Vector2(778.67, 162.67)])
	_eq("character art at the same corner (1168, 244), own size x 2/3", [lob.art.size(), lob.art[2].position, lob.art[2].scale], [3, Vector2(778.67, 162.67), Vector2(2.0 / 3.0, 2.0 / 3.0)])
	lob.queue_free()

# MN-shared-11
func _fade() -> void:
	await process_frame
	await process_frame
	_eq("wall alpha: opening 0 / 0.125 / 0.25 s", [MenuFrame.wall_alpha(4, 0.0), MenuFrame.wall_alpha(4, 0.125), MenuFrame.wall_alpha(4, 0.25)], [0.0, 0.5, 1.0])
	_eq("open = 1; closing 0 / 0.125 / 0.25 s", [MenuFrame.wall_alpha(5, 0.0), MenuFrame.wall_alpha(6, 0.0), MenuFrame.wall_alpha(6, 0.125), MenuFrame.wall_alpha(6, 0.25)], [1.0, 1.0, 0.5, 0.0])
	var f := MenuFrame.new()
	root.add_child(f)
	_eq("a fresh book starts with the wall at alpha 0", f.wall.modulate.a, 0.0)
	f.queue_free()
	await process_frame
	await process_frame
	await process_frame
	# book close (state 6, 0x824176f4): pages zoom from the spine top toward the top centre and fade, 0.25 s, then the overlay frees itself
	var p0 := MenuFrame.close_pose(0.0)
	var p1 := MenuFrame.close_pose(0.125)
	var p2 := MenuFrame.close_pose(0.3)
	_eq("close pose t 0: spine top, scale 1, alpha 1", [p0[0], p0[1], p0[2]], [Vector2(778.67, 96), 1.0, 1.0])
	_eq("close pose t 0.125: halfway", [p1[0], p1[1], p1[2]], [Vector2(709.33, 48), 1.0 + 2.0 / 11.0, 0.5])
	_eq("close pose t >= 0.25: top centre, scale 15/11, alpha 0", [p2[0], p2[1], p2[2]], [Vector2(640, 0), 15.0 / 11.0, 0.0])
	var closes := func() -> Array: return root.get_children().filter(func(c): return c is MenuFrame.BookClose)
	_eq("the last page left: a close overlay (earlier pages of this test may add one each)", closes.call().size() >= 1, true)
	var a := MenuFrame.new()
	root.add_child(a)
	await process_frame
	var b := MenuFrame.new()
	root.add_child(b)
	await process_frame
	b.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.3).timeout
	_eq("a page over another leaves: no close; the earlier overlay is gone after 0.25 s", closes.call().size(), 0)
	a.queue_free()
	await process_frame
	await process_frame
	_eq("then the last one leaves: close overlay", closes.call().size(), 1)
	var c: Node = closes.call()[0] if closes.call().size() > 0 else null
	if c != null:
		_eq("overlay wall fading (alpha < 1)", c.wall_rect.modulate.a < 1.0 or c.wall_tex == null, true)
	await create_timer(0.3).timeout
	_eq("overlay freed after the close", closes.call().size(), 0)
