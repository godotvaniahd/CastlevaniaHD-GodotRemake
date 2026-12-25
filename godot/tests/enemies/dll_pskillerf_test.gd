# Headless test: godot --headless --path godot --script res://tests/enemies/dll_pskillerf_test.gd   (docs/enemies/DLL_PSkillerf.md)
# Values from the DLL (0x8871xxxx): wait 2 s (Hard 1), swim 2..3 s accelerating to 59.94 (Hard 89.91) at 71.856 (Hard 107.78), brake 2.5 x accel, wall probes 32 px ahead at y + 16,
# forward ray > 16, turn anim then the other way, death = frame 14 fading over 0.8 s with 3 puffs.
extends SceneTree
const DIR := "res://assets/enemies_dlc/04/dll_pskillerf/uo"
var th := TestHarness.new(self)

func _hit() -> StageHit:   # 60 x 12 tiles, free water; solid walls (type 2) in columns 2 and 40
	var h := StageHit.new()
	h.w = 60
	h.h = 12
	h.data.resize(60 * 12 * 2)
	for y in 12:
		for x in 60:
			h.data[(y * 60 + x) * 2] = 1
			h.data[(y * 60 + x) * 2 + 1] = 2 if (x == 2 or x == 40) else 0
	return h

func _fish(pos: Vector2, facing: int, hard := false) -> EnemyDllPSkillerf:
	var f := EnemyDllPSkillerf.new()
	f.position = pos
	f.facing = facing
	f.hit = _hit()
	root.add_child(f)
	f.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_PSkillerf")}, null, hard)
	return f

func _step(b: EnemyBase, n: int) -> void:
	for i in n:
		b._physics_process(1.0 / 60.0)

func _init() -> void:
	SePlayer.enabled = false
	# the frame pivot (28, 16) of p_uo sits on the object point (0x823d34e0 box - pivot, the draw 0x823d69e0): art x -28..36 / -36..28, body box 32 x 16 about the point (y -6..10)
	for face in [1, -1]:
		var pv := _fish(Vector2(700, 300), face)
		pv._ensure_init()
		pv._set_anim(1, true)
		var tex: Vector2 = pv.spr.sprite_frames.get_frame_texture("a001", 0).get_size()
		var left: float = pv.spr.position.x + pv.spr.offset.x
		th.check_eq("art about the pivot, facing %d" % face, [left, pv.spr.position.y + pv.spr.offset.y, tex], [-28.0 if pv.spr.flip_h == false else -36.0, -16.0, Vector2(64, 40)])
		th.check_eq("body box about the point, facing %d" % face, pv.hurt_boxes(), [Rect2(pv.position + Vector2(-16, -6), Vector2(32, 16))])
		pv.free()
	var f := _fish(Vector2(300, 100), 1)
	_step(f, 1)
	th.check("state 0 -> wait", f.state == EnemyDllPSkillerf.S_WAIT and f.dir == 1.0)
	_step(f, 118)
	th.check("waits 2 s (still waiting at 1.98 s)", f.state == EnemyDllPSkillerf.S_WAIT, str(f.clock))
	_step(f, 4)
	th.check("then swims", f.state == EnemyDllPSkillerf.S_SWIM)
	_step(f, 2)
	th.check("swim anim 1, speed grows by 71.856 dt", f.spr.animation == "a001" and absf(f.spd - 71.85606 * 2.0 / 60.0) < 0.3, str(f.spd))
	_step(f, 60)
	th.check("speed capped at 59.94, velocity = speed x dir", absf(f.spd - 59.94) < 0.01 and absf(f.vel.x - 59.94) < 0.01, str(f.vel))
	# Hard
	var hf := _fish(Vector2(300, 100), -1, true)
	_step(hf, 62 + 30)
	th.check("Hard waits 1 s, swims left, max 89.91", hf.state == EnemyDllPSkillerf.S_SWIM and hf.dir == -1.0 and hf.max_spd == 89.91, str(hf.state))
	# swim time 2..3 s, then it brakes and ends
	var g := _fish(Vector2(300, 100), 1)
	var n := 0
	while g.state != EnemyDllPSkillerf.S_SWIM and n < 400:
		_step(g, 1)
		n += 1
	var t0 := n
	while g.state == EnemyDllPSkillerf.S_SWIM and n < 1200:
		_step(g, 1)
		n += 1
	var swim_s := float(n - t0) / 60.0
	th.check("swim round lasts about 2..3 s + braking + turn", swim_s > 2.0 and swim_s < 4.5, str(swim_s))
	# wall: probe at x + 32 reaches column 40 (x 640..655) at x = 608; the fish stops, plays the turn anim and swims back
	var w := _fish(Vector2(560, 100), 1)
	n = 0
	while not (w.state == EnemyDllPSkillerf.S_SWIM and w.sub == 2) and n < 2400:
		_step(w, 1)
		n += 1
	th.check("turns at the wall: probe cell reached", w.sub == 2 and w.spr.animation == "a002" and w.vel == Vector2.ZERO and w.position.x > 540.0 and w.position.x <= 640.0, str(w.position))
	var d0 := w.dir
	n = 0
	while w.sub == 2 and n < 200:   # the turn anim ends in the engine animation clock: let real physics frames run
		await physics_frame
		n += 1
	th.check("after the turn anim: dir flipped, swim anim", w.dir == -d0 and w.spr.animation != "a002", str(w.dir))
	# forward ray: at speed > half max, a wall closer than 16 px ahead of the probe starts the brake
	var r := _fish(Vector2(500, 100), 1)
	r.state = EnemyDllPSkillerf.S_SWIM
	r.sub = 1
	r.spd = 50.0
	r.dur = 3.0
	r.dir = 1.0
	r.wall_r = false
	var ray := r._ray_ahead()
	th.check("ray distance from (x + 32, y + 16) to the wall cell (16 px line sampling: first sample inside the cell is 644)", absf(ray - 112.0) < 0.5, str(ray))
	# death
	var d := _fish(Vector2(300, 100), 1)
	_step(d, 2)
	var before := root.get_child_count()
	d.kill()
	_step(d, 1)
	th.check("death: frame 14 shown, 3 puffs spawned", d.spr.animation == "a900" and d.spr.visible and root.get_child_count() == before + 3, str(root.get_child_count() - before))
	th.check("no boxes in the death state", d.boxes().is_empty())
	_step(d, 30)
	th.check("fading", d.spr.modulate.a < 1.0 and d.spr.modulate.a > 0.0 and not d.removed, str(d.spr.modulate.a))
	_step(d, 25)
	th.check("gone after 0.8 s", d.removed and not d.spr.visible)
	for i in 90:
		await physics_frame
	var left := root.get_children().filter(func(c): return (c is FxSprite or c is DllPuff) and is_instance_valid(c) and not c.is_queued_for_deletion())
	th.check("puffs free themselves", left.is_empty(), str(left.size()))
	th.finish()
