# Brauner's ink bit (child 0x824a22d8, vtable 0x821ea800, size 0x19c): thrown up from 150 px above him every 0.05 s during the shot charge. CONFIRMED:
# ctor flag `+0xb0 |= 8` (bit 3 = a player's attack lands on it) and the hit callback 0x824a36d8, so it is BREAKABLE (rule 9: yes), no attack bit in the ctor.
# Update 0x824a2638 (read 2026-11-10, Opus; built 2026-11-10, Sonnet): the sprite is a brau00 player (anims 0x1a / 0x1b / 0x26), not the okunoe frame.
# state 0: angle rand(0, pi), anim 0x1a, speed rand(180, 220) along the heading; state 1: anim 0x1a -> 0x1b when it ends, spin pi / 5 per s (minus while vx >= 0),
# vy += 500 dt, a floor probe 5 px ahead along the velocity: on a hit it snaps to the surface, angle pi / 2 (3 pi / 2 on a ceiling hit with vx < 0), v = 0, SE 0x139, state 3
# (splash anim 0x26 after 0x1b, removed when it ends). State 2 (set by the hit callback while in state 1): spin, gravity, alpha 255 - 600 t, removed at 0.
# The hit callback sets the velocity = (hit direction) x (attacker's +0x18 = the attack's knock speed, an int, no clamp; fix list INK5, brau.md): hit_from / hit_knock are filled by
# HitCheck.mark_attack (weapon swings); an attack without a knock speed (0, or a skill / sub-weapon shot that does not pass its o08 yet: open item as DLL_FcDracula) leaves it at 0.
# State 4 (recalled; read 2026-11-12): when Brauner builds a shot object he calls recall(point) (0x82271ae0) on every live ink: byte +0x190 = 1 and the
# point +0x17c / +0x180 = the shot's spawn point. In state 1 (still flying) that moves the ink to state 4: drag v *= rand(0, 0.05) x 60 x dt + 0.8 in EVERY
# update (re-read 2026-12-27); once +0x184 > rand(0, 0.5) + 0.1 also spin and a flight to the point (v components += +-10 per update toward it), gone within 7 px.
# Landed / hit inks (state 3 / 2) are not recalled.
class_name BraunerInk extends EnemyProjectile

const DIR := "res://assets/enemies/brau00"
const SPEED_MIN := 180.0    # 0x821db888
const SPEED_MAX := 220.0    # 0x821d5958
const GRAVITY := 500.0      # 0x821cbb08
const SPIN := 0.6283185     # 0x828ff178 = pi / 5 rad/s
const FADE := 600.0         # state 2: alpha 255 - 600 t
const ROOM_MAX_Y := 624.0   # 0x821dd560, ink +0x194 via SetRoomMaxY
const PROBE := 5.0          # 0x821f8a10: the probe point lies 5 px ahead
const CULL := 60.0          # the shared shot age

var heading := Vector2.UP
var flags := 0x40000008
var t := 0.0
var hp := 1.0
var hit_on := true                   # +0xc0: its regions (and its mask-3 query, 0x824823a0 tail) exist while set; the hit callback clears it
var state := 1                       # +0x164: 1 flying, 2 knocked (fall + fade), 3 splash
var alpha := 255.0
var _part: BraunerShot.Part = null
var _t2 := 0.0                       # +0x184 (state 2 clock)
var _recalled := false               # +0x190
var _target := Vector2.ZERO          # +0x17c / +0x180
var _push := Vector2.ZERO            # +0x174 / +0x178
var _t4 := 0.0                       # +0x184 (state 4 clock)

func _init() -> void:
	harmful = false   # until its own code switches it on

func recall(point: Vector2) -> void:   # 0x82271ae0 per live ink
	_target = point
	_recalled = true

func _ready() -> void:
	z_index = DrawOrder.FRONT + 1   # 0x824a24b8: layer 5, depth 25065
	_part = BraunerShot.Part.new()
	_part.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json")))
	add_child(_part)
	_part.visible = true
	_part.set_anim(0x1a, false)
	_part.rotation = randf_range(0.0, PI)   # 0x825c0958(0, 0x828ff174)
	vel = heading * randf_range(SPEED_MIN, SPEED_MAX)

func hit_rects() -> Array:
	return []

## vt+0x78 0x824a36c8 -> 0x824844b8: the boxes of the sprite's current frame (flags 0x40000008), mirrored by the flip, not turned with the part angle.
## Anims 0x1a (frames 122..125) and 0x26 (191..200) have no boxes.
func hurt_rect() -> Rect2:
	if not hit_on or dead or _part == null or _part.cur < 0:
		return Rect2()
	var out := Rect2()
	for b in _part.data.frames[_part.cur].get("boxes", []):
		var x := float(b.x)
		var w := float(b.w)
		if _part.flip:
			x = -x - w
		var r := Rect2(position + Vector2(x, float(b.y)), Vector2(w, float(b.h)))
		out = r if out.size == Vector2.ZERO else out.merge(r)
	return out

## AL-I-11: the ink reaches a shield only through its own mask-3 query (PlayerDamage._guard_inks).
func guard_self_query() -> bool:
	return hit_on and not dead

var hit_from := Vector2.INF     # HitCheck.mark_attack: the attacker's box centre of the coming hit
var hit_knock := 0.0            # the attack's knock speed (attacker +0x18, int)

func take_player_hit(_power: float, _flags: int, from: Vector2, _kick := false) -> float:
	if dead or not hit_on:
		return 0.0
	var src := hit_from if hit_from != Vector2.INF else from
	var d := (position - src)
	vel = (d.normalized() if d != Vector2.ZERO else Vector2.UP) * float(int(hit_knock))   # 0x824a36d8: direction x attacker +0x18
	hit_on = false   # 0x824a36d8: velocity and hit-off in any state, state 1 -> 2 only from state 1
	if state == 1:
		state = 2
		_t2 = 0.0
	return 0.0

func _spin(dt: float) -> void:
	_part.rotation -= -SPIN * dt if vel.x >= 0.0 else SPIN * dt   # exe angle, counter-clockwise

func _physics_process(dt: float) -> void:
	t += dt
	_part.tick()
	position += vel * dt   # the shot base moves it before its own update
	if state == 1 and _recalled:   # 0x824a2638: +0x190 set while still flying -> state 4
		state = 4
		_t4 = 0.0
	match state:
		1:
			if _part.anim == 0x1a and _part.done:
				_part.set_anim(0x1b, true)
			_spin(dt)
			vel.y += GRAVITY * dt
			var lead := vel.normalized() * PROBE
			if _floor_ofs(position + lead) < 0:
				_land(lead)
		2:
			_spin(dt)
			vel.y += GRAVITY * dt
			_t2 += dt
			alpha = 255.0 - FADE * _t2
			_part.modulate.a = clampf(alpha / 255.0, 0.0, 1.0)
			if alpha <= 0.0:
				_remove()
		4:
			vel *= randf_range(0.0, 0.05) * 60.0 * dt + 0.8   # the drag, in every update: the flight home settles at 50 to 67 px/s per axis
			_t4 += dt
			if _t4 > randf_range(0.0, 0.5) + 0.1:
				_spin(dt)
				vel = (vel + _push).clamp(Vector2(-100, -100), Vector2(100, 100))
				_push = Vector2(signf(_target.x - position.x), signf(_target.y - position.y)) * 10.0   # used from the next update on
				if position.distance_to(_target) < 7.0:   # 0x821d87bc
					_remove()
					return
		3:
			if _part.anim == 0x1b:
				_part.set_anim(0x26, false)
			if _part.done:
				_remove()
	if t >= CULL and not dead:
		_remove()

## Splash rotation on a tile hit (PS3-brau-5, CONFIRMED 0x824a2638): above the line room max Y - 5 (a wall) 3 pi / 2 when vx < 0 else pi / 2; at or below it (the floor) 0.
static func splash_rotation(pre_snap_y: float, vx: float) -> float:
	if pre_snap_y < ROOM_MAX_Y - 5.0:
		return 3.0 * PI / 2.0 if vx < 0.0 else PI / 2.0
	return 0.0

## 0x823c2d80 at `p`; a query that is not the stage's own (tests) is walked up row by row.
func _floor_ofs(p: Vector2) -> int:
	if not is_solid.is_valid():
		return 0
	var h := is_solid.get_object() as StageHit
	if h != null:
		return h.floor_ofs(int(p.x), int(p.y), false, true)
	var n := 0
	while n <= 16 and is_solid.call(Vector2(p.x, p.y - n)):
		n += 1
	return -n

## 0x823c2468 / 0x823c2720 at `p`: the first free column beside a wall, on the side the ink comes from.
func _wall_ofs(p: Vector2, left: bool) -> int:
	var h := is_solid.get_object() as StageHit
	if h == null:
		return 0
	return h.edge_l(int(p.x), int(p.y), true) if left else h.edge_r(int(p.x), int(p.y), true)

## Floor probe hit at position + lead: snap (x by the wall edge, y by the floor probe, both from the probe point), stop, SE 0x139, splash. On the floor the
## right-hand edge counts whichever way it flew: the splash sits at the left end of its cell, as in the original.
func _land(lead: Vector2) -> void:
	var at := position + lead
	var on_wall := position.y < ROOM_MAX_Y - 5.0
	_part.rotation = -splash_rotation(position.y, vel.x)   # 0x824a2638: the pre-snap y against the room-max-Y line, not the velocity
	position = at + Vector2(_wall_ofs(at, on_wall and vel.x < 0.0), _floor_ofs(at))
	vel = Vector2.ZERO
	SePlayer.enemy_play(self, 0x139, position)
	state = 3

func _remove() -> void:
	dead = true
	queue_free()

## SH-G3 / AL-I-7 / AL-I-11 (shield.md "Shot guard reaction", CONFIRMED 0x824a36d8 / 0x823c7010): the ink's own query found a guard region: velocity =
## unit(ink - guard centre) x int(the guarding player's +0x18 knock field), both filled by HitCheck.mark_attack in PlayerDamage._guard_inks (0 until a knocking swing).
func on_guarded() -> void:
	take_player_hit(0.0, 0, position)
