## Charlotte's Acidic Bubbles (learningset local 5, global 1866), CHARLOTTE.md 3b. CONFIRMED from the exe (Ghidra 2026-10-29):
## - wrapper 0x8248c6d8: emitter 0x824ab048 (vtable 0x821eac58) with heading (dir, 0), offset (30 x dir, -5), spread 0.2618 rad (15 deg, 0x821dfbbc), bubble life 1.5 s
##   (0x821c67c8), bubble scale 0.2 -> 0.5 (0x82103d38 / 0x82103838 via vt+0x90 0x824aaf50); every frame it sits on the caster's body centre (0x82448730) + the offset;
## - count by type (0x824ab1d8): 6 / 7 / 7 / 8 / 8 / 10 / 10 / 12 / 12 for a player owner; a bubble each time its timer passes 0.5 / count s (0x824ab270), the emitter
##   ends when it made them all (0x824ab540, cue 0x16a at the start);
## - bubble 0x824ab5f8 (vtable 0x821ead10, sprite data/opd/skill/mg/p_mg0e.opd: part 0 anim 0 "bubble", part 1 anim 1 "high", 0x824ab7b8; damage (8, 5) = its row,
##   re-hit o28 = 1 f), update 0x824ab8b8: start: speed 60 + rand(-5, 5) px/s (0x821c3000), heading y += sin(rand(-15, 15) deg), wobble sign +-1 (coin flip), alpha 0x99,
##   random part rotation; flight, per frame: w = rand(-0.05, 0.05), heading y += 0.1 x sign x cos(8 (t + w)) + w, velocity = heading x speed, scale = min(0.2 + 0.5 t, 0.5);
##   ends after 1.5 s or on its first hit (vt+0x6c 0x824ac1a0 / vt+0x84 0x824ac178): cue 0x16b, part 0 plays anim 2 "spark", part 1 hidden, stops, removed after the anim;
## - hit region (0x824abe58) only in flight: square, half size 20 x scale (0x820f8cdc), centred on the bubble.
##   A tile contact (vt+0x6c 0x824ac1a0, the base tile check 0x82482ac0) pops it too, except contact kinds 1 and 8.
## INFERRED: contact kinds 1 / 8 (not decoded; every tile contact pops it here).
class_name CharlotteAcidBubbles extends CharlotteSpellObj

const SPR := "res://assets/fx/skill/mg/mg0e"
const OFFSET := Vector2(30.0, -5.0)
const SPREAD := 0.2618                       # 0x821dfbbc
const LIFE := 1.5                            # 0x821c67c8
const SCALE0 := 0.2
const SCALE1 := 0.5
const GROW := 0.5                            # 0x82103838
const EMIT_TIME := 0.5                       # 0x82103838 / count
const SPEED := 60.0                          # 0x821c3000
const HALF := 20.0                           # 0x820f8cdc
const SE_EMIT := 0x16a
const SE_POP := 0x16b

static func count_for(type: int) -> int:     # 0x824ab1d8
	if type == 0:
		return 6
	if type < 3:
		return 7
	if type < 5:
		return 8
	return 10 if type < 7 else 12

## Emitter state.
var emitter := false
var count := 6
var made := 0
var timer := 0.0
var follow: Callable = Callable()
var on_shot: Callable = Callable()
## Bubble state.
var heading := Vector2.RIGHT
var speed := SPEED
var sign_w := 1.0
var state := 0                               # 0 start, 1 fly, 2 pop
var t := 0.0
var scale_v := SCALE0
var vel := Vector2.ZERO
var part0: Dictionary = {}
var part1: Dictionary = {}
var is_solid := Callable()                   # tile test, set by CharacterSpells._add_shot
var tile_type := Callable()                  # AB-K1: the tile type at a pixel (0 = none), set by CharacterSpells._add_shot
var spread := SPREAD                         # emitter +0x180 (Glasya Labolas 0.2)
var scale0 := SCALE0                         # vt+0x90 scale range (Glasya Labolas 0.1 / 0.6)
var scale1 := SCALE1

static func make_emitter(facing: int, dmg: float, cast_point: Vector2, type: int, follow_cb: Callable, shot_cb: Callable, who: Node = null) -> CharlotteAcidBubbles:
	var e := CharlotteAcidBubbles.new()
	e.emitter = true
	e.harmful = false
	e.dir = -1 if facing < 0 else 1
	e.power = dmg
	e.count = count_for(type)
	e.follow = follow_cb
	e.on_shot = shot_cb
	e.position = cast_point + Vector2(OFFSET.x * e.dir, OFFSET.y)
	Player.attack_se(who, SE_EMIT, e.position) if who != null else SePlayer.play(SE_EMIT, e.position)
	return e

func _ready() -> void:
	if emitter:
		return
	z_index = DrawOrder.ENEMY_BACK   # load 0x824ab7b8: every part at depth 1.1 on layer 3, never changed: behind all characters
	part0 = make_part(SPR, 0)
	part1 = make_part(SPR, 1)
	for p in [part0, part1]:
		p.spr.modulate.a = 0x99 / 255.0
		p.spr.scale = Vector2(scale_v, scale_v)
	part0.spr.rotation = deg_to_rad(randi() % 360)

func _bubble() -> void:
	var b := CharlotteAcidBubbles.new()
	b.dir = dir
	b.power = power
	b.position = position
	b.speed = SPEED + randf_range(-5.0, 5.0)
	b.heading = Vector2(dir, sin(randf_range(-spread, spread)))
	b.sign_w = -1.0 if randi() % 2 == 0 else 1.0
	b.vel = b.heading * b.speed
	b.state = 1
	if on_shot.is_valid():
		on_shot.call(b)
	made += 1

func hit_rects() -> Array:
	if emitter or state != 1 or dead:
		return []
	var h := HALF * scale_v
	return [Rect2(position - Vector2(h, h), Vector2(h, h) * 2.0)]

func on_hit(_e: Node2D) -> void:
	_pop()

func _pop() -> void:
	if state != 1:
		return
	state = 2
	vel = Vector2.ZERO
	Player.attack_se(self, SE_POP, position)
	part0.spr.queue_free()
	part0 = make_part(SPR, 2, false)
	part0.spr.scale = Vector2(scale_v, scale_v)
	part1.spr.visible = false

func step(dt: float) -> void:
	if emitter:
		if follow.is_valid():
			position = follow.call() + Vector2(OFFSET.x * dir, OFFSET.y)
		timer += dt
		if timer >= EMIT_TIME / count:
			timer -= EMIT_TIME / count
			_bubble()
		if made >= count:
			dead = true
		return
	match state:
		1:
			var w := randf_range(-0.05, 0.05)
			heading.y += 0.1 * sign_w * cos(8.0 * (t + w)) + w
			vel = heading * speed
			scale_v = minf(t * GROW + scale0, scale1)
			for p in [part0, part1]:
				p.spr.scale = Vector2(scale_v, scale_v)
				tick_part(p, dt)
			position += vel * dt
			t += dt
			if _tile_pops():
				_pop()   # vt+0x6c 0x824ac1a0
			elif t > LIFE:
				_pop()
		2:
			tick_part(part0, dt)
			if part0.t >= 13.0:   # anim 2: 2+2+2+3+2+3 ticks
				dead = true

## AB-K1: a flying bubble passes jump-through floor cells (type 1) and type-8 cells; every other tile pops it.
func _tile_pops() -> bool:
	var tip := position + vel.normalized() * 5.0   # tile probe +0x34 = unit(v) x 5 (0x824abb54)
	if tile_type.is_valid():
		var ty: int = tile_type.call(tip)
		return ty != 0 and ty != 1 and ty != 8
	return ShotTileHit.touch(is_solid, tip, false) != 0
