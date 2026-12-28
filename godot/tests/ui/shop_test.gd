extends SceneTree
# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/ui/shop_test.gd
# Shop (M3/07 + MN-shop-1..8, docs/menus/shop.md): catalogue by shop field and character, prices, quantity range min(9 - owned, affordable), sell = price >> 2 and only
# copies above the most any character wears, Exit Shop saves only after a trade, lobby hook.
var th := TestHarness.new(self)

func _id(kind: int, name: String) -> int:
	var t := ItemCatalog.table(kind)
	for i in t.size():
		if t[i].name == name:
			return ItemCatalog.THRESHOLDS[kind - 1] + i
	return -1

func _names(ids: Array) -> Array:
	return ids.map(func(i): return ItemDef.of(i).item_name)

## Check the nib itself at subpixel precision so rounding the pitch cannot pass.
func _check_pen(shop: Shop, row_name: String, expected: Vector2) -> void:
	var tip: Vector2 = shop.list.position + shop.list.pen.position
	th.check_eq(row_name + " pen at " + str(expected) + " x 2/3", tip.distance_to(expected * (2.0 / 3.0)) < 0.0001, true)

func _init() -> void:
	th.check_eq("legend glyph cells 32 px (MN-shop-9)", Shop.GLYPH_PX, 32.0)
	await th.setup()
	MenuInput.setup()
	var s := SaveData.new_game()
	var potion := _id(13, "Potion")
	var gladius := _id(3, "Gladius")
	var cestus := _id(3, "Cestus")
	var great_axe := _id(3, "Great Axe")
	var axe := _id(3, "Axe")
	th.check_eq("Potion price 200", Shop.price(potion), 200)
	th.check_eq("Gladius price 7700", Shop.price(gladius), 7700)
	th.check_eq("Cestus sells for 1320", Shop.sell_price(cestus), 1320)
	th.check_eq("Potion sells for 50", Shop.sell_price(potion), 50)
	th.check_eq("Great Axe is shop field 2", Shop.shop_field(great_axe), 2)
	# catalogue
	th.check_eq("Soma items: 9", Shop.buy_ids(s, 1, 0).size(), 9)
	th.check_eq("Soma weapons on a fresh save: 14", Shop.buy_ids(s, 1, 1).size(), 14)
	th.check_eq("captured weapon order", Shop.sort_ids(Shop.buy_ids(s, 1, 1), Shop.KEY_DEFAULT).map(func(i): return ItemDef.of(i).item_name), ["Long Sword", "Damascus Sword", "Gladius", "Hrunting", "Claymore", "Combat Knife", "Axe", "Battle Axe", "Blunt Sword", "Katana", "Lance", "Cestus", "Morning Star", "Handgun"])
	th.check_eq("last weapon is Handgun-priced 12000", Shop.price(_id(3, "Handgun")), 12000)
	th.check_eq("Great Axe hidden before Chapter 6", great_axe in Shop.buy_ids(s, 1, 1), false)
	th.check_eq("Jagdplaute (not Soma) hidden", _id(3, "Jagdplaute") in Shop.buy_ids(s, 1, 1), false)
	th.check_eq("Jagdplaute listed for a character that can equip it", Shop.buy_ids(s, 2, 1).size() > 0, true)
	s.set_cleared(6, false)
	th.check_eq("after Chapter 6 Normal: 10 more weapons for Soma", Shop.buy_ids(s, 1, 1).size(), 24)
	th.check_eq("Great Axe now listed", great_axe in Shop.buy_ids(s, 1, 1), true)
	th.check_eq("Gram (not Soma) still hidden", _id(3, "Gram") in Shop.buy_ids(s, 1, 1), false)
	var guards := 0
	for t in range(2, 7):
		guards += Shop.buy_ids(s, 1, t).size()
	th.check_eq("guards listed for Soma after the clear (field 1 + 2, minus not-Soma)", guards > 26, true)
	s.set_cleared(6, false, false)
	# buy quantity
	s.set_gold(1000)
	th.check_eq("1000 G buys 5 Potions", Shop.buy_max(s, potion), 5)
	s.set_gold(99999)
	th.check_eq("rich: capped at 9", Shop.buy_max(s, potion), 9)
	th.check_eq("buy 0 refused", Shop.buy(s, potion, 0), false)
	th.check_eq("buy 10 refused", Shop.buy(s, potion, 10), false)
	th.check_eq("buy 4 ok", Shop.buy(s, potion, 4), true)
	th.check_eq("gold paid", s.gold(), 99999 - 800)
	th.check_eq("owned 4", s.count(potion), 4)
	th.check_eq("quantity now 9 - 4", Shop.buy_max(s, potion), 5)
	th.check_eq("buy 6 refused", Shop.buy(s, potion, 6), false)
	th.check_eq("buy 5 ok to the cap", Shop.buy(s, potion, 5), true)
	th.check_eq("at the cap: none", Shop.buy_max(s, potion), 0)
	s.set_gold(7699)
	th.check_eq("1 G short of Gladius: none", Shop.buy_max(s, gladius), 0)
	th.check_eq("buy refused when short", Shop.buy(s, gladius, 1), false)
	th.check_eq("gold unchanged", s.gold(), 7699)
	s.set_gold(7700)
	th.check_eq("exactly enough: 1", Shop.buy_max(s, gladius), 1)
	th.check_eq("buy it", Shop.buy(s, gladius, 1), true)
	th.check_eq("gold 0", s.gold(), 0)
	# sell
	th.check_eq("start Axe pair is worn: not sellable", Shop.sellable(s, axe), 0)
	th.check_eq("Axe not in the sell list", axe in Shop.sell_ids(s, 1), false)
	th.check_eq("unworn Gladius sellable 1", Shop.sellable(s, gladius), 1)
	th.check_eq("sell list has Gladius", gladius in Shop.sell_ids(s, 1), true)
	s.set_equip(1, 0, gladius)
	th.check_eq("worn Gladius: 0 sellable", Shop.sellable(s, gladius), 0)
	th.check_eq("sell refused while worn", Shop.sell(s, gladius, 1), false)
	s.set_equip(1, 0, axe)
	s.set_equip(2, 6, potion)   # another character wears a copy (any slot)
	th.check_eq("another character's worn copy counts", Shop.worn_max(s, potion) >= 1, true)
	s.set_equip(2, 6, 0)
	th.check_eq("sell 10 Potions refused", Shop.sell(s, potion, 10), false)
	th.check_eq("sell 9 Potions", Shop.sell(s, potion, 9), true)
	th.check_eq("gold +450", s.gold(), 450)
	th.check_eq("owned 0", s.count(potion), 0)
	th.check_eq("sell Gladius for 1925", Shop.sell(s, gladius, 1), true)
	th.check_eq("gold 2375", s.gold(), 2375)
	# screen: Buy a Potion with the keys, Exit Shop saves only after a trade
	var sh := Shop.create(s, 1)
	root.add_child(sh)
	await process_frame
	th.check_eq("main list", sh.list.rows.map(func(r): return r.text), ["Buy", "Sell", "Exit Shop"])
	sh.list.check_on_confirm = false
	sh.list.handle("menu_ok")   # Buy
	th.check_eq("catalog has 7 tabs", sh.list.rows.size(), 7)
	sh.list.handle("menu_ok")   # Item
	th.check_eq("item list 9 rows", sh.list.rows.size(), 9)
	th.check_eq("captured item order", sh.list.rows.map(func(r): return r.text), ["Potion", "High Potion", "Super Potion", "Mind Up", "High Mind Up", "Mana Prism", "Remedy", "Uncurse Potion", "Anti-Venom"])
	sh.list.handle("menu_rb")
	th.check_eq("RB goes to Weapons", sh.tab_index, 1)
	sh.list.handle("menu_lb")
	sh.list.index = 0   # Potion
	th.check_eq("cursor on Potion", sh.current_id(), potion)
	sh.list.handle("menu_ok")
	th.check_eq("quantity popup open, max 9", [sh.qty_open, sh.qty_max], [true, 9])
	sh.qty_input("menu_up")
	th.check_eq("quantity 2", sh.qty, 2)
	sh.qty_input("menu_ok")
	th.check_eq("2 Potions bought", [s.count(potion), s.gold()], [2, 1975])
	th.check_eq("traded flag", sh.traded, true)
	sh.list.handle("menu_cancel")   # list -> catalog
	sh.list.handle("menu_cancel")   # catalog -> main
	th.check_eq("back on the main list", sh.mode, Shop.Mode.MAIN)
	var closed := []
	sh.closed.connect(func(t: bool): closed.append(t))
	sh.list.index = 2
	sh.list.handle("menu_ok")
	th.check_eq("Exit Shop closes with traded = true", closed, [true])
	var sh2 := Shop.create(s, 1)
	root.add_child(sh2)
	await process_frame
	var closed2 := []
	sh2.closed.connect(func(t: bool): closed2.append(t))
	sh2.list.check_on_confirm = false
	sh2.list.index = 2
	sh2.list.handle("menu_ok")
	th.check_eq("no trade: Exit Shop reports traded = false", closed2, [false])
	th.check_eq("no trade: nothing saved", sh2.last_saved, false)
	# ---- MN-shop-2: Hunter Skills tab
	var fresh := SaveData.new_game()
	th.check_eq("fresh Soma: no Hunter Skills to buy", Shop.hunter_enabled(fresh, 1, false), false)
	th.check_eq("Jonathan (3): Hunter Skills buy list exists", Shop.hunter_enabled(fresh, 3, false), true)
	th.check_eq("hunter tab ids are skill kinds", Shop.tab_ids(7).all(func(i): return ItemCatalog.kind(i) in Shop.HUNTER_KINDS), true)
	# ---- MN-shop-1 / 3 / 7: layout, colours, info box (Soma, fresh)
	var s3 := SaveData.new_game()
	s3.set_gold(5000)
	var sh3 := Shop.create(s3, 1)
	root.add_child(sh3)
	await process_frame
	var w0: Dictionary = sh3.widget("row0")
	th.check_eq("top row 0 at 720p (400, 245.33)", [snappedf(w0.x, 0.01), snappedf(w0.y, 0.01)], [400.0, 245.33])
	th.check_eq("top row 1 / 2 bottoms", [snappedf(sh3.widget("row1").y, 0.01), snappedf(sh3.widget("row2").y, 0.01)], [302.0, 358.67])
	th.check_eq("top cursor row has the red copy", [sh3.widget("row0").red, sh3.widget("row1").red], [true, false])
	th.check_eq("Gold widget right edge 709.33", snappedf(sh3.widget("gold").x, 0.01), 709.33)
	th.check_eq("catalog shown on the top page, black, 7 rows with icons (0x82437530, capture menus_shop_01)", [sh3.widget("catalog").is_empty(), range(7).any(func(k: int) -> bool: return sh3.widget("cat%d" % k).red),
		sh3.widget("cat7").is_empty(), sh3.cat_icons.map(func(c) -> bool: return c.visible)], [false, false, true, [true, true, true, true, true, true, true, false]])
	th.check_eq("hint Buy", sh3.hint_label.text, "Purchase weapons, armor, and items.")
	_check_pen(sh3, "Buy", Vector2(580, 352))
	sh3.list.move(1)
	_check_pen(sh3, "Sell", Vector2(580, 437))
	th.check_eq("hint Sell = exe text", sh3.hint_label.text, "Sell your possessions.")
	sh3.list.move(1)
	th.check_eq("hint Exit Shop = exe text", sh3.hint_label.text, "Return to the Hunters' Camp.")
	_check_pen(sh3, "Exit Shop", Vector2(580, 522))
	sh3.list.move(-2)
	sh3.list.check_on_confirm = false
	sh3.list.handle("menu_ok")
	th.check_eq("catalog: 7 rows without Hunter Skills", sh3.list.rows.size(), 7)
	th.check_eq("seven-row catalog pitch (74 x 2/3)", snappedf(sh3.widget("cat1").y - sh3.widget("cat0").y, 0.01), 49.33)
	th.check_eq("seven-row cursor pitch", roundi(sh3.list.row_h * 1000), 49333)
	th.check_eq("Accessories bottom at 812 x 2/3", roundi(sh3.widget("cat6").y * 1000), 541333)
	var hunter_shop: Shop = Shop.create(fresh, 3)
	root.add_child(hunter_shop)
	await process_frame
	hunter_shop.list.check_on_confirm = false
	hunter_shop.list.handle("menu_ok")
	th.check_eq("eight rows with Hunter Skills", hunter_shop.list.rows.size(), 8)
	th.check_eq("eight-row cursor pitch", roundi(hunter_shop.list.row_h * 1000), 42286)
	th.check_eq("Hunter Skills bottom at 812 x 2/3", roundi(hunter_shop.widget("cat7").y * 1000), 541333)
	th.check_eq("Hunter Skills icon follows the last row", roundi((hunter_shop.cat_icons[7].position.y + 30.67) * 1000), 541333)
	hunter_shop.list.move(7)
	_check_pen(hunter_shop, "Hunter Skills", Vector2(1300, 796))
	hunter_shop.queue_free()
	th.check_eq("catalog row 0 at x 946.67, bottom 245.33", [roundi(sh3.widget("cat0").x * 100), roundi(sh3.widget("cat0").y * 100)], [94667, 24533])
	_check_pen(sh3, "Item", Vector2(1300, 352))
	sh3.list.move(6)
	_check_pen(sh3, "Accessories", Vector2(1300, 796))
	th.check_eq("Accessories icon frame 165", Shop.TAB_ICON_FRAME[6], 165)
	th.check_eq("Hunter Skills icon frame 163", Shop.TAB_ICON_FRAME[7], 163)
	sh3.list.index = 1
	sh3.list.handle("menu_ok")   # Weapons
	th.check_eq("list mode, 14 weapons", [sh3.mode, sh3.list.rows.size()], [Shop.Mode.LIST, 14])
	th.check_eq("name row 0 x 837.33 bottom 241.33", [snappedf(sh3.widget("name0").x, 0.01), snappedf(sh3.widget("name0").y, 0.01)], [837.33, 241.33])
	th.check_eq("name row 11 bottom 593.33", snappedf(sh3.widget("name11").y, 0.01), 593.33)
	# resistances: the totals after buying beside the right icons (capture menus_shop_buy_back_01: Cape = fire +5 and ice +5 in blue, everything else +0)
	var shc := Shop.create(SaveData.new_game(), 1)
	root.add_child(shc)
	await process_frame
	shc.selling = false
	shc.tab_index = 5
	shc._enter(Shop.Mode.LIST)
	var cape: int = shc.list.rows.find_custom(func(r: Dictionary) -> bool: return r.text == "Cape")
	shc.list.index = cape
	shc._on_moved(cape)
	th.check_eq("Cape: +5 at fire (row 1, column 2) and ice (row 2, column 2)", range(11).map(func(k: int) -> String: return shc.widget("res%d" % k).text), ["+0", "+5", "+0", "+0", "+0", "+5", "+0", "+0", "+0", "+0", "+0"])
	th.check_eq("raised totals are blue, the others black", [shc.widget("res1").col, shc.widget("res5").col, shc.widget("res4").col], [Color8(0, 64, 255), Color8(0, 64, 255), Shop.BLACK])
	shc.queue_free()
	var shb := Shop.create(SaveData.new_game(), 1)
	root.add_child(shb)
	await process_frame
	shb.selling = false
	var seen := []
	for tab in [1, 2]:   # Weapons is longer than 12 rows, Head is not
		shb.tab_index = tab
		shb._enter(Shop.Mode.LIST)
		shb._draw_scroll_bar()
		seen.append([shb.list.rows.size() > 12, shb.bar.visible])
	th.check_eq("the long list has the bone scroll bar at (1799, 317), the short one none", [seen, shb.bar.position.is_equal_approx(Vector2(1799, 317) * 2.0 / 3.0)], [[[true, true], [false, false]], true])
	shb.queue_free()
	th.check_eq("prices stay black on the cursor row too (only the names change colour)", [sh3.widget("name0").red, sh3.widget("price0").red, sh3.widget("price0").col], [true, false, Shop.BLACK])
	th.check_eq("price right edge 1177.33", snappedf(sh3.widget("price0").x, 0.01), 1177.33)
	th.check_eq("category title white", sh3.widget("cat_title").col, Color(1, 1, 1))
	th.check_eq("cursor row red with copy", [sh3.widget("name0").col, sh3.widget("name0").red], [Color(1, 0, 0), true])
	th.check_eq("others black", [sh3.widget("name1").col, sh3.widget("name1").red], [Color(0, 0, 0), false])
	th.check_eq("grid icon frames", Shop.GUID_GRID, [15, 18, 21, 23, 16, 19, 24, 22, 17, 20, 25])
	th.check_eq("pen at (820, row bottom - 9.33)", [snappedf(sh3.list.position.x + sh3.list.pen_x, 0.01), snappedf(sh3.list.position.y + 16.0, 0.01)], [820.0, 232.0])
	var axe_row := -1
	var gl_row := -1
	for k in sh3.list.rows.size():
		if int(sh3.list.rows[k].value) == axe:
			axe_row = k
		if int(sh3.list.rows[k].value) == gladius:
			gl_row = k
	th.check_eq("worn Axe row flagged equipped (green)", sh3.list.rows[axe_row].equipped, true)
	sh3.list.index = gl_row
	sh3._set_top(0)
	sh3._on_moved(gl_row)
	th.check_eq("Gold red when it is below the price", sh3.widget("gold").col, Color(1, 0, 0))
	th.check_eq("buy row flagged refuse", sh3.list.rows[gl_row].refuse, true)
	# ---- MN-shop-4: wrap on a fresh press only, LT / RT 11 rows
	sh3.list.index = 0
	sh3._set_top(0)
	sh3.list.move(-1, false)
	th.check_eq("held up at row 0 does not wrap", sh3.list.index, 0)
	sh3.list.move(-1, true)
	th.check_eq("fresh up at row 0 wraps to the last row", sh3.list.index, 13)
	sh3.list.index = 0
	sh3._set_top(0)
	sh3._on_list_button("menu_rt")
	th.check_eq("RT from row 0: row 11 (14 rows: top 2)", [sh3.list.index, sh3.list.top], [11, 2])
	th.check_eq("RT pulses the down marker, scroll leaves the up one (MN-shared-6)", [sh3.mk_down.pulse_t > 0.0, sh3.mk_up.pulse_t > 0.0], [true, false])
	sh3._on_list_button("menu_lt")
	th.check_eq("LT back: row 0, top 0", [sh3.list.index, sh3.list.top], [0, 0])
	th.check_eq("LT pulses the up marker", sh3.mk_up.pulse_t > 0.0, true)
	sh3.list.index = 3
	sh3._on_moved(3)
	sh3._on_tab(1)
	th.check_eq("RB: Head tab", sh3.tab_index, 2)
	sh3._on_tab(-1)
	th.check_eq("LB back: Weapons cursor remembered", [sh3.tab_index, sh3.list.index], [1, 3])
	sh3._on_tab(-1)
	sh3._on_tab(-1)
	th.check_eq("LB twice wraps past Item to Accessories (Hunter Skills hidden)", sh3.tab_index, 6)
	sh3._on_tab(1)
	th.check_eq("RB from Accessories skips the hidden Hunter Skills tab", sh3.tab_index, 0)
	var rich := SaveData.new_game()
	for id in Shop.tab_ids(0):
		rich.acquire(id, 5)
	var shr := Shop.create(rich, 1)
	root.add_child(shr)
	await process_frame
	shr.selling = true   # as A on Sell; the top page itself follows its cursor
	shr.tab_index = 0
	shr._enter(Shop.Mode.LIST)
	var nrows: int = shr.list.rows.size()
	th.check_eq("sell Item list has rows", nrows > 0, true)
	if nrows > 12:
		shr.list.index = 0
		shr._set_top(0)
		shr._on_list_button("menu_rt")
		th.check_eq("RT from row 0: row 11, top min(11, n - 12)", [shr.list.index, shr.list.top], [11, mini(11, nrows - 12)])
	# ---- MN-shop-5: B from the list returns to the catalog on the same category
	sh3.tab_index = 3
	sh3._enter(Shop.Mode.LIST)
	sh3.list.handle("menu_cancel")
	th.check_eq("B from Buy tab 3 -> catalog on row 3", [sh3.mode, sh3.list.index, sh3.tab_index], [Shop.Mode.CATALOG, 3, 3])
	# ---- MN-shop-6: sounds
	sh3.tab_index = 1
	sh3._enter(Shop.Mode.LIST)
	sh3.list.index = gl_row
	sh3._on_moved(gl_row)
	MenuList.record = true
	MenuList.recorded.clear()
	sh3.list.check_on_confirm = true
	sh3.list.handle("menu_ok")
	th.check_eq("A on an unaffordable row: kind 3 only", MenuList.recorded, [3])
	MenuList.recorded.clear()
	sh3.list.handle("menu_cancel")
	th.check_eq("B in the list: kind 0 then kind 6", MenuList.recorded, [0, 6])
	MenuList.recorded.clear()
	sh3.list.handle("menu_cancel")
	th.check_eq("B in the catalog: kind 0 only", MenuList.recorded, [0])
	MenuList.record = false
	# ---- MN-shop-6 / 7: a buy: SEs and the count-up
	var s4 := SaveData.new_game()
	s4.set_gold(1000)
	var sh4 := Shop.create(s4, 1)
	root.add_child(sh4)
	await process_frame
	sh4.tab_index = 0
	sh4._enter(Shop.Mode.LIST)
	sh4.list.index = 0
	sh4._on_moved(0)
	sh4._open_qty(potion)
	th.check_eq("popup max 5 (1000 G)", sh4.qty_max, 5)
	sh4.qty_input("menu_up")
	sh4.qty_input("menu_ok")
	th.check_eq("2 Potions bought for 400", [s4.count(potion), s4.gold()], [2, 600])
	th.check_eq("click at once on a buy", sh4.se_log, ["SE_GM_SWITCH_PUSH"])
	th.check_eq("gold shows the old value at t 0", sh4.gold_shown(), 1000)
	sh4.advance(0.1)
	th.check_eq("gold halfway at 0.1 s", sh4.gold_shown(), 800)
	th.check_eq("bell + click at 0.1 s", sh4.se_log, ["SE_GM_SWITCH_PUSH", "SE_GM_ELEVATOR_BELL", "SE_GM_SWITCH_PUSH"])
	sh4.advance(0.15)
	th.check_eq("gold settled at 600", sh4.gold_shown(), 600)
	th.check_eq("cursor row stays after the buy", sh4.list.index, 0)
	th.check_eq("Stock widget shows 2", sh4.text_of("stock"), "2")
	s4.acquire(potion, 7)
	sh4._fill_list()
	sh4._on_moved(sh4.list.index)
	th.check_eq("Stock red at 9", sh4.widget("stock").col, Color(1, 0, 0))
	var s5 := SaveData.new_game()
	s5.acquire(potion, 3)
	var sh5 := Shop.create(s5, 1)
	root.add_child(sh5)
	await process_frame
	sh5.selling = true   # as A on Sell; the top page itself follows its cursor
	sh5.tab_index = 0
	sh5._enter(Shop.Mode.LIST)
	sh5._open_qty(potion)
	sh5.qty_input("menu_ok")
	th.check_eq("sell: no click on the first frame", sh5.se_log, [])
	sh5.advance(0.1)
	th.check_eq("sell: bell + click at 0.1 s", sh5.se_log, ["SE_GM_ELEVATOR_BELL", "SE_GM_SWITCH_PUSH"])
	# ---- MN-shop-4: sort chooser
	th.check_eq("sort modes of Weapons: Alphabetical, Strength, Value first", Shop.sort_modes(1, Shop.buy_ids(s, 1, 1)).slice(0, 3), [0, 1, 2])
	th.check_eq("Item category: no By Strength", Shop.sort_modes(0, Shop.buy_ids(s, 1, 0)), [0, 2])
	th.check_eq("Accessories: no By Strength", 1 in Shop.sort_modes(6, []), false)
	var alpha: Array = Shop.sort_ids(Shop.buy_ids(s, 1, 0), 0).map(func(i): return ItemDef.of(i).item_name)
	th.check_eq("Alphabetical order", alpha.slice(0, 2), ["Anti-Venom", "High Mind Up"])
	var byv: Array = Shop.sort_ids(Shop.buy_ids(s, 1, 1), 2)
	th.check_eq("By Value is descending", Shop.price(byv[0]) >= Shop.price(byv[1]), true)
	# ---- MN-shop-7: use-item line
	# ---- MN-shop-11: item icon rect and the sort label widget 77
	th.check_eq("item icon 32 px at (346.67, 530)", Shop.new().item_icon_rect(), Rect2(346.67, 530.0, 32.0, 32.0))
	var shl := Shop.new()
	th.check_eq("sort label: empty for the default order", shl.sort_label(), "")
	shl.sort_keys[0] = 2
	th.check_eq("sort label: By Value", shl.sort_label(), "By Value")
	shl.sort_keys[0] = 7
	th.check_eq("sort label: By Type for every weapon-type mode", shl.sort_label(), "By Type")
	shl.free()
	th.check_eq("Potion line", Shop.use_line(potion).map(func(u): return u[0]), ["HP%+d" % ItemDef.of(potion).use_amount()])
	# 0x824334f8 / 0x82439678: p_ui_equip0 frame 58 (up) / 59 (down), origin bottom centre: at (1015, 252 + 40 k) of every stat row that changes (V's Xenia captures
	# menus_shop_buy_*), and at (value x - 10, 962) before an HP / MP bonus in the info line
	var sa := Shop.new()
	sa.stat_arrows({"ATK": 9, "DEF": 3, "STR": 5, "CON": 5, "INT": 5, "MND": 5, "LCK": 5}, {"ATK": 6, "DEF": 4, "STR": 5, "CON": 5, "INT": 5, "MND": 5, "LCK": 5})
	th.check_eq("stat arrows: ATK down, DEF up", sa.arrows, [{"foot": Vector2(1015, 252), "up": false}, {"foot": Vector2(1015, 292), "up": true}])
	sa.arrows.clear()
	sa.info_arrows([["HP", Color.BLACK, 536.0], ["12", Color8(0, 64, 255), 626.0], ["MP", Color.BLACK, 806.0], ["3", Color(1, 0, 0), 896.0]])
	th.check_eq("info line arrows: HP up, MP down", sa.arrows, [{"foot": Vector2(616, 962), "up": true}, {"foot": Vector2(886, 962), "up": false}])
	sa.free()
	th.check_eq("the equipment list has its stat arrows at the same place", FileAccess.get_file_as_string("res://ui/menus/grimoire.gd").contains("_arrow(Vector2(1015, 252 + 40.0 * k)"), true)
	th.finish()
