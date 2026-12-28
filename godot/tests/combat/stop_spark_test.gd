# Headless test: godot --headless --path godot/godot --script res://tests/combat/stop_spark_test.gd
# A flying weapon that is stopped by a wall or a guard shows 0x82228d38(pos, 0x20, 0, mode 1): the generic spark (p_com00 anim 0x3f) in palette row 0xd5 with SE 0x2a at the same point
# (callers 0x82528f28 / 0x82529040 Gurkha soul, 0x82582ff8 / 0x825831a8 Heaven's Sword, 0x82565760 its art, 0x8258d070 gun bullet, 0x8258c538 / 0x8258edb0 thrown weapons, Tomahawk).
# Until 2026-12-28 ours had the spark's own colours, and the first four were silent.
extends SceneTree
var th := TestHarness.new(self)

func _one(what: String, make: Callable) -> void:
	var w := Node2D.new()
	w.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(w)
	SePlayer.played.clear(); SePlayer.played_pos.clear(); SePlayer.recent.clear()
	make.call(w)
	var sp: Array = w.get_children().filter(func(c: Node) -> bool: return c is HitSpark)
	th.check_eq(what + ": one spark, anim 0x3f", sp.map(func(c: HitSpark) -> String: return String(c.animation)), ["a063"])
	if sp.size() == 1:
		th.check_eq(what + ": palette row 0xd5", sp[0].material.get_shader_parameter("palette_offset"), 0xd5)
		var k := SePlayer.played.find(SePlayer.cue(0x2a))
		th.check(what + ": SE 0x2a", k >= 0)
		if k >= 0: th.check_eq(what + ": the sound is at the spark", SePlayer.played_pos[k], sp[0].position)
	w.free()

func _init() -> void:
	SePlayer.enabled = false
	await process_frame
	_one("Tomahawk", func(w: Node2D) -> void:
		var o := WeaponTomahawk.new(); o.setup(1); o.position = Vector2(300, 200); w.add_child(o); o.struck(true))
	_one("Throwing Sickle", func(w: Node2D) -> void:
		var o := WeaponThrown.new(); o.setup(0x43, 1); o.position = Vector2(300, 200); w.add_child(o); o.stop())
	_one("gun bullet on a guard", func(w: Node2D) -> void:
		var o := WeaponGunShot.new(); o.setup(1, Vector2(300, 200), false); w.add_child(o); o.struck(true))
	_one("Gurkha soul", func(w: Node2D) -> void:
		var o := SomaSoulGurkha.new(); o.setup_soul(1, 1, 10.0); o.position = Vector2(300, 200); w.add_child(o); o._stop(Vector2(310, 200)))
	_one("Heaven's Sword", func(w: Node2D) -> void:
		var o := AlucardHeavensSword.new(); o.setup_sword(1, func() -> Vector2: return Vector2(300, 200), Vector2(300, 200), false); w.add_child(o); o.state = 0; o._contact_turn())
	# every other direct spark goes through the same helper; the plain one stays for the Globus bounce (0x8222d6d0 itself, no palette row)
	# a hit on a player without an element: neutral row too; blunt (0x40) keeps the spark's own colours
	for c in [[0, 0xd5], [0x40, null], [0x400, null]]:
		var w := Node2D.new(); root.add_child(w)
		var s := HitSpark.spawn_hit(w, Vector2.ZERO, c[0])
		th.check_eq("flags 0x%x: palette row" % c[0], s.material.get_shader_parameter("palette_offset"), c[1])
		w.free()
	var plain := []
	_scan("res://characters", plain)
	th.check_eq("plain sparks of characters", plain, ["shanoa_globus.gd"])
	th.finish()

func _scan(dir: String, out: Array) -> void:
	for d in DirAccess.get_directories_at(dir): _scan(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and "AttackFx.hit_spark(" in FileAccess.get_file_as_string(dir.path_join(f)): out.append(f)
	out.sort()
