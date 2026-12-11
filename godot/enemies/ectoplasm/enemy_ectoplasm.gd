# Ectoplasm ("fu_he") per docs/enemies/fu_he.md. Think 0x822cff10 (state +0xf3a4, sub +0xf414), damaged vt+0x84 0x822d2798,
# OnDeath 0x822d2820, hit box vt+0x9c 0x822d24c0 (the body frame's box, flags 0x40002009), wisp helper 0x822d18f8, part update vt+0x1c 0x822d23d8.
# A slow drifting ghost; a hit makes it wobble for 49 frames and then spiral in on the point where the player stood when it was hit,
# dash through it and brake. Five flickering wisps rise from its head; the death sinks, shrinks and fades it while it sheds flame
# blobs and sparks. Motion steps are per 60 Hz frame in the exe (scaled by dt x 60 here). Init 0x822cfc88 puts every part on render
# layer 5 (SRN2D_FRONT, part vt+0xb0(5)): the Ectoplasm draws in front of the players; the wisps (list +0xf8) draw before the body (+0x108).
class_name EnemyEctoplasm extends EnemyBase
const S_INIT := 0
const S_WANDER := 1
const S_LUNGE := 2
const S_DEAD := 4
const S_GONE := 5

const DRIFT := Vector2(0.01, 0.03)   # state 1: per-axis direction drift frand(0.01, 0.03) (0x821c8af0, 0x821beebc); +0.01 outside the spawn room
const WANDER_V := 10.0               # state 1: v = dir x 10 (0x821f89d0, store 0x822d1758); +0xf418 ramps by 60 / s below 10 but is not used here
const WOBBLE_FRAMES := 49            # hit wobble: 49 frames (0x31)
const WOBBLE_K := 0.4                # y scale = 1 + 0.4 sin(n x 0.5) (0x821c06c4, 0x82103838; 0x822402e0 = body part vt+0x58 = y scale only)
const WOBBLE_RELAX := 0.1            # squash back to 0 by 0.1 per frame (0x821037d8) ...
const RELAX_K := 0.5                 # ... with y scale = 1 + 0.5 squash (0x82103838, 0x822d18e0)
const LUNGE_BOX := 300.0             # 0x8224eeb8(-300, -300, 300, 300, room test on): target point within +-300 px and in the same room
const SPIRAL_R := 140.0              # sub 1 radius 140 - 7 t (0x821f8b90, 0x821d4b54, 0x821d87bc)
const SPIRAL_SHRINK := 7.0
const SPIRAL_STEP := 0.04363323      # sub 1: +2.5 deg per frame (0x821e0184)
const SPEED0 := 1.2                  # lunge start speed, px per frame (0x821c0710)
const SPEED_UP := 0.05               # +0.05 per frame (0x821bfa40) ...
const SPEED_MAX := 4.0               # ... up to 4 (0x821c070c)
const TURNS := 3.0                   # sub 1 ends after 3 axis crossings (0x821be748) with the spiral point within 50 px of the goal's y (0x821c4524)
const END_X := 3.0                   # sub 2 ends when |x - goal x| <= 3 (0x821be748)
const SINK := 3.0                    # death: y += 3 t^2 per frame, t in seconds (0x821be748, 0x822d0128)
const STEER := 0.13                  # sub 2: dir = normalize(dir x 0.87 + to_target x 0.13) (0x821f99a0 / b0)
const BRAKE := 0.08                  # sub 3: -0.08 per frame (0x821c5f20) down to 1
const FADE_PER_FRAME := 2.0          # death: alpha 255 - 2 n (0x821d8f38, 0x821ddf30)
const SE_DEATH := 0xab               # SE_EN_FIRE_OUT, every 7 frames while dying
const VX_DEATH := "VX_ECTOPLASM_OUT" # cue 0x821e2fe4
const BODY_PIVOT := Vector2(20, 19)  # OPD frame pivot of the body frames 11..18 (header +0x21 / +0x23): the position sits there
# death shrink (0x822d0338..0x822d03b0): scale -= t / 150 per frame (0x821dfe30); x scale = scale, y scale = scale - 0.5 sin(25 t) (0x821bd494);
# the wisp spawn spread +0xf420 = scale x 90 (0x821dab1c; 90 from the ctor)
const SHRINK := 1.0 / 150.0
const WOBBLE_DEATH := 25.0
# death effects: every 3rd frame (while the 0..128 alpha counter < 250) a spark emitter 0x82228780 at (x, y + 10): radius 20 x scale, 0.1 s, 2 objects
# (factory 0x822d2090 = p_com00 type 0 anim 0, velocity (0, -5), acceleration (0, -rand(100, 400)), layer 5); every frame a flame-blob emitter
# (0x822d21a8) at (x, y + 5): radius 17 x scale, 0.1 s, int(2 x scale) + 1 blobs (factory 0x822d22f0: drift (rand(-1, 1), -rand(2, 4)) px per tick,
# colour 0xFFCC7FCC, ctor defaults damping 1 and fade from 0 s)
const SPARK_DY := 10.0
const SPARK_R := 20.0
const SPARK_DUR := 0.1
const SPARK_N := 2
const SPARK_V := Vector2(0, -5)
const SPARK_ACC := Vector2(100, 400)
const BLOB_DY := 5.0
const BLOB_R := 17.0
const BLOB_DUR := 0.1
const BLOB_COLOR := Color(1.0, 0.8, 127.0 / 255.0)
const BLOB_ALPHA := 204.0            # colour byte 0xcc
# wisps (0x822d18f8, records +0xf4c4 + 0x24 i: pos, vel, age, fade, frame counter, state byte): frame FU_HE_13..17 = rand(0, 5) + 0x13 per part at load
const WISP_N := 5
const WISP_FRAME0 := 19
const WISP_PIVOT := Vector2(8, 7)    # OPD pivot of frames 19..23
const WISP_R := 12.0                 # spawn: body + (12 sin(a + pi/2), 12 sin(a + 3.0)), a = rand(90 - spread, 90 + spread) deg (0x821bf80c, 0x821df71c, 0x821be748)
const WISP_PHASE := 3.0              # the y term adds 3.0 (0x821be748), not pi
const WISP_RISE := Vector2(0.5, 1.8) # vel.y = -rand(0.5, 1.8) px per frame (0x82103838, 0x82103bc4)
const WISP_SHRINK := 0.7             # scale = 1 - 0.7 x age (s) (0x82103bc8); at <= 0 the wisp ends
const WISP_FADE_AFTER := Vector2(10, 30)   # fade starts once age (frames) > rand(10, 30), re-rolled every frame (0x82103b00, 0x821bfa84)
const WISP_FADE_RATE := 4000.0       # alpha -= 4000 per second (0x821dfeb4)
const WISP_DEATH_VX := 5.0           # dying: vel.x = rand(-5, 5) every frame (0x821d8f54, 0x821d8700)
const WISP_DIST := [1400.0, 800.0, 500.0]  # 5 wisps when the local player's target point is within this of the body (zoom <= 1 / <= 2 / more), else 0;
                                           # 2 when the camera zoom <= the full-screen fit zoom (0x825989e8)

class Wisp:
	var spr: Sprite2D
	var pos := Vector2.ZERO      # +0x00 (world)
	var vel := Vector2.ZERO      # +0x08 px per frame (x is never reset: it keeps the last lunge / death value)
	var age := 0.0               # +0x14 frames
	var fade := 0.0              # +0x18
	var n := 0                   # +0x1c
	var st := 0                  # +0x20: 0 spawn, 1 alive, 2 ended
	var alpha := 255             # part colour alpha (vt+0x8c)
	var scale := 1.0             # part scale (vt+0x50)
	var shown := false           # part vt+0x20

var sub := 0
var set_facing := 1                  # +0x78: the loader's facing vector x (set.dat flip); drives the first drift direction only
var _facing_seen := false
var home := Vector2.ZERO             # +0xf3a8
var dir := Vector2.ZERO              # +0xf3c0
var speed := 0.0                     # +0xf418
var goal := Vector2.ZERO             # +0xf3b8: the player's position at the last hit
var ctrl := Vector2.ZERO             # +0xf3b0: spiral point
var ang := 0.0                       # +0xf41c
var turns := 0.0                     # +0xf444
var wobble := false                  # +0xf4b8
var wobble_n := 0                    # +0xf4b4
var squash := 0.0                    # +0xf428
var dead_t := 0.0                    # +0xf438
var dead_n := 0                      # +0xf43c
var fade_n := 0.0                    # +0xf42c: death alpha counter
var dscale := 1.0                    # +0xf424: death scale
var spread := 90.0                   # +0xf420: wisp spawn angle spread (deg)
var v80 := Vector2.ZERO              # +0x80 as last written by state 1 (the lunge does not touch it; the wisps read it)
var body_scale := Vector2.ONE        # body part scale (vt+0x54 x / vt+0x58 y)
var room_at: Callable = Callable()
var home_room := 0                   # +0xe4 room id at the spawn
var zoom_fit: Callable = Callable()  # () -> Vector2(camera zoom, full-screen fit zoom); default: the viewport's PlayerCamera
var wisps: Array = []
var _wisp_layer: Node2D = null

func _init_state() -> void:
	origin_shift = -BODY_PIVOT
	z_index = DrawOrder.FRONT        # Init: part vt+0xb0(5) on every part = render layer 5 (SRN2D_FRONT)
	home = position
	home_room = room_at.call(position) if room_at.is_valid() else 0
	play(4, true)   # Init 0x822cfc88: body anim 4
	if not _facing_seen:   # the set.dat flip is only the facing vector +0x78 (dir.x); Init 0x822cfc88 never calls the part flip vt+0x70, so the art is never mirrored
		_facing_seen = true
		set_facing = facing
	facing = art_dir
	dir = Vector2(set_facing, 0)   # state 0 (0x822d1778): dir.x = facing vector x (+0x78), dir.y 0
	speed = 0.0
	state = S_WANDER
	_make_wisps()

func _make_wisps() -> void:   # load 0x822cf9a8: 5 parts, frame rand(0, 5) + 0x13 each; records zeroed, state 0
	if _wisp_layer != null:
		return
	_wisp_layer = Node2D.new()
	add_child(_wisp_layer)
	move_child(_wisp_layer, 0)   # list +0xf8 is drawn before the body list +0x108 (0x82241ba0); body depth + 65.536
	for i in WISP_N:
		var w := Wisp.new()
		w.spr = Sprite2D.new()
		var fr := WISP_FRAME0 + rng.randi_range(0, 4)
		w.spr.texture = load("%s/frames/%03d.png" % [asset_dir, fr]) if asset_dir != "" else null
		w.spr.material = spr.material
		w.spr.centered = false
		w.spr.offset = -WISP_PIVOT
		w.spr.visible = false
		_wisp_layer.add_child(w.spr)
		wisps.append(w)

func _place_sprite() -> void:   # as EnemyBase; parts scale about the object position (draw 0x823d5008 builds the corners relative to it)
	if spr.sprite_frames == null or not sf.get_meta("offsets").has(spr.animation):
		return
	if spr.frame >= sf.get_meta("offsets")[spr.animation].size():
		return
	var o: Vector2 = sf.get_meta("offsets")[spr.animation][spr.frame]
	SpriteFlip.place(spr, o + origin_shift, facing != art_dir, _pivot_x())
	spr.position *= body_scale
	spr.scale = body_scale

func _set_body_scale(s: Vector2) -> void:
	body_scale = s
	_place_sprite()

func _on_hit_alive() -> void:   # vt+0x84 0x822d2798: wobble on, goal = the target point +0x60 (player body centre)
	wobble = true
	wobble_n = 0
	if target != null:
		goal = _target_point()

func _target_point() -> Vector2:   # +0x60 (0x822438f0 / 0x82448730): Player.target_point(), else the node position
	return target.target_point() if target.has_method("target_point") else target.position

func _think(dt: float) -> void:
	var f := dt * 60.0
	match state:
		S_INIT:
			state = S_WANDER
			return
		S_WANDER:
			_wander(dt)
		S_LUNGE:
			_lunge(f)
		S_DEAD:
			_death(dt, f)
			if state == S_DEAD:
				_wisps(dt, f)
			return
	_wisps(dt, f)
	_squash(f)

func _wander(dt: float) -> void:   # state 1 (0x822d0fac): per axis -drift past home, +drift otherwise; outside the spawn room drift + 0.01
	var dx := rng.randf_range(DRIFT.x, DRIFT.y)
	var dy := rng.randf_range(DRIFT.x, DRIFT.y)
	if room_at.is_valid() and room_at.call(position) != home_room:
		dx += DRIFT.x
		dy += DRIFT.x
	dir.x += -dx if position.x > home.x else dx
	dir.y += -dy if position.y > home.y else dy
	dir = dir.normalized()
	vel = dir * WANDER_V
	v80 = vel
	if speed < WANDER_V:
		speed += 60.0 * dt

func _squash(f: float) -> void:   # hit wobble / relax (0x822402e0 = body y scale)
	if wobble:
		squash = sin(wobble_n * 0.5)
		wobble_n += 1
		if wobble_n >= WOBBLE_FRAMES:
			wobble_n = 0
			wobble = false
			if state == S_WANDER and _near():
				state = S_LUNGE
				sub = 0
		_set_body_scale(Vector2(body_scale.x, 1.0 + squash * WOBBLE_K))
	else:
		squash = move_toward(squash, 0.0, WOBBLE_RELAX * f)
		_set_body_scale(Vector2(body_scale.x, 1.0 + squash * RELAX_K))

func _near() -> bool:
	if target == null:
		return false
	var p := _target_point()
	var d := p - position
	if absf(d.x) > LUNGE_BOX or absf(d.y) > LUNGE_BOX:
		return false
	return not room_at.is_valid() or room_at.call(p) == room_at.call(position)

func _step(f: float) -> void:   # position += dir x speed per frame (0x824d3cb8)
	vel = Vector2.ZERO
	position += dir * speed * f

func _lunge(f: float) -> void:
	match sub:
		0:   # 0x822d0d14: n = normalize(goal - body); angle of (body - goal): acos(-n.x), negative when -n.y < 0; spiral point 140 px out
			var n := (goal - position).normalized()
			ang = acos(clampf(-n.x, -1.0, 1.0))
			if -n.y < 0.0:
				ang = -ang
			ang = fmod(ang, TAU)
			ctrl = goal - n * SPIRAL_R
			speed = SPEED0
			turns = 0.0
			sub = 1
		1:   # 0x822d0948: spiral point = goal + (cos, sin)(angle) x (140 - 7 t); t += 1 when an axis offset was 0 or changed sign
			ang = fmod(ang + SPIRAL_STEP * f, TAU)
			var prev := ctrl - goal
			ctrl = goal + Vector2(cos(ang), sin(ang)) * (SPIRAL_R - turns * SPIRAL_SHRINK)
			var now := ctrl - goal
			if prev.x == 0.0 or now.x * prev.x < 0.0 or prev.y == 0.0 or now.y * prev.y < 0.0:
				turns += 1.0
			dir = (ctrl - position).normalized()
			if turns >= TURNS and absf(now.y) < 50.0:
				turns = 0.0
				sub = 2
			_ramp(f)
			_step(f)
		2:   # 0x822d0584: dash, steer toward the goal; ends when within 3 px of the goal's x (y not tested)
			var to := (goal - position).normalized()
			dir = (dir * (1.0 - STEER) + to * STEER).normalized()
			_ramp(f)
			_step(f)
			turns += f   # +0xf444 counts frames here (no limit in the exe)
			if absf(position.x - goal.x) <= END_X:
				turns = 0.0
				sub = 3
		3:   # 0x822d04a0: brake by 0.08 per frame; at <= 1 back to wandering (speed kept); still moves this frame
			if speed <= 1.0:
				state = S_WANDER
				sub = 0
			else:
				speed -= BRAKE * f
			_step(f)

func _ramp(f: float) -> void:   # +0.05 per frame while under 4
	if speed < SPEED_MAX:
		speed += SPEED_UP * f

# state 4 (0x822cffb0): SE every 7 frames, sink, spark / flame-blob emitters, shrink, alpha 255 - 2 n on the body and the wisps, removed at 0
func _death(dt: float, f: float) -> void:
	vel = Vector2.ZERO
	if sub == 0:
		SePlayer.play_cue(VX_DEATH, position)
		dead_t = 0.0
		dead_n = 0
		sub = 1
	var fr := int(dead_t * 60.0)
	if fr % 7 == 0 and fr != int((dead_t - dt) * 60.0):
		SePlayer.play(SE_DEATH, position)
	position.y += SINK * dead_t * dead_t * f   # sinks: y + 3 t^2 per frame (y down)
	var fx_parent := get_parent()
	if dead_n % 3 == 0 and fade_n < 250.0:
		FxBurst.start(fx_parent, position + Vector2(0, SPARK_DY), SPARK_R * dscale, SPARK_DUR, SPARK_N, _spark.bind(fx_parent))
	FxBurst.start(fx_parent, position + Vector2(0, BLOB_DY), BLOB_R * dscale, BLOB_DUR, int(dscale * 2.0) + 1, _blob.bind(fx_parent))
	dscale -= dead_t * SHRINK * f
	var sn := sin(dead_t * WOBBLE_DEATH)
	var bs := body_scale
	if dscale > 0.0:
		bs.x = dscale
	if dscale - sn > 0.0:
		bs.y = dscale - 0.5 * sn
	_set_body_scale(bs)
	if dscale > 0.0:
		spread = dscale * 90.0
	fade_n += f
	var a := int(255.0 - FADE_PER_FRAME * fade_n)
	if a < 1:
		fade_n = 0.0
		modulate.a = 0.0
		visible = false
		removed = true
		state = S_GONE
	else:
		spr.modulate.a = a / 255.0
		for w in wisps:
			w.alpha = a
	dead_t += dt
	dead_n += 1

# Layers (read 2026-11-15): the spark factory sets vt+0x38(5) = layer 5 at depth 0x8291fc90 = 25000 (static initialiser chain 0x827d7520: +5000 steps),
# in front of the Ectoplasm's own layer-5 parts; the blob factory sets no layer (effect base default 3) at depth 65.536 + 0x8291fc70 = 15065.536:
# in front of the players (15000 + slot), behind the Ectoplasm (layer 5).
func _spark(at: Vector2, parent: Node) -> void:   # 0x822d2090
	var s := FxSprite.spark(parent, 0, at)
	if s != null:
		s.z_index = DrawOrder.FRONT + 1
		s.vel = SPARK_V
		s.accel = Vector2(0, -rng.randf_range(SPARK_ACC.x, SPARK_ACC.y))

func _blob(at: Vector2, parent: Node) -> void:   # 0x822d22f0
	var b := FxBlob.spawn(parent, at, Vector2(rng.randf_range(-1.0, 1.0), -rng.randf_range(2.0, 4.0)), Vector2.ONE, BLOB_COLOR, 0.0, BLOB_ALPHA)
	if b != null:
		b.z_index = DrawOrder.layer_depth(3, 15065.536)

func _zoom_fit() -> Vector2:
	if zoom_fit.is_valid():
		return zoom_fit.call()
	var c := get_viewport().get_camera_2d() if is_inside_tree() else null
	if c is PlayerCamera:
		return Vector2(c.z, c.zoom_for(PlayerCamera.FULL))
	return Vector2(1.0, 0.0)

func _wisp_count() -> int:   # 0x822d18f8 head (LOD): 2 at full-screen zoom, else 5 near the local player's target point (+0xf4bc), 0 far
	var zf := _zoom_fit()
	if zf.x <= zf.y:
		return 2
	var lim: float = WISP_DIST[0] if zf.x <= 1.0 else (WISP_DIST[1] if zf.x <= 2.0 else WISP_DIST[2])
	var p := _target_point() if target != null else position
	return WISP_N if (p - position).length() <= lim else 0

func _wisps(dt: float, f: float) -> void:   # 0x822d18f8 (states 1, 2 and 4), then vt+0x1c 0x822d23d8 places the parts at the records
	var count := _wisp_count()
	for i in wisps.size():
		var w: Wisp = wisps[i]
		match w.st:
			0:
				if i < count:
					w.shown = true
					var a := deg_to_rad(rng.randf_range(90.0 - spread, 90.0 + spread))
					w.pos = position + Vector2(sin(a + PI * 0.5), sin(a + WISP_PHASE)) * WISP_R
					w.vel.y = -rng.randf_range(WISP_RISE.x, WISP_RISE.y)
					w.st = 1
					w.n = 0
				else:
					w.shown = false
			1:
				if state == S_LUNGE:
					w.vel.x = -v80.normalized().x   # normalize(+0x80) x (-1, ...)
				elif state == S_DEAD:
					w.vel.x = rng.randf_range(-WISP_DEATH_VX, WISP_DEATH_VX)
				w.pos += w.vel * f
				w.age += f
				var s := 1.0 - w.age / 60.0 * WISP_SHRINK
				if s > 0.0:
					w.scale = s
				else:
					w.scale = 0.0
					w.st = 2
					w.alpha = 0
					w.age = 0.0
					w.fade = 0.0
				if w.age > rng.randf_range(WISP_FADE_AFTER.x, WISP_FADE_AFTER.y):
					w.fade += dt * WISP_FADE_RATE
				var al := 255.0 - w.fade
				w.n += 1
				w.shown = w.n % 2 == 0   # drawn every other frame
				if al > 0.0:
					w.alpha = int(al)
				else:
					w.alpha = 0
					w.shown = false
					w.age = 0.0
					w.st = 2
					w.fade = 0.0
			2:
				w.st = 0   # index < 5: respawns on the next call
		w.spr.visible = w.shown and w.scale > 0.0 and w.alpha > 0
		w.spr.position = w.pos - position
		w.spr.scale = Vector2(w.scale, w.scale)
		w.spr.modulate.a = w.alpha / 255.0

func _on_death() -> void:   # OnDeath 0x822d2820
	state = S_DEAD
	sub = 0

func _reset() -> void:
	modulate.a = 1.0
	spr.modulate.a = 1.0
	position = spawn_pos
	wobble = false
	squash = 0.0
	sub = 0
	fade_n = 0.0
	dscale = 1.0
	spread = 90.0
	body_scale = Vector2.ONE
	for w in wisps:
		w.st = 0
		w.shown = false
		w.alpha = 255
		w.scale = 1.0
		w.age = 0.0
		w.fade = 0.0
		w.spr.visible = false
	_init_state()

# The body frame's hit box carries flags 0x40002009 (vt+0x9c 0x822d24c0): bit 0x2000 = curse, applied to the player by the hit resolver (docs/PLAYER_AILMENTS.md).
func contact_flags() -> int:
	return 0x40002009
