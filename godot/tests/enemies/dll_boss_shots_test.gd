# Headless test: godot --headless --fixed-fps 60 --path godot --script res://tests/enemies/dll_boss_shots_test.gd   (docs/DLC_ENEMIES.md, docs/enemies/DLL_*.md)
# The DLC bosses' shot objects against their own DLLs (Update / tile / contact routines), read side by side 2026-12-27.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	call_deferred("_run")

func _step(s: Node, n: int) -> void:
	s.set_physics_process(false)
	for i in n:
		if is_instance_valid(s) and not s.dead:
			s._physics_process(DT)

func _run() -> void:
	SePlayer.enabled = false
	_fcdra_fire()
	_region_fire()
	_region_human()
	_ryukotsu()
	_dokugan()
	_ryukibi()
	_kyokotsu()
	th.finish()

class KatanaOwner extends Node2D:
	var dir := -1.0
	var slots := [{"ax": 0.0, "ay": 0.0, "dying": false, "active": false, "go": false, "side": 1.0, "idx": 0, "ready": false}]
	var spawn_shot: Callable

func _kyokotsu() -> void:   # state 2 0x8529257c: a ready katana takes the owner sprite's mirror (shell +0x54, 0x8248ff20) at every update
	var own := KatanaOwner.new()
	own.spawn_shot = func(n: Node) -> void: root.add_child(n)
	root.add_child(own)
	var a := DllShotFumaKatana.emit(own, {"pos": Vector2.ZERO, "mode": 1, "flags": 0x400010a2, "power": 5.0, "face_left": true, "slot": 0})
	_step(a, 130)
	var left := a.state == 2 and a.dir == -1.0
	own.dir = 1.0
	_step(a, 1)
	th.check("ready katana turns with its owner", left and a.dir == 1.0 and a.spr.flip_h, "%d %s %s" % [a.state, a.dir, a.spr.flip_h])
	a.queue_free()
	own.queue_free()

func _ryukibi() -> void:   # tile contact 0x85312c28: both kinds start at the point + the probe push, the sparks 8 px further out
	for m in [[0x11, 200.0, 198.0], [0x21, 192.0, 190.0]]:
		var kids := []
		var a := DllShotFumaSoul.make({"pos": Vector2(0, 197.5), "vel": Vector2(0, 1), "mode": m[0], "flags": 0x40001042, "power": 5.0})
		a.is_solid = func(p: Vector2) -> bool: return p.y >= 200.0
		a.spawn_shot = func(n: Node) -> void: kids.append([n, n.position])
		root.add_child(a)
		_step(a, 6)
		th.check("jet %x on the floor: two pieces, from the surface" % m[0], kids.size() == 2 and kids.all(func(k) -> bool: return k[1].y < m[1] and k[1].y >= m[2]), str(kids.map(func(k): return k[1])))
		for k in kids:
			k[0].free()
		a.queue_free()

func _dokugan() -> void:   # tile contact 0x85212d48: the fragments start on the surface (point + the probe push +0x234..0x240 along the normal)
	var kids := []
	var a := DllShotFumaDokugan.make({"pos": Vector2(0, 197.5), "vel": Vector2(0, 1), "mode": 0x21, "flags": 0x40001102, "power": 5.0})
	a.is_solid = func(p: Vector2) -> bool: return p.y >= 200.0
	a.spawn_shot = func(n: Node) -> void: kids.append([n, n.position])
	root.add_child(a)
	_step(a, 3)
	th.check("soul ball on the floor: fragments and pillar start on the surface", kids.size() == 5 and kids.all(func(k) -> bool: return k[1].y <= 200.0 and k[1].y > 198.0), str(kids.map(func(k): return k[1])))
	for k in kids:
		k[0].free()
	a.queue_free()

func _ryukotsu() -> void:   # Init 0x85411ac8: the form 0 companion takes flags (vt+0x1c4), power and re-hit of the first ball
	var kids := []
	var a := DllShotFumaRyukotsu.make({"pos": Vector2.ZERO, "mode": 0x1000000, "flags": 0x4000010a, "power": 12.0})
	a.spawn_shot = func(n: Node) -> void:
		kids.append(n)
		root.add_child(n)
	root.add_child(a)
	_step(a, 1)
	th.check("skeleton's ball: its companion has the same flags and can be struck down", kids.size() == 1 and kids[0].flags == 0x4000010a and kids[0].atk == 12.0 and kids[0].breakable(), "%x" % (kids[0].flags if kids.size() else 0))
	kids[0].queue_free()
	a.queue_free()

func _fcdra_fire() -> void:   # 0x85611c90: the end of the 1.5 s clears +0x351: state 2 -> 4, no pop anim; a tile contact 0x85611f60 sets it: anim 2
	var a := DllShotFcDraFire.make({"pos": Vector2.ZERO, "vel": Vector2(500, 0), "power": 10.0, "word8": 0})
	root.add_child(a)
	_step(a, 89)
	th.check("cape fireball: flies 1.5 s", not a.dead and a.harmful)
	_step(a, 3)
	th.check("  then it is gone at once, without the pop", a.dead and a.fx == null, "dead %s fx %s" % [a.dead, a.fx])
	var b := DllShotFcDraFire.make({"pos": Vector2.ZERO, "vel": Vector2(300, 0), "power": 10.0, "word8": 0})
	b.is_solid = func(p: Vector2) -> bool: return p.x > 100.0
	root.add_child(b)
	_step(b, 40)
	th.check("  on a wall it pops", b.popped and b.fx != null)
	b.queue_free()

func _region_fire() -> void:   # 0x83811bd0: past 200 px only the box goes off; only a tile contact 0x83811e18 stops it; 0x83811c80 grows it in the fade too
	var a := DllShotRegionFire.make({"pos": Vector2.ZERO, "vel": Vector2(280, 0), "power": 10.0})
	root.add_child(a)
	while a.harmful:
		_step(a, 1)
	var x := a.position.x
	var g := a.scale_f
	_step(a, 6)
	th.check("fire jet past 200 px: harmless, but flies on while it fades", not a.dead and absf(a.position.x - x - 28.0) < 1.0, "%.1f" % (a.position.x - x))
	th.check("  and still grows (0.6 / s)", a.scale_f > g + 0.05, "%.3f -> %.3f" % [g, a.scale_f])
	_step(a, 10)
	th.check("  gone after 0.2 s", a.dead)
	var b := DllShotRegionFire.make({"pos": Vector2.ZERO, "vel": Vector2(280, 0), "power": 10.0})
	b.is_solid = func(p: Vector2) -> bool: return p.x > 60.0
	root.add_child(b)
	while b.harmful:
		_step(b, 1)
	x = b.position.x
	_step(b, 6)
	th.check("  on a wall it stops", b.position.x == x)
	b.queue_free()

func _human(coin: int, pos: Vector2, solid: Callable) -> DllShotRegionHuman:
	var h := DllShotRegionHuman.make({"pos": pos, "power": 10.0, "coin": coin})
	h.is_solid = solid
	root.add_child(h)
	return h

func _region_human() -> void:   # Init 0x83891ab8, Update 0x83891d40, tile 0x83892120
	var floor_at := func(p: Vector2) -> bool: return p.y >= 200.0
	var h := _human(0, Vector2(100, 100), floor_at)
	_step(h, 5)
	th.check("corpse: falls in one of three poses (frames 114 / 116 / 118), the walker hidden", h.pose_f in [114, 116, 118] and h.pose.visible and not h.spr.visible, str(h.pose_f))
	th.check("  with that frame's box", h.box_local().size in [Vector2(16, 24), Vector2(32, 16)], str(h.box_local()))
	_step(h, 60)
	th.check("  on the floor: the walker, its point 16 px above the floor", h.spr.visible and not h.pose.visible and absf(h.position.y - 184.0) < 0.01, "%.2f" % h.position.y)
	h.spr.pause()
	h.spr.set_frame_and_progress(1, 0.0)
	var x := h.position.x
	_step(h, 30)
	th.check("  walks 30 px/s", absf(h.position.x - x - 15.0) < 1.0, "%.1f" % (h.position.x - x))
	h.spr.set_frame_and_progress(4, 0.0)   # frame 108
	_step(h, 1)
	x = h.position.x
	_step(h, 10)
	th.check("  stands still on frames 104 / 108", absf(h.position.x - x) < 0.01, "%.2f" % (h.position.x - x))
	h.spr.set_frame_and_progress(1, 0.0)
	_step(h, 2)
	x = h.position.x
	h.take_player_hit(1.0, 1, Vector2.ZERO)
	_step(h, 12)
	th.check("  struck: frame 113, pushed back at half its speed", h.pose_f == 113 and h.pose.visible and not h.spr.visible and absf(h.position.x - x + 3.0) < 0.6, "%d %.2f" % [h.pose_f, h.position.x - x])
	_step(h, 30)
	th.check("  gone after 0.5 s", h.dead)
	var k := _human(1, Vector2(100, 0), floor_at)
	_step(k, 5)
	var f0: int = k.pose_f
	k.take_player_hit(1.0, 1, Vector2.ZERO)
	x = k.position.x
	_step(k, 5)
	th.check("  struck in the air: the next frame of its pose, straight down", k.pose_f == f0 + 1 and absf(k.position.x - x) < 0.01 and k.vel.y > 0.0, "%d -> %d" % [f0, k.pose_f])
	k.queue_free()
	# 0x83892120: a contact with a slope cell (host bits 0xc0) makes it walk at 0.7 of its speed, one with any other cell at the full speed again
	var hm := StageHit.new()
	hm.w = 40
	hm.h = 20
	hm.data.resize(hm.w * hm.h * 2)
	for tx in hm.w: hm.data[(12 * hm.w + tx) * 2 + 1] = 3
	for tx in range(8, 20): hm.data[(11 * hm.w + tx) * 2 + 1] = 0x81
	var sl := _human(0, Vector2(150, 140), Callable())
	sl.hit = hm
	sl.is_solid = hm.point
	_step(sl, 40)
	sl.spr.pause()
	sl.spr.set_frame_and_progress(1, 0.0)
	_step(sl, 1)
	th.check("  landed on a slope: walks 0.7 x 30 px/s", sl.on_floor and is_equal_approx(sl.vel.x, 21.0), "%s %.1f state %d at %s" % [sl.on_floor, sl.vel.x, sl.state, sl.position])
	sl.queue_free()
	var steps := func(p: Vector2) -> bool: return p.y >= 200.0 or (p.x >= 130.0 and p.y >= 180.0)
	var w := _human(0, Vector2(100, 180), steps)
	_step(w, 60)
	w.spr.pause()
	w.spr.set_frame_and_progress(1, 0.0)
	_step(w, 100)
	th.check("  a step of 20 px ends it", w.state == 2 or w.dead)
	if is_instance_valid(w):
		w.queue_free()
