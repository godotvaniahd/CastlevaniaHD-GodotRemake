# Headless: godot --headless --path godot -s res://tests/combat/hit_spark_test.gd
# Hit spark (COMBAT.md "Hit spark"): effect type -> p_com00 anim (ctor table 0x8222d758), spawned on a damaging enemy hit, freed when done.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	th.check("no element -> anim 0x3f hit", HitSpark.anim_for(0) == 0x3f)
	th.check("ice -> hit_ice", HitSpark.anim_for(0x200) == 0x0e)
	th.check("elect -> hit_inazuma", HitSpark.anim_for(0x400) == 0x0f)
	th.check("dark -> hit_noroi", HitSpark.anim_for(0x1000) == 0x10)
	th.check("light -> hit_hikari", HitSpark.anim_for(0x800) == 0x11)
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _run() -> void:
	if not FileAccess.file_exists(HitSpark.DIR + "/object.json"):
		print("skip spawn checks (fx not built)")
	else:
		var z = load("res://enemies/zombie/enemy_zombie.gd").new()
		var w := Node2D.new()
		root.add_child(w)
		z.process_mode = Node.PROCESS_MODE_DISABLED   # not set up (no sprite frames); set_physics_process before add_child is undone at _ready
		w.add_child(z)
		z.max_hp = 100.0; z.hp = 100.0
		z.receive_hit(50.0)
		var sp: Array = w.get_children().filter(func(c): return c is HitSpark)
		th.check("enemy hit spawns one spark", sp.size() == 1)
		if sp.size() == 1:
			th.check("generic spark anim a063", sp[0].animation == "a063")
			var t := 0
			while is_instance_valid(sp[0]) and t < 300:
				await process_frame
				t += 1
			th.check("spark freed after its anim (%d frames)" % t, not is_instance_valid(sp[0]))
	th.finish()
