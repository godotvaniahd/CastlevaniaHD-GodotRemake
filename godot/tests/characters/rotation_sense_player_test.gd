# Headless test: godot --headless --path godot --script res://tests/characters/rotation_sense_player_test.gd
# Player shots: the exe part angle is counter-clockwise on screen (FACTS "Sprite angle handedness"), so Godot's rotation is its negative.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	create_timer(30.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	_go.call_deferred()

func _still(o: Node, side: int) -> void:
	if "dir" in o: o.set("dir", side)
	root.add_child(o)
	o.set_physics_process(false)
	o.set_process(false)

func _turn(o: Node2D, side: int, what: String, ccw: int, r0: float) -> void:   # ccw: +1 = counter-clockwise for this side
	th.check("%s %s turns %s" % [what, "right" if side > 0 else "left", "counter-clockwise" if ccw > 0 else "clockwise"], signf(angle_difference(r0, o.rotation)) == -ccw, "%f -> %f" % [r0, o.rotation])

func _go() -> void:
	for side in [1, -1]:
		var bo := BelmontBoomerang.new()
		_still(bo, side)
		if bo.rotation == 0.0: bo._start()
		th.check("boomerang %d starts at the exe angle pi / 4 (0x82516210)" % side, is_equal_approx(bo.rotation, -PI / 4.0), str(bo.rotation))
		bo.queue_free()
		# 0x825276a8: angle += fuse x (left ? 1 : -1) x 2 pi dt
		var gr := BelmontGrenade.new()
		gr.dir = side
		gr.fuse = 1.0
		gr._update(DT)
		_turn(gr, side, "grenade", -side, 0.0)
		gr.free()
		# 0x8252b7e8 / 0x8252c588: bounced angle += (left ? -1 : 1) x 10 pi dt
		for ku in [false, true]:
			var kn := BelmontKnife.new()
			kn.dir = side
			kn.kunai = ku
			kn.bouncing = true
			kn._update(DT)
			_turn(kn, side, "bounced kunai" if ku else "bounced knife", side, 0.0)
			kn.free()
		# 0x8254ab60 state 2: angle += side x 2 dt
		var zq := MariaZhuQue.new()
		zq.dir = side
		zq.state = 2
		zq._update(DT)
		_turn(zq, side, "rising Zhu Que", side, 0.0)
		zq.free()
		var at := func() -> Vector2: return Vector2.ZERO
		# 0x825824d8: angle += side x 18.85 dt; 0x825818b0: angle = pi / 2 x k x side; 0x82567b10: part 2 at side x pi / 4
		var hs := AlucardHeavensSword.new()
		hs.setup_sword(side, at, Vector2.ZERO, false)
		_still(hs, side)
		hs._spin(DT)
		_turn(hs.part.sprite, side, "Heaven's Sword", side, 0.0)
		hs.queue_free()
		var hb := AlucardHolbeinDagger.new()
		hb.setup_copy(0, side, at, Vector2.ZERO, false, Callable())
		_still(hb, side)
		hb.age = 0.1
		hb._update(DT)
		_turn(hb.spr, side, "Holbein dagger", side, 0.0)
		hb.queue_free()
		var ho := HolySwordArt.new()
		ho.setup_art(side, at, Vector2.ZERO)
		_still(ho, side)
		_turn(ho.parts[2].pivot, side, "Holy Sword light 2", side, 0.0)
		ho.queue_free()
		# 0x82561f68: parts 1 (flip 2) and 2 (flip 0) at -side x pi / 2, whatever the facing
		var gu := GungnerArt.new()
		gu.setup_art(side, at, Vector2.ZERO)
		_still(gu, side)
		var sp: Array = [gu.get("spark"), gu.get("spark_b")] if "spark_b" in gu else [gu.get("spark")]
		th.check("Gungner: two end sparks, one mirrored, turned clockwise facing right", sp.size() == 2 and sp[0].sprite.flip_h and not sp[1].sprite.flip_h and is_equal_approx(sp[0].pivot.rotation, side * PI / 2.0) and is_equal_approx(sp[1].pivot.rotation, side * PI / 2.0), str(sp.size()))
		gu.queue_free()
		# 0x82577e10: bone spin negative thrown right; 0x82508138: part 0 +, part 1 -
		var bn := CharlotteSummonShot.make_bone(side, 1.0, Vector2.ZERO)
		_still(bn, side)
		bn.step(DT)
		_turn(bn.part.spr, side, "Summon Skeleton bone", -side, 0.0)
		bn.queue_free()
		var fl := CharlotteEnergyFlow.make(side, 1.0, Vector2.ZERO, func() -> Array: return [])
		_still(fl, side)
		var a0: float = fl.parts[0].spr.rotation
		var a1: float = fl.parts[1].spr.rotation
		fl.step(DT)
		_turn(fl.parts[0].spr, side, "Energy Flow part 0", 1, a0)
		_turn(fl.parts[1].spr, side, "Energy Flow part 1", -1, a1)
		fl.queue_free()
		# 0x8258c470: angle -= side x 8 pi dt
		var si := WeaponThrown.new()
		si.setup(0x43, side)
		_still(si, side)
		si._physics_process(DT)
		_turn(si.pivot, side, "Throwing Sickle", -side, 0.0)
		si.queue_free()
		await process_frame
	th.finish()
