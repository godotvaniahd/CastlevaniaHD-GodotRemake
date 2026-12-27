## Charlotte's Poison Spores (learningset local 15, global 1876), CHARLOTTE.md 3c. CONFIRMED from the exe (Ghidra 2026-10-29):
## - wrapper 0x8248ca80: burst object 0x824dac28 (vtable 0x821ec570, sprite `matan0` = the Matango enemy) at cast point + (30 x dir, -5); its update 0x824dad38 makes
##   n = 4 / 6 / 8 spores (type < 4 / < 8 / else) with flag 0 and n more with flag 1, cue 0x50, then ends;
## - spore 0x824daea8 (vtable 0x821ec600; setup 0x824dafe8: four static parts = matan0 frames 44..47, one anim part = anim 10 "Eq"; damage (8, 0xf) = its row),
##   update 0x824db270: start: fade rate r = rand(100, 200) x 0.1, velocity = (15 x 2 x (kx + 0.5 dir), 90 x ky) with, for flag 0, kx = 0.7 x (1, -1, 2, -2, ..) by
##   index and ky = 0.6 + rand(0, 50) x 0.01, for flag 1 kx = rand(-20, 20) x 0.1 and ky = 0.5 + rand(0, 50) x 0.01; per frame: vy -= 75 x dt (0x821dfe34),
##   |vx| > 500 is braked by 500 / s, a wall / floor probe 5 px ahead pushes the velocity back by 8 x the overlap (clamped +-5); scale = min(3 t, 1); flag 0 shows one
##   random of the four frames every 5 frames, flag 1 the anim; after 0.6 s (0x821c5144) the fade grows by r x 60 x dt, alpha = 255 - fade, removed at 0;
## - hit region 0x824dbe90: flag 0 spores only, while fade < 178.5 (0x821d948c): square 10 x 10 centred (+-5, 0x821f8a10); flag 1 spores are smoke (no box);
##   after its first enemy hit (vt+0x84 0x824dc360) a spore's hit is off (+0xc0 = 0) but it keeps drifting.
## INFERRED: the overlap depth of the wall probe (0x823c2720 / 0x823c2d80 not traced: taken as the full 5 px when the probe point is solid), rand ranges inclusive of the low end only.
class_name CharlottePoisonSpores extends CharlotteSpellObj

const SPR := "res://assets/enemies/matan0"
const OFFSET := Vector2(30.0, -5.0)
const FRAMES := [44, 45, 46, 47]
const SMOKE_ANIM := 10
const RISE := -75.0                  # 0x821dfe34 (added to vy per second)
const FADE_AFTER := 0.6              # 0x821c5144
const HARM_FADE := 178.5             # 0x821d948c
const HALF := 5.0                    # 0x821f8a10
const PUSH := 8.0                    # 0x821c0328
const SE_BURST := 0x50

static func count_for(type: int) -> int:   # 0x824dad38
	if type < 4:
		return 4
	return 6 if type < 8 else 8

var smoke := false
var stage_hit: StageHit = null   # PS-P1: the stage probes (set by CharacterSpells._add_shot)
var vel := Vector2.ZERO
var t := 0.0
var fade := 0.0
var rate := 10.0
var flick := 0
var frames: Array = []
var anim_part: Dictionary = {}
var is_solid := Callable()           # tile test, set by CharacterSpells._add_shot

static func make_burst(facing: int, dmg: float, cast_point: Vector2, type: int, cls: GDScript = null, who: Node = null) -> Array:   # cls: subclass (Moldy Corpse: EnemyMoldSpore)
	var d := -1 if facing < 0 else 1
	var at := cast_point + Vector2(OFFSET.x * d, OFFSET.y)
	var n := count_for(type)
	var out := []
	for flag in 2:
		for i in n:
			var s: CharlottePoisonSpores = cls.new() if cls != null else CharlottePoisonSpores.new()
			s.dir = d
			s.power = dmg
			s.position = at
			s.smoke = flag == 1
			s.harmful = flag == 0
			var kx: float
			var ky: float
			if flag == 0:
				kx = 0.7 * (float(i / 2 + 1) if i % 2 == 0 else float(-(i / 2) - 1))
				ky = 0.6 + randi_range(0, 49) * 0.01
			else:
				kx = randi_range(-20, 19) * 0.1
				ky = 0.5 + randi_range(0, 49) * 0.01
			kx += 0.5 * d
			s.vel = Vector2(15.0 * 2.0 * kx, 90.0 * ky)
			s.rate = randi_range(100, 199) * 0.1
			s.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
			out.append(s)
	Player.attack_se(who, SE_BURST, at) if who != null else SePlayer.play(SE_BURST, at)
	return out

func _ready() -> void:
	if smoke:
		anim_part = make_part(SPR, SMOKE_ANIM)
		anim_part.spr.scale = Vector2.ZERO
		anim_part.spr.modulate.a = 0x99 / 255.0
		return
	for f in FRAMES:
		var p := make_part(SPR, 0)
		p.steps = [{"frame": f, "dur": 1}]
		p.cur = -1
		_show(p, 0.0)
		p.spr.visible = false
		p.spr.scale = Vector2.ZERO
		p.spr.modulate.a = 0x99 / 255.0
		frames.append(p)

func hit_rects() -> Array:
	if smoke or dead or not harmful or fade >= HARM_FADE:
		return []
	return [Rect2(position - Vector2(HALF, HALF), Vector2(HALF, HALF) * 2.0)]

func on_hit(_e: Node2D) -> void:
	harmful = false   # 0x824dc360

func step(dt: float) -> void:
	if not smoke and flick % 5 == 0:
		var k := randi() % 4
		for i in frames.size():
			frames[i].spr.visible = i == k
	flick += 1
	var sc := minf(t * 3.0, 1.0)
	for p in (frames if not smoke else [anim_part]):
		p.spr.scale = Vector2(sc, sc)
	if smoke:
		tick_part(anim_part, dt)
	var ax := 0.0
	if vel.x > 500.0:
		ax = -500.0 * dt
	elif vel.x < -500.0:
		ax = 500.0 * dt
	var push := Vector2.ZERO
	if is_solid.is_valid() and vel.length() > 0.0:
		var ahead := vel.normalized() * 5.0
		push.x = -signf(ahead.x) * overlap_x(ahead.x)
		push.y = -signf(ahead.y) * overlap_y(ahead.y)
	vel.x += ax + PUSH * push.x
	vel.y += RISE * dt + PUSH * push.y
	if t > FADE_AFTER:
		fade += rate * dt * 60.0
	var a := 255.0 - fade
	if a <= 0.0:
		dead = true
		return
	for p in (frames if not smoke else [anim_part]):
		p.spr.modulate.a = a / 255.0   # colour (ff ff ff, 255 - fade) every frame; the 0x99 of the start state lasts one frame
	position += vel * dt
	t += dt

## PS-P1: the overlap is the stage probe return (0x823c2720 / 0x823c2d80), clamped to 5, not a fixed 5 px. Without a stage probe: 5 when the probe point is solid.
func overlap_x(ax: float) -> float:
	var q := position + Vector2(ax, 0.0)
	if stage_hit == null:
		return 5.0 if is_solid.is_valid() and is_solid.call(q) else 0.0
	if ax > 0.0:
		var r := stage_hit.edge_r(int(floor(q.x)), int(floor(q.y)), true)
		return minf(-float(r), 5.0) if r < 0 else 0.0
	if ax < 0.0:
		return minf(float(stage_hit.edge_l(int(floor(q.x)), int(floor(q.y)), true)), 5.0)
	return 0.0

func overlap_y(ay: float) -> float:
	var q := position + Vector2(0.0, ay)
	if stage_hit == null:
		return 5.0 if is_solid.is_valid() and is_solid.call(q) else 0.0
	if ay > 0.0:
		var r := stage_hit.floor_ofs(int(floor(q.x)), int(floor(q.y)), false, true)
		return minf(-float(r), 5.0) if r < 0 else 0.0
	if ay < 0.0:
		return minf(float(stage_hit.ceil_ofs(int(floor(q.x)), int(floor(q.y)), true)), 5.0)
	return 0.0
