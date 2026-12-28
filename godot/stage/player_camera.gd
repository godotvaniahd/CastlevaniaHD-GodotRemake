# One camera per local player object (N-player ready: no global player). Behaviour from default.xex 0.0.2.4
# (docs/CAMERA.md): push-box follow, per-slot zoom cycle, linear zoom transition, right-stick look.
# State is kept like the original: `off` = view top-left in screen pixels (world * zoom) of the original's 1920 x 1080 picture (REF); only _apply() converts
# to our canvas. So Actual Size shows 1920 x 1080 world px, 2x 960 x 540, 3x 640 x 360 (docs/CAMERA.md "Screen size").
class_name PlayerCamera extends Camera2D
const ACTUAL := 0; const X2 := 1; const X3 := 2; const FULL := 3; const OFF := -1   # options byte values
const MODE_NAMES := {0: "actual", 1: "2x", 2: "3x", 3: "full"}
const SLOTS_DEFAULT := [FULL, ACTUAL, X3, OFF]   # options +0x1038..0x103b (init 0x82224608); slot 0 not editable
const TRANSITION_DEFAULT := 3                    # options +0x103c, 1..10, x 0.1 s
const MARGIN_FRAC := 0.45                        # push-box margin from each view edge (0x821c2ce8)
const MARGIN_MIN := 128.0                        # ... at least 128 screen px (0x821c0708)
const LOOK_DEAD := 0.2                           # right-stick look: start (0x82103d38)
const LOOK_GAIN := 1.25                          # (mag - 0.2) * 1.25 (0x821c866c)
const LOOK_STEP := 0.12                          # max change of look amount per frame (0x821c5bf0)
const LOOK_RANGE := 0.3                          # look distance = 0.3 x screen size (0x821c1240)
const RSTICK_DZ := 8689.0 / 32767.0              # XInput right-stick dead zone used by the pad reader 0x8260fc50
const REF := Vector2(1920, 1080)                 # the original's render size on every HD TV (0x825c7210)
static var slots: Array = SLOTS_DEFAULT.duplicate()
static var transition := TRANSITION_DEFAULT

# slots / transition from the save (MN-camera-settings-4): at stage start and when Camera Settings commits. The exe loader (0x82476de0)
# accepts slots -1..3 and transition 1..10 only; other values keep the defaults here (INFERRED).
static func load_save(s: SaveData) -> void:
	if s == null:
		return
	var out: Array = [FULL]
	for i in range(1, 4):
		var v := s.camera_slot(i)
		out.append(v if v >= -1 and v <= 3 else SLOTS_DEFAULT[i])
	slots = out
	var t := s.camera_transition()
	transition = t if t >= 1 and t <= 10 else TRANSITION_DEFAULT
var slot := 0
var atlas := Vector2(1280, 720)
var off := Vector2.ZERO          # view top-left in screen px (camera +0x2e0/+0x2e4)
var fit := false                 # Full Screen active: no follow, no look (camera +0x10)
var z := 1.0                     # zoom (render +0x298)
var z_target := 1.0
var z_rate := 0.0                # zoom units per second while switching (camera +0x28)
var off_vel := Vector2.ZERO      # off units per second while switching (camera +0x20)
var look_amt := 0.0              # camera +0x58
var look := Vector2.ZERO         # look offset in screen px (camera +0x5c/+0x60)
# stage-intro state machine (object of 0x82478cd8, update 0x82478ce8; state = obj+4, timer = obj+8)
const INTRO_WAIT := 0.5          # state 0 / 5 wait (0x82103838)
const INTRO_EASE_RATE := 2.0     # states 1, 4: 0.5 s sine ease-out (0x821d8f38)
const INTRO_FIT_RATE := 1.25     # state 3: 0.8 s out-and-in via the fitted map (0x821c866c)
var intro_state := 6             # 6 = finished
var intro_t := 0.0
var intro_z0 := 1.0; var intro_z1 := 1.0; var intro_zfit := 1.0
var intro_o0 := Vector2.ZERO; var intro_o1 := Vector2.ZERO; var intro_ofit := Vector2.ZERO
var intro_hold := 0.0            # obj+0x30: how long state 2 holds on the focus (vt+0x7c's hold: 2.0 s base, Puppet Master 8.5 s)
var intro_focus = null           # world position of the manager's focus object (+0x28c handle), or null
# screen shake (camera +0x2c..+0x54; start 0x82598c40, update 0x82598ee8): offset in screen px added to the look offset
var trans_to := Vector2.ZERO     # camera +0x14: where the view goes while off_vel is not zero
var focus_pt = null              # Vector2 while a boss death holds the camera: camera state +4 = 1 (no follow, 0x82597678 skips 0x82597138)
var shake_on := false
var shake_dur := 0.0             # +0x30 (<0 = until stopped)
var shake_t := 0.0               # +0x34
var shake_dir := Vector2.ZERO    # +0x48: current bounce target (signed amplitude)
var shake_spd := Vector2.ZERO    # +0x40: bounce speed in px/s = 2 x amplitude x N per axis
var shake_off := Vector2.ZERO    # +0x50

func setup(atlas_size: Vector2) -> void:
	atlas = atlas_size
	top_level = true
	process_physics_priority = -10   # before every player and object: the original's camera runs in the manager update, the players move after it (0x825c2280), so it follows the point of the update before
	anchor_mode = ANCHOR_MODE_FIXED_TOP_LEFT
	limit_left = -10000000; limit_top = -10000000; limit_right = 10000000; limit_bottom = 10000000
	# 0x82597050: zoom 1.0, slot = first non-Off of slots 1..3
	z = 1.0; z_rate = 0.0; fit = false; look_amt = 0.0; look = Vector2.ZERO
	slot = 0
	for i in range(1, 4):
		if slots[i] != OFF:
			slot = i
			break
	off = _clamp_off(_target() * z - _scr() * 0.5, z)
	start_intro()
	# 0x82596e80(3) in stage-flow state 3 (puppet.md "Re-read 2026-11-15", PT1): the stage starts in Full Screen, so the intro's start zoom / view = the whole map
	z = zoom_for(FULL); z_target = z; fit = true
	SePlayer.set_camera_zoom(z_target)   # SetMode -> sound camera mode (0x82598bb8)
	off = _fit_off(z)
	_apply()

func mode_name() -> String:
	return MODE_NAMES.get(slots[slot], "off")

func _scr() -> Vector2:
	return REF

## Canvas px per px of the original's picture (0.667 on our 1280 x 720 canvas).
static func canvas_k(vp: Viewport) -> float:
	return vp.get_visible_rect().size.y / REF.y

## The original's zoom (renderer +0x298: px of the 1920 x 1080 picture per world px) of whatever camera the viewport shows now.
static func view_zoom(vp: Viewport) -> float:
	return maxf(vp.get_canvas_transform().get_scale().x / canvas_k(vp), 0.001)

func _target() -> Vector2:   # 0x825929c8 -> 0x824486b8: the player's point plus his draw offset (Soma's axe hop); a focused camera centres its focus point instead
	if focus_pt != null:
		return focus_pt
	var p := get_parent()
	return p.global_position + (p.draw_offset if "draw_offset" in p else Vector2.ZERO)

func zoom_for(mode: int) -> float:   # 0x82598338 / fit 0x825989e8
	if mode == OFF:   # mode -1 (0x82596ee8 from warpMirror): keep the current zoom, no fit
		return z
	if mode >= ACTUAL and mode <= X3:
		return float(mode + 1)
	var s := _scr()
	var f := minf(s.x / atlas.x, s.y / atlas.y)
	return f if f > 0.0 else 1.0

func _clamp_off(o: Vector2, zz: float) -> Vector2:   # 0x82598780: keep the view inside the stage
	var r := atlas * zz - _scr()   # per axis: below 0 -> 0, else min(o, r), also when the stage is smaller than the view (r < 0)
	return Vector2(0.0 if o.x < 0.0 else minf(o.x, r.x), 0.0 if o.y < 0.0 else minf(o.y, r.y))

func _fit_off(zz: float) -> Vector2:   # 0x82598ac8: centre the whole stage
	return (atlas * zz - _scr()) * 0.5

## R3 pressed (0x8247bda0): only while the follow is on (state 2, not in the intro), no zoom runs (+0x11) and the local player is not locked (menu, stage end).
func press_zoom() -> bool:
	if intro_state != 6 or focus_pt != null or z_rate != 0.0 or GameInput.menu_mode != 0:
		return false
	next_zoom()
	return true

func next_zoom() -> void:   # R3, 0x82596f40: next non-Off slot (wraps over all 4)
	for k in range(1, 5):
		var i := (slot + k) % 4
		if slots[i] != OFF:
			slot = i
			_switch(slots[i], transition * 0.1)
			return

func _switch(mode: int, time: float) -> void:   # 0x825983c8
	z_target = zoom_for(mode)
	fit = mode == FULL
	var to := _fit_off(z_target) if fit else _clamp_off(_target() * z_target - _scr() * 0.5, z_target)
	trans_to = to
	if time <= 0.0:
		z = z_target; z_rate = 0.0; off = to; off_vel = Vector2.ZERO
	else:
		z_rate = (z_target - z) / time
		off_vel = (to - off) / time   # same zoom: the view still moves linearly over `time`
	if z_rate == 0.0:
		SePlayer.set_camera_zoom(z_target)   # the sound camera mode (0x82598bb8): at once without a zoom, else when the zoom ends
	_apply()

## 0x82596ee8(time, point, mode) with camera state +4 = 1 (Dracula form 3 death sub 0, docs/enemies/DRA3.md "Death camera"): SetMode(mode) + a linear zoom / view
## move that centres `point` over `time`; the follow stays off until release().
func focus(point: Vector2, mode: int, time: float) -> void:
	focus_pt = point
	look = Vector2.ZERO
	_switch(mode, time)

## 0x825982c8 / 0x82598bb8 + 0x82598600 / 0x82598150 (warpFrame 0x823ad930, docs/gimmicks/warpFrame.md): camera mode -1 (no fit), the zoom set at once and the view centred
## (clamped to the stage) on `centre`; the follow stays off while a focus is held (focus() / release()).
func set_view(zoom: float, centre: Vector2) -> void:
	fit = false
	z = zoom; z_target = zoom; z_rate = 0.0; off_vel = Vector2.ZERO
	SePlayer.set_camera_zoom(zoom)   # 0x823ad930 calls 0x82598bb8 with every zoom it sets
	off = _clamp_off(centre * zoom - _scr() * 0.5, zoom)
	_apply()

## World position of the view centre when `point` is centred at `zoom` and clamped to the stage (0x82598600; warpFrame 0x823ad498 uses it at zoom 1.2).
func clamped_centre(point: Vector2, zoom: float) -> Vector2:
	return (_clamp_off(point * zoom - _scr() * 0.5, zoom) + _scr() * 0.5) / zoom

## Camera state +4 = 2 (follow on) and 0x82596ee8(time, local player point, saved mode): back to the player over `time`.
func release(mode: int, time: float) -> void:
	focus_pt = null
	_switch(mode, time)

## End of the warpMirror hand-off (0x823ae6c0 state 6 end): camera state +4 = 2 and nothing else (no mode switch, no zoom or view snap): the follow resumes.
func resume_follow() -> void:
	focus_pt = null

## The zoom the sound camera mode is picked from (0x82598338(mode, 0), MN-sound-settings-8): modes 0..2 -> 1 / 2 / 3, Full Screen (fit) -> 0, other modes 1.0
func sound_zoom() -> float:
	var m := current_mode()
	if m >= ACTUAL and m <= X3:
		return zoom_for(m)
	return 0.0 if m == FULL else 1.0

func current_mode() -> int:   # camera +8: the mode of the active slot
	return slots[slot]

func start_intro(focus = null, hold := 0.0) -> void:   # 0x8247a7c8 runs it at stage start; state 0 waits 0.5 s
	intro_state = 0; intro_t = 0.0; intro_focus = focus; intro_hold = hold if focus != null else 0.0

func _mode_zoom() -> void:   # 0x82596e80: SetMode(slot) = SetZoom(zoom of the slot's mode), fit flag follows
	var m: int = slots[slot]
	if m == OFF:
		return
	z_target = zoom_for(m); z = z_target; z_rate = 0.0; off_vel = Vector2.ZERO; fit = m == FULL
	SePlayer.set_camera_zoom(z_target)   # 0x82598bb8
	off = _fit_off(z) if fit else _clamp_off(off, z)

func _intro_apply(e: float) -> void:   # mode -1 (no fit, no follow), SetZoom, SetOffset
	fit = false; z_rate = 0.0
	z = lerpf(intro_z0, intro_z1, e); off = intro_o0.lerp(intro_o1, e)
	SePlayer.set_camera_zoom(z)   # 0x82478cd8 states 1, 3, 4

func _intro_target(zz: float) -> Vector2:   # 0x82598600: player centred at zoom zz, clamped
	return _clamp_off(_target() * zz - _scr() * 0.5, zz)

func _intro_step(dt: float) -> void:   # 0x82478ce8
	if intro_state == 6:
		return
	if intro_state == 0:
		intro_t += dt
		if intro_t <= INTRO_WAIT:
			return
		intro_z0 = z; intro_o0 = off; intro_t = 0.0
		intro_zfit = zoom_for(FULL); intro_ofit = _fit_off(intro_zfit)
		if intro_focus != null:   # to the focus object at zoom 1, then out to the map and in on the player
			intro_z1 = 1.0
			intro_o1 = _clamp_off(intro_focus * 1.0 - _scr() * 0.5, 1.0)
			intro_state = 1
		else:   # straight in on the player at the first slot's zoom
			intro_z1 = zoom_for(slots[slot]) if slots[slot] != OFF else 1.0
			intro_o1 = _intro_target(intro_z1)
			intro_state = 4
	elif intro_state == 1 or intro_state == 4:
		intro_t += dt
		var s := intro_t * INTRO_EASE_RATE
		if s >= 1.0:
			s = 1.0; intro_t = 0.0
			intro_state = 2 if intro_state == 1 else 5
		_intro_apply(sin(PI * 0.5 * s))
	elif intro_state == 2:   # waits until its timer > the hold obj+0x30 (0x82478f9c..fb0): 2.0 s base / 8.5 s Puppet; 0 without a focus
		intro_t += dt
		if intro_t > intro_hold:
			intro_z0 = 1.0; intro_o0 = off
			intro_z1 = zoom_for(slots[slot]) if slots[slot] != OFF else 1.0
			intro_o1 = _intro_target(intro_z1)
			intro_t = 0.0; intro_state = 3
	elif intro_state == 3:
		intro_t += dt
		var s := intro_t * INTRO_FIT_RATE
		if s >= 1.0:
			s = 1.0; intro_t = 0.0; intro_state = 6
		var e := sin(PI * s)
		fit = false; z_rate = 0.0
		if s <= 0.5:   # out: current view -> fitted map
			z = lerpf(intro_z0, intro_zfit, e); off = intro_o0.lerp(intro_ofit, e)
		else:          # in: fitted map -> player at the slot's zoom
			var u := 1.0 - e
			z = lerpf(intro_zfit, intro_z1, u); off = intro_ofit.lerp(intro_o1, u)
		SePlayer.set_camera_zoom(z)
		if intro_state == 6:
			_mode_zoom()
	elif intro_state == 5:   # SetMode(slot) every frame, hold 0.5 s
		_mode_zoom()
		intro_t += dt
		if intro_t > INTRO_WAIT:
			intro_t = 0.0; intro_state = 6
	if intro_state == 6:
		_mode_zoom()

func shake(duration: float, amp: Vector2, n_min: int, n_max: int = 0) -> void:   # 0x82598c40 (amp in screen px)
	if n_max == 0:
		n_max = n_min
	shake_dur = duration; shake_t = 0.0
	if duration != 0.0 and n_min != 0 and n_max >= n_min:
		shake_on = true
		var s1 := 1.0 if (randi() & 4) != 0 else -1.0
		var s2 := 1.0 if (randi() & 4) != 0 else -1.0
		shake_dir = Vector2(amp.x * s1, amp.y * s2)
		var na := n_min; var nb := n_min
		if n_max != n_min:
			na = randi_range(n_min, n_max)
			nb = randi_range(n_min, n_max - 1)
			if nb >= na:
				nb += 1
		shake_spd = Vector2(amp.x * 2.0 * na, amp.y * 2.0 * nb)
	else:   # note: the original leaves shake_off as it is
		shake_on = false; shake_dir = Vector2.ZERO; shake_spd = Vector2.ZERO

func _shake_axis(c: float, d: float, l: float, dt: float) -> Vector2:   # triangle wave between +d and -d
	if d == 0.0:
		return Vector2(0.0, d)
	var step := l * dt
	# c == d is arrival (Vector2 stores float32, so the offset can land exactly on the target): aim at -d
	if c == d:
		d = -d
	var dir := signf(d - c)
	var n := c + dir * step
	if dir * (n - d) < 0.0:
		return Vector2(n, d)
	# reached or passed: mirror about the target (2d - n = d - overshoot) and flip the target
	return Vector2(2.0 * d - n, -d)

func _shake_step(dt: float) -> void:   # 0x82598ee8
	if not shake_on:
		return
	if shake_dur > 0.0:
		shake_t += dt
		if shake_t >= shake_dur:
			shake_dur = 0.0; shake_t = 0.0; shake_on = false
			shake_dir = Vector2.ZERO; shake_off = Vector2.ZERO
			return
	var rx := _shake_axis(shake_off.x, shake_dir.x, shake_spd.x, dt)
	var ry := _shake_axis(shake_off.y, shake_dir.y, shake_spd.y, dt)
	shake_off = Vector2(rx.x, ry.x); shake_dir = Vector2(rx.y, ry.y)

func _physics_process(dt: float) -> void:   # 0x82597678
	dt = minf(dt, Player.DT_MAX)   # measured frame time clamped to 2/59.94 (exe 0x82222c08, roadmap M1/08)
	_shake_step(dt)
	if intro_state != 6:
		_intro_step(dt)
		_apply()
		return
	if not fit and focus_pt == null and GameInput.menu_mode == 0:
		_update_look()
	else:   # no look this frame; the amount +0x58 stays, so the pan goes on where it was
		look = Vector2.ZERO
	if not fit and focus_pt == null and z_rate == 0.0:   # the follow runs before the pan: a pan without a zoom starts from the box edge
		_follow()
	if z_rate != 0.0:   # linear zoom and view, each on its own: the exact target once the next step would not get closer
		var nz := z + z_rate * dt
		if absf(z_target - z) <= absf(z_target - nz):
			nz = z_target; z_rate = 0.0
			SePlayer.set_camera_zoom(z_target)
		z = nz
	if off_vel != Vector2.ZERO:
		var no := off + off_vel * dt
		if off.distance_to(trans_to) <= no.distance_to(trans_to):
			no = trans_to; off_vel = Vector2.ZERO
		off = no
	_apply()

# 0x82597138: push box. The way the target sticks out is measured in world px and added to the view offset (screen px) as it is: exact at 1x, but at 2x / 3x the
# view closes only a half / a third of the rest per frame, a soft follow (run in the emulator 2026-12-28, CAMERA.md).
func _follow() -> void:
	var s := _scr() / z                 # view size in world px
	var m := (s * MARGIN_FRAC).max(Vector2.ONE * (MARGIN_MIN / z))
	var tl := off / z
	var p := _target()
	var d := Vector2.ZERO
	if p.x < tl.x + m.x: d.x = p.x - (tl.x + m.x)
	elif p.x > tl.x + s.x - m.x: d.x = p.x - (tl.x + s.x - m.x)
	if p.y < tl.y + m.y: d.y = p.y - (tl.y + m.y)
	elif p.y > tl.y + s.y - m.y: d.y = p.y - (tl.y + s.y - m.y)
	off = _clamp_off(off + d, z)

func _raw_stick() -> Vector2:
	return Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))

static func tilt(raw: Vector2) -> float:   # 0x825c3c28: how far the stick is pushed, from the raw axes, radial dead zone = length of (dead zone, dead zone)
	var d := Vector2(RSTICK_DZ, RSTICK_DZ).length()
	return clampf((raw.length() - d) / (1.0 - d), 0.0, 1.0)

static func stick_dir(v: Vector2) -> Vector2:   # the direction: each axis after the XInput dead-zone remap of 0x8260fc50
	for i in 2:
		var a := absf(v[i])
		v[i] = 0.0 if a <= RSTICK_DZ else signf(v[i]) * (a - RSTICK_DZ) / (1.0 - RSTICK_DZ)
	return v

func _update_look() -> void:   # "Adjust camera": right-stick tilt pans the view, eased per frame
	var raw := _raw_stick()
	var st := stick_dir(raw)
	var want := clampf((tilt(raw) - LOOK_DEAD) * LOOK_GAIN, 0.0, 1.0)
	look_amt = move_toward(look_amt, want, LOOK_STEP)
	if look_amt <= 0.0:
		look = Vector2.ZERO
		return
	var dir := st
	if absf(st.x) < LOOK_DEAD and absf(st.y) < LOOK_DEAD:
		dir = look   # stick released: keep the last direction while easing out
	dir = dir.normalized()
	var want_look := dir * look_amt * _scr() * z * LOOK_RANGE
	# clamp so the panned view stays inside the stage
	look = _clamp_off(off + want_look, z) - off

func _apply() -> void:
	var cz := z * canvas_k(get_viewport())
	zoom = Vector2(cz, cz)
	global_position = Vector2(Vector2i(off + look + shake_off)) / z   # the renderer cuts the sum to whole px (0x82472740)
	if is_current():   # the sound listener [0x82930b14] = the view centre (0x82596e30)
		SePlayer.listener = global_position + _scr() * 0.5 / z
