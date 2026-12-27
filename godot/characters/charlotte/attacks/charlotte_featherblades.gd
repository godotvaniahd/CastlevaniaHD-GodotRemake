## Charlotte's Featherblades (learningset local 14, global 1875), CHARLOTTE.md 3c: the exe's Harpy soul class. CONFIRMED from the exe (Ghidra 2026-10-29):
## - factory case 14 (0x824898e0): cast point + (20 dir, -5); 0x824d6c10 makes n = 1 / 2 / 3 blades for type < 4 / < 8 / else (player owner), heading (dir, 0);
## - blade 0x824d6d88 (vtable 0x821ec2e8; sprite data/opd/enemy/harpy/p_harpy.opd anim 8, 0x824d6ea0; damage (0, 0x20) = soulset row 32 Harpy, 9 / 54, re-hit 1 f:
##   the numbers of learningset row 14); update 0x824d70c8:
##   state 0: speed 300 (0x821d9470), heading turned by blade index i of n: n odd: i = 0 straight (cue 0x3e), odd i -pi/6 / (n - 1) x (i / 2 + 1), even i
##   +pi/6 / (n - 1) x (i / 2); n even: even i -15 deg, odd i +15 deg (0x821dfbbc); the sprite turned to the heading;
##   state 1: hidden 0.1 s (0x821037d8), not moving; state 2: v = heading x 300, scale += 0.1 per frame up to 1; after 1 s in state 2 the hit goes off and the
##   alpha drops by int(960 dt) per frame (0x821038a0) -> removed at 255;
## - a tile contact in state 2 (vt+0x6c 0x824d7750, contact kinds 1 / 8 excluded) or the first enemy hit (vt+0x84 0x824d77e0) starts that fade with the hit off.
## Art turn (read 2026-11-19): the part is never mirrored; at the launch its angle (vt+0x64) is set once to -(a) - pi with a = acos(heading.x) signed by heading.y (0x825c0368):
## Godot rotation = a + pi (a right-going blade is the left-pointing art turned half round). FB-D1 (2026-11-21): the frame is placed by its pivot (8, 8), rotation about the pivot.
class_name CharlotteFeatherblades extends CharlotteSpellObj

const SPR := "res://assets/enemies/harpy"
const ANIM := 8
const OFFSET := Vector2(20.0, -5.0)
const SPEED := 300.0              # 0x821d9470
const PROBE := 10.0               # tile probe +0x34 = heading x 10 (0x824d70c8)
const WAIT := 0.1                 # 0x821037d8
const LIFE := 1.0
const FADE_RATE := 960.0          # 0x821038a0
const SPREAD := PI / 6.0          # 0x821d7a9c
const PAIR := 0.2618              # 0x821dfbbc
const BOX := Vector2(10, 10)
const SE := 0x3e

static func count_for(type: int) -> int:
	if type <= 3:
		return 1
	return 2 if type < 8 else 3

## Heading angle of blade i of n around the base angle (0x824d70c8 state 0).
static func angle_of(base: float, i: int, n: int) -> float:
	if n % 2 == 1:
		if i == 0:
			return base
		var step := SPREAD / float(n - 1)
		return base - step * float(i / 2 + 1) if i % 2 == 1 else base + step * float(i / 2)
	return wrapf(base - PAIR, -PI, PI) if i % 2 == 0 else wrapf(base + PAIR, -PI, PI)

var heading := Vector2.RIGHT
var state := 0
var t := 0.0
var scale_v := 0.0
var fade := 0.0
var fading := false
var part: Dictionary = {}
var is_solid := Callable()

static func make_cast(facing: int, dmg: float, cast_point: Vector2, type: int, who: Node = null) -> Array:
	var d := -1 if facing < 0 else 1
	var n := count_for(type)
	var base := Vector2(d, 0.0).angle()
	var out := []
	for i in n:
		var b := CharlotteFeatherblades.new()
		b.dir = d
		b.power = dmg
		b.position = cast_point + Vector2(OFFSET.x * d, OFFSET.y)
		var a := angle_of(base, i, n)
		b.heading = Vector2(cos(a), sin(a))
		b.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
		out.append(b)
		if i == 0 and n % 2 == 1:
			Player.attack_se(who, SE, b.position) if who != null else SePlayer.play(SE, b.position)
	return out

func _ready() -> void:
	part = make_part(SPR, ANIM)
	part.spr.centered = false   # FB-D1: the OPD frame placed by its pivot (0x823d34e0), turned about the pivot
	part.spr.visible = false
	part.spr.rotation = heading.angle() + PI   # 0x824d70c8 state 0: part vt+0x64(-(a) - pi), a = signed acos of the heading (= atan2): never mirrored, turned only
	part.spr.scale = Vector2.ZERO

func _show(p: Dictionary, tt: float) -> void:
	super._show(p, tt)
	if p.cur >= 0 and p.cur < p.frames.size():
		var fr = p.frames[p.cur]
		p.spr.offset = Vector2(float(fr.ox) - float(fr.get("px", 0)), float(fr.oy) - float(fr.get("py", 0)))

func hit_rects() -> Array:
	if dead or state != 2 or fading:
		return []
	return [Rect2(position - BOX * 0.5, BOX)]   # FB-B1: the frame box as is, never scaled

func on_hit(_e: Node2D) -> void:
	fading = true   # 0x824d77e0

func step(dt: float) -> void:
	match state:
		0:
			state = 1
		1:
			t += dt
			if t >= WAIT:
				t = 0.0
				state = 2
				part.spr.visible = true
		2:
			scale_v = minf(scale_v + 0.1, 1.0)
			part.spr.scale = Vector2(scale_v, scale_v)
			tick_part(part, dt)
			if fading:
				fade += int(dt * FADE_RATE)
				part.spr.modulate.a = maxf(255.0 - fade, 0.0) / 255.0
				if fade >= 255.0:
					dead = true
					return
			if t > LIFE:
				fading = true
			t += dt
			position += heading * SPEED * dt
			var tip := position + heading * PROBE
			var tile := 0 if fading else ShotTileHit.touch(is_solid, tip)
			if tile != 0:
				ShotTileHit.once(self, tip)
			if tile != 0 and tile != 1 and tile != 8:   # the class's own filter
				fading = true   # 0x824d7750
