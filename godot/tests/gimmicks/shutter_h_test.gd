# Headless test: godot --headless --path godot --script res://tests/gimmicks/shutter_h_test.gd   (docs/gimmicks/shutterH.md fix list 1-5)
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 600.0


class FakePlayer extends Node2D:
	var fx := 0.0
	var fy := 0.0
	var on_ground := true
	var dead := false

func _run(s: GimmickShutterH, secs: float) -> void:
	for i in int(secs / DT + 0.5):
		s.update(DT, [])

func _init() -> void:
	await th.setup()
	var rp := Player.new()
	root.add_child(rp)
	rp.set_physics_process(false)
	for stage in ["00_02", "00_04"]:
		var hit := StageHit.load_bin("res://assets/stage%s/stage%s_hit.bin" % [stage, stage])
		rp.hit = hit
		for hard in [false, true]:
			var so := StageObjects.new()
			root.add_child(so)
			so.setup(hit, stage, [rp], hard)
			so.process_mode = Node.PROCESS_MODE_DISABLED
			var tag := "%s %s" % [stage, "Hard" if hard else "Normal"]
			if stage == "00_02":
				var s: GimmickShutterH = so.nodes_by_index[5]
				var lv = so.nodes_by_index[4]
				th.check("%s: #5 at (160, 1376), open x = +320, time 1.0 s, child of lever #4" % tag, s.position == Vector2(160, 1376) and s.x_open == 480.0 and s.dur == 1.0, str(s.position))
				lv.toggled.emit(true)   # lever throw 0x20a byte 1
				s.update(DT, [])
				s.update(DT, [])
				th.check("%s: a lever throw locks the lever (0x20b) while it moves" % tag, lv.locks == 1 and s.state == 2, "locks=%d state=%d" % [lv.locks, s.state])
				_run(s, 0.5)
				th.check("%s: half way after 0.5 s (x 320)" % tag, absf(s.cur_x - 320.0) < 1.0, "x=%.2f" % s.cur_x)
				_run(s, 0.6)
				th.check("%s: 320 px right after 1.0 s, lever unlocked (0x20c)" % tag, s.cur_x == 480.0 and lv.locks == 0 and s.state == 1, "x=%.2f locks=%d" % [s.cur_x, lv.locks])
				lv.toggled.emit(false)   # the next throw (byte 0) slides it back
				_run(s, 1.1)
				th.check("%s: byte 0 slides it back to x 160" % tag, s.cur_x == 160.0 and lv.locks == 0, "x=%.2f" % s.cur_x)
				lv.toggled.emit(false)   # same byte as the direction: no request
				_run(s, 0.2)
				th.check("%s: a byte equal to the direction is ignored" % tag, s.state == 1 and s.cur_x == 160.0)
			else:
				var s2: GimmickShutterH = so.nodes_by_index[30]
				th.check("%s: #30 at (2520, 1776), p0 224, no parent: never moves" % tag, s2.position == Vector2(2520, 1776) and s2.x_open == 2744.0)
				_run(s2, 3.0)
				th.check("%s: stays put" % tag, s2.cur_x == 2520.0 and s2.state == 1)
			so.queue_free()
	# ---- shapes, hurt, riders (synthetic)
	var so := StageObjects.new()
	root.add_child(so)
	var s := GimmickShutterH.add_to(so, {"x": 100, "y": 200, "params": [224, 1065353216], "index": 1})
	th.check("solid slab (X + 21, Y)..(X + 381, Y + 25), kind 3", s.solid_kind() and s.rect() == Rect2(121, 200, 360, 25), str(s.rect()))
	th.check("end hurt boxes (X + 2..20, Y + 1..29) and (X + 382..400)", s.ends[0].box() == Rect2(102, 201, 18, 28) and s.ends[1].box() == Rect2(482, 201, 18, 28), str(s.ends[0].box()))
	var e: GimmickShutterH.EndBox = s.ends[1]
	th.check("flags 0x30081, power 10 = 10 % of max HP", e.flags == 0x30081 and e.atk == 10.0 and CvDamage.enemy_hits_player(e.atk, e.flags, 0.0, 0.0, 300.0, []) == 30.0)
	th.check("not breakable (rule 9)", not s.has_method("take_player_hit") and not s.has_method("hurt_rect"))
	var pr := Rect2(485, 205, 8, 20)
	th.check("an end box hurts a player rect, the slab does not", e.hits_rect(pr) and not s.ends[0].hits_rect(pr))
	th.check("re-hit 0.5 s, kept in the list of the player it hit (PlayerDamage)", e.player_rehit == 0.5)
	s.update(0.51, [])
	th.check("hits again after 0.5 s", e.hits_rect(pr))
	th.check("time <= 0 -> 0.05", GimmickShutterH.add_to(so, {"x": 0, "y": 0, "params": [10, 0], "index": 2}).dur == 0.05)
	# rider
	var p := FakePlayer.new()
	root.add_child(p)
	p.fx = 300.0
	p.fy = 200.0
	s.message(true)
	s.update(DT, [p])
	for i in int(1.0 / DT):
		s.update(DT, [p])
	th.check("a rider on the slab is carried by dx (224 px)", absf(p.fx - 300.0 - 224.0) < 2.0, "fx=%.2f" % p.fx)
	th.finish()
