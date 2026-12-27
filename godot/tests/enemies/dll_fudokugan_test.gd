# Headless test: godot --headless --path godot --script res://tests/enemies/dll_fudokugan_test.gd   (docs/enemies/DLL_FuDokugan.md)
# Values from the DLL (0x891918a8 .. 0x89194380): room probes grow 8 px per update, links to DLL_FuKyokotsu / DLL_FuRyukibi at their set.dat points, hold 1.5 s (Hard 1.0),
# hover 60 px/s (Hard 80) with the y weave sin(t x 2 pi x 0.667) x 36 (period 1.5 s), aimed shot 0.7 / 0.8 s into the open frame, souls released by a companion's death,
# rain after 15 s + 1.5 s with both souls, 8 s of shots every 0.4 s at 90 px/s, death 3 s with five effects.
extends SceneTree
const DIR := "res://assets/enemies_dlc/03/dll_dokugan/dokugan"
const DT := 1.0 / 60.0
var th := TestHarness.new(self)

class Comp extends Node2D:
	var pub_dead := false
	var pub_pos := Vector2.ZERO

func _step(e: EnemyBase, n: int) -> void:
	for i in n:
		e._physics_process(DT)

var finds: Array = []
var comps := {}

func _find(n: String, pt: Vector2, _me: Node) -> Node2D:
	finds.append([n, pt])
	return comps.get(n, null)

func _d(pos: Vector2, target: Node2D, hard := false) -> EnemyDllFuDokugan:
	var z := EnemyDllFuDokugan.new()
	z.position = pos
	z.facing = 1
	z.room_at = func(p: Vector2) -> int: return 1 if p.y < 5000.0 else 2
	z.find_enemy = _find
	root.add_child(z)
	z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_FuDokugan")}, target, hard)
	return z

func _to_hover(d: EnemyDllFuDokugan) -> void:   # run the init pass with probe results and the links, then wait for the hold
	_step(d, 2)
	d.p_wall_l_ofs.x = -24.0
	d.p_wall_r_ofs.x = 40.0
	d.p_ceil_ofs.y = -16.0
	d.p_floor_ofs.y = 24.0
	d.r_wall_l = 5
	d.r_wall_r = -3
	d.r_ceil = 2
	d.r_floor = -4
	_step(d, 8)

func _init() -> void:
	var t := Node2D.new()
	root.add_child(t)
	t.position = Vector2(9000, 9000)   # other room
	comps = {}
	finds.clear()
	var d := _d(Vector2(400, 300), t)
	_step(d, 2)
	th.check("state 0 sub 1 after the first updates: the four room probes are on at 8 px", d.state == 0 and d.sub == 1 and d.p_wall_l and d.p_wall_r and d.p_ceil and d.p_floor, "%s %s" % [d.state, d.sub])
	# probes grow by 8 px per update while no hit
	var l0 := d.p_wall_l_ofs.x
	var r0o := d.p_wall_r_ofs.x
	var c0 := d.p_ceil_ofs.y
	var f0 := d.p_floor_ofs.y
	d.r_wall_l = 0
	d.r_wall_r = 0
	d.r_ceil = 0
	d.r_floor = 0
	_step(d, 3)
	th.check("each probe grows 8 px per update while it finds nothing", d.p_wall_l_ofs.x == l0 - 24.0 and d.p_wall_r_ofs.x == r0o + 24.0 and d.p_ceil_ofs.y == c0 - 24.0 and d.p_floor_ofs.y == f0 + 24.0, "%s %s %s %s" % [d.p_wall_l_ofs, d.p_wall_r_ofs, d.p_ceil_ofs, d.p_floor_ofs])
	# all four hit -> bounds: min = left + 16, max = right - 32, then it waits for the companions
	d.p_wall_l_ofs.x = -24.0
	d.p_wall_r_ofs.x = 40.0
	d.r_wall_l = 5
	d.r_wall_r = -3
	d.r_ceil = 2
	d.r_floor = -4
	_step(d, 1)
	th.check("bounds: left wall x + 16 = (-24 + 5 + 400) + 16, right wall x - 32 = (40 - 3 + 400) - 32, probes off", d.bound_min == 397.0 and d.bound_max == 405.0 and not d.p_wall_l and not d.p_floor, "%s %s" % [d.bound_min, d.bound_max])
	_step(d, 10)
	th.check("no companion found: stays in state 0 and asks for DLL_FuKyokotsu at (3872, 1248)", d.state == 0 and finds.size() > 0 and finds[0][0] == "DLL_FuKyokotsu" and finds[0][1] == Vector2(3872, 1248), str(finds.slice(0, 1)))
	var kyo := Comp.new()
	var ryu := Comp.new()
	comps = {"DLL_FuKyokotsu": kyo, "DLL_FuRyukibi": ryu}
	kyo.position = Vector2(3872, 1248)
	ryu.position = Vector2(608, 688)
	root.add_child(kyo)
	root.add_child(ryu)
	_step(d, 8)
	th.check("both links found -> state 1", d.state == EnemyDllFuDokugan.S_WAIT and d.comp[0] == kyo and d.comp[1] == ryu, "%s" % d.state)
	var asked_r := false
	for f in finds:
		if f[0] == "DLL_FuRyukibi" and f[1] == Vector2(608, 688):
			asked_r = true
	th.check("DLL_FuRyukibi asked at (608, 688)", asked_r)
	_step(d, 10)
	th.check("wait: the target is in another room", d.state == EnemyDllFuDokugan.S_WAIT)
	t.position = Vector2(500, 300)
	_step(d, 2)
	th.check("target in the room -> hold (state 7)", d.state == EnemyDllFuDokugan.S_HOLD, str(d.state))
	_step(d, 89)
	th.check("hold lasts 1.5 s", d.state == EnemyDllFuDokugan.S_HOLD)
	_step(d, 4)
	th.check("then hover", d.state == EnemyDllFuDokugan.S_HOVER, str(d.state))
	# hover: moves 60 px/s along dir, y weave
	var x0 := d.position.x
	d.dir = 1.0
	d.bound_max = 100000.0
	d.bound_min = -100000.0
	_step(d, 30)
	th.check("hover speed 60 px/s (half a second = 30 px)", absf((d.position.x - x0) - 30.0) < 1.5, str(d.position.x - x0))
	var maxy := 0.0
	for i in 90:
		_step(d, 1)
		maxy = maxf(maxy, absf(d.weave_y))
	th.check("weave amplitude 36", maxy > 35.0 and maxy <= 36.001, str(maxy))
	# turn at the bound
	d.bound_max = d.off.x + 5.0
	_step(d, 10)
	th.check("turns at the right bound", d.dir < 0.0, str(d.dir))
	d.bound_max = 100000.0
	# shot: the aimed shot needs the open frame, a target pick at the close frame, and 0.7 / 0.8 s
	var saw_shot := false
	var guard := 0
	while d.shots_requested == 0 and guard < 1500:
		await physics_frame   # the engine steps the node (the sprite animation advances only that way)
		guard += 1
	saw_shot = d.shots_requested > 0
	th.check("an aimed shot leaves during the open frame", saw_shot, str(guard))
	if saw_shot:
		var s: Dictionary = d.shot_log[0]
		th.check("shot id 0x56 mode 1 flags 0x40001102 life 5, velocity = target - start", s.id == 0x56 and s.mode == 1 and s.flags == 0x40001102 and s.life == 5.0 and s.vel.is_equal_approx(t.position - s.pos), str(s))
		th.check("start = (x + dir x 10, y + 16)", is_equal_approx(s.pos.y, s.own.y + 16.0) and is_equal_approx(absf(s.pos.x - s.off_x), 10.0), str(s.pos))
	th.check("one shot per open frame (not repeated at once)", d.shots_requested == 1, str(d.shots_requested))
	# souls: a companion dies
	kyo.pub_dead = true
	kyo.pub_pos = Vector2(3000, 1000)
	var n0 := d.shots_requested
	_step(d, 60)
	th.check("soul 1 released: 20 wisps over 2 s at the companion", d.soul_state[0] == 2 and d.soul_count[0] >= 9, "%s %s" % [d.soul_state[0], d.soul_count[0]])
	_step(d, 60 * 9)
	th.check("soul 1 arrives after 9 s: souls 1, visible", d.souls == 1 and d.soul_vis[0] and d.soul_state[0] == 4, "%s %s" % [d.souls, d.soul_state[0]])
	var flash: Array = d.shot_log.filter(func(r) -> bool: return r.id == 0x59 and r.mode == 5)
	th.check("arrival flash 1 at (352, 1584) (table 0x89181d6c + 8 x souls)", flash.size() == 1 and flash[0].pos == Vector2(352, 1584), str(flash.map(func(r): return r.pos)))
	var wisps := 0
	for s in d.shot_log:
		if s.id == 0x59 and s.mode == 4:
			wisps += 1
	th.check("exactly 20 wisp records", wisps == 20, str(wisps))
	_step(d, 90)
	var anchor := d.position + Vector2(d.dir * 32.0, -48.0)
	th.check("soul 1 follows the head to (dir x 32, -48)", d.soul_pos[0].distance_to(anchor) < 40.0, "%s %s" % [d.soul_pos[0], anchor])
	ryu.pub_dead = true
	ryu.pub_pos = Vector2(608, 688)
	_step(d, 60 * 5)
	th.check("soul 2 arrives after 4 s: souls 2", d.souls == 2 and d.soul_vis[1], str(d.souls))
	# rain
	var guard2 := 0
	while d.state != EnemyDllFuDokugan.S_RAIN and guard2 < 60 * 40:
		_step(d, 1)
		guard2 += 1
	var secs := guard2 * DT
	th.check("rain after 15 s + 1.5 s with both souls and a player in the room", d.state == EnemyDllFuDokugan.S_RAIN and secs > 14.0 and secs < 19.0, "%s %s" % [d.state, secs])
	var r0 := d.shots_requested
	var t0 := d.off.x
	_step(d, 90)
	th.check("rain: 0.5 s wait, 1 s climb to -36", d.sub == 2 or d.sub == 1, str(d.sub))
	_step(d, 60)
	th.check("weave y -36", d.weave_y == -36.0, str(d.weave_y))
	var r1 := d.shots_requested
	_step(d, 60 * 2)
	var drops := 0
	for i in range(r1, d.shots_requested):
		var s: Dictionary = d.shot_log[i]
		if s.id == 0x56 and s.mode == 4 and s.vel == Vector2(0, 40) and s.flags == 0x40001042:
			drops += 1
	th.check("rain shots every 0.4 s (5 in 2 s), velocity (0, 40), mode 4, flags 0x40001042", drops >= 4 and drops <= 6, str(drops))
	var tx := d.off.x
	_step(d, 30)
	th.check("rain speed 90 px/s", absf(absf(d.off.x - tx) - 45.0) < 3.0, str(d.off.x - tx))
	var guard3 := 0
	while d.state == EnemyDllFuDokugan.S_RAIN and guard3 < 60 * 12:
		_step(d, 1)
		guard3 += 1
	th.check("the rain lasts 8 s then hold -> hover", d.state == EnemyDllFuDokugan.S_HOLD or d.state == EnemyDllFuDokugan.S_HOVER, "%s %s" % [d.state, guard3 * DT])
	# Hard
	var h := _d(Vector2(400, 300), t, true)
	_to_hover(h)
	_step(h, 4)
	h.bound_max = 1e6
	h.bound_min = -1e6
	_step(h, 4)
	th.check("Hard: anim speed 1.2, hold 1.0 s", h.anim_speed_now == 1.2 and h.hold_dur == 1.0, "%s %s" % [h.anim_speed_now, h.hold_dur])
	# death
	var dd := _d(Vector2(400, 300), t)
	_to_hover(dd)
	_step(dd, 3)
	dd.kill()
	var before := root.get_child_count()
	_step(dd, 1)
	th.check("death: state 6, five effects, published dead flag", dd.state == EnemyDllFuDokugan.S_DYING and dd.pub_dead and root.get_child_count() >= before + 5, "%s %s" % [dd.state, root.get_child_count() - before])
	var fxn := root.get_children().filter(func(c): return c is AnimatedSprite2D and not c is EnemyBase and c.get_parent() == root and c.z_index == DrawOrder.EFFECT)
	for i in 100:
		await physics_frame
		_step(dd, 1)
	th.check("done after 3 s: hidden, removed", dd.done and dd.removed and not dd.spr.visible)
	var left := fxn.filter(func(c): return is_instance_valid(c) and not c.is_queued_for_deletion())
	th.check("every effect frees itself", left.is_empty(), str(left.size()))
	th.check("draw: part 0 at layer 5 / depth 25000 (FRONT, in front of the players), the two soul parts at the record default layer 3 / 25000 (effect band, absolute z)", d.z_index == DrawOrder.FRONT and d.soul_sprite[0].z_index == DrawOrder.EFFECT_ORTHO and not d.soul_sprite[0].z_as_relative and d.pal_row == 0, "%s %s" % [d.z_index, d.soul_sprite[0].z_index])
	# the look toward the player: +0x44d4 is written every 0.3 s but put on the head on every open frame, also after a turn at the bound (0x89192378)
	var tl := Node2D.new()
	root.add_child(tl)
	tl.position = Vector2(100, 300)
	var dl := _d(Vector2(400, 300), tl)
	_to_hover(dl)
	dl.set_physics_process(false)
	dl.state = EnemyDllFuDokugan.S_HOVER
	dl.entered = true
	dl.home_room = 1
	dl.bound_min = -100000.0
	dl.bound_max = 100000.0
	dl.off = Vector2(400, 300)
	dl.spr.stop()
	dl._set_part_anim(3, true)
	dl.spr.pause()
	for i in dl.sf.get_frame_count("a003"):
		dl.spr.set_frame_and_progress(i, 0.0)
		if dl._frame_id() == EnemyDllFuDokugan.OPEN_FRAME:
			break
	dl.target_idx = 0
	dl._face(1.0)
	_step(dl, 25)
	th.check("open head: looks at the player (left)", dl.part_flip == 0 and dl.dir > 0.0, "%d %f" % [dl.part_flip, dl.dir])
	dl.aim_clock = 0.0
	dl.target_idx = 0
	dl.dir = -1.0
	dl.off.x = -100000.0   # at the left bound: turns right
	dl.bound_min = -99999.0
	dl.shot_clock = 0.0
	tl.position = Vector2(-200000, 300)
	_step(dl, 1)
	th.check("  a turn at the bound does not turn the open head away", dl.dir > 0.0 and dl.part_flip == 0, "%d %f" % [dl.part_flip, dl.dir])
	th.finish()
