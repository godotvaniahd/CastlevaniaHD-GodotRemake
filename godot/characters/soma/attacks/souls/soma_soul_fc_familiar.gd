# Soma's DLC familiars from the FC shot DLLs (RB toggle, soma_guardian.gd): R. Vampire Bat (0x3e, p_FCbat anim 1, palette row 2), R. Raven (0x40, p_FCcrow anim 1, row 1) and R. Ghost
# (0x42, p_FCghost anim 0, row 1): SO-B2-19 / SO-B2-21, docs/attacks/soul/r-vampire-bat.md / r-raven.md / r-ghost.md. `dllshotSoulFCbat` / `Fccrow` run the same code (one class, `kind` 0
# bat / raven, 1 ghost = the same machine with its own constants and an always-on hit). Count by level: 1 (1..4), 2 (5..8), 3 (9), each with phase (pi / count) x (index - 1) (ghost x 1.7).
# Host: owner point (Callable), owner facing (+0x54: 1 = right), `release()` = the ending flag, searches the nearest enemy (the shell tracker; range 300 bat / 210 ghost).
#   State 1 (setup): home H = owner + (30 side, -70), position = H, speed floor 100 + frand(0, 100) (ghost 70 + frand(0, 70)); side = -1 facing right, +1 left (flip x facing right).
#   State 2 (cruise): speed steps 1 (ghost 0.5) per update toward the floor; blink in 0.5 s (shown toggles every update); s = min(|H - p|, speed) + frand(-30, 30) x 0.2 + 30 (ghost
#     frand(-10, 10) x 0.2 + 10); heading turns 0.05 (ghost 0.03) rad per update toward H; v = (cos h, sin h) s; 1 in 100 per update, ready and cooldown <= 0: search; a hit -> state 3,
#     cooldown 3 s. H = owner + (20 cos(2.5 phase) + 30 side, 30 sin(2.5 phase) - 50) (ghost (10 cos phase + 30 side, 20 sin phase - 50)).
#   Bat state 3: recoil v -= 100 d, v x 0.95 per update for 0.5 s, then speed +40 per update up to 400 toward the stored target point (hit ON) until |t - p|^2 < 30 or 1 s, then v x 0.85
#     per update (hit on) until the speed is below the floor -> state 2. Ghost state 3: heading turns 0.03 toward the target, speed +2 per update up to 80, until |t - p|^2 < 20 or 3 s,
#     then x 0.95 per update until below the floor. Ending: blink out 0.5 s (INFERRED length: the doc says the toggle runs and the timer is reset), hidden, removed.
# Flags: bat 0x80000022 knock 100, raven 0x80000082 knock 100, ghost 0x80003002 knock 100 (rows); re-hit 16 / 16 / 60 f. Rule 9: BREAKABLE NO (no hurt record, flies through walls).
class_name SomaSoulFcFamiliar extends SomaDllShot
const BAT := 0
const RAVEN := 1
const GHOST := 2
const BAT_DIR := "res://assets/enemies_dlc/02/dll_fcbat/fcbat"
const RAVEN_DIR := "res://assets/enemies_dlc/02/dll_fccrow/fccrow"
const GHOST_DIR := "res://assets/enemies_dlc/02/dll_fcghost/fcghost"
const FLAGS := [0x80000022, 0x80000082, 0x80003002]
const BLINK := 0.5
const COOLDOWN := 3.0

var kind := BAT
var idx := 1
var n := 1
var phase := 0.0
var home := Vector2.ZERO
var speed := 0.0
var floor_speed := 100.0
var heading := 0.0
var side := 1.0
var cooldown := 0.0
var is_ready := false
var blink_t := 0.0
var sub := 0
var sub_t := 0.0
var tgt := Vector2.ZERO
var ending := false
var lead: SomaSoulFcFamiliar = null   # SO-G8: the first familiar (set on the extras)
var _lead_ended := false
var rng := RandomNumberGenerator.new()
var attacks := 0
var release_t := 0.0
var rehit := 16.0 / 59.94

static func count_for(rank_v: int) -> int:
	return 1 if rank_v < 4 else (2 if rank_v < 8 else 3)

func _init() -> void:
	self_step = false

func setup_fam(k: int, i: int, count: int, facing: int, dmg: float, lvl: int) -> void:
	kind = k
	idx = i
	n = count
	sheet = [BAT_DIR, RAVEN_DIR, GHOST_DIR][k]
	anim = 1 if k != GHOST else 0
	palette_row = 2 if k == BAT else 1
	shown = false
	setup_soul(lvl, facing, dmg)

func _init_soul() -> void:
	tag(FLAGS[kind], 100.0)
	set_meta("rehit_time", [16.0, 16.0, 60.0][kind] / 59.94)
	box_on = kind == GHOST

func _ofs() -> Vector2:
	return owner_point.call() if owner_point.is_valid() else position

func _face_right() -> bool:
	return (int(owner_facing.call()) if owner_facing.is_valid() else dir) > 0

func release() -> void:   # SO-G8: only the first familiar takes the guardian's release; the others follow it one update later (see _update)
	if idx <= 1 or lead == null:
		ending = true

func _floor_range() -> Vector2:
	return Vector2(70.0, 70.0) if kind == GHOST else Vector2(100.0, 100.0)

func _home() -> Vector2:
	var o := _ofs()
	if kind == GHOST:
		return o + Vector2(10.0 * cos(phase) + 30.0 * side, 20.0 * sin(phase) - 50.0)
	return o + Vector2(20.0 * cos(2.5 * phase) + 30.0 * side, 30.0 * sin(2.5 * phase) - 50.0)

func _set_side() -> void:
	var r := _face_right()
	side = -1.0 if r else 1.0
	flip_x = r if kind != GHOST else not r

func _update(dt: float) -> void:
	var f := dt * 60.0
	if idx > 1 and lead != null and is_instance_valid(lead):
		if _lead_ended:
			ending = true
		_lead_ended = lead.ending
	if kind != GHOST:
		box_on = false   # hit off at the top of every update
	match state:
		0:
			state = 1
		1:
			_set_side()
			var o := _ofs()
			home = o + Vector2(30.0 * side, -70.0)
			position = home
			var fr := _floor_range()
			floor_speed = fr.x + rng.randf_range(0.0, fr.y)
			heading = 0.0
			phase = (PI / float(n)) * (1.7 if kind == GHOST else 1.0) * float(idx - 1)
			state = 2
			blink_t = 0.0
		2:
			_cruise(dt, f)
		3:
			_attack(dt, f)
		4:
			remove()
			return
	if state >= 2:
		phase += dt
		home = _home()

func _cruise(dt: float, f: float) -> void:
	var step_s := 0.5 if kind == GHOST else 1.0
	speed = move_toward(speed, floor_speed, step_s * f)
	if ending:   # SO-G8: the blink-out counts the timer down from its current value; the following, the search roll and the attack trigger keep running
		blink_t -= dt
		shown = not shown
		if blink_t <= 0.0:
			shown = false
			state = 4
			return
	elif not is_ready:
		blink_t += dt
		shown = not shown
		if blink_t >= BLINK:
			is_ready = true
			shown = true
	else:
		shown = true
		blink_t = BLINK
	_set_side()
	var jit := 30.0 if kind != GHOST else 10.0
	var s := minf((home - position).length(), speed) + rng.randf_range(-jit, jit) * 0.2 + (30.0 if kind != GHOST else 10.0)
	var want := (home - position).angle()
	heading = turn_toward(heading, want, (0.03 if kind == GHOST else 0.05) * f)
	vel = Vector2.from_angle(heading) * s
	cooldown -= dt
	if is_ready and cooldown <= 0.0 and (search_armed() or search_roll()):
		var e := search_tick(position, 210.0 if kind == GHOST else 300.0, _ofs())
		if e != null:
			tgt = enemy_point(e)
			cooldown = COOLDOWN
			sub = 0
			sub_t = 0.0
			state = 3
			attacks += 1
			if kind == GHOST:
				speed = s

func _attack(dt: float, f: float) -> void:   # SO-G8: the attack runs to its end whatever the ending flag; the blink-out resumes in cruise
	if kind == GHOST:
		_chase(dt, f)
		return
	match sub:
		0:
			var d := (tgt - position).normalized()
			vel -= 100.0 * d
			flip_x = d.x >= 0.0
			sub = 1
			sub_t = 0.0
		1:
			vel *= pow(0.95, f)
			sub_t += dt
			if sub_t >= 0.5:
				flip_x = tgt.x > position.x
				sub = 2
				sub_t = 0.0
				speed = 0.0
		2:
			box_on = true
			sub_t += dt
			var d2 := (tgt - position).normalized()
			speed = minf(speed + 40.0 * f, 400.0)
			vel = d2 * speed
			if (tgt - position).length_squared() < 30.0 or sub_t >= 1.0:
				sub = 3
		3:
			box_on = true
			speed *= pow(0.85, f)
			vel *= pow(0.85, f)
			if speed < floor_speed:
				state = 2

func _chase(dt: float, f: float) -> void:
	box_on = true
	match sub:
		0:
			flip_x = tgt.x < position.x
			sub = 1
			sub_t = 0.0
			heading = vel.angle() if vel.length_squared() > 0.0 else heading
		1:
			sub_t += dt
			flip_x = vel.x <= 0.0
			heading = turn_toward(heading, (tgt - position).angle(), 0.03 * f)
			speed = minf(speed + 2.0 * f, 80.0)
			vel = Vector2.from_angle(heading) * speed
			if (tgt - position).length_squared() < 20.0 or sub_t >= 3.0:
				sub = 2
		2:
			speed *= pow(0.95, f)
			vel = vel.normalized() * speed
			if speed < floor_speed:
				state = 2

func search_roll() -> bool:   # SO-G3: vt+0x4cc(0, 100) = 0..99, the search fires when r == 0 (exactly 1 in 100 per update)
	return rng.randi() % 100 == 0
