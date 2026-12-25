# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/weapon_slash_test.gd
# Valmanway (row 0x11) cast object (docs/ATTACK_AND_CANDLES.md 3b): X spawns a chain of four slashes 0.08 s apart at the body centre - 24 dir, boxes by stage,
# scale / alpha life 0.1 s, damage = weapon ATK, re-hit by rec+0x28, MP and the 0.2 s cooldown, no body swing.
extends SceneTree
var th := TestHarness.new(self)


class Dummy extends Node2D:
	var hp := 1000.0
	var removed := false
	var got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -40), Vector2(16, 40))]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		return power

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/weaponset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	var world := Node2D.new()
	root.add_child(world)
	var pl := TestPlayerStub.new()
	pl.position = Vector2(100, 200)
	world.add_child(pl)
	var d := Dummy.new()
	d.position = Vector2(140, 200)   # 40 px ahead: inside box 1 of stage 0 (x +38..+72 from the slash at 76)
	world.add_child(d)
	var a := SomaAttack.new()
	pl.add_child(a)
	a.setup(pl, "", {"o1c": 8, "o1e": 8, "o24": 3}, 5.0, [d])
	th.check("equip Valmanway", a.set_weapon(ItemDef.of(51 + 0x11)) and a.no_swing)
	a.mp_cost = 3.0
	a.rehit_time = 0.25
	var mp0 := pl.mp
	th.check("X accepted, MP spent, no swing", a.request() and not a.attacking and absf(mp0 - pl.mp - 3.0) < 0.001)
	th.check("one slash at once", a.slashes.size() == 1)
	var s0: WeaponSlash = a.slashes[0]
	th.check("stage 0 at cast point - 24 dir", s0.stage == 0 and s0.position.is_equal_approx(Vector2(76, 180)), str(s0.position))
	var r := s0.hit_rects()
	th.check("stage 0 boxes: x 38..72, y +-25 and x 8..38, y -38..-18", r.size() == 2 and r[0].is_equal_approx(Rect2(114, 155, 34, 50)) and r[1].is_equal_approx(Rect2(84, 142, 30, 20)), str(r))
	th.check("cooldown 0.2 s refuses a second press", not a.request())
	# run 0.4 s at 60 fps
	var spawn_t := []
	var seen_ids := {s0.get_instance_id(): 0}
	for f in 24:
		a._physics_process(1.0 / 60.0)
		for s in a.slashes:
			if is_instance_valid(s):
				s.step(1.0 / 60.0)
		for s in a.slashes:
			if is_instance_valid(s) and not seen_ids.has(s.get_instance_id()):
				seen_ids[s.get_instance_id()] = s.stage
				spawn_t.append(f + 1)
	th.check("chain builds stages 1, 2, 3 (4 slashes)", seen_ids.values() == [0, 1, 2, 3], str(seen_ids.values()))
	th.check("stages 0.08 s apart (5 frames at 60 fps)", spawn_t.size() == 3 and spawn_t[0] >= 4 and spawn_t[0] <= 6, str(spawn_t))
	th.check("enemy hit with weapon ATK power", d.got.size() >= 1 and d.got.size() <= 2 and absf(d.got[0] - a.power()) < 0.001, str(d.got))
	# stage scale / flip
	var s1 := WeaponSlash.new()
	s1.setup(1, 1)
	var s3 := WeaponSlash.new()
	s3.setup(-1, 3)
	th.check("stage 1 scale 0.6, stage 3 scale 1.0", is_equal_approx(s1.scale0, 0.6) and is_equal_approx(s3.scale0, 1.0))
	th.check("odd stage box 2 below, left facing mirrors", s1.hit_rects()[1].position.y > 0.0 and s3.hit_rects()[0].position.x < 0.0, str(s3.hit_rects()))
	# life: boxes end at 0.09 s, object at 0.1 s + one frame
	var s := WeaponSlash.new()
	s.setup(1, 3)
	s.step(0.085)
	th.check("boxes live at 0.085 s", not s.hit_rects().is_empty())
	s.step(0.01)
	th.check("boxes gone at 0.095 s", s.hit_rects().is_empty() and s.state == 0)
	s.step(0.01)
	th.check("faded at 0.105 s", s.state == 1 and is_equal_approx(s.cur_scale, 0.3))
	s.step(0.01)
	th.check("removed the next frame", s.dead)
	# look and flight, start 0x8258f3f0: 640 px/s forward, frame 0 on its own pivot, additive, only the HEIGHT shrinks (vt+0x58), about the slash point
	for side in [1, -1]:
		var w := WeaponSlash.new()
		w.setup(side, 0)
		world.add_child(w)
		w.set_physics_process(false)
		if w.spr == null: w._ready()   # no frame has run yet
		w.position = Vector2(300, 100)
		var at0: Rect2 = w.hit_rects()[0]
		w.step(0.05)
		th.check("flies 640 px/s forward (%d), boxes with it" % side, is_equal_approx(w.position.x, 300.0 + 32.0 * side) and is_equal_approx(w.hit_rects()[0].get_center().x - at0.get_center().x, 32.0 * side), str(w.position))
		var q: Transform2D = w.global_transform.affine_inverse() * w.spr.global_transform
		var tl: Vector2 = q * (w.spr.offset if not w.spr.centered else w.spr.offset - Vector2(32, 32))
		th.check("frame 0 at (11, -39) from the slash point, height x 0.65 only", is_equal_approx(tl.x, 11.0 * side) and is_equal_approx(tl.y, -39.0 * 0.65) and is_equal_approx(absf(q.x.x), 1.0) and is_equal_approx(q.y.y, 0.65), str([tl, q]))
		var cm = w.spr.material
		th.check("additive", cm is ShaderMaterial and cm.shader == (OpdLoader.make_material(WeaponSlash.SPR_DIR, OpdLoader.BLEND_ADD) as ShaderMaterial).shader)
	world.queue_free()
	th.finish()
