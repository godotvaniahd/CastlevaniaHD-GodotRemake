# Headless test: godot --headless --path godot --script res://tests/ui/page_turn_test.gd
# The exe makes a new page object for every sub-page and turns the book (0x82417e48): forward for param 0 (into a page), backward for param 1 (B). Pages that are modes of one
# MenuFrame here turn the same way: Shop catalog 0x3b <-> list 0x3c, Grimoire 0x11 <-> gear 0x12 / 0x13 <-> list 0x18, solo lobby 0x28 <-> 0x1e / 0x20, 0x1e <-> 0x1f.
extends SceneTree
var th := TestHarness.new(self)

# "f" / "b" / "-" : the turn that one action made
func _turn(f: MenuFrame, act: Callable) -> String:
	for i in 200: f.book.step(1.0 / 60.0)   # the last turn is over
	var old := f.book.current()
	act.call()
	var now := f.book.current()
	if now.is_empty() or (not old.is_empty() and now.l == old.l and now.r == old.r):
		return "-"
	return "f" if now.l == old.r else ("b" if now.r == old.l else "?")

func _init() -> void:
	SePlayer.enabled = false
	await th.setup()
	MenuInput.setup()
	var s := SaveData.new_game()
	s.acquire(ItemCatalog.THRESHOLDS[2] + 1, 1)
	SaveData.set_current(s)
	var sh := Shop.create(s, 1)
	root.add_child(sh)
	await process_frame
	th.check_eq("Shop: Buy opens the catalog on the same page, a category turns forward, B back, B closes the catalog", [_turn(sh, func(): sh._on_confirm(0)), _turn(sh, func(): sh._on_confirm(1)), _turn(sh, sh._on_back), _turn(sh, sh._on_back)], ["-", "f", "b", "-"])
	sh.queue_free()
	var g := Grimoire.create(s, false)
	root.add_child(g)
	await process_frame
	th.check_eq("Grimoire: Offensive forward, a slot forward, B back, B back", [_turn(g, func(): g._on_confirm(0)), _turn(g, func(): g.open_slot(0)), _turn(g, g._on_back), _turn(g, g._on_back)], ["f", "f", "b", "b"])
	g.queue_free()
	var l := SoloLobby.new()
	root.add_child(l)
	await process_frame
	th.check_eq("solo lobby: Change Characters forward, biography forward, back, B back; Select a Chapter forward, a pick back", [_turn(l, func(): l._lobby_confirm(0)), _turn(l, func(): l._open_bio(1)), _turn(l, func(): l.bio_input("menu_cancel")), _turn(l, l._on_back), _turn(l, func(): l._lobby_confirm(1)), _turn(l, func(): l._chapter_picked(1))], ["f", "f", "b", "b", "f", "b"])
	l.queue_free()
	th.finish()
