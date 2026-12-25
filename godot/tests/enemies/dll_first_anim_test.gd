# Headless test: godot --headless --path godot --script res://tests/enemies/dll_first_anim_test.gd
# Load starts part 0 with anim 0 looped (vt+0x388(0, 1, 0)): every DLC enemy that keeps anim 0 at speed 1 must show more than one picture of it.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	create_timer(100.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	var tg := Node2D.new()
	tg.position = Vector2(5000, 5000)
	root.add_child(tg)
	for n in ["DLL_FCzombi", "DLL_FCghost", "DLL_FCskl", "DLL_FCnomi", "DLL_FuKetsugan", "DLL_FuKyokotsu", "DLL_FuSimon", "DLL_FuFugubara", "DLL_FuHiguruma", "DLL_PSgaibon"]:
		var cls = StageObjects.CLASSES.get(n, StageObjects.STATIC_CLASSES.get(n))
		var e: EnemyDllBase = cls.new()
		e.position = Vector2(100, 100)
		e.facing = 1
		root.add_child(e)
		e.setup("res://assets/enemies_dlc/" + StageObjects.DLC_SPRITES[n], {"stats": StageObjects._dlc_stats(n)}, tg)
		for i in 3: await physics_frame
		if n == "DLL_FuHiguruma": e._anim(0, 1.0)   # held at speed 0 until its walk
		var seen := {}
		for i in 90:
			await physics_frame
			if e.spr.animation == &"a000": seen[e.spr.frame] = true
		th.check(n + " moves on anim 0", seen.size() > 1, "%s of %d" % [seen.keys(), e.sf.get_frame_count("a000")])
		e.queue_free()
	th.finish()
