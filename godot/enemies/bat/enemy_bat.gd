# Bat ("armc02"), docs/enemies/armc02.md (checklist 2026-11-02). States (+0xf3a4): 0 start, 1 hang, 2 wake, 3 fly, 4 death, 5 removed.
# Anims: 0 A_YABA_0 (hang), 1 A_YABA_1 (wake), 2 A_YABA_2 (fly). Think 0x822c85c0, Init 0x822c7fe0, boxes 0x822c9138, OnDeath 0x822c9378.
# Stage hooks (optional Callables): room_at(pos) -> int; the ceiling search uses `hit` (StageHit.ceil_ofs = 0x823c29c8).
class_name EnemyBat extends EnemyBase
const S_START := 0
const S_HANG := 1
const S_WAKE := 2
const S_FLY := 3
const S_DYING := 4
const S_GONE := 5
const PIVOT := Vector2(75, 58)   # every OPD frame's pivot = the exe position (+0x58): the sprite hangs below it, the art is canvas-origin
const WAKE_AHEAD := 200.0   # 0x821d7aa4; behind 32 (0x821bf808); y 0..160 (0x821be488), box test 0x8224eeb8 (inclusive) + same room id
const WAKE_BEHIND := 32.0
const WAKE_DOWN := 160.0
const BOX_HALF := 5.0       # vt+0x9c outside the fly state: a 10 x 10 region at part 0 + (-5..5, 5..15), flags 0x40000009

var room_at: Callable = Callable()
var max_speed := 0.0   # +0xf3d0 (re-rolled every hang frame)
var cur_speed := 0.0   # +0xf3cc (ramp to max at 10 x max px/s^2)
var dir := 1.0         # +0xf3d4
var drift := 0.5       # +0xf3b4
var amp := 1.0         # +0xf3d8
var rate := 0.05       # +0xf3dc
var phase := 0.0       # +0xf3a8
var loops := 0         # +0xf3b8: anim passes counted in the wake state
var fade_t := 0.0      # +0xf3c8
var alpha_b := 255     # body sprite alpha byte (vt+0x8c / vt+0x90)
var on_sound: Callable = Callable()   # tests: on_sound(id, pos)

func _ready() -> void:
	spr.animation_looped.connect(_on_loop)

func _snd(id: int) -> void:
	if on_sound.is_valid(): on_sound.call(id, position)
	else: SePlayer.play(id, position)

func _on_loop() -> void:   # a finished anim pass (+0x4a clear): the wake anim counts passes, the fly anim flaps SE_EN_BAT_WING 0x9e
	if state == S_WAKE:
		loops += 1
	elif state == S_FLY:
		_snd(0x9e)

func setup(dir_path: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	origin_shift = -PIVOT   # the position sits at the frame pivot (all 12 frames (75, 58)); mirrored about it (_pivot_x)
	super.setup(dir_path, enemy_json, p_target, is_hard)

func _pivot_x() -> float:
	return 0.0

func _tp() -> Vector2:   # +0x60: the target player's body middle
	return target.target_point() if target.has_method("target_point") else target.position

# Init 0x822c7fe0: search for the ceiling. Loop i = 0..99: the position goes up i px from where the previous round left it (so the total is
# i (i + 1) / 2: 0, 1, 3, 6, ...); the ceiling probe 0x823c29c8 at the new point returns > 0 inside a ceiling cell: position += that, done.
func _init_state() -> void:
	z_index = DrawOrder.FRONT   # Init 0x822c7fe0: vt+0xb0(5) on every part = render layer 5, in front of the players
	if hit != null:
		for i in 100:
			position.y -= i
			var r := hit.ceil_ofs(int(position.x), int(position.y), true)
			if r > 0:
				position.y += r
				break
	play(0, true)

func _in_wake_box() -> bool:   # 0x8224eeb8(-behind, 0, ahead, 160) with the sides swapped by the facing; part 0 = position
	if target == null:
		return false
	var p := _tp()
	var a := WAKE_BEHIND if facing > 0 else WAKE_AHEAD
	var c := WAKE_AHEAD if facing > 0 else WAKE_BEHIND
	if p.x < position.x - a or p.x > position.x + c or p.y < position.y or p.y > position.y + WAKE_DOWN:
		return false
	return not room_at.is_valid() or room_at.call(position) == room_at.call(p)

func _think(dt: float) -> void:
	match state:
		S_START:
			state = S_HANG
		S_HANG:
			max_speed = (rng.randi_range(1200, 1799) if hard else rng.randi_range(600, 1199)) * 0.1
			if _in_wake_box():
				play(1, true)
				state = S_WAKE
			else:
				play(0, true)
		S_WAKE:
			if loops > 1:
				play(2, true)
				state = S_FLY
				dir = -1.0 if _tp().x < position.x else 1.0
				loops = 0
			drift = 1.0 if hard else 0.5
			amp = (2.0 if hard else 1.0) + rng.randi_range(-30, 29) * 0.01
			rate = 0.1 if hard else 0.05
		S_FLY:
			var ty := _tp().y
			var dy := 0.0
			if ty >= position.y + 50.0:
				dy = drift
			elif not (position.y - 50.0 < ty):
				dy = -drift
			var wave := amp * sin(phase) * dt * 60.0
			cur_speed += max_speed * 10.0 * dt
			phase += rate * dt * 60.0
			position.y += wave + dy * dt * 60.0
			cur_speed = minf(cur_speed, max_speed)
			vel = Vector2(dir * cur_speed, 0.0)
			var away: bool = room_at.is_valid() and room_at.call(position) != room_at.call(spawn_pos)
			if away:   # left its spawn room: fades 255 - 240 t and is removed at 0; the clock only runs while it is out
				var a := 255.0 - fade_t * 240.0
				if a <= 0.0:
					alpha_b = 0
					state = S_GONE
				else:
					alpha_b = int(a)
				modulate.a = alpha_b / 255.0
				fade_t += dt
			if vel.x != 0.0:   # 0x82242960: face along the velocity
				facing = 1 if vel.x > 0.0 else -1
		S_DYING:
			_snd(0x9f)   # SE_EN_BAT_OUT at part 0
			vel = Vector2.ZERO
			state = S_GONE
		S_GONE:
			removed = true
			visible = false
			vel = Vector2.ZERO

# vt+0x9c 0x822c9138: nothing while the body alpha < 127.5; the fly state registers the OPD frame boxes (0x82245af8: one box = body + contact),
# every other state a 10 x 10 region under part 0 (flags 0x40000009).
func boxes() -> Array:
	if float(alpha_b) < 127.5:
		return []
	if state == S_FLY:
		return super.boxes()
	return [Rect2(position + Vector2(-BOX_HALF, BOX_HALF), Vector2(2.0 * BOX_HALF, 2.0 * BOX_HALF))]

func _on_hit_alive() -> void:   # vt+0x84 0x822c9360 sets +0xf3bc = 1; nothing in the class reads it
	pass

func _on_death() -> void:   # vt+0x88 0x822c9378: base OnDeath, then state 4 (Think plays the sound and removes it two updates later)
	state = S_DYING

func _reset() -> void:   # set.dat enemy, not respawned by a zone
	modulate.a = 1.0
	alpha_b = 255
	fade_t = 0.0
	loops = 0
	cur_speed = 0.0
	phase = 0.0
	position = spawn_pos
	state = S_START
	_first = true
