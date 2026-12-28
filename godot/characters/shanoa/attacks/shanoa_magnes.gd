## Shanoa's Magnes on RB (SHANOA.md 1, dllShanoa states 0x25 and 0x26, CONFIRMED code unless tagged). Holding RB with a magnet hook within 64 px of the body
## centre latches her on (Function_832514E8, called by nearly every state's Update): state 0x25 (Enter 0x832525a8, Update 0x832526d0) has no gravity and
## sets her velocity every frame to a spring toward the magnet, 6 x (magnet - centre) px/s, plus the stick: each held direction adds 64 per frame to an offset
## (none held = 0, capped at length 384), so she hovers up to 384 / 6 = 64 px from the hook in the steered direction. Past 80 px from the hook (d^2 > 6400) she
## lets go and falls (0xf). Releasing RB launches her toward the hook (state 0x26, Update 0x83252b28): velocity (magnet - centre) x walk speed x 0.09375,
## ax = -0.5 vx, normal gravity; the flight is Julius's launch flight (JuliusSwing): double jump in place, dive kick, +-walk steering, rolling landing at |vx| > walk / 2.
## While latched or in flight, X / Y / B attacks run as air overlays. The magnet search is the nearest hook of the room at the body centre (0x8244fee8 -> 0x823c3440), then the 64 px latch test.
class_name ShanoaMagnes extends CharacterSkill

enum Phase { NONE, PULL, FLIGHT }

const SE_LATCH := 0x1f2      # SE_PL_MAGNET, pushed by the DLL at the latch Enter 0x832525a8
const GRAB_R2 := 4096.0     # 0x83242d14: d^2 <= 4096 (64 px) latches
const BREAK_R2 := 6400.0    # 0x83242d20: d^2 > 6400 (80 px) lets go
const SPRING := 6.0         # 0x832421e0
const STEP := 64.0          # 0x8324222c: per frame and held direction
const CLAMP2 := 147456.0    # 0x83242d2c (384^2)
const CLAMP := 384.0
const ANALOG_MIN := 0.1     # stick magnitude threshold of the analog branch
        # 0x83242d30
const LAUNCH_K := 0.09375   # 0x83242d24: x walk speed (P+0x13c)
const LAUNCH_BRAKE := -0.5  # 0x83242d28
const LAUNCH_VY := -203.0   # 0x8324214c: the double jump
const FLIGHT_STEER := 0.1   # 0x832421a4
const LAND_ROLL_VX := 0.5   # x walk
const LAND_ROLL_KEEP := 1.0 / 3.0   # 0x83242d1c
const ANIM_MAGNES := 0xfa   # OPD 91
const ANIM_DJ := 0x20

var phase := Phase.NONE
var mag := Vector2.ZERO
var offset := Vector2.ZERO   # state +0x14 / +0x18
var vx := 0.0
var vy := 0.0
var ax := 0.0
var grav := Player.GRAVITY
var dj_used := false
var steer_free := false
var save: SaveData = null
## Tests: left / right / up / down / RB held, jump pressed this frame.
## Test hook: an analog stick value (screen y down) used while the player is scripted.
var script_stick := Vector2.ZERO
var script_left := false
var script_right := false
var script_up := false
var script_down := false
var script_rb := false
var script_jump := false
var ring: MagnesRing = null    # MG-E1: the search ring (effect 0xe) while RB is held
var link: MagnesLink = null    # MG-E2: the link field while latched (effect 5)
var _hurt_latch: bool = false

func setup_magnes(p: Player, s: SaveData) -> void:
	player = p
	save = s
	p.skill = self

func busy() -> bool:
	return false   # the pull and the flight accept attack requests (overlays)

# --- input ---
func _held(a: StringName, scripted: bool) -> bool:
	return scripted if player.use_script else GameInput.held(a)

func _rb() -> bool:
	return script_rb if player.use_script else (InputMap.has_action("guardian") and GameInput.held("guardian"))

func _jump_pressed() -> bool:
	if player.use_script:
		var j := script_jump
		script_jump = false
		return j
	return GameInput.just("jump")

## The RB slot (equip word 12) holds Magnes (INFERRED gate: the DLL's vt+0x3c4 check is not traced).
func ready_slot() -> bool:
	if save == null:
		return true
	if not save.char_initialized(ShanoaGlyphs.SHANOA):
		return ItemCatalog.START_EQUIPMENT["Shanoa"].get(12, 0) == ShanoaGlyphs.MAGNES
	return save.equip(ShanoaGlyphs.SHANOA, 12) == ShanoaGlyphs.MAGNES

func centre() -> Vector2:
	return player.body_rect().get_center()

func magnet_points() -> Array:
	var out := []
	if player == null or not player.is_inside_tree():
		return out
	var room := -1   # the anchors are 0x40000000 room objects of the hook object's room: only a player in that room finds them (magnetHook.md)
	if "hit" in player and player.hit != null:
		room = player.hit.room_px(centre())
	return GimmickMagnetHook.query(player.get_tree(), room)

## The hook search (host 0x8244fee8): the nearest hook point of the body centre's room (0x823c3440, no distance cap), then the latch test d^2 <= 4096 (64 px).
func find_magnet() -> Variant:
	var c := centre()
	var best = GimmickMagnetHook.nearest(magnet_points(), c)
	if best != null and c.distance_squared_to(best) > GRAB_R2:
		return null
	return best

## Only local actions can request Magnet. Death, stone and a grab exclude it.
func _can_latch() -> bool:
	var p := player
	return not (p.dead or p.stone or p.held_by != null) and p._is_local()

func _skill_update(dt: float) -> bool:
	_effects()
	_hurt_latch = false
	match phase:
		Phase.PULL:
			return _pull(dt)
		Phase.FLIGHT:
			return _flight(dt)
	if player.hurt_t > 0.0 or player.knock or player.vacuum:
		_hurt_latch = true
		return false
	return _try_latch() and _pull(dt)

## Run only after a continuing reaction. Landing, vacuum release and a new hit
## interrupting an active pull or flight have already chosen the next action.
func after_hurt_update() -> void:
	if _hurt_latch:
		_try_latch()

func _try_latch() -> bool:
	if not (_rb() and ready_slot() and _can_latch()):
		return false
	var m: Variant = find_magnet()
	if m == null:
		return false
	begin(m)
	return true

## MG-E1 / MG-E2: effect 0xe on while RB is held and she can act (the latch routine runs), off when RB is up or she is latched / hurt-free states end; effect 5 only in state 0x25.
func _effects() -> void:
	var p := player
	if p == null:
		return
	if ring != null and not is_instance_valid(ring):
		ring = null
	if link != null and not is_instance_valid(link):
		link = null
	var rb := _rb() and ready_slot()
	if rb and ring_state() == 1:
		if ring == null:
			ring = MagnesRing.new()
			ring.ctrl = self
			add_child(ring)
			ring.global_position = centre()
	elif ring != null:
		ring.release()   # RB up / not able to act: phase 1, it fades on its own
		ring = null
	if link != null and phase != Phase.PULL:
		link.release()
		link = null

## 0 = she is dead (the ring goes at once), 1 = she can act or is in the flight 0x26 (the ring follows the body centre), 2 = a state that cannot (the ring fades, still growing).
func ring_state() -> int:
	var p := player
	if p == null or p.dead:
		return 0
	if p.held_by != null or p.stone or phase == Phase.PULL:
		return 2
	return 1

# --- 0x25 Enter ---
func begin(m: Vector2) -> void:
	var p := player
	if link == null:
		link = MagnesLink.new()
		link.ctrl = self
		add_child(link)
		link.global_position = centre()
	if p.attack != null and p.attack.attacking and not p.attack.air:
		p.attack.cancel()   # a ground swing does not survive the change to the air overlay
	mag = m
	offset = Vector2.ZERO
	phase = Phase.PULL
	p.se(SE_LATCH)
	# Magnet Enter clears the current damage kind. Keep the host's re-hit timers.
	if p.damage != null:
		p.damage.hit_type = 0
	p.hurt_t = 0.0
	p.hurt_low = false
	p.knock = false
	p.knock_vx = 0.0
	p.vacuum = false
	p.vacuum_hold = false
	p.on_ground = false
	p.vel = Vector2.ZERO
	p.slide_t = -1.0
	p.dash_t = -1.0
	p.land = 0
	p.crouching = false
	p.air_mvx = 0.0
	p.air_ax = 0.0
	_play(ANIM_MAGNES)

# --- 0x25 Update ---
func _pull(dt: float) -> bool:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock:
		phase = Phase.NONE
		return false
	var c := centre()
	var d := mag - c
	if d.length_squared() > BREAK_R2:   # too far from the hook: let go (state 0xf, speeds 0)
		_to_fall()
		return false
	var atk_running := p.attack != null and p.attack.attacking
	if not _rb():   # release: launch toward the hook
		vx = d.x * p.walk_speed() * LAUNCH_K
		vy = d.y * p.walk_speed() * LAUNCH_K
		ax = vx * LAUNCH_BRAKE
		grav = Player.GRAVITY
		dj_used = false
		steer_free = false
		p.air_jump_used = false
		phase = Phase.FLIGHT
		return _flight(dt)
	# analog branch (docs/attacks/glyph/magnes.md step 5): stick magnitude >= 0.1 -> offset = (cos a, -sin a) x magnitude x 64 x 6 = the stick vector (screen y down) x 384
	var stick := _analog_stick()
	if stick.length() >= ANALOG_MIN:
		offset = Vector2(stick.x, stick.y).normalized() * minf(stick.length(), 1.0) * (STEP * 6.0)
		var va := offset + d * SPRING
		_move(va, dt)
		_pose(atk_running)
		p._place_sprite()
		return true
	# digital stick: each held direction adds STEP to its axis (nothing held = 0)
	var l := _held(&"left", script_left)
	var r := _held(&"right", script_right)
	var u := _held(&"up", script_up)
	var dn := _held(&"down", script_down)
	offset.x = -STEP + offset.x if l else (STEP + offset.x if r else 0.0)
	offset.y = -STEP + offset.y if u else (STEP + offset.y if dn else 0.0)
	if offset.length_squared() > CLAMP2:
		offset = offset.normalized() * CLAMP
	var v := offset + d * SPRING
	_move(v, dt)
	_pose(atk_running)
	p._place_sprite()
	return true

## Left stick of the first pad (raw, so the keyboard / d-pad keep the digital path); script_stick while scripted.
func _analog_stick() -> Vector2:
	if player.use_script:
		return script_stick
	if GameInput.menu_mode != 0:
		return Vector2.ZERO
	return Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))

# One step with 1 px steps per axis against the stage; a blocked axis stops.
func _move(v: Vector2, dt: float) -> void:
	var p := player
	var x := int(floor(p.fx))
	var y := int(floor(p.fy))
	var tx := p.fx + v.x * dt
	while int(floor(tx)) != x:
		var nx := x + (1 if tx > x else -1)
		if p._blocked(nx, y):
			tx = float(x)
			break
		x = nx
	var ty := p.fy + v.y * dt
	var ny := y
	while int(floor(ty)) != ny:
		var step := 1 if ty > ny else -1
		if (step > 0 and p._floor_below(x, ny + 1, true)) or (step < 0 and p._blocked(x, ny - 1)):
			ty = float(ny)
			break
		ny += step
	p.fx = tx
	p.fy = ty
	p.position = Vector2(x, int(floor(ty)))
	p.vel = v

func _to_fall() -> void:
	var p := player
	phase = Phase.NONE
	vx = 0.0
	vy = 0.0
	p.vel = Vector2.ZERO
	p.air_mvx = 0.0
	p.gravity = Player.GRAVITY
	p._air(Player.Air.FALL)

func _pose(atk_running: bool) -> void:
	var p := player
	if atk_running:
		if p.attack.fresh:
			p.attack.fresh = false
			p.cur_anim = ""
		p._play(p.attack.body_anim(), true)
	elif p.soul != null and p.soul.casting:
		if p.soul.cast_fresh:
			p.soul.cast_fresh = false
			p.cur_anim = ""
		p._play(p.soul.body_anim(), true)
	elif dj_used and phase == Phase.FLIGHT and vy < 0.0:
		_play(ANIM_DJ)
	else:
		_play(ANIM_MAGNES)

func _play(dll_id: int) -> void:
	var p := player
	var n := "a%03d" % maxi(p.def.opd_of(dll_id), 0)
	if p.spr != null and p.spr.sprite_frames != null and p.spr.sprite_frames.has_animation(n):
		p._play(n, true)

# --- 0x26 Update ---
func _flight(dt: float) -> bool:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock:
		phase = Phase.NONE
		return false
	if ax * vx > 0.0:
		ax = 0.0
	if _try_latch():
		return _pull(dt)
	var atk_running := p.attack != null and p.attack.attacking
	if _jump_pressed() and not atk_running:   # the first press is a double jump in place; the next one with down held is the dive kick
		if not dj_used:
			dj_used = true
			p.air_jump_used = true
			vy = LAUNCH_VY
			grav = Player.GRAVITY
			Player.attack_se(self, 1, p.position)
		elif _held(&"down", script_down):
			phase = Phase.NONE
			p.vel = Vector2.ZERO
			p.air_mvx = 0.0
			p.gravity = Player.GRAVITY
			p._air(Player.Air.FALL)
			p.jump_held = false
			return false
	var spd := p.walk_speed()
	var left := _held(&"left", script_left)
	var right := _held(&"right", script_right) and not left
	if left or right:
		var target := -spd if left else spd
		if not atk_running:
			p.facing = -1 if left else 1
		if absf(vx) <= spd:
			ax = 0.0   # +0x158 = 0 (0x83252b28)
			steer_free = true
		if steer_free:
			vx = target
		elif target * vx <= 0.0:
			vx += target * FLIGHT_STEER
	vx += ax * dt
	var landed := _step(dt)
	if not landed and phase == Phase.FLIGHT:
		_pose(atk_running)
	p._place_sprite()
	if landed:
		phase = Phase.NONE
		p.air = Player.Air.NONE
		p.air_jump_used = false
		p.gravity = Player.GRAVITY
		p.vel = Vector2.ZERO
		if absf(vx) > spd * LAND_ROLL_VX:
			p._set_land(0x14, vx * LAND_ROLL_KEEP)
		else:
			p.air_vx = 0.0
			p._set_land(0x11, 0.0)
		p.cur_anim = ""
		return false
	return phase == Phase.FLIGHT

# One flight step: 1 px horizontal steps, floor / ceiling checks (as JuliusSwing._step). A wall or ceiling contact is the plain fall with vy 0 (0x83253080).
func _step(dt: float) -> bool:
	var p := player
	var x := int(floor(p.fx))
	var y := int(floor(p.fy))
	var target := p.fx + vx * dt
	while int(floor(target)) != x:
		var nx := x + (1 if target > x else -1)
		if p._blocked(nx, y):
			p.fx = float(x)
			_to_fall()
			return false
		x = nx
	var ty := p.fy + vy * dt
	vy = minf(vy + grav * dt, Player.MAX_FALL)
	var ny := y
	var landed := false
	while int(floor(ty)) != ny:
		if ty > ny:
			ny += 1
			if p._floor_below(x, ny, true):
				ty = ny
				landed = true
				p.on_ground = true
				break
		else:
			if p._blocked(x, ny - 1):
				p.fx = target
				p.fy = float(ny)
				p.position = Vector2(x, ny)
				_to_fall()
				return false
			ny -= 1
	p.fx = target
	p.fy = ty
	p.position = Vector2(x, int(floor(ty)))
	p.air_vx = vx
	return landed


## MG-E1: the vector-disc ring of effect 0xe (class 0x82236238 in ring mode, layer 5): a triangle-strip annulus between 0.9 r (0x0f0fff, alpha 15 f) and r (0x9f9fff, alpha 127 f),
## r 30 -> 60 at 200 px/s (no cap once released), f 0 -> 1 at 8 /s; released: f falls 8 /s, freed at 0. Follows the body centre while `ctrl.ring_state()` is 1.
class MagnesRing extends Node2D:
	const R0 := 30.0
	const R_MAX := 60.0
	const GROW := 200.0
	const FADE := 8.0
	const SEGMENTS := 32   # SH-P1-1: exe N = max(4, int(max(32, r / 4))) = 32 for r <= 128 (0x822359a8)
	var ctrl: ShanoaMagnes
	var r := R0
	var f := 0.0
	var phase := 0                 # 0 on, 1 off (fading)
	var inner := 0.9
	var alpha_out := 0.0           # draw alphas (0..255 scale)
	var alpha_in := 0.0
	var fixed_alpha := false       # the link's ring sets its own alphas

	func _init() -> void:
		top_level = true
		z_index = DrawOrder.FRONT

	func release() -> void:
		phase = 1

	func _physics_process(dt: float) -> void:
		if fixed_alpha:
			return   # the link drives its own ring
		var st := ctrl.ring_state() if ctrl != null and is_instance_valid(ctrl) else 0
		if st == 0:
			queue_free()
			return
		if st == 1:
			global_position = ctrl.centre()
		else:
			phase = 1
		if phase == 0:
			f = minf(f + FADE * dt, 1.0)
			r = minf(r + GROW * dt, R_MAX)
		else:
			f -= FADE * dt
			r += GROW * dt
			if f <= 0.0:
				queue_free()
				return
		if not fixed_alpha:
			alpha_out = 127.0 * f
			alpha_in = 15.0 * f
		queue_redraw()

	func _draw() -> void:
		draw_annulus(self, r, inner, alpha_out, alpha_in)

	static func draw_annulus(n: CanvasItem, radius: float, inner_ratio: float, a_out: float, a_in: float) -> void:
		var ci := Color8(0x0f, 0x0f, 0xff, int(clampf(a_in, 0.0, 255.0)))
		var co := Color8(0x9f, 0x9f, 0xff, int(clampf(a_out, 0.0, 255.0)))
		for i in SEGMENTS:
			var a0 := TAU * float(i) / float(SEGMENTS)
			var a1 := TAU * float(i + 1) / float(SEGMENTS)
			var v0 := Vector2.from_angle(a0)
			var v1 := Vector2.from_angle(a1)
			n.draw_polygon(PackedVector2Array([v0 * radius * inner_ratio, v0 * radius, v1 * radius, v1 * radius * inner_ratio]), PackedColorArray([ci, co, co, ci]))


## MG-E2: the link field of effect 5 (object 0x824e90d8, p_rbc08) while she is latched (state 0x25). Object point = the body centre (INFERRED), hook = the latched point.
## State 1 (each 60 Hz update): ring size x 1.02 up to 65; part 0 = frame 0 rotated to the hook, part 1 / 2 = frames 1 / 2 at 70 / 78 px toward it, four lightning pieces (frame 3 + rand(0, 2)).
## State 2 (released): parts hidden, ring grows x 1.02 and fades (alpha 127 - 20 k / 15 - 20 k), freed after 13 updates.
class MagnesLink extends Node2D:
	const DIR := "res://assets/fx/skill/rbc/rbc08"
	const MAX_L := 65.0
	var ctrl: ShanoaMagnes
	var hook := Vector2.ZERO
	var state := 0                 # 0 first update, 1 on, 2 off
	var size := 60.0
	var c := 0.0
	var k := 0                     # off updates
	var inner := 0.97
	var ring: MagnesRing
	var p0: Sprite2D
	var p1: Sprite2D
	var p2: Sprite2D
	var bolts: Array = []
	var mat0: ShaderMaterial
	var mat2: ShaderMaterial
	var _acc := 0.0
	var _frames: Array = []

	func _init() -> void:
		top_level = true
		z_index = DrawOrder.FRONT

	func _ready() -> void:
		_frames = OpdLoader.load_object(DIR).get_meta("frames")
		mat0 = OpdLoader.make_material(DIR)
		mat2 = OpdLoader.make_material(DIR)
		var mat_n := OpdLoader.make_material(DIR)
		p0 = _part(0, mat0)
		p1 = _part(1, mat_n)
		p2 = _part(2, mat2)
		for i in 4:
			bolts.append(_part(3, mat_n))
		ring = MagnesRing.new()
		ring.fixed_alpha = true
		ring.alpha_out = 127.0
		ring.alpha_in = 15.0
		ring.top_level = true
		add_child(ring)

	func _part(frame: int, m: ShaderMaterial) -> Sprite2D:
		var sp := Sprite2D.new()
		sp.centered = false
		sp.material = m
		sp.visible = false
		_set_frame(sp, frame)
		add_child(sp)
		return sp

	func _set_frame(sp: Sprite2D, frame: int) -> void:
		var fd: Dictionary = _frames[frame]
		sp.texture = OpdLoader.held("%s/frames/%03d.png" % [DIR, frame])
		sp.offset = Vector2(float(fd.ox), float(fd.oy))

	func release() -> void:
		if state != 2:
			state = 2
			k = 0

	func _physics_process(dt: float) -> void:
		_acc += dt * 60.0 + 0.0001
		while _acc >= 1.0:
			_acc -= 1.0
			_step()

	func _step() -> void:
		if state == 2:
			for sp in [p0, p1, p2] + bolts:
				(sp as Sprite2D).visible = false
			size *= 1.02
			k += 1
			ring.r = size
			ring.alpha_out = maxf(127.0 - 20.0 * float(k), 0.0)
			ring.alpha_in = maxf(15.0 - 20.0 * float(k), 0.0)
			ring.inner = inner
			ring.global_position = global_position
			ring.queue_redraw()
			if 20 * k >= 255:
				queue_free()
			return
		if ctrl == null or not is_instance_valid(ctrl):
			release()
			return
		var pt := ctrl.centre()
		hook = ctrl.mag
		global_position = pt
		if state == 0:
			size = 60.0
			state = 1
		size = minf(size * 1.02, MAX_L)
		ring.r = size
		ring.global_position = pt
		var d := hook - pt
		var L := d.length()
		var u := d / L if L > 0.0 else Vector2.RIGHT
		var rot := d.angle() + PI * 0.5
		c += 0.5
		if c >= 31.0:
			c = 0.0
		mat0.set_shader_parameter("palette_offset", int(c + 16.0))
		mat2.set_shader_parameter("palette_offset", int(c + 14.0))
		var show := hook != Vector2.ZERO and L <= MAX_L
		for sp in [p0, p1, p2] + bolts:
			(sp as Sprite2D).visible = show
		if not show:
			inner = 0.97
			ring.inner = inner
			ring.queue_redraw()
			return
		var near := L < 10.0
		p0.rotation = rot
		p0.modulate.a = (12.0 if near else (L / MAX_L * 0.1 + 0.05) * 255.0) / 255.0
		p1.visible = not near
		p2.visible = not near
		p1.position = u * 70.0
		p1.rotation = rot
		p2.position = u * 78.0
		p2.rotation = rot
		p2.scale = Vector2(L / MAX_L, 1.0)
		inner = 0.75 if near else maxf(0.22 * L / MAX_L + 0.75, 0.75)
		ring.inner = inner
		ring.queue_redraw()
		# lightning: four pieces from the point to the hook in quarters, +-4 f px jitter per joint (f = max(1 - L / 65, 0))
		var f := maxf(1.0 - L / MAX_L, 0.0)
		var start := Vector2.ZERO
		for i in 4:
			var e := start + u * L * 0.25 + Vector2(randf_range(-4.0 * f, 4.0 * f), randf_range(-4.0 * f, 4.0 * f))
			if i == 3:
				e = d
			var sp: Sprite2D = bolts[i]
			_set_frame(sp, 3 + randi_range(0, 2))
			var seg := e - start
			sp.position = start
			sp.rotation = seg.angle()
			sp.scale = Vector2(seg.length() / 30.0, maxf(1.5 * f + 0.0625, 0.015625))
			sp.modulate = Color(1, 1, 1, 102.0 / 255.0)
			start = e
