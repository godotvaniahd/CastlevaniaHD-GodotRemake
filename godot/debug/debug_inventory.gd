# Debug inventory menu (docs/DEBUG_INVENTORY.md). Debug tool, not part of the original game's design.
# F4 opens / closes it in every run (no flag needed). While open the game tree is paused;
# Esc closes the menu (it does not quit). Model: debug_inventory_model.gd.
# Bag page: Up/Down select, Enter equips (or unequips) the item, Backspace/Delete removes one copy. Souls go to the slot of
# their class (bullet -> B, guardian -> RB, enchant); keys 1-4 put a bullet soul on B / Up / Side / Down; a wrong-type soul is
# refused with the reason (SomaSouls.refuse_reason).
# Shows the selected item's settled stats (ItemDef.stat_lines) and the worn armour fold (EquipStats). Use items
# equip into a "selected use item" slot: its real slot is OPEN, so it is a debug pick only.
# Catalog page: Left/Right change the kind, Enter adds one copy to the bag. Tab switches the page.
class_name DebugInventory extends CanvasLayer

const CATALOG_KINDS := [3, 4, 5, 6, 7, 8, 9, 12, 13, 15]   # identified kinds (ItemCatalog.KIND_TABLES)
const VISIBLE_ROWS := 18
static var start_applied := "--debug" in OS.get_cmdline_user_args() or "--debug" in OS.get_cmdline_args()
# The model is a view of the save (SaveData); main.gd sets it per stage load, so the saved equipment applies at once.
static var instance: DebugInventory = null
static var model: DebugInventoryModel = null   # survives stage reloads (main.gd recreates the menu per stage)

var souls: SomaSouls
var player: Player   # worn armour goes to its stat block (apply_equip); null = souls only
var open := false
var page := 0        # 0 bag, 1 catalog
var cursor := 0
var kind_i := 0      # index into CATALOG_KINDS
var msg := ""
var bg: ColorRect
var text: Label

static func create(p_souls: SomaSouls, p_player: Player = null) -> DebugInventory:
	var d := DebugInventory.new()
	instance = d
	d.name = "DebugInventory"
	d.layer = 101
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	d.souls = p_souls
	d.player = p_player
	d.bg = ColorRect.new()
	d.bg.color = Color(0, 0, 0, 0.88)
	d.bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	d.bg.visible = false
	d.add_child(d.bg)
	d.text = Label.new()
	d.text.position = Vector2(16, 12)
	d.text.add_theme_font_size_override("font_size", 12)
	d.text.add_theme_color_override("font_color", Color.WHITE)
	d.bg.add_child(d.text)
	d._ensure_model()   # the saved equipment (weapon, armour, souls) applies at every stage start, not only with --debug (2026-10-24 fix)
	d._apply()
	return d

func _ensure_model() -> void:
	if model == null:
		model = DebugInventoryModel.for_save(SaveData.current())   # the model is a view of the save (docs/SAVE.md)

# Model change: souls and worn armour go to Soma.
func _apply() -> void:
	if souls != null:   # null: the character has no soul slots (CharacterSpells.soul_slots)
		model.apply_to(souls)
	if player != null and player.soul != null:
		player.soul.reload_slots()   # spells kept in the save's equip words (Alucard: words 8..11)
	_sync_equip()

# Worn armour folded into Soma's stat block (EquipStats.fold). Nothing worn = empty fold = no effect.
func _sync_equip() -> void:
	if player != null:
		player.enchant_stat = souls.enchant_stats() if souls != null else {}   # SO-P1..P4: regen / resist / Succubus / Mimic of the enchant soul
		player.apply_equip(EquipStats.fold(model.equipped_defs()))
		_sync_weapon()
		var st := GrimoireStats.compute(model.save, model.char_id)   # max HP / MP incl. bonuses (a full bar stays full)
		# STR / CON / MND / LCK / INT totals (base + equipment + enchant soul, GrimoireStats = the game's stat block) into the live Soma
		player.con_bonus = float(st.CON) - player.con
		player.mnd_bonus = float(st.MND) - player.mnd
		player.lck_bonus = float(st.LCK) - player.lck
		if player.attack != null:
			player.attack.strength = float(st.STR)
		if player.soul != null:
			player.soul.int_total = float(st.INT)
		UseItem.add_stats(player, UseItem.timed_totals(player))   # running food keeps its share (0x830a80e8)
		var full_hp: bool = player.hp >= player.max_hp
		var full_mp: bool = player.mp >= player.max_mp
		player.max_hp = float(st.HP)
		player.max_mp = float(st.MP)
		player.hp = player.max_hp if full_hp else minf(player.hp, player.max_hp)
		player.mp = player.max_mp if full_mp else minf(player.mp, player.max_mp)

# The Grimoire closed inside a stage (book fountain): rebuild the model from the save and push it to Soma (souls, weapon, armour, max HP / MP).
static func resync() -> void:
	if instance != null and is_instance_valid(instance):
		model = DebugInventoryModel.for_save(SaveData.current(), SaveData.sel_char)
		instance._apply()

# The equipped weapon (kind 3) drives Soma's X attack; none equipped = the starting Axe (SomaAttack.set_default_weapon).
func _sync_weapon() -> void:
	var atk: CharacterAttack = player.attack
	if atk == null:
		return
	var w0: int = model.hand(0)
	var w1: int = model.hand(1)
	atk.set_hands(ItemDef.of(w0) if w0 != 0 else null, ItemDef.of(w1) if w1 != 0 else null)

func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if not DebugTools.enabled():   # release build: the menu does not exist, the node only applies the saved equipment
		return
	if e.keycode == KEY_F4:
		_set_open(not open)
	elif open:
		_menu_key(e.keycode)
	else:
		return
	get_viewport().set_input_as_handled()

func _set_open(v: bool) -> void:
	open = v
	bg.visible = v
	if v and model == null:
		_ensure_model()
		_apply()
	get_tree().paused = v or (is_instance_valid(DebugTime.instance) and DebugTime.instance.paused)   # F4 closing keeps the F8 pause
	if v:
		_refresh()
	else:
		SaveData.save_point()   # closing = leaving the Grimoire, a save point of the original (0x823edaa8, docs/SAVE.md)

func _menu_key(k: int) -> void:
	var rows := _rows()
	match k:
		KEY_ESCAPE:
			_set_open(false)
			return
		KEY_M:   # music on / off
			BgmPlayer.set_muted(get_tree(), not BgmPlayer.muted)
			msg = "Music " + ("OFF" if BgmPlayer.muted else "ON")
		KEY_TAB:
			page = 1 - page
			cursor = 0
		KEY_UP:
			cursor = maxi(cursor - 1, 0)
		KEY_DOWN:
			cursor = mini(cursor + 1, maxi(rows.size() - 1, 0))
		KEY_LEFT:
			if page == 1:
				kind_i = (kind_i + CATALOG_KINDS.size() - 1) % CATALOG_KINDS.size()
				cursor = 0
		KEY_RIGHT:
			if page == 1:
				kind_i = (kind_i + 1) % CATALOG_KINDS.size()
				cursor = 0
		KEY_ENTER, KEY_KP_ENTER:
			_activate(rows)
		KEY_Y:   # bag page: weapon into hand 2 (the Y button)
			if page == 0 and not rows.is_empty():
				var yid: int = rows[cursor]
				if model.hand(1) == yid and model.hand(0) != yid:
					model.unequip(yid)
					msg = "unequipped %s" % _name(yid)
				else:
					msg = ("equipped %s in hand 2 (Y)" % _name(yid)) if model.equip_hand(yid, 1) else "cannot equip in hand 2 (needs a weapon Soma can use, one copy per hand)"
				_apply()
		KEY_1, KEY_2, KEY_3, KEY_4:   # bag page: bullet soul into B / Up / Side / Down
			if page == 0 and not rows.is_empty():
				_equip_soul_slot(rows[cursor], k - KEY_1)
		KEY_BACKSPACE, KEY_DELETE:
			if page == 0 and not rows.is_empty():
				var id: int = rows[cursor]
				msg = ("removed %s" % _name(id)) if model.remove(id) else "cannot remove"
				_apply()
	_refresh()

const WEAPON_KIND := 3   # equipped weapon -> SomaAttack.set_weapon (ATTACK_AND_CANDLES.md 3b)

func _activate(rows: Array) -> void:
	if rows.is_empty():
		return
	var id: int = rows[cursor]
	if page == 1:
		msg = ("added %s" % _name(id)) if model.add(id) else "cannot add"
	elif model.is_equipped(id):
		model.unequip(id)
		msg = "unequipped %s" % _name(id)
	elif model.equip(id):
		msg = "equipped %s" % _name(id)
	else:
		msg = "cannot equip: " + model.refusal if ItemCatalog.kind(id) == DebugInventoryModel.SOUL_KIND else "cannot equip"
	_apply()

const SLOT_NAMES := ["B", "Up+B", "Side+B", "Down+B"]

# Keys 1..4 on the bag page: a bullet soul into that slot (moved there if it sits in another one). Other souls are refused with the reason.
func _equip_soul_slot(id: int, slot: int) -> void:
	if ItemCatalog.kind(id) != DebugInventoryModel.SOUL_KIND:
		msg = "keys 1-4 are for bullet souls"
		return
	var why := SomaSouls.refuse_reason(SomaSouls.key_of_item(id), SomaSouls.SLOT_KIND_BULLET)
	if why != "":
		msg = "cannot equip: " + why
		return
	model.unequip(id)
	model.equip(id, slot)
	msg = "equipped %s on %s" % [_name(id), SLOT_NAMES[slot]]
	_apply()

# Bag page: the owned copies. Catalog page: every named row of the current kind (global id = threshold + index).
func _rows() -> Array:
	if page == 0:
		return model.bag
	var k: int = CATALOG_KINDS[kind_i]
	var ids := []
	for i in ItemCatalog.table(k).size():
		ids.append(ItemCatalog.THRESHOLDS[k - 1] + i)
	return ids

func _name(id: int) -> String:
	var r := ItemCatalog.row(id)
	if r.has("name"):
		return str(r.name)
	return "%s #%d" % [_kind_name(id), ItemCatalog.local_index(id)]

func _kind_name(id: int) -> String:
	return ItemCatalog.KIND_NAMES.get(ItemCatalog.kind(id), "kind %d" % ItemCatalog.kind(id))

# Money: the player's gold (a view of save +0x348c, docs/SAVE.md), else the save.
func _gold() -> int:
	if player != null and player.get("gold") != null:
		return int(player.gold)
	return SaveData.current().gold()

func _refresh() -> void:
	var rows := _rows()
	cursor = clampi(cursor, 0, maxi(rows.size() - 1, 0))
	var s := "DEBUG INVENTORY - debug tool, not in the original game          Gold: %d G\n" % _gold()
	if page == 0:
		s += "[Bag]  Catalog\n\n"
	else:
		s += "Bag  [Catalog: %s]\n\n" % ItemCatalog.KIND_NAMES.get(CATALOG_KINDS[kind_i], "?")
	s += "   id  kind        name\n"
	var first := maxi(0, cursor - VISIBLE_ROWS / 2)
	for i in range(first, mini(rows.size(), first + VISIBLE_ROWS)):
		var id: int = rows[i]
		var mark := ">" if i == cursor else " "
		var eq := "  *" if page == 0 and model.is_equipped(id) else ""
		s += "%s %5d  %-12s %s%s\n" % [mark, id, _kind_name(id), _name(id), eq]
	if rows.is_empty():
		s += "  (empty)\n"
	if not rows.is_empty():
		var d := ItemDef.of(rows[cursor])
		if d != null:
			s += "\n%s: %s\n" % [d.item_name if d.item_name != "" else _kind_name(d.id), d.desc]
			for line in d.stat_lines():
				s += "  " + line + "\n"
	s += "\n%s\n" % msg
	s += "\nWorn stats (equipped armour, EquipStats.fold): %s\n" % _worn_summary()
	s += "Bag: %s\n" % _bag_summary()
	s += "\nUp/Down select   Enter equip / add (bullet soul -> B)   1-4 bullet soul -> B / Up / Side / Down   Backspace remove   Tab page   Left/Right kind   M music %s   F4 or Esc close" % ("off (now on)" if not BgmPlayer.muted else "on (now OFF)")
	text.text = s

# Equipped armour folded into the stat block (only the settled effects; EquipStats.NAMES), plus the regen rates.
func _worn_summary() -> String:
	var f := EquipStats.fold(model.equipped_defs())
	var parts := []
	for t in f["stat"]:
		parts.append("%s %s" % [EquipStats.stat_name(t), str(f["stat"][t])])
	for name in f["bonus"]:
		if f["bonus"][name] != 0:
			parts.append("%s %+d" % [name, f["bonus"][name]])
	if parts.is_empty():
		return "none"
	return ", ".join(parts)

func _bag_summary() -> String:
	var parts := []
	for i in model.bullet.size():
		parts.append("%s=%s" % [["B", "Up", "Side", "Down"][i], _name(model.bullet[i]) if model.bullet[i] != 0 else "-"])
	parts.append("enchant=%s" % (_name(model.enchant) if model.enchant != 0 else "-"))
	parts.append("RB=%s" % (_name(model.guardian) if model.guardian != 0 else "-"))
	return ", ".join(parts)
