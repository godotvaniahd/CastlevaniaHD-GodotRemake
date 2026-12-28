# Headless test: godot --headless --path godot --script res://tests/enemies/dll_fcguillotine_test.gd   (docs/enemies/DLL_FcGuillotine.md)
# Values from the DLL (0x88c91548 param, 0x88c915c0 Load, 0x88c916e8 Init, 0x88c91768 Update): param -> variant (0 / 1 / 2, others 0) and anim speed ((p >> 4) & 0xff) x 0.1;
# anims down 4 / 2 / 0, up 5 / 3 / 1 swapped at the host anim end; percent attack 25 (Hard 50), flags 0x300a1; no gravity, no flip, removed on death.
extends SceneTree
const DIR := "res://assets/enemies_dlc/02/dll_fcgilo/fcgilo"
var th := TestHarness.new(self)

func _step(g: EnemyBase, n: int) -> void:
	for i in n:
		g._physics_process(1.0 / 60.0)

func _gil(param: int, hard := false) -> EnemyDllFcGuillotine:
	var g := EnemyDllFcGuillotine.new()
	g.position = Vector2(100, 100)
	g.param = param
	root.add_child(g)
	g.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_FcGuillotine")}, null, hard)
	return g

func _init() -> void:
	th.check("stats row in EnemyParam04", StageObjects._dlc_stats("DLL_FcGuillotine") != null)
	var g := _gil(0)
	_step(g, 1)
	th.check("param 0: variant 0, speed 1.0, down anim 4 first", g.variant == 0 and g.speed == 1.0 and g.anim_name == "a004" and g.state == EnemyDllFcGuillotine.S_DOWN, g.anim_name)
	th.check("flags 0x300a1, percent attack 25, no gravity, no flip", g.flags == 0x300a1 and g.contact_flags() == 0x300a1 and g.atk == 25.0 and not g.terrain.gravity_on and g.facing == g.art_dir)
	th.check("depth rule not replicated, part shown", g.spr.visible)
	# variant 0: down 5 x 3 = 15 ticks, up (13 + 14 + 15 + 15) = 57 ticks; the clock 0x823d3330 reports the end one tick earlier: 14 and 56
	var n := 0
	while g.anim_name == "a004" and n < 100:
		_step(g, 1)
		n += 1
	th.check("down anim 4 lasts 14 ticks (one already stepped) then the up anim 5", n >= 13 and n <= 14 and g.anim_name == "a005" and g.state == EnemyDllFcGuillotine.S_UP, "%d %s" % [n, g.anim_name])
	n = 0
	while g.anim_name == "a005" and n < 200:
		_step(g, 1)
		n += 1
	th.check("up anim 5 lasts 56 ticks then the down anim 4 again", n >= 56 and n <= 57 and g.anim_name == "a004" and g.state == EnemyDllFcGuillotine.S_DOWN, "%d %s" % [n, g.anim_name])
	# box: the 8 px blade edge at the bottom of the current frame
	_step(g, 13)
	var bs := g.boxes()
	th.check("box = the blade edge (frame 4: y 40..48 below the point)", bs.size() == 1 and absf(bs[0].position.y - 140.0) < 0.6 and absf(bs[0].size.y - 8.0) < 0.1, str(bs))
	# variant 1 (medium) and 2 (long, param 130 = speed 0.8)
	var m := _gil(1)
	_step(m, 1)
	th.check("param 1: variant 1, down anim 2", m.variant == 1 and m.anim_name == "a002")
	var l := _gil(130)
	_step(l, 1)
	th.check("param 130: variant 2 (down anim 0), speed 0.8", l.variant == 2 and l.anim_name == "a000" and absf(l.speed - 0.8) < 0.0001, "%s %s" % [l.anim_name, l.speed])
	n = 0
	while l.anim_name == "a000" and n < 200:
		_step(l, 1)
		n += 1
	th.check("variant 2 down: (24 - 1) ticks / 0.8 = 29 updates (one already stepped), then up anim 1", n >= 28 and n <= 29 and l.anim_name == "a001", "%d" % n)
	var o := _gil(2)
	th.check("param 3 / 7: variant 0 (others 0)", _gil(3).variant == 0 and _gil(7).variant == 0 and o.variant == 2)
	var h := _gil(0, true)
	th.check("Hard: power 50", h.atk == 50.0 and h.power == 50.0)
	# death: the DLL has no handler: removed at once, nothing drawn
	g.kill()
	_step(g, 2)
	th.check("death: removed, hidden, no boxes", g.removed and not g.spr.visible and g.boxes().is_empty())
	for k in root.get_children():
		k.queue_free()
	await process_frame
	await process_frame
	th.check("no node left behind", root.get_children().size() == 0)
	th.finish()
