# Headless test: godot --headless --path godot --script res://tests/gimmicks/stage_start_gate_test.gd
# Gimmick stage-start gate (roadmap M4/09 "Gimmick stage-start gate"; exe base flag vt+0x50 = "stage not started", cleared by 0x8247c3b0 at stage flow
# state 10 = StageObjects.begin_stage): for each class, nothing gated advances before the hook and it does after.
# Rock, PushBox, switch (lever), enemySwitch, ceiling base (ceilingGuillotine), guillotine, rotateNeedle, survivalItem: the update state waits;
# firePillar: only its SE loop waits; magnetHook, moveFloor, opdObject, candle: the anim play flag (moveFloor's path and opdObject's load state are not gated).
extends SceneTree
var th := TestHarness.new(self)

static func f32(v: float) -> int:   # set.dat word of a float
	var b := PackedByteArray()
	b.resize(4)
	b.encode_float(0, v)
	return b.decode_u32(0)

func _init() -> void:
	var so := StageObjects.new()
	root.add_child(so)
	var h := StageHit.new()   # empty grid: no floor anywhere
	h.w = 80
	h.h = 60
	h.data.resize(80 * 60 * 2)
	so.hit = h
	SePlayer.played.clear()
	so.set_physics_process(false)   # the test drives every step (and the start) itself

	var rock := GimmickRock.add_to(so, {"x": 300, "y": 300, "params": [1, 5, 0]})   # 0.5 s interval, endless
	var box := GimmickPushBox.add_to(so, {"x": 600, "y": 300, "index": 0, "params": []})
	var lever := LeverSwitch.add_to(so, {"x": 100, "y": 100, "params": [1, 0, 0, 48, 64]})
	lever.set_physics_process(false)
	var es := GimmickEnemySwitch.add_to(so, {"x": 520, "y": 500, "index": 0, "params": [1]})
	es.set_physics_process(false)
	var cg := GimmickCeilingGuillotine.add_to(so, {"x": 700, "y": 100, "index": 0, "params": [1, f32(0.5)]})
	cg.set_physics_process(false)
	var gu := GimmickGuillotine.add_to(so, {"x": 800, "y": 100, "index": 0, "params": [1, 64, f32(30.0), 0, f32(3.0)]})
	gu.set_physics_process(false)
	var fp := GimmickFirePillar.add_to(so, {"x": 400, "y": 600, "params": [0, 64, 0, 1, f32(5.0), f32(2.0)]})
	fp.set_physics_process(false)
	var mh := GimmickMagnetHook.add_to(so, {"x": 900, "y": 300, "params": [900, 300, 940, 300]})
	var mf := GimmickMoveFloor.add_to(so, {"x": 0, "y": 0, "fields": {"type": 0, "p1": false, "p2": false, "speed": 90, "p4zero": true, "path": [[200, 800], [400, 800]], "reverse": false}})
	var od := GimmickOpdObject.add_to(so, {"x": 0, "y": 0, "params": [2, 0, 0, 1, f32(20000.0), 0, 0, f32(1.0), 0]})
	od.set_physics_process(false)
	var rn := GimmickRotateNeedle.add_to(so, {"x": 600, "y": 700, "params": [90, f32(2.0), 0, 1]})
	rn.set_physics_process(false)
	var si := GimmickSurvivalItem.add_to(so, {"index": 90, "x": 1000, "y": 500, "params": [852023, f32(1.0), f32(1.0)]})
	si.set_physics_process(false)
	var si0 := GimmickSurvivalItem.add_to(so, {"index": 91, "x": 1040, "y": 500, "params": [852023, 0, f32(1.0)]})
	si0.set_physics_process(false)
	so._add_candle({"x": 400, "y": 160, "fields": {"snap": "none", "variant": 5}, "params": [0, 5, 0]})   # group 0 variant 5: an animated start anim
	var cd = so.candles[0]
	rock.set_physics_process(false)

	var box_y := box.position.y
	var gu_angle := gu.angle
	var rn_angle := rn.angle
	var od_clock := od.clock
	var mf_x := mf.position.x
	var pe := GimmickPendulum.add_to(so, {"x": 500, "y": 100, "params": [0, 0, f32(35.0), f32(3.5), f32(0.0)]})
	var pe_phase := pe.phase
	pe.step(0.5)
	lever.message(true)   # a request before the start waits in state 1
	for i in 20:   # 2 s before the stage start
		rock.step(0.1)
		box.update(0.1, [])
		lever._physics_process(0.1)
		es.step(0.1)
		cg.step(0.1)
		gu.step(0.1)
		fp.step(0.1)
		mf.step(0.1)
		od.step(0.1)
		rn._physics_process(0.1)
		si._physics_process(0.1)
		si0._physics_process(0.1)
	var fire_cue := SePlayer.cue(0x114)
	th.check("hook not fired yet", not so.stage_started)
	th.check("Rock: state 1, no boulder, timer untouched", rock.state == 1 and rock.spawned == 0 and rock.timer == rock.interval, "state %d spawned %d" % [rock.state, rock.spawned])
	th.check("PushBox: no physics step (does not fall)", box.position.y == box_y and box.vy == 0.0, str(box.position))
	th.check("lever: state 1, the queued request does not throw", lever.state == 1 and not lever.current and lever.requested, "state %d" % lever.state)
	th.check("enemySwitch: state 0, no search yet", es.state == 0 and es.tries == 0)
	th.check("ceilingGuillotine: state 1, region off", cg.state == 1 and not cg.region_on)
	th.check("guillotine: state 1, angle held", gu.state == 1 and gu.angle == gu_angle)
	th.check("firePillar: the on / off clock waits (0x82390790), no SE loop", fp.state == 2 and fp._loop == null and not (fire_cue in SePlayer.played))
	th.check("magnetHook: anims hold", mh.get_children().all(func(s): return not (s is AnimatedSprite2D) or not s.is_playing()))
	th.check("moveFloor: neither the path (flag +0xc bit 2, 0x8239c754) nor the anim runs", mf.position.x == mf_x and (mf.spr == null or not mf.spr.is_playing()))
	th.check("opdObject: clock held at the start offset", od.clock == od_clock and od.state == 1)
	th.check("rotateNeedle: angle held", rn.angle == rn_angle)
	th.check("survivalItem: state 0, no timer, no spawn", si.state == 0 and si.timer == 0.0 and si.spawned == 0)
	th.check("survivalItem p1 <= 0: Init spawns at once (spawn step not gated), update still waits", si0.spawned == 1 and si0.state == 0)
	th.check("candle: start anim holds", cd.spr != null and not cd.spr.is_playing())

	var pe_still: bool = pe.phase == pe_phase
	so.begin_stage()
	pe.step(0.1)
	th.check("hook fired", so.stage_started and rock.started and box.started and lever.state == 2 and es.started and cg.started and gu.state == 2 and fp.started and mh.started and mf.started and od.started and rn.started and si.started and cd.spr.is_playing())
	for i in 10:   # 1 s after the stage start
		rock.step(0.1)
		box.update(0.1, [])
		lever._physics_process(0.1)
		es.step(0.1)
		cg.step(0.1)
		gu.step(0.1)
		fp.step(0.1)
		od.step(0.1)
		rn._physics_process(0.1)
		si._physics_process(0.1)
	th.check("Rock: running, first boulder one interval after the start", rock.state == 2 and rock.spawned == 1, "spawned %d" % rock.spawned)
	th.check("PushBox: physics step on (falls)", box.position.y > box_y)
	th.check("lever: the queued request throws after the start", lever.current)
	th.check("enemySwitch: watching, first search done", es.tries >= 1 or es.state == 2)
	th.check("ceilingGuillotine: armed, region on", cg.state >= 2 and cg.region_on)
	th.check("guillotine: swings", gu.angle != gu_angle)
	th.check("firePillar: SE loop 0x114 started", fire_cue != "" and fire_cue in SePlayer.played, fire_cue)
	th.check("magnetHook: anims play", mh.get_children().all(func(s): return not (s is AnimatedSprite2D) or s.is_playing()))
	th.check("moveFloor: anim plays", mf.spr == null or mf.spr.is_playing())
	mf.step(0.1)
	th.check("moveFloor: the path runs", mf.position.x != mf_x)
	th.check("pendulum: hung still before the start (0x8239ff40), swings now", pe_still and pe.phase != pe_phase)
	th.check("opdObject: clock advances", absf(od.clock - od_clock - 1.0) < 1e-4)
	th.check("rotateNeedle: turns", rn.angle != rn_angle)
	for i in 30:   # _physics_process clamps dt to Player.DT_MAX (2 / 59.94): 1.0 s delay = 30 updates after state 0 -> 1
		si._physics_process(0.1)
	th.check("survivalItem: state 1, food after the first delay", si.state == 1 and si.spawned == 1, "state %d spawned %d timer %f period %f" % [si.state, si.spawned, si.timer, si.period])
	var late := GimmickRock.add_to(so, {"x": 300, "y": 300, "params": [1, 5, 0]})
	th.check("a gimmick added after the start is started at once", late.started)
	var starts := {}
	for k in 12:
		so._add_candle({"x": 400 + 20 * k, "y": 160, "fields": {"snap": "none", "variant": 5}, "params": [0, 5, 0]})
		var c = so.candles.back()
		starts[c.spr.frame + snappedf(c.spr.frame_progress, 0.05)] = true
	th.check("candle flames start at a random point of their anim (0x8238230c)", starts.size() > 4, str(starts.keys()))
	th.finish()
