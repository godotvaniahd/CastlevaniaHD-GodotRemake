# Dracula form 2 RAY drop (ctor 0x824c25f0, vtable 0x821eb750, update 0x824c2868; docs/enemies/x1dr01.md "Shots"): three per latch at P + (0 / +64 / -64, 70), SE_BS_DRA_RAY once per
# latch. State 0: anim 14 loop, speed 200 + 200 dt, falls straight down; a solid tile at (x, y + 14) -> v = 0, anim 15 (burst), alpha -= 32 per update, removed at the anim end.
# Region = the frame boxes. Flags 0x4000 (poison) on top of the base enemy flags. Rule 9: NOT breakable (no bit 8). Puffs: five slots with timers rand(0.05, 0.2), the object's own
# sprite (anim 16) at radius rand(8, 16), acceleration (0, -100) from rest, scale rand(0.4, 0.6), life 0.7 s with fade (PS3-x1dr01-1, CONFIRMED).
class_name DraculaRay extends Node2D

const ANIM_FALL := 14
const ANIM_BURST := 15
const ANIM_PUFF := 16   # 0x824c2868 writes the effect +0x66 = 0x10 (PS3-x1dr01-1)
const PUFF_ACCEL_Y := -100.0
const PUFF_LIFE := 0.7

var boss: Node = null
var atk := 0.0
var flags := 0x40004002
var harmful := true
var dead := false
var state := 0
var speed := 200.0
var is_solid: Callable = Callable()
var spr: AnimatedSprite2D = null
var slots := [0.1, 0.1, 0.1, 0.1, 0.1]

func _ready() -> void:
	z_index = DrawOrder.FRONT
	spr = StepSprite.new()
	spr.sprite_frames = DraculaFx.frames2()
	spr.material = DraculaFx.mat2()
	spr.centered = false
	spr.frame_changed.connect(_place)
	add_child(spr)
	_play(ANIM_FALL, true)
	for i in 5:
		slots[i] = randf_range(0.05, 0.2)

func _play(n: int, loop: bool) -> void:
	var an := "a%03d" % n
	if spr.sprite_frames.has_animation(an):
		spr.sprite_frames.set_animation_loop(an, loop)
		spr.play(an)
		_place()

func _place() -> void:
	if spr != null and spr.sprite_frames.has_animation(spr.animation):
		var o: Vector2 = spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame]
		SpriteFlip.place(spr, o, false)

func hit_rects() -> Array:
	var out := []
	if dead or spr == null or not spr.sprite_frames.has_animation(spr.animation):
		return out
	for b in HitCheck.frame_boxes(spr.sprite_frames, spr.animation, spr.frame):
		out.append(SpriteFlip.box(b, position, false))
	if out.is_empty() and state < 3:
		out.append(Rect2(position - Vector2(6, 6), Vector2(12, 12)))
	return out

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	if dead:
		return
	if boss == null or not is_instance_valid(boss) or boss.get("removed") == true:
		dead = true
		queue_free()
		return
	if state < 3:
		speed += 200.0 * dt
		position.y += speed * dt
		_puffs(dt)
		if is_solid.is_valid() and bool(is_solid.call(position + Vector2(0, 14))):
			state = 3
			_play(ANIM_BURST, false)
	else:
		spr.modulate.a = maxf(spr.modulate.a - 32.0 / 255.0 * dt * 60.0, 0.0)
		if not spr.is_playing():
			dead = true
			queue_free()

func _puffs(dt: float) -> void:
	var p := get_parent()
	for i in 5:
		slots[i] -= dt
		if slots[i] <= 0.0:
			slots[i] = randf_range(0.05, 0.2)
			if p != null:
				var a := randf_range(-PI, PI)
				var r := randf_range(8.0, 16.0)
				var f := FxSprite.spawn_from(p, DraculaFx.frames2(), DraculaFx.mat2(), ANIM_PUFF, position + Vector2(cos(a), sin(a)) * r)
				if f != null:
					f.accel = Vector2(0.0, PUFF_ACCEL_Y)   # vt+0x20 = (the drop's vx = 0, -100): starts at rest
					f.life = PUFF_LIFE   # 0x822338e0(0.7, mode 1): life 0.7 s, alpha 1 -> 0
					f.fade_out = true
					f.scale = Vector2.ONE * randf_range(0.4, 0.6)   # vt+0x28
