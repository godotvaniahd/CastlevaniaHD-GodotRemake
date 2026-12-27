# Merman ("fm68") per docs/enemies/fm68.md (checklist run 2026-11-02; vtable 0x821e34f8, Think 0x822df750). Actions 0 walk, 1 approach, 2 wind-up,
# 3 spit, 4 release, 6 swim, 7 leap, 8 death, 9 removed. OPD anims 0 walk, 1 wind-up, 2 release, 3 swim.
# Hooks: is_solid(p) -> bool, is_water(p) -> bool (collision type 8, 0x823c4300), room_at(p) -> int, spawn_shot(shot), on_se(id, pos).
# The exe position (+0x58, "part 0") is the OPD frame pivot (79, 33) of every frame 0..17; the Godot position is the feet, FEET_BELOW = 27 below it
# (body box bottom canvas 57 + 3 = 60, the Init probe box is moved 3 px down). All exe tests use _pt() = the pivot.
# Sight 0x822e1640: target point (+0x60, body middle) within 180 px of the pivot, same room. Water 0x822e1368 = water at (x, pivot y + box top) (head),
# 0x822e1490 = at box bottom (feet); 0x822e15b8(standing) = head, or feet and standing. Wall / edge 0x822e18e0: box edge +-8 on the moving side at the
# pivot's y (wall edge probes 0x823c2468 / 0x823c2720), else a floor tile 8 px under the box bottom.
# Swim 0x822e0558: phase += (pi/2)*dt, vy = 15*sin(phase) px/s, turn to the target every 1 s, leap when seen, |dx| <= 40, 2 s run out and the target
# not below the box bottom; floor probe 30 px under the pivot re-places it. Leap 0x822e0970: gravity only while the head is out of water,
# 600 dt + 0.4 T^2 per frame, snaps to the swim surface (+0xf3e4, set on entering swim from anything but the leap) when below it, splash out / in.
# Spit: the holder (0x824f6388, type 8) is placed at the pivot + (30 dir, -5) and fires every 0.12 s (+0x184 = 1.0 for type 8; 2.0 is the other types) from its first
# update until released (action 4 / death) or 20 s; each shot starts there + (rand(0,5) dir, rand(-5,5)). Wind-up ends when anim 1 reaches OPD frame 12.
# Death 0x822e0ce8: frame 13 part fades 255 -> 0 in 0.5 s, p_com00 effect every 0.02 s at pivot + (rand(-15, 15), -20 + rand(-25, 25)), SE 0x38 every 0.06 s.
class_name EnemyMerman extends EnemyBase
const PIVOT_X := 79.0
const PIVOT_Y := 33.0
const FEET_BELOW := 27.0
## the set.dat point is the exe position = the frame pivot (79, 33), 27 px above the feet; Init 0x822df398 tests the water at the head there
func place_at(set_point: Vector2) -> void:
	position = set_point + Vector2(0, FEET_BELOW)

func _init() -> void:
	origin_shift = Vector2(-PIVOT_X, -(PIVOT_Y + FEET_BELOW))
	exe_terrain = EnemyTerrain.new()   # BT-6: the base terrain step (EnemyBase._terrain_frame); the exe point = the pivot
	exe_pt = Vector2(0.0, -FEET_BELOW)

func _pivot_x() -> float:   # sprite and boxes mirror about the pivot (the exe position)
	return 0.0

func _pt() -> Vector2:   # +0x58 / part 0
	return position - Vector2(0.0, FEET_BELOW)

func _tp() -> Vector2:   # +0x60 target point
	if target == null:
		return _pt()
	return target.target_point() if target.has_method("target_point") else target.position

const A_WALK := 0
const A_APPROACH := 1
const A_WINDUP := 2
const A_SPIT := 3
const A_RELEASE := 4
const A_SWIM := 6
const A_LEAP := 7
const A_DEATH := 8
const A_GONE := 9
const WALK_VX := 40.0
const RECOIL_VX := 100.0
const MOUTH := Vector2(30, -5)   # holder offset from the pivot (ctor 0x824f6388 type 8: +-30 = 0x821bfa84, y - 5 = 0x821f8a10)
const WINDUP_END_FRAME := 12     # 0x823d4098(sprite, 1) == 12 ends action 2
const LEAP_VY := -400.0
const LEAP_G := 600.0          # 0x821c6d4c, plus 0.4 T^2 per frame (0x821c497c 0.8 x 0.5)
const SIGHT := 180.0           # 0x821db888
const SWIM_AMP := 15.0         # vy amplitude px/s (0x821c4528)
const SWIM_RATE := PI / 2      # phase rate (0x82920018, static init)
const SWIM_WAIT := 2.0         # +0xf3c8 before a leap
const SWIM_FLOOR := 30.0       # floor probe 30 px under the pivot (0x821f8b50)
const SURFACE_SNAP := 5.0      # 0x821d8700
const EDGE_K := 8.0            # 0x821c0328
const SE_SHOT := 0x9b          # SE_EN_HANGYOJIN_SHOT
const SE_SPLASH := 0x10        # SE_PL_WATER_2 (0x822e1c88, with the splash effect 0x8223dd90 = WaterSplash)
const SE_DEATH := 0x38         # SE_EN_ZAKO_OUT_SMALL, every 0.06 s of action 8 (+0xf3b0 resets after each play)
const DEATH_FRAME := 13        # +0xf8[0] frame part shown at death
const DEATH_FADE := 0.5        # +0xf3b4
const DEBRIS_EVERY := 0.02     # 0x821c2cb4
const WALK_TURN := 4.0         # +0xf3bc
const WALK_LOOK := 0.5         # +0xf3c0 at entry; 0.25 between polls
const WALK_LOOK_AGAIN := 0.25
const AIM_EVERY := 1.0         # +0xf3cc
const SPIT_NEAR := 30.0        # 0x821bfa84
const SPIT_FAR := 60.0         # 0x821c3000

var is_water: Callable = Callable()
var water_top: Callable = Callable()   # stage hook: surface y of the water volume holding a point, NAN when none (0x822e1ec0 / 0x823772f0)
var water_prev := -1.0                  # +0xf3d0 (negative = not seen yet)
var water_rects: Callable = Callable()  # stage hook: () -> [Rect2 or null, Rect2 or null], the water manager's volumes 0 / 1 (0x823772f0; null = absent)
var splashes := 0                       # for tests
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()
var on_se: Callable = Callable()
var holder: Dictionary = {}   # active spit holder: t (spawn timer +0x170), age (+0x174)
var holder_fx: EnemyMermanHolder = null
const SHOT_DT := 0.12          # 0.12 x +0x184 (1.0 for type 8)
const HOLD_MAX := 20.0
var req := -1                  # +0xf3a8
var t := 0.0                   # action timer
var phase := 0.0               # +0xf3c4
var surface_y := 0.0           # +0xf3e4 (exe y)
var shots := 0                 # for tests
var swim_t := 0.0              # +0xf3c8
var turn_t := 0.0              # +0xf3cc
var death_se := 0.0            # +0xf3b0
var debris_t := 0.0            # +0xf3ac
var turn_walk := 0.0           # +0xf3bc
var look_t := 0.0              # +0xf3c0
var aim_t := 0.0               # +0xf3cc in action 1
var leap_t := 0.0              # +0xf3b8
var splash_out := false        # +0xf3fd
var splash_in := false         # +0xf3fe
var seen := false              # +0xf3dc

func _se(id: int) -> void:
	if on_se.is_valid():
		on_se.call(id, position)
	else:
		SePlayer.play(id, position)

# Splash 0x822e1c88 (CONFIRMED 2026-11-15): type = the volume holding part 0 (0x822e1ec0: the first manager rect containing the point, 2 when
# none or no manager), effect 0x8223dd90 at part 0 x (type 2 also reads the tile surface 0x8223eae0), then SE 0x10 when the effect registered.
func _splash() -> void:
	var p := _pt()
	var vtype := 2
	if water_rects.is_valid():
		var r: Array = water_rects.call()
		for i in mini(r.size(), 2):
			if r[i] != null and _in_rect(r[i], p):   # edges inclusive (the vector compares are <=)
				vtype = i
				break
	var sy := WaterSplash.tile_surface(hit, p) if vtype == 2 else 0.0
	WaterSplash.spawn(get_parent(), p.x, vtype, sy, water_rects, rng)
	splashes += 1
	_se(SE_SPLASH)

static func _in_rect(r: Rect2, p: Vector2) -> bool:
	return p.x >= r.position.x and p.x <= r.end.x and p.y >= r.position.y and p.y <= r.end.y

func _water(p: Vector2) -> bool: return is_water.is_valid() and is_water.call(p)

# Water level follow 0x822e1b00 (CONFIRMED 2026-11-07, called by the swim 0x822e0558): v = the volume holding part 0 (0x822e1ec0: 0, 1, 2 = none);
# with a volume, its top y (0x823772f0) is compared with the last one +0xf3d0: delta +0xf3d4 = top - last (0 the first time), last = top; delta > 0
# (the surface went down: a draining sluice) -> y = part y + delta. Never upward.
func _water_follow() -> void:
	if not water_top.is_valid():
		return
	var top: float = water_top.call(_pt())
	if is_nan(top):
		return
	var d := 0.0
	if water_prev >= 0.0:
		d = top - water_prev
	water_prev = top
	if d > 0.0:
		position.y += d

# Body box 0 of the current frame relative to the pivot, mirrored (vt+0xe4 of the sprite part with the flip).
func _box() -> Rect2:
	var bs := super.boxes()
	if bs.is_empty():
		return Rect2(-3.0, -18.0, 8.0, 42.0)
	var r: Rect2 = bs[0]
	return Rect2(r.position - _pt(), r.size)

func _head_water() -> bool:   # 0x822e1368
	return _water(_pt() + Vector2(0.0, _box().position.y))

func _feet_water() -> bool:   # 0x822e1490
	return _water(_pt() + Vector2(0.0, _box().end.y))

func _in_water(standing := false) -> bool:   # 0x822e15b8
	if _head_water():
		return true
	return standing and _feet_water() and _solid(position + Vector2(0, 1))

# 0x822e1640: same room, 2D distance pivot -> target point <= 180.
func _sees() -> bool:
	if target == null:
		return false
	var tp := _tp()
	if room_at.is_valid() and room_at.call(tp) != room_at.call(_pt()):
		return false
	return _pt().distance_to(tp) <= SIGHT

func _init_state() -> void:   # Init 0x822df398
	exe_terrain.clear()
	exe_terrain.gravity_on = true
	if _in_water():
		vel = Vector2.ZERO
		surface_y = _pt().y
	else:
		vel = Vector2(WALK_VX * (1 if rng.randi_range(-50, 49) > 0 else -1), 0)
		_register_body()
		_floor_drop()
	state = A_WALK
	look_t = WALK_LOOK
	turn_walk = WALK_TURN
	play(0, true)

# Base first-update drop (+0x11d != 0 with probes set): 100 px ray from the exe point, probe point on the surface.
func _floor_drop() -> void:
	if hit != null:
		position.y = BodyProbe.exe_drop(hit, _pt(), 0.0)
	else:
		position.y = BodyProbe.drop_to_floor(_solid, position)

# Init / walk setup: the body box 0 of the current frame with top and bottom + 3 -> 0x82243b90.
func _register_body() -> void:
	var b := _box()
	exe_terrain.register_frame_box({"x": b.position.x, "y": b.position.y, "w": b.size.x, "h": b.size.y}, 3, 3)

func _set_action(a: int) -> void:   # table 0x821def00: every setup starts with +0x11d = 1
	var prev := state
	state = a
	t = 0.0
	exe_terrain.gravity_on = true
	match a:
		A_WALK:
			_register_body()
			look_t = WALK_LOOK
			turn_walk = WALK_TURN
			play(0, true)
			vel = Vector2(WALK_VX * (1 if rng.randi_range(-50, 49) > 0 else -1), 0)
		A_APPROACH:
			play(0, true)
			vel = Vector2(WALK_VX * (1.0 if target and _tp().x - _pt().x > 0.0 else -1.0), 0)
			aim_t = 0.0
		A_WINDUP:
			vel = Vector2.ZERO
			play(1, false)
		A_SPIT:
			vel.x = -RECOIL_VX * facing
			holder = {"t": 0.0, "age": 0.0}
			holder_fx = EnemyMermanHolder.new()
			add_child(holder_fx)
			holder_fx.position = _holder_pos() - position
		A_RELEASE:
			play(2, false)
			vel = Vector2.ZERO
			_release()
		A_SWIM:   # +0x125 = 0, counts 0, +0x11d = 0
			exe_terrain.clear()
			exe_terrain.gravity_on = false
			_release()
			play(3, true)
			vel = Vector2.ZERO
			if prev == A_LEAP:
				phase = PI / 2
			else:
				phase = float(rng.randi_range(0, 2))   # rand(0, 3)
				surface_y = _pt().y
			swim_t = SWIM_WAIT
			turn_t = 0.0
		A_LEAP:
			leap_t = 0.0
			splash_out = false
			splash_in = false
			exe_terrain.clear()   # +0x125 = 0, counts 0 (+0x11d stays 1, no probes: the leap's own gravity)
			vel.y = LEAP_VY
		A_DEATH:
			_release()
			death_se = 0.0
			debris_t = 0.0
			var away := 1.0 if target == null or position.x >= target.position.x else -1.0   # no hit record (a shot, a contact): away from the target
			if _hit_sx != 0.0:
				away = _hit_sx   # +0x1b4 > 0 -> +100, else -100 (the hit direction x: attacker region vector, else victim centre - attacker centre)
			vel = Vector2(RECOIL_VX * away, -200)
			show_frame(DEATH_FRAME)

var _hit_sx := 0.0             # sign of +0x1b4.x of the last player hit (0 = none recorded)

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if hit_from != Vector2.INF or hit_vec != Vector2.ZERO:   # 0x82246df0: +0x1b4 = the attack region vector, else unit(victim centre - attacker centre)
		var hb := hurt_boxes()
		var vc: Vector2 = hb[0].get_center() if not hb.is_empty() else position
		var dv: Vector2 = hit_vec if hit_vec != Vector2.ZERO else (vc - hit_from)
		_hit_sx = 1.0 if dv.x > 0.0 else -1.0
	else:
		_hit_sx = 0.0
	return super(power, flags, dragon_helm, berserker)

func streams_late_parts() -> bool:   # the spit holder glow is made in the think
	return true

func _think(dt: float) -> void:
	if (state == A_WALK or state == A_APPROACH) and vel.x != 0.0:
		facing = 1 if vel.x > 0.0 else -1
	t += dt
	seen = _sees()
	_holder_step(dt)
	match state:
		A_WALK:   # 0x822e0018
			if _in_water():
				_splash()
				if req < 0:
					req = A_SWIM
			elif not exe_terrain.in_air:   # 0x82240348(this, 1, 0): nothing while not standing
				look_t -= dt
				turn_walk -= dt
				if look_t >= 0.0:
					if _blocked() or turn_walk < 0.0:
						vel.x = -vel.x
						turn_walk = WALK_TURN
				else:
					look_t = WALK_LOOK
					if not seen:
						look_t = WALK_LOOK_AGAIN
					elif req < 0:
						req = A_APPROACH
		A_APPROACH:   # 0x822e0190
			if _in_water():
				_splash()
				if req < 0:
					req = A_SWIM
			else:
				aim_t += dt
				var dx := _tp().x - _pt().x if target else 0.0
				if aim_t > AIM_EVERY:
					aim_t = 0.0
					vel = Vector2(WALK_VX * (-1.0 if dx <= 0.0 else 1.0), 0)
				if not seen:
					if req < 0: req = A_WALK
				else:
					var d := _pt().distance_to(_tp())
					if d >= SPIT_NEAR:
						if d < SPIT_FAR and req < 0: req = A_WINDUP
					elif req < 0:
						req = A_WALK
					if _blocked():
						vel.x = -vel.x
						aim_t = 0.0
		A_WINDUP:   # 0x822e1198; actions 2, 3 and 4 all splash and swim when the head is under water
			if _in_water():
				_splash()
				if req < 0:
					req = A_SWIM
			elif _frame_index() == WINDUP_END_FRAME and req < 0:
				req = A_SPIT
		A_SPIT:
			if _in_water():
				_splash()
				if req < 0: req = A_SWIM
			else:
				vel.x -= 1.2 * vel.x * dt
				if t >= 0.8 and req < 0: req = A_RELEASE
		A_RELEASE:
			if _in_water():
				_splash()
				if req < 0: req = A_SWIM
			elif anim_finished() and req < 0: req = A_WALK
		A_SWIM:   # 0x822e0558
			_water_follow()
			phase += SWIM_RATE * dt
			swim_t -= dt
			vel = Vector2(0, sin(phase) * SWIM_AMP)
			if not _in_water(true):
				if req < 0:
					req = A_WALK
			else:
				var tp := _tp()
				var dx := tp.x - _pt().x
				turn_t += dt
				if turn_t > 1.0:
					turn_t = 0.0
					facing = 1 if dx > 0.0 else -1
				if seen and absf(dx) <= 40.0 and swim_t < 0.0:
					if int(tp.y) <= int(_pt().y) + int(_box().end.y) and req < 0:
						req = A_LEAP
				_swim_floor()
		A_LEAP:   # 0x822e0970
			var delta := surface_y - _pt().y
			if splash_out and not splash_in and _in_water():
				splash_in = true
				_splash()
			if absf(delta) >= SURFACE_SNAP or vel.y <= 0.0:
				if delta < 0.0:
					position.y = surface_y + FEET_BELOW
					if req < 0: req = A_SWIM
			else:
				position.y = surface_y + FEET_BELOW
				if req < 0: req = A_SWIM
			if not _head_water():
				if not splash_out:
					splash_out = true
					_splash()
				leap_t += dt
				vel.y += LEAP_G * dt + 0.4 * leap_t * leap_t
		A_DEATH:   # 0x822e0ce8
			# gravity: the base step while the probes stay registered (a death in swim / leap keeps flying up at -200)
			debris_t += dt
			if debris_t > DEBRIS_EVERY:
				debris_t = 0.0
				_debris()
			death_se += dt
			if death_se > 0.06:
				death_se = 0.0
				_se(SE_DEATH)
			spr.modulate.a = clampf(1.0 - t / DEATH_FADE, 0.0, 1.0)
			if t >= DEATH_FADE:
				spr.visible = false
				if req < 0: req = A_GONE
		A_GONE:
			removed = true
			visible = false
			vel = Vector2.ZERO
	if req >= 0:
		var r := req
		_set_action(r)
		req = -1

# OPD frame index of the animation step now showing (the exe asks 0x823d4098 for the frame of the current step).
func _frame_index() -> int:
	var steps: Array = sf.get_meta("steps").get(spr.animation, [])
	if spr.frame < steps.size():
		return int(steps[spr.frame])
	return -1

# Floor probe 30 px under the pivot (0x823c2d80): lifts the swimmer out of the floor (only while a target exists).
func _swim_floor() -> void:
	var p := _pt()
	if hit != null:
		var ofs := hit.floor_ofs(int(p.x), int(p.y + SWIM_FLOOR), false, true)
		if ofs != 0:
			position.y += ofs
	else:
		var up := BodyProbe.lift_out(_solid, position, 64)
		if up > 0:
			position.y -= up

func _release() -> void:   # 0x8249c260: the holder only fades out
	if not holder.is_empty() and holder_fx != null and is_instance_valid(holder_fx):
		holder_fx.release()
	holder_fx = null
	holder.clear()

func _holder_pos() -> Vector2:   # ctor / update 0x824f66c0: pivot + (+-30, -5)
	return _pt() + Vector2(MOUTH.x * facing, MOUTH.y)

func _holder_step(dt: float) -> void:   # 0x824f66c0
	if holder.is_empty():
		return
	holder.age += dt
	if holder_fx != null and is_instance_valid(holder_fx):
		holder_fx.position = _holder_pos() - position
	if holder.age > HOLD_MAX:
		_release()
		return
	holder.t -= dt
	if holder.t >= 0.0:
		return
	holder.t = SHOT_DT
	var s := EnemyMermanShot.new()
	var hp := _holder_pos()
	s.launch(hp, facing, atk, rng)
	CharlotteBound.tag(s, self)   # BS-C2: once per caster (Splash Needle 1870)
	shots += 1
	_se(SE_SHOT)
	_droplet(hp)
	if spawn_shot.is_valid():
		spawn_shot.call(s)
	else:
		s.free()

# The 0xcc-byte flame blob the holder starts with every shot (0x824970a0): drift (+-rand(2, 5), rand(0, 1)) px per tick, damping 0.7 (0x82103bc8),
# colour 0x4080ffff, fade after 0.1 s (0x821037d8).
func _droplet(at: Vector2) -> void:
	var par := get_parent()
	if par == null:
		return
	var b := FxBlob.spawn(par, at, Vector2(rng.randf_range(2.0, 5.0) * facing, rng.randf_range(0.0, 1.0)), Vector2(0.7, 0.7), Color(0.25, 0.5, 1.0), 0.1, 255.0)
	if b != null:
		b.z_index = DrawOrder.layer_depth(3, 15065.536)   # made without an emitter (0x824f66c0)

# Death debris: p_com00 effect type 0 (0x8222d4d0) at the pivot + (rand(-15, 15), -20 + rand(-25, 25)); it plays its anim once and frees itself.
func _debris() -> void:
	var par := get_parent()
	if par == null:
		return
	var at := _pt() + Vector2(rng.randf_range(-15.0, 15.0), -20.0 + rng.randf_range(-25.0, 25.0))
	FxSprite.spark(par, 0, at)

# Wall or edge ahead (0x822e18e0): x = pivot + box edge -+ 8 on the moving side (vx <= 0 left), y = the pivot; a wall edge probe there is a wall,
# else the tile 8 px under the box bottom must be non-empty or it is an edge.
func _blocked() -> bool:
	var b := _box()
	var p := _pt()
	var px := p.x + (b.position.x - EDGE_K if vel.x <= 0.0 else b.end.x + EDGE_K)
	if hit != null:
		var w := hit.edge_l(int(px), int(p.y), true) if vel.x <= 0.0 else hit.edge_r(int(px), int(p.y), true)
		if w != 0:
			return true
		return (hit.tile_px(int(px), int(p.y + b.end.y + EDGE_K)) & 0xff) == 0
	return _solid(Vector2(px, p.y)) or not _solid(Vector2(px, p.y + b.end.y + EDGE_K))

func boxes() -> Array:
	return [] if state >= A_DEATH else super.boxes()

func _on_death() -> void:
	_set_action(A_DEATH)

# Driver vt+0x10 0x822df620 (CONFIRMED 2026-11-07): base driver 0x82240cb0, then while petrified (+0x220) a held shot holder (+0xf3f8) is released
# (0x82487e28, as action 4) and the handle cleared.
func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if petrified and not holder.is_empty():
		_release()

func _reset() -> void:
	spr.visible = true
	spr.modulate.a = 1.0
	req = -1
	_release()
	_init_state()
