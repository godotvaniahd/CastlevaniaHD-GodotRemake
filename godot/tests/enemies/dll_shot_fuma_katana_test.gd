# Headless test: godot --headless --path godot --script res://tests/enemies/dll_shot_fuma_katana_test.gd   (docs/enemies/DLL_FuKyokotsu.md "Shots")
# DllShotFumaKatana = dllshotSoulFumaKyokotsu (0, 0x58): mode 1 katana (slot record shared with the owner) and mode 2 ceiling rain drop; not breakable.
extends SceneTree
const DT := 1.0 / 60.0
var th := TestHarness.new(self)
var floor_y := 1.0e9
var wall_x := 1.0e9

func _solid(p: Vector2) -> bool:
	return p.y >= floor_y or p.x >= wall_x

func _slot(k := 0) -> Dictionary:
	return {"ax": 36.0, "ay": -16.0, "dying": false, "active": true, "go": false, "side": 0.0, "idx": k, "ready": false, "timer": 0.0}

var owner_at := Vector2(1000, 500)

func _mk(mode: int, slot: Variant, at := Vector2.ZERO, face_left := false) -> DllShotFumaKatana:
	var rec := {"pos": at, "mode": mode, "flags": 0x400010a2, "power": 30.0, "face_left": face_left, "slot_ref": slot}
	var s := DllShotFumaKatana.make(rec, RandomNumberGenerator.new())
	if s.dead:
		return s
	s.is_solid = _solid
	s.owner_pos = func() -> Vector2: return owner_at
	root.add_child(s)
	s._build()
	return s

func _step(s: Node, n: int) -> void:
	for i in n:
		if s.dead:
			return
		s._physics_process(DT)

func _fx() -> int:
	return root.get_children().filter(func(q): return (q is FxSprite or q is DllPuff)).size()

func _init() -> void:
	SePlayer.enabled = false
	# --- mode 1: no slot pointer = removed at Init
	var none := _mk(1, null)
	th.check("katana without a slot pointer is removed at Init", none.dead)
	# --- katana life: state 0 -> 1 (blink 2 s, no hit box, follows owner + anchor) -> 2 armed (ready, hit box)
	var sl := _slot(3)
	var k := _mk(1, sl, owner_at + Vector2(36, -16))
	th.check("slot index copied at construction", k._idx == 3)
	_step(k, 1)
	th.check("state 1 after the first update, anim 2 spin, anim time idx x 0.05", k.state == 1 and k.spr.animation == "a002" and not k.harmful, "%d %s" % [k.state, k.spr.animation])
	owner_at = Vector2(1100, 500)
	_step(k, 10)
	th.check("position follows owner + anchor (36, -16)", k.position == Vector2(1136, 484), str(k.position))
	th.check("blinking while materialising, hit box off, slot not ready", not k.harmful and not sl.ready and sl.active)
	var vis0 := k.visible_part
	_step(k, 1)
	th.check("visible toggles every update", k.visible_part != vis0)
	_step(k, 118)
	th.check("state 2 after ~2 s", k.state == 2, "%d" % k.state)
	_step(k, 2)
	th.check("armed: ready byte in the slot, hit box on, visible", sl.ready and k.harmful and k.visible_part and not k.hit_rects().is_empty())
	th.check("armed: palette row cycles 9..15", [9, 10, 11, 12, 13, 14, 15].has(int(k.PAL[k.pal_i])))
	th.check("not breakable: flags bit 3 clear, no hurt_rect / take_player_hit", (k.flags & 8) == 0 and not k.has_method("hurt_rect") and not k.has_method("take_player_hit"))
	# --- go: 0.6 s wind-up, then the blade flies toward the side at 150 + 14 t
	sl.go = true
	sl.side = -1.0
	_step(k, 2)
	th.check("go: state 3, ready byte 0 and the slot's go word cleared", k.state == 3 and not sl.ready and not sl.go, "%d" % k.state)
	var p3 := k.position
	_step(k, 30)
	th.check("wind-up: stays put (no owner follow)", k.state == 3 and k.position == p3)
	_step(k, 12)
	th.check("after 0.6 s: state 4, anim 1 blade, side -1: v = (-150, 0), dir -1", k.state == 4 and k.spr.animation == "a001" and k.dir == -1.0 and k.vel.x < -149.0 and k.vel.y == 0.0, "%d %s %s" % [k.state, k.spr.animation, k.vel])
	var x0 := k.position.x
	_step(k, 60)
	th.check("slash: keeps 150 px/s (0x85292704 writes the tile offset, no acceleration)", absf(k.vel.x + 150.0) < 0.01 and absf(k.position.x - (x0 - 150.0)) < 3.0, "%s %f" % [k.vel, k.position.x - x0])
	th.check("slash: blade box (28 x 4) as hit box", k.harmful and absf(k.hit_rects()[0].size.y - 4.0) < 0.01 and absf(k.hit_rects()[0].size.x - 28.0) < 0.01, str(k.hit_rects()))
	# --- tile contact: hit off, v = 0, burst (1 puff), slot active 0, removed
	var fx0 := _fx()
	k.is_solid = func(p: Vector2) -> bool: return p.x <= 0.0   # a wall at x = 0
	k.position.x = 20.0
	_step(k, 1)
	th.check("slash: the wall is asked 14 px ahead: not yet at 17.5", k.harmful and not k.burst_flag, str(k.position))
	k.position.x = 16.0
	_step(k, 1)
	th.check("tile contact in state 4: hit box off, v 0, burst flag", not k.harmful and k.vel == Vector2.ZERO and k.burst_flag)
	_step(k, 3)
	th.check("burst: one puff, slot active 0, removed", k.dead and k.puffs == 1 and not sl.active and _fx() - fx0 == 1, "%d %s" % [_fx() - fx0, sl.active])
	# --- orphan: owner dying -> blink 2 s -> removed (slot not written any more)
	var sl2 := _slot(0)
	var o := _mk(1, sl2, owner_at + Vector2(36, -16))
	_step(o, 30)
	sl2.dying = true
	_step(o, 2)
	th.check("owner dying (read by the sync): state 6", o.state == 6, "%d" % o.state)
	_step(o, 125)
	th.check("orphan removed after the 2 s blink", o.dead, "%d" % o.state)
	# --- mode 2: rain drop: blink 0.8 s, visible to 1.6 s, falls (0, 150), blade rotated -pi/2 (dir >= 0), burst on the floor
	var r := _mk(2, null, Vector2(300, 100))
	wall_x = 1.0e9
	floor_y = 400.0
	_step(r, 1)
	th.check("rain: state 1, hit box off", r.state == 1 and not r.harmful)
	_step(r, 40)
	th.check("rain: blinking before 0.8 s", not r.harmful and r.state == 1)
	_step(r, 12)
	th.check("rain: visible between 0.8 and 1.6 s", r.visible_part and not r.harmful)
	_step(r, 60)
	th.check("rain: after 1.6 s state 4, anim 1, v (0, 150), hit box on, blade rotated", r.state == 4 and r.vel == Vector2(0, 150) and r.harmful and r.spr.animation == "a001" and absf(absf(r.piv.rotation) - PI / 2.0) < 0.001, "%d %s %f" % [r.state, r.vel, r.piv.rotation])
	var n := 0
	while not r.dead and n < 400:
		_step(r, 1)
		n += 1
	th.check("rain falls to the floor and bursts", r.dead and r.position.y >= 400.0 and r.puffs == 1, "%s %d" % [r.position, n])
	for i in 400:
		await physics_frame
	var left := _fx()
	th.check("no FxSprite left after 6 s", left == 0, str(left))
	th.finish()
