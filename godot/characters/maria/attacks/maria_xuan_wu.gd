## Maria's RB, Xuan Wu (MARIA.md 4): states 0x25 stand (anim 0xd9 -> OPD 33, 22 steps x 2 t, plays to its end), 0x26 crouch / 0x27 air (0xea / 0xeb -> OPD 32, a held pose that
## ends when RB is released). Start: RB pressed, MP >= obj+0x2fc (0 for her, CONFIRMED: dllMaria never calls vt+0x22c, host init 0x82445d78 writes 0x823ca298(0, 0) = 0), paid. No MP drain, no host object. The game sets the
## flag vt+0x218(1) at the stand Enter and clears it at 0.5 s; closed 2026-11-15 (xuan-wu.md): invulnerability, no damage while it is on.
class_name MariaXuanWu extends CharacterSkill

const ANIM_STAND := 0xd9
const ANIM_CROUCH := 0xea
const ANIM_AIR := 0xeb
const SE_CROUCH := 0x1e5              # SE_PL_GENBU01: crouch Enter 0x83491c40 (not when it comes from the air hold)
const SE_LAND := 0x1e7                # SE_PL_GENBU03: the air hold lands, 0x83491f50. The stand and air Enters push no sound
const FLAG_TIME := 0.5                # 0x83482144: the state timer at which the stand Update clears the flag
const STAND_TICKS := 44.0             # 22 steps x 2 t of OPD 33 (measured from the sprite when loaded)

var cost := 0.0                       # obj+0x2fc
var active := false
var in_air := false
var crouched := false
var t := 0.0
var script_press := false
var script_held := false

func setup_xuan_wu(p: Player, d: CharacterDef) -> void:
	player = p
	cost = d.personal_skill_cost
	p.skill = self

func busy() -> bool:
	return active

func rooted() -> bool:
	return active

## XW-G1: the crouch / air holds guard (damage x 0.5, no flinch except hit types 0xb / 0xc).
func damage_factor() -> float:
	return 0.5 if active and (crouched or in_air) else 0.0

func flinches(hit_type: int) -> bool:
	return not (active and (crouched or in_air)) or hit_type in [0xb, 0xc]

## The 0.5 s flag window of the stand state (INFERRED to protect).
func invulnerable() -> bool:
	return active and not in_air and not crouched and t < FLAG_TIME

func pose() -> String:
	if not active:
		return ""
	var aid := ANIM_AIR if in_air else (ANIM_CROUCH if crouched else ANIM_STAND)
	return "a%03d" % player.def.opd_of(aid)

func _pressed() -> bool:
	if player.use_script:
		var p := script_press
		script_press = false
		return p
	return InputMap.has_action("guardian") and GameInput.just("guardian")

func _held() -> bool:
	if player.use_script:
		return script_held
	return InputMap.has_action("guardian") and GameInput.held("guardian")

## Function_8349B148: not hurt, not dead, no swing or cast running, MP for the start.
func can_start() -> bool:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock or p._swinging() or p.slide_t >= 0.0 or p.air == Player.Air.KICK:
		return false
	if p.has_method("_casting") and p._casting():
		return false
	return p.mp_available() >= cost

func _stand_ticks() -> float:
	if player.spr != null and player.spr.sprite_frames != null:
		var n := pose()
		var f: SpriteFrames = player.spr.sprite_frames
		if f.has_animation(n):
			var s := 0.0
			for i in f.get_frame_count(n):
				s += f.get_frame_duration(n, i)
			return s
	return STAND_TICKS

func _skill_update(dt: float) -> bool:
	var pressed := _pressed()
	if not active:
		if pressed and can_start():
			_enter()
		return false
	t += dt
	var hold := in_air or crouched
	if player.dead or player.hurt_t > 0.0 or player.knock or (hold and not _held()) or (not hold and t * 60.0 >= _stand_ticks()):
		active = false   # release / anim end -> idle / crouch idle on the floor, fall in the air
		return false
	if player.on_ground:
		if in_air:   # the air state turns into the crouch state on landing (0x27 -> 0x26)
			in_air = false
			crouched = true
			player.se(SE_LAND)
	elif not in_air:
		in_air = true
		_stop_air()
	_stop()
	return false

func _enter() -> void:
	player.spend_mp(cost)
	active = true
	t = 0.0
	in_air = not player.on_ground
	crouched = player.on_ground and player.crouching
	player.dash_t = -1.0
	player.slide_t = -1.0
	if in_air:
		_stop_air()
	elif crouched:
		player.se(SE_CROUCH)
	_stop()

func _stop_air() -> void:
	player.vel.y = maxf(player.vel.y, 0.0)
	player.gravity = Player.GRAVITY
	player._air(Player.Air.FALL)

func _stop() -> void:
	player.air_mvx = 0.0
	player.air_ax = 0.0
	player.land = 0
	player.land_vx = 0.0
	if player.on_ground:
		player.vel = Vector2.ZERO
