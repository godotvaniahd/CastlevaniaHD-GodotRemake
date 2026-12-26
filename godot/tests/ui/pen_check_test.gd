# The pen's check mark on pages that stay open (0x823dca50(t) sets it, 0x823dcb20 ends it t s after its animation, t = -1 never; 0x823dc940 = every pen move or return to
# the rows clears it): docs/menus/shared-widgets.md "Pen check". Read in the input routines of the pages (0x82427ea0, 0x82424a08, 0x823f5108, 0x823e6eb0, 0x823e8500).
# godot --headless --fixed-fps 60 --path godot --script res://tests/ui/pen_check_test.gd
extends SceneTree
var th: TestHarness

func _wait(s: float) -> void:
	for i in int(s * 60.0): await process_frame

func _init() -> void:
	SePlayer.enabled = false
	await process_frame
	th = TestHarness.new(self)
	var sv := SaveData.new()
	SaveData.set_current(sv)
	# Screen Settings: Member Windows stays checked while its value is open; Defaults 2.0 s after the animation
	var s := ScreenSettings.create(sv, true)
	root.add_child(s)
	await process_frame
	s.handle("menu_ok")
	await _wait(1.5)
	th.check_eq("Screen: the row stays checked while its value is edited", String(s.pen.animation), "a001")
	s.handle("menu_cancel")
	th.check_eq("Screen: back to the rows clears it", String(s.pen.animation), "a000")
	s.handle("menu_down")
	s.handle("menu_ok")
	await _wait(2.0)
	th.check_eq("Screen: Defaults still checked after 2.0 s", String(s.pen.animation), "a001")
	await _wait(0.5)
	th.check_eq("Screen: Defaults cleared 2.0 s after the animation", String(s.pen.animation), "a000")
	s.handle("menu_ok")
	await _wait(0.5)
	s.handle("menu_down")
	th.check_eq("Screen: a cursor move clears it at once", String(s.pen.animation), "a000")
	s.handle("menu_up")
	s.handle("menu_ok")
	await _wait(1.0)
	s.handle("menu_ok")   # again: the time starts afresh
	await _wait(1.5)
	th.check_eq("Screen: Defaults twice: the time starts afresh", String(s.pen.animation), "a001")
	s.queue_free()
	# Camera Settings
	var c := CameraSettings.create(sv, true)
	root.add_child(c)
	await process_frame
	c.handle("menu_ok")
	await _wait(1.0)
	th.check_eq("Camera: Transition Time stays checked while edited", String(c.row_pen.animation), "a001")
	c.handle("menu_ok")
	th.check_eq("Camera: back to the rows clears it", String(c.row_pen.animation), "a000")
	c.handle("menu_down")
	c.handle("menu_ok")
	c.handle("menu_ok")
	await _wait(1.0)
	th.check_eq("Camera: row and slot stay checked in the zoom list", [String(c.row_pen.animation), String(c.slot_pen.animation)], ["a001", "a001"])
	c.handle("menu_cancel")
	th.check_eq("Camera: back to the slots clears the slot's check only", [String(c.row_pen.animation), String(c.slot_pen.animation)], ["a001", "a000"])
	c.handle("menu_cancel")
	th.check_eq("Camera: back to the rows clears the row's", String(c.row_pen.animation), "a000")
	c.queue_free()
	# Window Settings
	var w := WindowSettings.create(sv, true)
	root.add_child(w)
	await process_frame
	w.handle("menu_ok")
	await _wait(1.0)
	th.check_eq("Window: a colour stays checked while edited", String(w.pen.animation), "a001")
	w.handle("menu_cancel")
	th.check_eq("Window: the end of the edit clears it", String(w.pen.animation), "a000")
	w.row = 7
	w.handle("menu_ok")
	await _wait(2.0)
	th.check_eq("Window: Defaults still checked after 2.0 s", String(w.pen.animation), "a001")
	await _wait(0.5)
	th.check_eq("Window: Defaults cleared 2.0 s after the animation", String(w.pen.animation), "a000")
	w.queue_free()
	# Controller Settings: Defaults
	var k := ControllerSettings.create(sv, true)
	root.add_child(k)
	await process_frame
	k.list.index = ControllerSettings.ROW_DEFAULTS
	k.list.handle("menu_ok")
	await _wait(2.0)
	th.check_eq("Controller: Defaults still checked after 2.0 s", String(k.list.pen.animation), "a001")
	await _wait(0.5)
	th.check_eq("Controller: Defaults cleared 2.0 s after the animation", String(k.list.pen.animation), "a000")
	k.list.handle("menu_ok")
	await _wait(0.5)
	k.list.handle("menu_down")
	th.check_eq("Controller: a cursor move clears it at once", String(k.list.pen.animation), "a000")
	k.queue_free()
	await process_frame
	th.finish()
