## The Belmont held whip (state 0x2b + host effect 10, JONATHAN.md 3): X kept down through a lash keeps the character standing still while a rope of 13 links
## (4 px apart, behind the hand anchor) hangs from the hand. Each new direction press flings the rope (a measured impulse, then gravity and damping swing it back),
## after 1.87 s without a press it goes limp (laid straight down), and every link is a 4 x 4 hit box with 1/6 of the weapon power. Releasing X ends it.
## The rope maths is fitted to V's live Xenia recording of the original (tools/ce/whip_log.py, JONATHAN.md 3, MEASURED).
## Shared by Jonathan and the later Belmonts (Richter 0x2a, Julius 0x27: same host effect; the link count and hand offsets are per character, set before setup_whip).
## It wraps the RB skill (the Guard) as `inner`: while the hold runs it owns the pose and, on the ground, roots the input (in the air the arrows still steer the flight),
## otherwise the inner skill gets the frame.
class_name BelmontHeldWhip extends CharacterSkill

## Rope: points (point 0 = the hand anchor, the rest = the simulated links; Jonathan 14, Richter 16), link spacing (px), hand offset from the feet (facing right).
var links := 14
const LINK_LEN := 4.0
var hand_stand := Vector2(25.0, -37.0)
var hand_crouch_y := -21.0
var hand_air_down := Vector2(18.0, -25.0)
## Per-character switches (Jonathan true / true; Richter false / false: Enter 0x83371f50 passes angle 0, Update 0x833720d0): RH-H1 an air hold takes the pi/4 down pose (start angle,
## `hand_air_down`, anim 0xc1) when down is held; RH-H2 a landing in the air hold with down held leaves the state (otherwise the hold goes on as the stand hold).
var air_down_pose := true
var landing_down_exits := true
## Seconds after the last press during which the rope moves; then it is laid straight again (limp). The test is on the timer before the frame is added (MEASURED).
const LIMP_TIME := 1.87
## Rope step per 1/60 s frame (MEASURED fit of the original, 0.02 px mean error per link per frame): pos += v x DAMP + GRAVITY, then each link is pulled to 4 px
## from its (already moved) parent in order 1..13, v = new pos - old pos. GRAVITY.x is the constant lean of the resting rope (2.7 deg).
const DAMP := 0.8412
const GRAVITY := Vector2(0.0243, 0.5179)
## Press impulse added to the link positions right after the step of the press frame (MEASURED, rope at rest). Up / Down: -/+ min(8 x (i + 1), 48) px in y (Down is the
## mirror of Up, INFERRED: on a hanging rope it changes nothing). Right: the table; Left: the table mirrored in x.
const PUSH_STEP := 8.0
const PUSH_CAP := 48.0
const PUSH_RIGHT: Array[Vector2] = [
	Vector2(3.97, -3.52), Vector2(7.87, -6.62), Vector2(11.63, -9.27), Vector2(15.18, -11.42), Vector2(18.42, -13.08), Vector2(21.26, -14.26),
	Vector2(23.62, -15.03), Vector2(25.45, -15.47), Vector2(26.77, -15.70), Vector2(27.61, -15.79), Vector2(28.04, -15.81), Vector2(28.12, -15.81),
	Vector2(27.91, -15.82)]
## Link box edge, power divisor, re-hit time (global 0x828fe208 at load).
const BOX := 4.0
const POWER_DIV := 6.0
const REHIT := 0.4004
## Direction bits of the host press word.
const BIT_UP := 1
const BIT_DOWN := 2
const BIT_LEFT := 4
const BIT_RIGHT := 8
## Weapon sprite frames of the rope: a link and the tip (last link).
const FRAME_LINK := 0
const FRAME_TIP := 1
## Player event 0x1c fired at every press: played as SE id 0x1c (SE_PL_ATK_WIP_SWING; INFERRED, AUDIO.md).
const PRESS_EVENT := 0x1c

enum Pose { STAND, CROUCH, AIR, AIR_DOWN }

## The part that owns the lash (CharacterAttack with the weapon sprite and power).
var attack: CharacterAttack = null
## The RB skill this part wraps; null without one.
var inner: CharacterSkill = null
## DLL anim ids: stand, crouch, air, air with down held.
var anim_ids := [0xbb, 0xbc, 0xbd, 0xc1]

var active := false
var pose_kind := Pose.STAND
## Link offsets from the hand (facing-right frame: the facing mirrors x at use) and the per-frame displacement of each link.
var pos: Array = []
var vel: Array = []
## Seconds since the last press (the rope moves while < LIMP_TIME).
var timer := 0.0
## Frame accumulator (the rope steps once per 1/60 s).
var _acc := 0.0
## Set on landing from the air hold: the player shows the stand pose from its last frame once.
var _seek_end := false
## Direction bits held last frame.
var prev_dirs := 0
## Candles and bones this hold already broke (once).
var done := {}
## Live hit boxes of the last frame (tests).
var last_boxes: Array = []

## Tests: X held, direction bits held (BIT_*).
var script_x := false
var script_dirs := 0

var _layer: Node2D = null
var _sprites: Array = []

func setup_whip(p: Player, atk: CharacterAttack, guard: CharacterSkill) -> void:
	player = p
	attack = atk
	inner = guard
	p.skill = self
	_build_sprites()

# --- CharacterSkill hooks ---
func busy() -> bool:
	return active or (inner != null and inner.busy())

func rooted() -> bool:
	if active:
		return pose_kind == Pose.STAND or pose_kind == Pose.CROUCH   # the air hold keeps the arrows steering the flight (V, Xenia)
	return inner != null and inner.rooted()

func pose() -> String:
	if active:
		return "a%03d" % player.def.opd_of(anim_ids[pose_kind])
	return inner.pose() if inner != null else ""

func damage_factor() -> float:
	return inner.damage_factor() if inner != null else 0.0

func flinches(hit_type: int) -> bool:
	return inner.flinches(hit_type) if inner != null else true

func on_guarded_hit(hit_type: int) -> void:
	if inner != null:
		inner.on_guarded_hit(hit_type)

func invulnerable() -> bool:
	return inner != null and inner.invulnerable()

# --- input ---
func x_held() -> bool:
	if player.use_script:
		return script_x
	return InputMap.has_action("attack") and GameInput.held("attack")

func _dirs() -> int:
	if player.use_script:
		return script_dirs
	var d := 0
	if GameInput.held("up"):
		d |= BIT_UP
	if GameInput.held("down"):
		d |= BIT_DOWN
	if GameInput.held("left"):
		d |= BIT_LEFT
	if GameInput.held("right"):
		d |= BIT_RIGHT
	return d

# --- state 0x2b ---
## Enter (0x83131ef8): called when a lash ran out with X still down. The posture follows the lash: air (down held in the air = the diagonal pose),
## crouch, stand.
func begin() -> void:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock:
		return
	attack.recovery = ""
	if not p.on_ground:
		pose_kind = Pose.AIR_DOWN if air_down_pose and _down_held() else Pose.AIR
		_air_start()
	elif attack.crouch:
		pose_kind = Pose.CROUCH
	else:
		pose_kind = Pose.STAND
	active = true
	prev_dirs = _dirs()
	done.clear()
	if p.on_ground:
		_stop()
	_lay_rope(true)
	timer = 0.0
	_acc = 0.0
	_show_rope(true)

func take_seek_end() -> bool:
	var r := _seek_end
	_seek_end = false
	return r

func _down_held() -> bool:
	return player.down_input

func hand() -> Vector2:
	var h := hand_stand
	if pose_kind == Pose.CROUCH:
		h.y = hand_crouch_y
	elif pose_kind == Pose.AIR_DOWN:
		h = hand_air_down
	return Vector2(h.x * player.facing, h.y)

## Start (MEASURED, the crouch hold of the log): the rope lies straight out forward from the hand (angle 90 deg) at rest and falls from there. The limp re-lay
## (`start` false) hangs it straight down with no velocity.
func _lay_rope(start := false) -> void:
	pos.clear()
	vel.clear()
	var dir := Vector2(cos(PI * 0.25), sin(PI * 0.25)) if start and pose_kind == Pose.AIR_DOWN else Vector2.RIGHT   # W2: the air-down hold starts at pi/4 (exe 0x824655a0)
	for i in links:
		pos.append(dir * (i * LINK_LEN) if start else Vector2(0.0, i * LINK_LEN))
		vel.append(Vector2.ZERO)

func _skill_update(dt: float) -> bool:
	if not active:
		return inner != null and inner.update(dt)
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock:
		_end_hold()
		return false
	if not x_held():
		_end_hold()   # ground -> idle 1 / crouch 8, air -> fall 0xf
		return false
	var airborne := not p.on_ground
	if pose_kind == Pose.CROUCH or pose_kind == Pose.STAND:
		if airborne:
			if pose_kind == Pose.CROUCH:
				_end_hold()   # the crouch hold loses the floor: fall
				return false
			pose_kind = Pose.AIR   # the stand hold loses the floor: air hold (anim 0xbd)
			_air_start()
	elif not airborne:
		if landing_down_exits and _down_held():
			_no_recovery = true
			_end_hold()   # landing with down held leaves the state (idle 1, no recovery)
			return false
		pose_kind = Pose.STAND   # landing without it: the hold goes on on the floor (anim 0xbb)
		_seek_end = true
		_stop()
	if p.on_ground:
		_stop()
	else:
		_rise_damp(dt)
	_step(dt, _press(_dirs()))
	_hits()
	return false

## `_no_recovery` set = the landing-with-down exit (idle 1 with no recovery anim).
var _no_recovery := false

func _end_hold() -> void:
	var recover := not _no_recovery
	_no_recovery = false
	var p := player
	var was_ground := p.on_ground
	var crouched := pose_kind == Pose.CROUCH
	active = false
	_rising = false
	done.clear()
	_show_rope(false)
	if not p.on_ground:
		p.vel.y = maxf(p.vel.y, 0.0)
		p._air(Player.Air.FALL)
	elif recover and was_ground and not p.dead and p.hurt_t <= 0.0 and not p.knock and attack != null:
		# W3: a ground release plays the recovery anim (stand / air-started 0xbf, crouch 0xc0), as a lash that ran out does (CharacterAttack._end)
		var id: int = attack.recovery_ids[1 if crouched else 0]
		if id != 0:
			attack.recovery = "a%03d" % id
			attack.recovery_crouch = crouched
			attack.recovery_left = attack._anim_ticks(attack.recovery)

## Hold entered from a jump (vy < 0): the rise is damped while it lasts (W4).
var _rising := false
const HOLD_RISE_SLOW := -32.0
const HOLD_RISE_DAMP := 12.0

# Air hold start (W4, 0x83131ef8): vy is kept (no clamp) and gravity runs on; the damping of a rise from a jump is in `_rise_damp`.
func _air_start() -> void:
	# JS-H2: only a hold started from the jump rise 0xb / 0xc is damped (`+0x240`); not after the damped rise 0xd, a fall or the swing flight 0x29
	_rising = player.vel.y < 0.0 and (player.air == Player.Air.RISE or player.air == Player.Air.DOUBLE)
	player.gravity = Player.GRAVITY
	player._air(Player.Air.FALL)

func _rise_damp(dt: float) -> void:
	var p := player
	if not _rising or p.on_ground:
		return
	if p.vel.y < HOLD_RISE_SLOW:
		p.vel.y -= HOLD_RISE_DAMP * dt * p.vel.y
	if p.vel.y >= 0.0:
		p.vel.y = 0.0
		_rising = false

# Ground hold: no horizontal motion, no landing lock.
func _stop() -> void:
	player.air_mvx = 0.0
	player.air_ax = 0.0
	player.land = 0
	player.land_vx = 0.0
	if player.on_ground:
		player.vel = Vector2.ZERO
	if pose_kind == Pose.CROUCH:
		player.crouching = true

# --- rope ---
## One update: the rope steps once per 1/60 s; a new press adds its impulse after the step of that frame and restarts the limp timer.
func _press(dirs: int) -> Array:
	var newly := (prev_dirs ^ dirs) & dirs
	prev_dirs = dirs
	var dv: Array = []
	if newly == 0:
		return dv
	dv.resize(links)
	dv.fill(Vector2.ZERO)
	for i in range(1, links):
		var m := minf(PUSH_STEP * float(i), PUSH_CAP)
		var q: Vector2 = Vector2.ZERO
		if newly & BIT_UP:
			q += Vector2(0.0, -m)
		if newly & BIT_DOWN:
			q += Vector2(0.0, m)
		var r: Vector2 = PUSH_RIGHT[mini(i - 1, PUSH_RIGHT.size() - 1)]   # links past the measured 13 take the last (flat) value, INFERRED
		if newly & BIT_RIGHT:
			q += Vector2(r.x * player.facing, r.y)   # the stick side on the screen, in the facing-right frame
		if newly & BIT_LEFT:
			q += Vector2(-r.x * player.facing, r.y)
		dv[i] = q
	return dv

func _step(dt: float, dv: Array) -> void:
	_acc += dt * 60.0
	var n := maxi(int(_acc + 0.05), 0)
	_acc -= n
	if not dv.is_empty() and n == 0:
		n = 1
	for s in n:
		if timer >= LIMP_TIME:
			_lay_rope()
			timer = LIMP_TIME
		else:
			_integrate()
		if s == 0 and not dv.is_empty():
			_add_impulse(dv)
			timer = 0.0
			SePlayer.play(PRESS_EVENT, player.position)   # event 0x1c = SE id 0x1c (INFERRED, AUDIO.md)
		timer += dt / float(n)
	_place_rope()

func _integrate() -> void:
	var old := pos.duplicate()
	for i in range(1, links):
		pos[i] = old[i] + vel[i] * DAMP + GRAVITY
	_constrain()
	for i in range(1, links):
		vel[i] = pos[i] - old[i]

func _add_impulse(dv: Array) -> void:
	var old := pos.duplicate()
	for i in range(1, links):
		pos[i] = pos[i] + dv[i]
	_constrain()
	for i in range(1, links):
		vel[i] = pos[i] - old[i]

## Every link 1..13 is pulled to 4 px from its parent, in order (the hand is point 0).
func _constrain() -> void:
	pos[0] = Vector2.ZERO
	for i in range(1, links):
		var d: Vector2 = pos[i] - pos[i - 1]
		if d.length() < 0.0001:
			d = Vector2(0.0, 1.0)
		pos[i] = pos[i - 1] + d.normalized() * LINK_LEN

## Link boxes in world space (4 x 4 around each link).
func link_boxes() -> Array:
	var out := []
	var o := player.position + hand()
	for q in pos:
		out.append(Rect2(o + Vector2(q.x * player.facing, q.y) - Vector2(BOX * 0.5, BOX * 0.5), Vector2(BOX, BOX)))
	return out

## Power of one link hit: the weapon power / 6 (0x82451908 x 0x821ca38c).
func link_power() -> float:
	return attack.power() / POWER_DIV

## Rope link flags (0x82465f20): side part 0x80000001 | the weapon row's element bits; not the lash's 0x20000 knock bit (AT-P3-4).
func _hits() -> void:
	last_boxes = link_boxes()
	var flags := 0x80000001 | (attack.flags & ~0x20000)
	var snap := {"kind": CharacterAttack.CHAIN_KIND, "power": link_power(), "flags": flags, "rehit_time": REHIT}
	if AttackReplay.record_region(player, AttackReplay.Region.ROPE, last_boxes, link_power(), flags, REHIT):   # Survival online: the other consoles replay the links and judge them
		snap["replayed"] = true
	attack._apply_boxes(last_boxes, done, snap)
	attack.free_partner_stone(last_boxes, link_power())   # AIL-6: the rope links are weapon regions too

# --- draw ---
func _build_sprites() -> void:
	var dir := attack.weapon_dir if attack != null else ""
	if dir == "" or player == null:
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))
	var mat := OpdLoader.make_material(dir)
	_layer = Node2D.new()
	_layer.z_index = CharacterAttack.WEAPON_Z
	_layer.visible = false
	player.add_child(_layer)
	for i in links:
		var f: Dictionary = data.frames[FRAME_TIP if i == links - 1 else FRAME_LINK]
		var s := Sprite2D.new()
		s.centered = false
		s.texture = load(dir + "/" + str(f.png))
		s.offset = Vector2(float(f.ox), float(f.oy))
		s.set_meta("ox", float(f.ox))
		s.material = mat
		_layer.add_child(s)
		_sprites.append(s)

func _show_rope(on: bool) -> void:
	if _layer != null:
		_layer.visible = on
	if on:
		_place_rope()

func _place_rope() -> void:
	if _layer == null:
		return
	var h := hand()
	for i in _sprites.size():
		_sprites[i].position = h + Vector2(pos[i].x * player.facing, pos[i].y)
		_sprites[i].flip_h = player.facing < 0
		_sprites[i].offset.x = SpriteFlip.mirror_x(_sprites[i].get_meta("ox"), _sprites[i].texture.get_width(), player.facing < 0)   # the tip's art lies 1 px off its point
