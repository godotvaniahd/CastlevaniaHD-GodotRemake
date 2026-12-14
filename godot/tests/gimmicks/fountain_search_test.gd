# Headless test: godot --headless --path godot --script res://tests/gimmicks/fountain_search_test.gd   (docs/roadmap/M1/37 fountain, 48 searchSwitch)
extends SceneTree
var th := TestHarness.new(self)


func _stub() -> Node2D:
	var s := GDScript.new()
	s.source_code = "extends Node2D\nvar search_state := 1\nvar dead := false\nvar gold := 0\nvar mp := 0.0\nvar max_mp := 100.0\nvar mp_recovery := 0.0\nvar inventory := []\nfunc body_rect() -> Rect2:\n\treturn Rect2(position + Vector2(-4, -40), Vector2(8, 39))\n"
	s.reload()
	return s.new()

func _init() -> void:
	GameInput.setup()
	var p := _stub()
	root.add_child(p)
	var so := StageObjects.new()
	so.data = StageObjects.load_data("00_00")
	so.players = [p]
	root.add_child(so)
	var fountains: Array[GimmickFountain] = []
	var search: GimmickSearchSwitch
	for o in so.data.get("objects", []):
		if o.name == "menuSwitch":
			fountains.append(GimmickFountain.add_to(so, o))
		elif o.name == "searchSwitch":
			search = GimmickSearchSwitch.add_to(so, o)
	th.check("4 fountains in stage00_00", fountains.size() == 4, str(fountains.size()))
	await physics_frame

	# fountain: default box +-48 x 80, prompt only inside, RT opens the Grimoire, B closes it
	var f: GimmickFountain = fountains[0]
	var pressed := [false]
	f.use_pressed = func() -> bool: return pressed[0]
	var opened := []
	f.opened.connect(func(pl): opened.append(pl))
	th.check("fountain default box", f.half_w == 48 and f.box_h == 80)
	th.check("draw order: sparkles behind the book, kira over the book, rings over the kira (depths 0 / 5000 / 5032.768 / 5065.536)", f.pedestal.z_index == f.book.z_index and f.kira.z_index == f.book.z_index and f.kira.get_index() > f.book.get_index() and f.ring_node.z_index > f.kira.z_index and f.sparks[0].spr.z_index < f.book.z_index)
	p.position = f.position + Vector2(100, 0)
	await physics_frame
	th.check("no prompt outside", not f.prompt.visible)
	pressed[0] = true
	await physics_frame
	th.check("RT outside does nothing", opened.is_empty() and not f.menu_open)
	pressed[0] = false
	p.position = f.position + Vector2(47, 0)
	await physics_frame
	th.check("prompt inside (edge)", f.prompt.visible and f.prompt.text == "Open book")
	p.position = f.position + Vector2(0, -60)       # body centre = feet - 20.5, above the 80 px box
	await physics_frame
	th.check("no prompt above the box", not f.prompt.visible)
	p.position = f.position + Vector2(0, 20)        # feet below the box, body centre inside
	await physics_frame
	th.check("prompt by the body centre, not the feet", f.prompt.visible)
	p.position = f.position + Vector2(0, -50)
	SePlayer.played.clear()
	await th.wait_until(func(): return f.prompt.can_confirm(), 60, "book prompt open")
	pressed[0] = true
	await physics_frame
	pressed[0] = false
	th.check("RT inside plays SE 0xdd (the player's RT handler 0x825a1168)", SePlayer.played.has(SePlayer.cue(0xdd)), SePlayer.cue(0xdd))
	th.check("RT inside opens the menu", f.menu_open and opened.size() == 1 and opened[0] == p)
	th.check("open sets menu mode 1 (book opens after 0.6 s, tests/ui/grimoire_test.gd)", GameInput.menu_mode == 1)
	pressed[0] = true
	await physics_frame
	pressed[0] = false
	th.check("RT while open does nothing more", opened.size() == 1)
	var lo := 99
	var hi := 0
	for i in 400:   # 0x825c08c8(12, 20): rand % 8 + 12 = 12..19, never 20
		f._respawn_spark(f.sparks[0])
		lo = mini(lo, f.sparks[0].count)
		hi = maxi(hi, f.sparks[0].count)
	th.check("sparkle frame budget 12..19 (hi excluded)", lo == 12 and hi == 19, "%d..%d" % [lo, hi])
	await _check_book_return(f)

	# searchSwitch #104 of stage00_00: rect 32x32 at (480,1312), mode 0, item cat 14 + 2 = 7323 at (384,1256)
	th.check("searchSwitch params", search.mode == 0 and search.size == Vector2(32, 32) and search.item == 7323 and search.item_pos == Vector2(384, 1256), "%s %s %s" % [search.mode, search.item, search.item_pos])
	p.position = Vector2(480 + 40, 1312)
	await physics_frame
	th.check("outside: not fired", not search.done)
	var before := so.pickups.size()
	p.position = Vector2(480 + 10, 1312 + 10)
	await physics_frame
	th.check("inside: fired, pickup placed", search.done and so.pickups.size() == before + 1)
	var pk: Pickup = so.pickups[-1]
	th.check("item at p5,p6, persistent, not snapped", pk.id == 7323 and pk.position == Vector2(384, 1256) and pk.persistent)
	await physics_frame
	th.check("fires once", so.pickups.size() == before + 1)

	# modes
	var cases := {1: [7, 8, 9, 10, 0x18], 2: [10], 3: [0x21], 4: [0xc], 5: [0x16], 6: [0x16, 0x17, 0x18, 0x19, 10]}
	var ok := true
	for m in cases:
		for st in range(0, 0x30):
			if GimmickSearchSwitch.mode_matches(m, st) != (st in cases[m]):
				ok = false
	th.check("mode table", ok and GimmickSearchSwitch.mode_matches(0, 99) and not GimmickSearchSwitch.mode_matches(7, 1))

	# state-gated switch: stage00_02 #89 mode 5 = dive kick only
	var d2 := StageObjects.load_data("00_02")
	var s2: GimmickSearchSwitch
	var so2 := StageObjects.new()
	so2.players = [p]
	root.add_child(so2)
	for o in d2.objects:
		if o.name == "searchSwitch":
			s2 = GimmickSearchSwitch.add_to(so2, o)
	th.check("stage02 mode 5", s2.mode == 5)
	p.position = s2.position + Vector2(0, 20)   # body centre on the switch
	p.search_state = 1
	s2.update(0.016, [p])
	th.check("mode 5 ignores standing", not s2.done)
	p.search_state = 0x16
	s2.update(0.016, [p])
	th.check("mode 5 fires on dive kick", s2.done)
	th.finish()


## Step the host separately so completion and the next host update are observable.
func _check_book_return(f: GimmickFountain) -> void:
	f.set_physics_process(false)
	f.book.play("a001")
	f.close_menu()
	th.check("close releases input", not f.menu_open and GameInput.menu_mode == 0)
	f._physics_process(1.0 / 60.0)
	th.check("host checks before glyphs arrive", f.fx_state == 7 and f.book.animation == &"a001")
	th.check("prompt stays hidden during return", not f.prompt.visible)
	for ring: GimmickFountain.Ring in f.rings:
		th.check("letters snapped to ring", not ring.arrived.has(false))
		ring.arrived[-1] = false
		f._fx_process(1.0 / 60.0)
		th.check("wait for the last letter in each ring", f.book.animation == &"a001")
	f._fx_process(1.0 / 60.0)
	th.check("all letters ready starts book intro", f.book.animation == &"a004" and f.book.is_playing())
	f._fx_process(10.0)
	th.check("elapsed time cannot end a playing intro", f.fx_state == 7 and f.book.animation == &"a004")
	await th.wait_until(func() -> bool: return not f.book.is_playing(), 180, "book intro ends")
	th.check("completion waits for host update", f.fx_state == 7)
	f._fx_process(1.0 / 60.0)
	th.check("idle and looping book resume together", f.fx_state == 2 and f.book.animation == &"a001" and f.book.is_playing())
	f.set_physics_process(true)
