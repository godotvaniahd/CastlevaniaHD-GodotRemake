class_name FcDraculaAttacks extends RefCounted
## DLL_FcDracula attack states: 4 cape (fan 0x8bf15328), 8 spiral, 10 out-of-room cast, and the spiral emitter 0x8bf15558 / 0x8bf125b8, moved out of enemy_dll_fcdracula.gd (M10 P4).

var own: EnemyDllFcDracula

func _init(o: EnemyDllFcDracula) -> void:
	own = o

func _st_cape(dt: float) -> void:   # 0x8bf13348
	if own.phase != 0 and own.latch:   # the head came off: the attack ends at once, both anims stopped
		own._head_loose()
		own.cape.pause()
		own._set_vis("cape", true)
		own._end()
		return
	match own.phase:
		0:
			own.vel.x = 0.0
			own._mode("head", 2)   # head + cape mode 2 at the start of the cape attack: the head box is on
			own._mode("cape", 2)
			own._flick = false
			own._cape_play("a003", false)   # part 1 +0x2b = 0: the cape opens once and stays open
			own.phase = 1
			own.timer = 0.0
		1:   # until the anim reaches its step 4 (anim 3: 31 ticks on frame 3), then 0.3 s
			own.timer += dt
			if own.timer >= 31.0 / 60.0 + 0.3:
				own.phase = 2
				own.sub = 0
		2:
			_fan(own.sub)
			if own.hard and own.sub == 0 and (own.volley & 0x10) != 0:
				own.sub = 1
				own.phase = 3
				own.timer = 0.0
			else:
				own.phase = 4
				own.timer = 0.0
		3:
			own.timer += dt
			if own.timer >= 0.2:
				own.phase = 2
		4:   # 1.5 s later the head flickers, 0.5 s after the body is shown
			own.timer += dt
			if own.timer >= 1.5 and not own._flick:   # 1.5 s after the volley the head goes into endless flicker (mode 4, timer -1) until another state writes a mode
				own._flick = true
				own._mode("head", 4, 0, -1.0)
			if own.timer >= 2.0:
				own._set_vis("cape", true)   # no animation call: the cape stays open until the next move
				own._end()

func _fan(k: int) -> void:   # 0x8bf15328: count 5 (Hard 7), set A boomerangs and set B arcs
	var n := 7 if own.hard else 5
	var odd := (own.volley & 1) != 0
	var a_first := not odd   # even: first volley A + B(-facing), second B(+facing); odd: first B(+facing), second A + B(-facing)
	var do_a := (k == 0) == a_first
	var o := own.position + Vector2(8.0 * own.facing_f, -32.0)
	for i in n:
		var u := float(i) / float(n - 1)
		if do_a:
			_fire(o, lerpf(171.0, 158.0, u), lerpf(500.0, 550.0, u), lerpf(200.0, 100.0, u), false, own.facing_f)
			_fire(o, lerpf(-50.0, -15.0, u), lerpf(700.0, 500.0, u), lerpf(100.0, 10.0, u), true, -own.facing_f)
		else:
			_fire(o, lerpf(-50.0, -15.0, u), lerpf(700.0, 500.0, u), lerpf(100.0, 10.0, u), true, own.facing_f)

func _fire(o: Vector2, deg: float, speed: float, par: float, type_b: bool, f: float) -> void:
	var a := deg_to_rad(deg)
	var w := (int(par) * 256) & 0xffff
	if type_b:
		w |= 0x80000000
	var spec := {"type": 0xb, "id": 6, "pos": o, "vel": Vector2(cos(a) * speed * f, -sin(a) * speed), "power": own.atk * 1.1, "flags": EnemyDllFcDracula.FLAGS_FAN, "word8": w, "mirror": own.facing_f < 0.0}
	own.shots.append(spec)
	own.shot_nodes.append(DllShotFcDraFire.emit(own, spec))

func _st_spiral(dt: float) -> void:   # 0x8bf13f30
	match own.phase:
		0:
			own._face(1.0 if own.dir_byte == 1 else -1.0)
			own.sf.set_animation_loop("a009", false)
			own.spr.play("a009")
			own.spr.set_frame_and_progress(0, 0.0)
			own.timer = 0.0
			own.phase = 1
		1:   # anim 9 once (17 + 36 + 17 ticks)
			own.timer += dt
			if own.timer >= 70.0 / 60.0:
				own.timer = 0.0
				own.phase = 2
		2:
			own.timer += dt
			if own.timer >= (1.0 if own.hard else 1.5):
				_spiral_start(1 if own.hard else 0, 1, own.position + Vector2(8.0 * own.facing_f, -44.0))
				own.timer = 0.0
				own.phase = 3
		3:
			own.timer += dt
			if own.timer >= 0.5 and own.spiral_done:
				own._end()   # no animation call: the last frame of anim 9 stays until the next state

func _st_cast(dt: float) -> void:   # 0x8bf145f0
	match own.phase:
		0:
			own._face(1.0 if own.dir_byte == 1 else -1.0)
			own._anim(9, 2.0)
			own.timer = 0.0
			own.phase = 1
		1:
			own.timer += dt
			if own.timer >= 0.5:
				var tp: Vector2 = own.far_pt   # stays where it was when he comes back into the room during the wind-up
				_spiral_start(2, 0, Vector2(tp.x, tp.y - 48.0))
				own.phase = 2
		2:
			if own.spiral_done:
				own._anim(5, 1.0)
				own._end()

# ---- spiral emitter 0x8bf15558 / 0x8bf125b8 ----
func _spiral_start(mode: int, kind: int, center: Vector2) -> void:
	var c: int = [3, 3, 5][mode]
	var sp: float = [500.0, 600.0, 700.0][mode]
	var iv: float = [0.2, 0.15, 0.1][mode]
	var du: float = [3.0, 3.0, 2.0][mode]
	var om: float = [10.0531, 10.0531, 8.7965][mode]
	if own.facing_f > 0.0:
		om = -om
	own.spiral = {"mode": mode, "count": c, "speed": sp, "interval": iv, "duration": du, "omega": om, "angle": (PI * 0.5 if kind == 0 else 0.0), "t": 0.0, "acc": iv, "center": center}
	own.spiral_done = false

func _spiral(dt: float) -> void:
	if own.spiral_done or own.spiral.is_empty():
		return
	own.spiral.t += dt
	own.spiral.acc += dt
	if own.spiral.acc >= own.spiral.interval:
		own.spiral.acc -= own.spiral.interval
		for i in own.spiral.count:
			var t: float = own.spiral.angle + TAU * float(i) / float(own.spiral.count)
			var spec := {"type": 0xb, "id": 7, "pos": own.spiral.center + Vector2(2.0 * sin(t), -2.0 * cos(t)), "vel": Vector2(sin(t), -cos(t)) * own.spiral.speed, "power": own.atk * 1.2, "flags": EnemyDllFcDracula.FLAGS_RING, "word8": 0x80000000 if own.spiral.mode == 2 else 0}
			own.shots.append(spec)
			own.shot_nodes.append(DllShotFcDraMaku.emit(own, spec))
		own.spiral.angle += own.spiral.omega * dt
	if own.spiral.t >= own.spiral.duration:
		own.spiral_done = true
