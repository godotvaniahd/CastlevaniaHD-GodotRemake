# Dracula form 3 charm shot (S6): ring object 0x824c49d8 (0x1a4 bytes, vtable 0x821eb998, flags 0x40000022, update 0x824c4c80, Load 0x824c4c08) and its 16 hearts (0x824c53d8, vtable 0x821eb908);
# docs/enemies/DRA3.md "RE pass 4" item C (CONFIRMED from the listings). Centre C = P, start angle frand(0, pi/2) (set by DRA3), long life flag (DRA3 sets 1).
# State 0: 16 hearts, a_i = i pi/8 + start, ring point Q_i = C + (32 (cos a_i - sin a_i), 32 (sin a_i + cos a_i)) (radius 45.25), each created at C heading normalize(Q_i - C), SE_BS_ASH_TEMP_DERU
# (0x136) at C -> state 1 (hold): t > 10 s (4 s without the long-life flag) -> state 2. DRA3 releases it at 1.0 s (state 2): every heart -> state 4, v = heading x 240; state 3: t2 > 2 s or no
# live heart -> state 5 (every heart bursts; removed). Heart: p_asyu anim 2, state 1 flies out (t += dt twice per update, scale 2 t, position lerp(C, Q_i, 2 t), at t >= 0.5 (0.25 s) at Q_i,
# scale 1 -> state 2 hold); state 4 (released): speed = |v| + 480 dt along the heading; a room exit probe (room id at position + heading x 40 differs from its own) bursts it; the grab box
# (x - 5, y - 4) .. (x + 4, y + 6) against the players: a female, living, not held, not dying player -> DRA3's grab (15 s hold) and the heart bursts. Burst: 5 p_com00 anim-1 sparks (speed 0.5,
# velocity (v + frand(-0.3 |v|, 0.3 |v|) per axis) x 0.5, acceleration = -velocity, layer 5) + SE_SW_JEWEL (0x16). Power 0 when the local player is female, else the base power (ATK, CONFIRMED RE pass 5) - a male local player is hurt by contact. Rule 9: NOT breakable (flags 0x40000022 carry no bit 3, no HP).
class_name DraculaCharm extends EnemyProjectile

const SE_START := "SE_BS_ASH_TEMP_DERU"
const SE_BURST := 0x16
const HEARTS := 16
const RING_R := 32.0
const FLY_OUT := 0.5          # t at which the fly-out ends (t runs twice as fast)
const RELEASE_V := 240.0
const RELEASE_A := 480.0
const HOLD_LONG := 10.0
const HOLD_SHORT := 4.0
const AFTER_RELEASE := 2.0

var boss: Node = null
var flags := 0x40000022
# harmful: the ring itself has no region
var long_life := true
var start_angle := 0.0
var state := 0
var t := 0.0
var t2 := 0.0
var hearts: Array = []
var players: Callable = Callable()        # -> Array of player nodes
var grab_ok: Callable = Callable()        # (player) -> bool: female, living, not held, not dying
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()
signal grab(player)

func _init() -> void:
	harmful = false   # until its own code switches it on

func hit_rects() -> Array:
	return []

func ring_point(i: int) -> Vector2:   # Q_i - C
	var a := float(i) * PI / 8.0 + start_angle
	return Vector2(RING_R * (cos(a) - sin(a)), RING_R * (sin(a) + cos(a)))

func live_hearts() -> Array:
	hearts = hearts.filter(func(h): return is_instance_valid(h) and not h.dead)
	return hearts

## DRA3 tells the charm to release its ring (+0x164 = 2).
func release() -> void:
	if state == 1:
		state = 2

func _owner_gone() -> bool:
	return boss == null or not is_instance_valid(boss) or boss.get("removed") == true

func _make_heart(i: int) -> DraculaHeart:
	var q := ring_point(i)
	var h := DraculaHeart.new()
	h.boss = boss
	h.ring = self
	h.centre = position
	h.target_pt = position + q
	h.heading = q.normalized()
	h.atk = atk
	h.flags = flags
	h.position = position
	h.room_at = room_at
	h.own_room = int(room_at.call(position)) if room_at.is_valid() else 0
	h.players = players
	h.grab_ok = grab_ok
	h.z_index = DrawOrder.layer_depth(5, 25000.0)
	if spawn_shot.is_valid():
		spawn_shot.call(h)
	elif get_parent() != null:
		get_parent().add_child(h)
	return h

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	if dead:
		return
	if _owner_gone() and state != 5:
		state = 5
	match state:
		0:
			for i in HEARTS:
				hearts.append(_make_heart(i))
			SePlayer.enemy_play_cue(self, SE_START, position)
			state = 1
		1:
			t += dt
			if t > (HOLD_LONG if long_life else HOLD_SHORT):
				state = 2
		2:
			for h in live_hearts():
				h.release()
			t2 = 0.0
			state = 3
		3:
			t2 += dt
			if t2 > AFTER_RELEASE or live_hearts().is_empty():
				state = 5
		5:
			for h in live_hearts():
				h.burst()
			dead = true
			queue_free()

# The sparkle emitter of the charm hold (0x8228d7e8, DRA3.md RE pass 5): an invisible p_com00 effect object at the held player's body point + (0, -32), following it; age += dt, every
# lerp(0.03, 0.8, age / time) one p_com00 anim 1 spark at the emitter + (frand(-10, 10), frand(-10, 10)), layer 5 (FRONT), acceleration (0, -300), speed factor 0.7, palette 0x43 / 0x44 (random bit).
class Sparkles extends Node2D:
	const OFS := Vector2(0, -32)
	var player: Node2D = null
	var time := 15.0
	var age := 0.0
	var sparks := 0
	var _acc := 0.0
	static var _mats := {}

	static func interval(age_: float, time_: float) -> float:
		return lerpf(0.03, 0.8, clampf(age_ / time_, 0.0, 1.0))

	static func palette_mat(pal: int) -> ShaderMaterial:   # com00 with every texel's palette shifted by pal (shift_all)
		if not _mats.has(pal):
			var m := OpdLoader.make_material(FxSprite.DIR)
			if m != null:
				m.set_shader_parameter("shift_all", true)
				m.set_shader_parameter("palette_offset", pal)
			_mats[pal] = m
		return _mats[pal]

	func _follow() -> void:
		if player != null and is_instance_valid(player):
			global_position = player.to_global(OFS)

	func _ready() -> void:
		_follow()

	func _physics_process(dt: float) -> void:
		_follow()
		age += dt
		_acc += dt
		var iv := interval(age, time)
		while _acc >= iv:
			_acc -= iv
			var par := get_parent()
			var at := global_position + Vector2(randf_range(-10.0, 10.0), randf_range(-10.0, 10.0))
			var fx := FxSprite.spawn(par, 1, (par as Node2D).to_local(at) if par is Node2D else at)
			if fx != null:
				sparks += 1
				fx.accel = Vector2(0.0, -300.0)
				fx.speed_scale = 0.7
				fx.z_index = DrawOrder.FRONT
				var pm := palette_mat(0x43 + (randi() & 1))
				if pm != null:
					fx.material = pm
