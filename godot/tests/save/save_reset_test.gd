# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/save/save_reset_test.gd
# Reset Save (ours, QoL, V 2026-12-08): SaveData.reset_save() wipes to a fresh new game and persists; the Help & Options >
# Settings "Reset Save" row confirms first (Yes / No) and only wipes on Yes. (docs/SAVE.md, docs/menus/help-options.md)
extends SceneTree
var th := TestHarness.new(self)

func _dirty() -> SaveData:   # a save that differs from a fresh new game in progress and settings
	var s := SaveData.new_game()
	s.set_gold(4321)
	s.acquire(2000, 1)              # learned a spell
	s.set_cleared(1, false)         # cleared chapter 1 (normal)
	s.block[SaveData.O_BUTTONS] = 7 # remapped a button away from the default (2)
	return s

func _init() -> void:
	SaveData.path = "user://test_save/savedata_reset_test.rchd"                    # never touch a real save
	MenuInput.setup()

	# --- reset_save(): fresh new game, current replaced, file written
	SaveData.set_current(_dirty())
	SaveData.current().init_character(2, ItemCatalog.START_EQUIPMENT["Alucard"])
	SaveData.sel_char = 2   # Alucard was the selected character before the reset
	var ok := SaveData.reset_save()
	th.check("reset_save() wrote the file", ok)
	var s := SaveData.current()
	th.check_eq("selection back to Soma (Alucard has no start equipment on the fresh save)", [SaveData.sel_char, s.char_initialized(2)], [SaveData.SOMA, false])
	th.check("current is the fresh save", s.gold() == 0 and s.count(2000) == 0 and not s.cleared(1, false))
	th.check("settings back to defaults (button 0 = 2, volumes 100)", s.byte_at(SaveData.O_BUTTONS) == 2 and s.byte_at(SaveData.O_VOLUMES) == 100)
	th.check("Soma start equipment restored (Skeleton soul level 1)", s.count(1674) == 1 and s.char_initialized(1))
	var r := SaveData.load_file(SaveData.path)
	th.check("the written file reloads as a fresh save", r != null and r.gold() == 0 and not r.cleared(1, false))

	# --- the Settings list carries a "Reset Save" row, last
	SaveData.set_current(_dirty())
	var h := HelpOptions.create(SaveData.current(), false, HelpOptions.Mode.SETTINGS)
	root.add_child(h)
	await process_frame
	var ids := h.list.rows.map(func(r): return r.id)
	th.check_eq("Reset Save is the last Settings row", [ids.has("reset_save"), ids[ids.size() - 1]], [true, "reset_save"])

	# --- No / Back: the save is untouched
	h.list.index = ids.find("reset_save")
	h.list.confirm()
	await process_frame
	th.check("confirm opens the Yes / No popup, list waits", h.reset_popup != null and not h.list.active)
	th.check_eq("popup is a Yes / No card", [h.reset_popup.type, h.reset_popup.text().begins_with("Erase all save data")], [LobbyPopup.TYPE_YES_NO, true])
	h._on_reset_answer(2)   # No
	await process_frame
	th.check("No: popup gone, list active again", h.reset_popup == null and h.list.active)
	th.check("No: the save still has the dirtied progress", SaveData.current().gold() == 4321 and SaveData.current().cleared(1, false))

	# --- Yes: the save is wiped
	h.list.confirm()
	await process_frame
	h._on_reset_answer(1)   # Yes
	await process_frame
	th.check("Yes: popup gone, list active again", h.reset_popup == null and h.list.active)
	th.check("Yes: the save is a fresh new game", SaveData.current().gold() == 0 and not SaveData.current().cleared(1, false))
	th.check("Yes: the page now edits the fresh save", h.save == SaveData.current())

	# --- the page underneath: Help & Options must not keep the dropped save (its next Settings page would edit that one)
	SaveData.set_current(_dirty())
	var top := HelpOptions.create(SaveData.current(), false)
	root.add_child(top)
	await process_frame
	top.list.index = top.list.rows.map(func(r): return r.id).find("settings")
	top._on_confirm(top.list.index)
	await process_frame
	top.sub._on_reset_answer(1)
	top.sub._on_back()
	await process_frame
	th.check("back on Help & Options: it uses the fresh save", top.save == SaveData.current())
	top._on_confirm(top.list.index)
	await process_frame
	top.sub._on_confirm(top.sub.list.rows.map(func(r): return r.id).find("sound"))
	await process_frame
	top.sub.sub.set_volume(0, 37)
	th.check_eq("a volume set afterwards goes into the current save", int(SaveData.current().block[SaveData.O_VOLUMES]), 37)
	top.queue_free()
	h.queue_free()
	await process_frame
	th.finish()
