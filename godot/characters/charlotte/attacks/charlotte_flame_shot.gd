## Charlotte's Flame Shot (learningset local 11, global 1872), CHARLOTTE.md 3c: the exe's Fire Demon soul class. CONFIRMED from the exe (Ghidra 2026-10-29):
## - wrappers 0x8248cc58 -> 0x8248c068: object 0x824ca6a0 (vtable 0x821ebda0) at cast point + (22 dir, 8) + (17 dir, -14) = + (39 dir, -6), heading (dir, 0);
##   damage (0, 0x27) = soulset row 39 Fire Demon (16 / 96, re-hit 15 f: the same numbers as learningset row 11);
## - sprite data/opd/skill/ub/p_ub09.opd, part 0 anim 0 and part 1 anim 1 (0x824caa10), turned to the heading (0x824caa68);
## - fly 0x824cb050: cue 0x39 at launch; scale 0 -> 1 in 0.3 s (0x821c1240, 0x821df7c8); v += heading x 600 x dt (0x821f92b0), |v| capped at 400 (0x821eb7e0);
##   two flame trails every 0.07 s (0x821be5a4; FS-T1 built 2026-11-19, flame-shot.md "Exe read 2026-11-19": a grey smoke puff 0x824cb830 and a fire spark 0x824cbaa0);
## - hit region 0x824cadb0 in flight: square, half 15 x scale (0x821c4528), centred;
## - a tile, guard or enemy hurt-box contact (vt+0x6c 0x824cace8, +0x7c / +0x80 0x824cad10) ends it: hit off, sprites hidden, stopped, burst effects, cue 0xab, removed after 1 s.
## Art turn CONFIRMED 2026-11-19 (start 0x824caa68): no mirror; both parts get angle atan2(heading.x, heading.y) = Godot rotation heading.angle() - pi/2; part 0 additive with alpha 0xDD.
## Built 2026-11-21 from the exe read (flame-shot.md "Exe read 2026-11-21"): FS-B1 start ring 0x824cbd48 (`StartRing`), FS-G1 heat lens 0x821eb500 (`lens`, optcam, layer 3),
## FS-E1 end bursts 0x824cbed8 / 0x824cc010 (smoke + sparks). INFERRED: the frames placed by their pivot, a 10 s cull (no timer in the code).
class_name CharlotteFlameShot extends CharlotteSpellObj

const SPR := "res://assets/fx/skill/ub/ub09"
const OFFSET := Vector2(39.0, -6.0)
const GROW_T := 0.3                 # 0x821c1240
const ACC := 600.0                  # 0x821f92b0
const VMAX := 400.0                 # 0x821eb7e0
const HALF := 15.0                  # 0x821c4528
const PROBE := 10.0                 # tile probe +0x34 = heading x 10 (0x824cacc0)
const END_T := 1.0
const CULL := 60.0   # DS-C1: the shared 60 s shot age
const SE_LAUNCH := 0x39
const SE_END := 0xab
const TRAIL_GAP := 0.07            # 0x821be5a4
const SMOKE_LIFE := 0.3            # 0x821c1240
const SMOKE_ROW := 161             # 0xa1
const SPARK_ROW := 171             # 0xab
const SMOKE_ANIM := 33             # ani_smoke02

var heading := Vector2.RIGHT
var vel := Vector2.ZERO
var scale_v := 0.0
var t := 0.0
var ended := false
var parts: Array = []
var is_solid := Callable()
var trail_t := 0.0
var trails_made := 0               # FS-T1 (tests)
var lens: AnimatedSprite2D = null  # FS-G1: optcam copy of part 0
var lens_mat: ShaderMaterial = null
var lens_t := 0.0                  # +0x190, wraps at 0.5 s
const LENS_K := 5.6667             # 0x821e0098
const LENS_Z := -16                # layer 3, behind the players (ENEMY_FIRE - 1)

static func make(facing: int, dmg: float, cast_point: Vector2) -> CharlotteFlameShot:
	var f := CharlotteFlameShot.new()
	f.dir = -1 if facing < 0 else 1
	f.power = dmg
	f.heading = Vector2(f.dir, 0.0)
	f.position = cast_point + Vector2(OFFSET.x * f.dir, OFFSET.y)
	f.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
	return f

func _ready() -> void:
	for a in 2:
		var p := make_part(SPR, a)
		p.spr.rotation = heading.angle() - PI / 2.0   # start 0x824caa68: both parts vt+0x64(atan2(hx, hy)) (0x825c0408 = atan2(f1, f2)), never mirrored
		if a == 0:   # part 0: additive (vt+0xb8(1)), colour 0xFFFFFFDD (vt+0x8c); part 1 normal
			p.spr.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
			p.spr.modulate.a = float(0xdd) / 255.0
		p.spr.scale = Vector2.ZERO
		parts.append(p)
	_build_lens()
	if get_parent() != null:
		StartRing.spawn(get_parent(), position, z_index + 1)
	Player.attack_se(self, SE_LAUNCH, position)

## FS-G1: the 0x4c-byte glow object 0x821eb500 around part 0's sprite: optcam, amount 1, power 0.2 at the launch, normal blend, anim 0, scale 0 at the start.
func _build_lens() -> void:
	var sf := OpdLoader.load_object(SPR, true)
	lens = StepSprite.new()
	lens.sprite_frames = sf
	lens.centered = false
	lens.rotation = heading.angle() - PI / 2.0
	lens.scale = Vector2.ZERO
	lens_mat = Optcam.material(OpdLoader.make_material(SPR), 1.0, 0.2, OpdLoader.BLEND_NORMAL)
	lens.material = lens_mat
	lens.z_as_relative = false
	lens.z_index = LENS_Z
	add_child(lens)
	sf.set_animation_loop("a000", true)
	lens.frame_changed.connect(_lens_place)
	lens.play("a000")
	_lens_place()

func _lens_place() -> void:
	if lens != null and lens.sprite_frames != null:
		lens.offset = lens.sprite_frames.get_meta("offsets")[lens.animation][lens.frame]

func _process(_dt: float) -> void:
	Optcam.update_quad(lens, lens_mat)

func _show(p: Dictionary, tt: float) -> void:
	super._show(p, tt)
	if p.cur >= 0 and p.cur < p.frames.size():
		var fr = p.frames[p.cur]
		p.spr.offset = Vector2(fr.ox - fr.get("px", 0), fr.oy - fr.get("py", 0))   # pivot on the object (INFERRED)

func hit_rects() -> Array:
	if dead or ended:
		return []
	var h := HALF * scale_v
	return [Rect2(position - Vector2(h, h), Vector2(h, h) * 2.0)]

func on_hit(_e: Node2D) -> void:
	_end()

func _end() -> void:
	if ended:
		return
	ended = true
	harmful = false
	vel = Vector2.ZERO
	t = 0.0
	for p in parts:
		p.spr.visible = false
	if lens != null:
		lens.queue_free()
		lens = null
	Player.attack_se(self, SE_END, position)
	end_bursts(get_parent(), position)

## FS-E1: two burst emitters 0x824cbed8 (5 grey smoke puffs in a disc of radius 15) and 0x824cc010 (5 additive fire sparks, radius 10), 0.3 s each, layer 5.
## Each object moves at (sin a, -cos a) x frand(30, 70) px/s, a = frand(-45, 45) deg, turned by a.
static func end_bursts(par: Node, at: Vector2) -> void:
	if par == null:
		return
	FxBurst.start(par, at, 15.0, 0.3, 5, func(p: Vector2) -> void:   # 0x824cc150: smoke 0x8222dd18, colour 0xCCCCCCFF, life 0.5 s
		var f := AttackFx.fx_sprite(par, 0x21, p, true)
		if f == null:
			return
		var sc := randf_range(1.6, 2.0)
		f.life = 0.5
		f.scale = Vector2.ONE * sc
		f.grow = 0.2 * sc / 0.5   # sc -> 1.2 sc
		f.modulate = Color(0.8, 0.8, 0.8, 1.0)
		_fly(f)
		f.z_index = DrawOrder.FRONT)
	FxBurst.start(par, at, 10.0, 0.3, 5, func(p: Vector2) -> void:   # 0x824cc308: fire spark 0x8222d4d0, row 0xab, additive, alpha 0x80
		var f := AttackFx.fx_sprite_from(par, Trail.frames(), Trail.spark_mat(), randi() % 3, p)
		if f == null:
			return
		f.scale = Vector2.ONE * randf_range(1.6, 2.0)
		f.modulate = Color(1, 1, 1, 128.0 / 255.0)
		_fly(f)
		f.z_index = DrawOrder.FRONT)

static func _fly(f: FxSprite) -> void:
	var a := randf_range(-PI / 4.0, PI / 4.0)
	f.vel = Vector2(sin(a), -cos(a)) * randf_range(30.0, 70.0)
	f.rotation = a

## FS-B1: the start ring 0x824cbd48 (class 0x8224ff80, ring path): a flat ellipse (x 0.3, y 1.0), radius 1 + 166.667 t, inner radius f x radius, outer edge yellow with
## alpha 1 - f, inner edge red alpha 0, f = 1 - t / 0.06 (t < 0.06) else t / 0.54, removed at 0.6 s, normal blend, layer 5.
class StartRing extends Node2D:
	var tt := 0.0
	static func spawn(parent: Node, at: Vector2, z: int) -> StartRing:
		var s := StartRing.new()
		s.position = at
		s.z_index = z
		parent.add_child(s)
		return s
	static func f_at(t: float) -> float:
		return clampf(1.0 - t / 0.06 if t < 0.06 else t / 0.54, 0.0, 1.0)
	static func radius_at(t: float) -> float:
		return 1.0 + 166.667 * t
	func _process(dt: float) -> void:
		tt += dt
		if tt >= 0.6:
			queue_free()
			return
		queue_redraw()
	func _draw() -> void:
		var r := radius_at(tt)
		var f := f_at(tt)
		var ri := r * f
		var co := Color(1, 1, 0, 1.0 - f)
		var ci := Color(1, 0, 0, 0.0)
		var n := 32
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var d0 := Vector2(cos(a0) * 0.3, sin(a0))
			var d1 := Vector2(cos(a1) * 0.3, sin(a1))
			draw_polygon(PackedVector2Array([d0 * r, d1 * r, d1 * ri, d0 * ri]), PackedColorArray([co, co, ci, ci]))

func step(dt: float) -> void:
	if ended:
		t += dt
		if t > END_T:
			dead = true
		return
	age += dt
	t += dt
	scale_v = minf(t / GROW_T, 1.0)
	position += vel * dt   # base 0x824823a0 moves first, the update accelerates after it
	vel += heading * ACC * dt
	if vel.length() > VMAX:
		vel = vel.normalized() * VMAX
	for p in parts:
		p.spr.scale = Vector2(scale_v, scale_v)
		tick_part(p, dt)
	if lens != null:   # FS-G1: scale = age x 5.6667 (age stops at 0.3), power = max(0, 0.2 + 0.1 sin(4 pi u)), u = timer mod 0.5
		lens.scale = Vector2.ONE * minf(age, GROW_T) * LENS_K
		lens_t = fmod(lens_t + dt, 0.5)
		lens_mat.set_shader_parameter("power", maxf(0.0, 0.2 + 0.1 * sin(4.0 * PI * lens_t)))
	trail_t += dt
	while trail_t >= TRAIL_GAP:   # two timers, both 0.07 s: one smoke puff and one spark each
		trail_t -= TRAIL_GAP
		_trails()
	var tip := position + heading * PROBE
	if ShotTileHit.touch(is_solid, tip) != 0:
		ShotTileHit.once(self, tip)
		_end()
	elif age > CULL:
		dead = true

## FS-T1: the flight trails (smoke 0x824cb830, spark 0x824cbaa0), both within +-15 x scale px of the flame, turned to the heading.
func _trails() -> void:
	var host := get_parent()
	if host == null:
		return
	trails_made += 1
	var rot := heading.angle() - PI / 2.0
	var r := 15.0 * scale_v
	host.add_child(Trail.make(true, position + Vector2(randf_range(-r, r), randf_range(-r, r)), rot, z_index))
	host.add_child(Trail.make(false, position + Vector2(randf_range(-r, r), randf_range(-r, r)), rot, z_index))

## One p_com00 trail effect: the grey smoke puff (ani_smoke02, palette row 161, 0.3 s, scale b -> 1.2 b, b = 0.8..1.2, colour 0x999999) or the additive fire spark
## (ani_fire00..02, palette row 171, white alpha 128, plays once).
class Trail extends StepSprite:
	const DIR := "res://assets/fx/common/com00"
	static var _sf: SpriteFrames = null
	static func frames() -> SpriteFrames:
		if _sf == null:
			_sf = OpdLoader.load_object(DIR, true)
		return _sf
	## The additive fire spark material (palette row 171).
	static func spark_mat() -> ShaderMaterial:
		var m := OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)
		m.set_shader_parameter("palette_offset", SPARK_ROW)
		return m
	var smoke := true
	var b := 1.0
	var age := 0.0

	static func make(is_smoke: bool, at: Vector2, rot: float, z: int) -> Trail:
		var t := Trail.new()
		t.smoke = is_smoke
		t.position = at
		t.rotation = rot
		t.z_index = z - 1 if is_smoke else z + 1   # depth = flame - 0.001 (0x824cb960) / + 0.001 (0x824cbc50)
		t.b = randf_range(0.8, 1.2)
		return t

	func _ready() -> void:
		if _sf == null:
			_sf = OpdLoader.load_object(DIR, true)
		sprite_frames = _sf
		centered = false
		var anim := SMOKE_ANIM if smoke else randi() % 3
		var n := "a%03d" % anim
		_sf.set_animation_loop(n, false)
		if smoke:
			material = OpdLoader.make_material(DIR)
			(material as ShaderMaterial).set_shader_parameter("palette_offset", SMOKE_ROW)
			modulate = Color(0.6, 0.6, 0.6, 1.0)   # 0x999999ff
			scale = Vector2.ONE * b
		else:
			material = OpdLoader.make_material(DIR, OpdLoader.BLEND_ADD)
			(material as ShaderMaterial).set_shader_parameter("palette_offset", SPARK_ROW)
			modulate = Color(1, 1, 1, 128.0 / 255.0)
			animation_finished.connect(queue_free)
		frame_changed.connect(_place)
		play(n)
		_place()

	func _place() -> void:
		if sprite_frames != null:
			offset = sprite_frames.get_meta("offsets")[animation][frame]

	func _physics_process(dt: float) -> void:
		super(dt)
		if not smoke:
			return
		age += dt
		if age >= SMOKE_LIFE:
			queue_free()
			return
		scale = Vector2.ONE * b * (1.0 + 0.2 * age / SMOKE_LIFE)   # b -> 1.2 b over the life
