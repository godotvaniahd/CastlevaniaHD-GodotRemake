# Dracula form 1 Hellfire: the spawner (class vtable 0x821eb878, update 0x824c30f8, fire 0x824c2fa8) and the fan fireballs (vtable 0x821eb7e8, update 0x824c3610,
# room exit 0x824c4098, hit 0x824c4240 / 0x824c4070 / 0x824c41d0), docs/enemies/x1dr00.md "Shots". Read 2026-11-09 (Opus), built 2026-11-10.
# Rule 9: the fireball is BREAKABLE (bit 8 set at spawn; vt+0x7c / vt+0x30 send it to the burst state): hurt_rect() + take_player_hit(). The spawner is not hittable.
# Power: the base default from the owner (INFERRED = ATK). Units: the exe's per-update steps are scaled by dt x 60.
class_name DraculaHellfire extends Node2D

const ANIM_FLASH := 8
const ANIM_BALL := 6
const FIRE_T := 1.0
const FADE_RATE := 400.0 / 255.0
const FAN := 16.0
const SPEED0 := 10.0
const SPEED_STEP := 10.0
const SPEED_MAX := 240.0
const LIFE := 10.0
const FADE_AFTER := 1.5
const SE_FIRE := 0x162

var boss: Node = null
var base := Vector2.ZERO          # B
var kind := 0                     # +0x184: 2 facing right / 0 left
var count := 3
var atk := 0.0
var spawn_shot: Callable = Callable()
var room_at: Callable = Callable()
var state := 0
var timer := 0.0
var fired := false
var spr: AnimatedSprite2D = null

func _ready() -> void:
	z_index = DrawOrder.FRONT
	spr = StepSprite.new()
	spr.sprite_frames = DraculaFx.frames1()
	spr.material = DraculaFx.mat1()
	spr.centered = false
	spr.frame_changed.connect(_place)
	add_child(spr)
	var an := "a%03d" % ANIM_FLASH
	spr.sprite_frames.set_animation_loop(an, false)
	spr.play(an)
	_place()
	var d := 1.0 if kind == 2 else -1.0
	position = base + Vector2(16.0 * d, -32.0)

func _d() -> float:
	return 1.0 if kind == 2 else -1.0

func _place() -> void:
	if spr == null:
		return
	var o: Vector2 = spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame]
	SpriteFlip.place(spr, o, kind == 2)

func fire() -> void:   # 0x824c2fa8
	SePlayer.enemy_play(self, SE_FIRE, position)
	for i in count:
		var f := DraculaFireball.new()
		f.boss = boss
		f.start = base
		f.index = i
		f.count = count
		f.sgn = _d()
		f.atk = atk
		CharlotteBound.tag(f, CharlotteBound.caster_of(self), 1879)   # BS-C2: Hellfire (the fireballs, not the spawner)
		f.room_at = room_at
		f.spawn_shot = spawn_shot
		f.position = base
		if spawn_shot.is_valid():
			spawn_shot.call(f)
		elif get_parent() != null:
			get_parent().add_child(f)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if boss == null or not is_instance_valid(boss) or boss.get("removed") == true:
		queue_free()
		return
	match state:
		0:
			if not spr.is_playing():
				state = 1
		1:
			fire()
			timer = FIRE_T
			state = 2
		2:
			if spr.modulate.a > 64.0 / 255.0:
				spr.modulate.a = maxf(spr.modulate.a - FADE_RATE * dt, 64.0 / 255.0)
			else:
				spr.visible = false
			timer -= dt
			position = base + Vector2(16.0 * _d(), -32.0) * maxf(timer, 0.0)
			if timer <= 0.0:
				spr.visible = false
				queue_free()

# ---- fireball
class DraculaFireball extends Node2D:
	var boss: Node = null
	var start := Vector2.ZERO
	var index := 0
	var count := 3
	var sgn := 1.0
	var atk := 0.0
	## The fireball gains the fire element on load and retains its breakable target bit.
	var flags: int = 0x40000109
	var harmful := true
	var dead := false
	var spawn_shot: Callable = Callable()
	var room_at: Callable = Callable()
	var state := 0
	var dir := Vector2.ZERO
	var aim_y := 0.0
	var lane := 0.0
	var turned := false
	var speed := SPEED0
	var scl := 0.0
	var clock := 0.0
	var fade := 0.0
	var room0 := 0
	var vel := Vector2.ZERO
	var spr: AnimatedSprite2D = null
	var _trail_phase := -1

	func _ready() -> void:
		z_index = DrawOrder.FRONT
		spr = StepSprite.new()
		spr.sprite_frames = DraculaFx.frames1()
		spr.material = DraculaFx.mat1()
		spr.centered = false
		spr.frame_changed.connect(_place)
		add_child(spr)
		var an := "a%03d" % ANIM_BALL
		spr.sprite_frames.set_animation_loop(an, true)
		spr.play(an)
		_place()

	func _place() -> void:
		if spr != null:
			var o: Vector2 = spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame]
			SpriteFlip.place(spr, o, sgn > 0.0)

	func lane_of(i: int, n: int) -> float:   # the fan lane y_i (x1dr00.md)
		if n % 2 == 1:
			if i == 0:
				return 0.0
			return FAN * float(i + 1) / 2.0 if i % 2 == 1 else -FAN * float(i) / 2.0
		return -(FAN * float(i) / 2.0 + 8.0) if i % 2 == 0 else FAN * float(i - 1) / 2.0 + 8.0

	func hurt_rect() -> Rect2:
		var h := 5.0 * maxf(scl, 0.2)
		return Rect2(position - Vector2(h, h), Vector2(h, h) * 2.0)

	func hit_rects() -> Array:
		if dead or state >= 3:
			return []
		return [hurt_rect()]

	func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:   # 0x824c4240: a player attack pops it (no HP)
		if state < 3:
			state = 3
		return 0.0

	func on_player_hit() -> void:   # the hit flag of its own region (0x824c4070): burst
		if state < 3:
			state = 3

	func on_guarded() -> void:   # SH-G3 0x824c4070 / 0x824c4240: state 3
		on_player_hit()

	var is_solid := Callable()   # StageHit.point
	func _wall() -> bool:   # the base tile contact before the slot 0x824c4098; the wall effect (fire) shows once
		if ShotTileHit.touch(is_solid, position) != 0:
			ShotTileHit.once(self, position)
			return true
		return false

	func _room(p: Vector2) -> int:
		return int(room_at.call(p)) if room_at.is_valid() else 0

	func _physics_process(delta: float) -> void:
		var dt := minf(delta, Player.DT_MAX)
		var k := dt * 60.0
		if dead:
			return
		if boss == null or not is_instance_valid(boss) or boss.get("removed") == true:
			dead = true
			queue_free()
			return
		if state == 0:
			position = start
			room0 = _room(start)
			lane = lane_of(index, count)
			dir = Vector2(sgn, lane / 64.0)
			aim_y = start.y + lane
			speed = SPEED0
			state = 2
		if state == 2:
			if not turned and lane != 0.0 and ((lane < 0.0 and position.y < aim_y) or (lane > 0.0 and position.y > aim_y)):
				dir.y = 0.0
				turned = true
			vel = dir * speed
			position += vel * dt
			speed = minf(speed + SPEED_STEP * k, SPEED_MAX)
			scl = minf(scl + 0.1 * k, 1.0)
			spr.scale = Vector2.ONE * maxf(scl, 0.01)
			var ph := int(clock * 100.0)
			if ph % 2 == 0 and ph != _trail_phase:
				_trail_phase = ph
				_trail()
			clock += dt
			if clock > FADE_AFTER:
				fade += k
			spr.modulate.a = clampf((255.0 - fade) / 255.0, 0.0, 1.0)
			if 255.0 - fade < 0.0:
				dead = true
				queue_free()
				return
			if clock > LIFE:
				state = 3
			elif _wall() and room_at.is_valid() and _room(position + vel.normalized() * 20.0) != room0:
				state = 3
		if state == 3:
			_burst()
			dead = true
			queue_free()

	func _trail() -> void:   # blob trail at (x + 10 s scale, y), 0.1 s, 1 blob, drift backward
		var p := get_parent()
		if p == null:
			return
		var at := position + Vector2(10.0 * sgn * scl, 0.0)
		FxBlob.spawn(p, at, Vector2(randf_range(1.0, 3.0) * -sgn, 0.0), Vector2(randf_range(0.8, 0.95), randf_range(0.8, 0.95)), Color(1.0, 0.8, 127.0 / 255.0), 0.2)

	func _burst() -> void:
		var p := get_parent()
		if p == null:
			return
		var at := position + Vector2(10.0 * sgn * scl, 0.0)
		FxBurst.start(p, at, 10.0, 0.1, 7, func(q: Vector2) -> void:
			var f := FxSprite.spark(p, 0, q)
			if f != null:
				f.vel = Vector2(0.0, -randf_range(1.0, 5.0))
				f.accel = Vector2(0.0, -randf_range(100.0, 400.0)))
		var n := int(4.0 * scl) + 1
		FxBurst.start(p, position + Vector2(0.0, 8.0), 3.0, 0.3, n, func(q: Vector2) -> void:
			FxBlob.spawn(p, q, Vector2(0.0, -randf_range(0.5, 2.0)), Vector2.ONE * randf_range(0.85, 0.95), Color(1.0, 0.8, 127.0 / 255.0), 0.4, 127.0))
