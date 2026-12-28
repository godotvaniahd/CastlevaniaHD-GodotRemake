# DLL shot (type 0xb, id 5) = `dllshotPsBeelShot` (Lord_of_Flies/dll/shot, base 0x85480000, descriptor 0x854918f8, Init 0x85491b10, Update 0x85491e98, orbit 0x854926e8,
# path 0x85492890, pop 0x85492678; docs/enemies/DLL_PsBeel.md "Flies (dllshotPsBeelShot), full behaviour", pass 2 2026-11-10, all CONFIRMED from the listings):
# the flies Beelzebub launches. p_bel.opd anims 2 `fly`, 4 `fly back` (while launching); frames 14..19 box (12, 13, 40 x 31), pivot (32, 32). Layer 5 (FRONT).
# Spec word 8 = (param byte << 16 | type << 8 | slot): HP = param byte x 10 (100 when 0: 120 normal / 240 Hard on 00_09), type 0 = orbit round the boss, types 1..15 = a waypoint path
# (table 0x85481cf0, entry type - 1; bit 7 of an entry = facing right ONLY, the waypoint is not mirrored; jitter by slot).
# States: 0 spawn, 1 grow (scale 5 -> 1 over 0.5 s, anim 4, hit box OFF until it ends), 2 orbit (chase 350, waits for the boss's dash flag, then (slot % 6) x 0.25 s, then dash at 300),
# 3 dash (straight), 4 path (400 px/s, straight on after the last entry), 5 pop (hit box off, fade 0.5 s, instant when killed). 3 / 4 pop when the room at the fly differs from the room at the boss.
# Rule 9: BREAKABLE YES (flags 0x4002104a bit 3; HP 120 / 240 the player's attacks reduce): hurt_rect + take_player_hit, active once the hit box is on (state 2 / 3 / 4).
# Contact: its tile, guard, contact and hit slots (vt+0x38..+0x48) are empty stubs, so touching the player does not pop it (read 2026-12-27). Unread: the shot's DEF; the fly's own death effect (a kill removes it at once, the instant pop).
class_name DllShotPsBeelFly extends DllShotBase
const DIR := "res://assets/enemies_dlc/01/dll_psbeel/bel"
const PIVOT := Vector2(32.0, 32.0)
const SPEED := 400.0
const CHASE_SPEED := 350.0
const DASH_SPEED := 300.0
const GROW_T := 0.5
const FADE := 0.5
const ORDER := [0, 4, 2, 6, 3, 7, 1, 5]
const MOFF := [0.0, -PI, PI * 0.5, -PI * 0.5]
const RTAB := [0.0, -32.0, 16.0, 54.0, 48.0, 0.0, -24.0, 32.0, -16.0, 24.0, -48.0, 72.0]
const JIT := [3, 0, 1, 4, 2]
const S_SPAWN := 0
const S_GROW := 1
const S_ORBIT := 2
const S_DASH := 3
const S_PATH := 4
const S_POP := 5
const PATHS := [[0x03, 0x08, 0x06, 0x01], [0x86, 0x81, 0x83, 0x88], [0x81, 0x83, 0x08, 0x06], [0x08, 0x06, 0x81, 0x83], [0x03, 0x01, 0x86, 0x88, 0x05, 0x04],
	[0x86, 0x88, 0x05, 0x04, 0x81, 0x83], [0x81, 0x86, 0x88, 0x05, 0x00, 0x82, 0x03], [0x08, 0x03, 0x02, 0x07, 0x06, 0x84, 0x85], [0x81, 0x86, 0x88, 0x03, 0x02, 0x80, 0x85],
	[0x81, 0x83], [0x84, 0x85], [0x86, 0x88], [0x03, 0x01], [0x05, 0x04], [0x08, 0x06]]   # entries 0..14 of 0x85481cf0 = types 1..15

var atk := 0.0
var flags := 0x4002104a
var player_rehit := 0.5   # launch record +0x2c, 0x8bf01d14
var slot := 0
var type := 0
var param_byte := 12
var hp := 120.0
var max_hp := 120.0
var state := S_SPAWN
var sub := 0                   # orbit sub state: 0 wait for the dash flag, 1 stagger timer
var sub_t := 0.0
var dash_pt := Vector2.ZERO
var t := 0.0
var fade_t := 0.0
var instant := false
var reported := false
var box_on := false            # the hit box (Init: off; on at the end of the grow / first path pass)
var path: Array = []           # [{p, face}] entries from the table, jittered by the slot
var path_i := 0
var speed := SPEED
var vel := Vector2.ZERO
var dir := 1.0                 # facing: +1 right (the art faces left: flipped)
var scale_f := 5.0
var boss_ref: WeakRef = null
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames
var _anim := ""

# spec: {pos, power, flags, word8}
static func make(spec: Dictionary) -> DllShotPsBeelFly:
	var s := DllShotPsBeelFly.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x4002104a))
	var w := int(spec.get("word8", 0))
	s.param_byte = (w >> 16) & 0xff
	s.type = (w >> 8) & 0xf
	s.slot = w & 0xff
	s.max_hp = float(s.param_byte * 10) if s.param_byte != 0 else 100.0
	s.hp = s.max_hp
	return s

# Init 0x85491b10: types 1..15 take the path entries 0 / 1 (jittered), start 250 px before entry 0 on the line from entry 1, and fly toward it.
static func emit(boss: Node2D, rec: Dictionary) -> DllShotPsBeelFly:
	var s := make(rec)
	s.boss_ref = weakref(boss)
	if s.type >= 1 and s.type <= 15 and boss.has_method("waypoint"):
		var j: int = JIT[s.slot % 5]
		var f := 1.3 if s.type >= 11 else 0.8
		var g := 16.0 if s.type >= 11 else 8.0
		for e in PATHS[s.type - 1]:
			var id: int = e & 0x7f
			var p: Vector2 = boss.waypoint(id)
			if id == 0:
				p += Vector2(float(j - 2) * 14.0, float(j - 2) * 14.0)
			else:
				p -= Vector2(float(s.slot % 5) * 14.0, float(j) * f * 14.0 - g)
			s.path.append({"p": p, "face": (e & 0x80) != 0})
		s.speed = SPEED + (float(s.slot % 5 - 2) * 15.0 if s.type < 10 else 0.0)
		if s.path.size() >= 2:
			var u: Vector2 = (s.path[0].p - s.path[1].p).normalized()
			s.position = s.path[0].p + u * s.speed * 0.625
			s.vel = -u * s.speed
			s.dir = 1.0 if s.vel.x > 0.0 else -1.0
	var cb = boss.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		cb.call(s)
	elif boss.get_parent() != null:
		boss.get_parent().add_child(s)
	return s

func _ready() -> void:
	_build()

func _build() -> void:
	if spr != null:
		return
	z_index = DrawOrder.FRONT   # layer 5
	_sf = OpdLoader.load_object(DIR, true)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	_play("a004")

func _play(a: String) -> void:
	if _anim == a:
		return
	_anim = a
	_sf.set_animation_loop(a, true)
	spr.play(a)
	_place()

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	var o: Vector2 = _sf.get_meta("offsets")[spr.animation][spr.frame]
	spr.flip_h = dir > 0.0   # the art faces left
	spr.scale = Vector2(scale_f, scale_f)
	spr.position = (o if not spr.flip_h else Vector2(-(o.x + float(spr.sprite_frames.get_frame_texture(spr.animation, spr.frame).get_width())), o.y)) * scale_f

## The sprite starts large and harmless. A fly slot can be reused while
## the previous shot id is still fading.
func net_contact_vars() -> Dictionary:
	return {"harmful": harmful, "box_on": box_on, "dir": dir, "scale_f": scale_f, "state": state}

func box_local() -> Rect2:
	var b := Rect2(12.0, 13.0, 40.0, 31.0)
	b.position -= PIVOT
	if dir > 0.0:
		b.position.x = -(b.position.x + b.size.x)
	return b

func hit_rects() -> Array:   # contact damage on the players: the hit box
	if dead or not harmful or not box_on:
		return []
	var b := box_local()
	return [Rect2(position + b.position * scale_f, b.size * scale_f)]

func hurt_rect() -> Rect2:   # rule 9: the player's attacks hit the same box (empty while the hit box is off)
	if not box_on or dead:
		return Rect2()
	var b := box_local()
	return Rect2(position + b.position * scale_f, b.size * scale_f)

var hit_at := Vector2.INF   # contact point of the coming hit (HitCheck.mark_object_contact)
func take_player_hit(power: float, hit_flags: int, _from: Vector2, _kick := false) -> float:
	if dead or not box_on or state == S_POP:
		return 0.0
	var d := CvDamage.player_hits_enemy(power, hit_flags, 0.0, max_hp, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	hp -= d
	var at := hit_at if hit_at.is_finite() else position
	hit_at = Vector2.INF
	if get_parent() != null:   # shot base 0x82484918: HP > 0 -> number, hit effect and sound at the contact point
		if int(d) != 0:
			DamageNumber.spawn_hit(get_parent(), at, int(d))
		HitSpark.on_object(self, at, hit_flags)
	if hp <= 0.0:
		_kill()
	return d

func _kill() -> void:   # the kill is reported to the boss (slot state 3, ack 3) and the fly pops with the instant flag
	_pop(true)

func _pop(inst: bool) -> void:   # 0x85492678; the boss learns of the loss (slot state 3), else it would wait for the fly for ever
	if not reported:
		reported = true
		var b = boss_ref.get_ref() if boss_ref != null else null
		if b != null and b.has_method("fly_died"):
			b.fly_died(slot)
	box_on = false
	harmful = false   # 0x85492678 leaves the speed alone: a fading fly drifts on
	if inst:
		instant = true
		dead = true
		queue_free()
		return
	if state != S_POP:
		state = S_POP
		fade_t = 0.0

func orbit_point(b: Node) -> Vector2:   # 0x854926e8
	var q := clampi(slot / 4, 0, 7)
	var m := slot % 4
	var a := wrapf(float(ORDER[q]) * PI / 16.0 + float(MOFF[m]) + b.swarm_angle, -PI, PI)
	var r: float = (b.home.y - (b.top + 16.0)) * 1.2 + float(RTAB[(q + m) % 12])
	return Vector2(b.home.x + r * cos(a), b.home.y - r * sin(a))

func _face(vx: float) -> void:
	if absf(vx) > 0.001:
		var nd := 1.0 if vx > 0.0 else -1.0
		if nd != dir:
			dir = nd
			_place()

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	var prev := position   # AT-P3-3: base tick 0x824823a0 moves by the previous update's v first; the states below only set v
	position += vel * dt
	var b = boss_ref.get_ref() if boss_ref != null else null
	if slot >= 32:
		_pop(true)
		return
	if b == null or ("removed" in b and b.removed):   # magic word wrong / boss gone -> pop (fade) and forget the boss
		boss_ref = null
		_pop(false)
	elif b.fly_state[slot] == 3 and state != S_POP:   # ack 3: pop with the instant flag
		_pop(true)
		return
	t += dt
	match state:
		S_SPAWN:
			scale_f = 5.0
			state = S_GROW
			t = 0.0
		S_GROW:
			_play("a004")
			var k := 2.0 * t
			scale_f = 1.0 + 4.0 * (1.0 - k) if k < 1.0 else 1.0
			if type == 0:
				vel = (orbit_point(b) - position).normalized() * CHASE_SPEED
				_face(vel.x)
				if k >= 1.0:
					_play("a002")
					box_on = true
					state = S_ORBIT
			else:
				var tgt: Vector2 = path[path_i].p
				var passed := (tgt - prev).length() <= (tgt - position).length()   # passes its target (this step's move)
				if passed:
					_play("a002")
					box_on = true
					path_i += 1
					if path_i >= path.size():
						_pop(false)
					else:
						_aim_path()
						state = S_PATH
			_place()
		S_ORBIT:
			vel = (orbit_point(b) - position).normalized() * CHASE_SPEED
			_face(vel.x)
			if sub == 0:
				if b.dash_flag:
					dash_pt = b.dash_pt
					sub_t = float(slot % 6) * 0.25
					sub = 1
			else:
				if b.dash_flag:
					dash_pt = b.dash_pt
				sub_t -= dt
				if sub_t <= 0.0:
					vel = (dash_pt - position).normalized() * DASH_SPEED
					_face(vel.x)
					state = S_DASH
		S_DASH:
			if b != null and b._room(position) != b._room(b.position):
				_pop(false)
		S_PATH:
			var tg: Vector2 = path[mini(path_i, path.size() - 1)].p
			var passed2 := path_i < path.size() and (tg - prev).length() <= (tg - position).length()
			if passed2:
				path_i += 1
				if path_i < path.size():
					_aim_path()   # after the last entry it keeps flying straight
			if b != null and b._room(position) != b._room(b.position):
				_pop(false)
		S_POP:
			fade_t += dt
			if 2.0 * fade_t >= 1.0:
				dead = true
				queue_free()
			else:
				spr.modulate.a = (1.0 - 2.0 * fade_t)

func _aim_path() -> void:   # S4 takes the next entry: v = unit x speed, facing = the entry's bit 7
	var e: Dictionary = path[path_i]
	vel = (e.p - position).normalized() * speed
	var nd := 1.0 if e.face else -1.0
	if nd != dir:
		dir = nd
		_place()
