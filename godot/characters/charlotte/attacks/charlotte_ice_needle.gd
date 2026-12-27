## Charlotte's Ice Needle (learningset local 7, global 1868), CHARLOTTE.md 3c: the exe's Frozen Shade soul class. CONFIRMED from the exe (Ghidra 2026-10-29):
## - wrapper 0x8248c830: spawner 0x824cfba0 (vtable 0x821ebf78) at the cast point, ring offset (30 dir, -5) (0x821bfa84, 0x821f9130); update 0x824cfd00: 4 needles,
##   needle i appears when 90 x (i + 1) < t x 343.775 deg (6 rad/s): at 0.26 / 0.52 / 0.79 / 1.05 s; the spawner ends after the 4th;
## - needle 0x824cfe48 (vtable 0x821ec030; sprite data/opd/skill/mg/p_mg06.opd static frame 7 or 8 (coin flip), 0x824cff68; damage (0, 0x28) = soulset row 40
##   Frozen Shade 6 / 24, re-hit 1 f: the numbers of learningset row 7); every frame the ring centre = the caster's body centre + the offset (0x824d01c8);
##   update 0x824d0388: state 0: cue 0x1f3, facing s; state 1 (ring): for t <= 2.75 s (0x821c72b8) x = centre x + 15 s sin(6 t) (0x821bda68), y = centre y +
##   40 cos(6 t) (0x821d8f34), scale 1 - 0.25 sin(6 t), brightness 204 + 51 cos(6 t); alpha += 600 / s (0x821c6d4c), hit on at 255; after 2.75 s it backs off at
##   250 px/s (0x821c4440) for 0.17 s (0x821c72c0), then state 2: vx = 800 s (0x821d64c4), cue 0x1f4; after 10 s of flight alpha -= 500 / s -> removed;
##   a tile contact in flight (vt+0x6c 0x824d0c68, kinds 1 / 8 excluded) or an enemy hit (vt+0x84 0x824d0ce0): cue 0x17c, state 3: hit off, alpha -= 300 / s
##   (0x821d9470), vx = -150 s (0x821c4468), spinning 20 deg per frame (0x821cb31c), removed at alpha 0.
## IN-T1 frost trail (0x824d0d50, CONFIRMED 2026-11-19): in the ring (t > 0.1 s) and the flight every update with int(t x 60) mod randi_range(3, 6) == 0 one p_mg06 frame
## 11..17 crystal at the needle point + (-20 s + rand(-100, 100) x 0.1, 0): static (k = 0.1 x the ring needle's 0 velocity), no fade, no timer in the exe.
## INFERRED: y during the 0.17 s back-off keeps following the ring; the box = the frame box 44 x 8 centred; (the crystal life is settled 2026-11-21: none, IN-T2).
class_name CharlotteIceNeedle extends CharlotteSpellObj

const SPR := "res://assets/fx/skill/mg/mg06"
const OFFSET := Vector2(30.0, -5.0)
const COUNT := 4
const SWEEP := 343.775             # 0x821dff88 deg / s
const RATE := 6.0                  # 0x821bd5bc
const RX := 15.0                   # 0x821bda68
const RY := 40.0                   # 0x821d8f34
const RING_T := 2.75               # 0x821c72b8
const BACK := 250.0                # 0x821c4440
const BACK_T := 0.17               # 0x821c72c0
const FLY_V := 800.0               # 0x821d64c4
const PROBE := 25.0                # tile probe +0x34 = unit(v) x 25 in flight (0x824d0388)
const FLY_T := 10.0                # 0x82103b00
const FADE_IN := 600.0             # 0x821c6d4c
const FADE_FLY := 500.0            # 0x821cbb08
const FADE_HIT := 300.0            # 0x821d9470
const BOUNCE := 150.0              # 0x821c4468
const SPIN := 20.0                 # 0x821cb31c deg per frame
const BOX := Rect2(-22, -4, 44, 8) # p_mg06 frames 7 / 8
const SE_START := 0x1f3
const SE_SHOOT := 0x1f4
const SE_HIT := 0x17c
const TRAIL_MIN_T := 0.1

## Spawner state.
var spawner := false
var made := 0
var follow: Callable = Callable()
var on_shot: Callable = Callable()
## Needle state.
var state := 0
var t := 0.0
var back := 0.0
var alpha := 0.0
var vx := 0.0
var centre := Vector2.ZERO
var spr: Sprite2D = null
var trail_made := 0                # IN-T1 (tests)
var is_solid := Callable()
var offset := OFFSET               # ring offset from the caster's body centre (Charlotte (30, -5), Soma's Frozen Shade (22, -5))
var needle_cls: GDScript = null   # spawner: subclass for the needles (Frozen Shade: EnemyIceNeedle)

static func make_spawner(facing: int, dmg: float, cast_point: Vector2, follow_cb: Callable, shot_cb: Callable) -> CharlotteIceNeedle:
	var s := CharlotteIceNeedle.new()
	s.spawner = true
	s.harmful = false
	s.dir = -1 if facing < 0 else 1
	s.power = dmg
	s.position = cast_point
	s.follow = follow_cb
	s.on_shot = shot_cb
	return s

func _ready() -> void:
	if spawner:
		return
	z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
	var p := make_part(SPR, 0)
	p.steps = [{"frame": 7 + randi() % 2, "dur": 1}]
	p.cur = -1
	_show(p, 0.0)
	spr = p.spr
	spr.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)   # start 0x824d0060
	spr.rotation = 0.0 if dir > 0 else PI
	spr.modulate.a = 0.0
	Player.attack_se(self, SE_START, position)

func _centre() -> Vector2:
	var c: Vector2 = follow.call() if follow.is_valid() else centre
	return c + Vector2(offset.x * dir, offset.y)

## IN-T1: one frost crystal behind the needle on frames where int(t x 60) mod (3..6) == 0 (state 1 only once t > 0.1 s).
func _trail() -> void:
	if state == 1 and t <= TRAIL_MIN_T:
		return
	if int(t * 60.0) % randi_range(3, 6) != 0 or get_parent() == null:
		return
	trail_made += 1
	var c := FrostCrystal.make(11 + randi() % 7, position + Vector2(-20.0 * dir + randf_range(-100.0, 100.0) * 0.1, 0.0))
	get_parent().add_child(c)

## The frost crystal particle (class 0x824d0f98): static p_mg06 frame, additive (0x824d10a8), stays until the stage / scene is freed (IN-T2: no fade, no timer, no cull in the exe).
class FrostCrystal extends Sprite2D:
	static func make(frame: int, at: Vector2) -> FrostCrystal:
		var c := FrostCrystal.new()
		var data = JSON.parse_string(FileAccess.get_file_as_string(SPR + "/object.json"))
		var f: Dictionary = data.frames[frame]
		c.texture = load(SPR + "/" + f.png)
		c.centered = false
		c.offset = Vector2(float(f.ox), float(f.oy))
		c.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
		c.position = at
		c.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
		return c

func hit_rects() -> Array:
	if spawner or dead or not harmful or state == 3:
		return []
	return [Rect2(position + BOX.position, BOX.size)]

func on_hit(_e: Node2D) -> void:
	_shatter()

func _shatter() -> void:
	if state == 3:
		return
	state = 3
	harmful = false
	vx = -BOUNCE * dir
	Player.attack_se(self, SE_HIT, position)

func step(dt: float) -> void:
	if spawner:
		age += dt
		while made < COUNT and 90.0 * (made + 1) < age * SWEEP:
			var n: CharlotteIceNeedle = needle_cls.new() if needle_cls != null else CharlotteIceNeedle.new()
			n.dir = dir
			n.power = power
			n.harmful = false
			n.follow = follow
			n.offset = offset
			n.centre = position
			n.state = 1
			n.position = n._centre() + Vector2(0.0, RY)
			if on_shot.is_valid():
				on_shot.call(n)
			made += 1
		if made >= COUNT:
			dead = true
		return
	match state:
		1:
			var ph := t * RATE
			var c := _centre()
			position.y = c.y + RY * cos(ph)
			var sc := 1.0 - 0.25 * sin(ph)
			spr.scale = Vector2(sc, sc)
			var b := (204.0 + 51.0 * cos(ph)) / 255.0
			spr.modulate = Color(b, b, b, spr.modulate.a)
			if alpha >= 255.0:
				harmful = true
			else:
				alpha += FADE_IN * dt
				spr.modulate.a = minf(alpha, 255.0) / 255.0
			t += dt
			_trail()
			if t <= RING_T:
				position.x = c.x + RX * dir * sin(ph)
			else:
				position.x -= dir * dt * BACK
				back += dt
			if back > BACK_T:
				state = 2
				t = 0.0
				vx = FLY_V * dir
				alpha = 255.0
				spr.modulate = Color(1, 1, 1, 1)
				spr.scale = Vector2.ONE
				Player.attack_se(self, SE_SHOOT, position)
		2:
			position.x += vx * dt
			_trail()
			if t > FLY_T:
				alpha -= FADE_FLY * dt
				if alpha <= 0.0:
					dead = true
					return
				spr.modulate.a = alpha / 255.0
			t += dt
			var tip := position + Vector2(PROBE * signf(vx), 0.0)
			var tile := ShotTileHit.touch(is_solid, tip)
			if tile != 0:
				ShotTileHit.once(self, tip)
			if tile != 0 and tile != 1 and tile != 8:   # the element effect of the base comes before the class's own filter
				_shatter()   # 0x824d0c68
		3:
			alpha -= FADE_HIT * dt
			if alpha <= 0.0:
				dead = true
				return
			spr.modulate.a = alpha / 255.0
			spr.rotation += deg_to_rad(-SPIN * dir) * dt * 60.0
			position.x += vx * dt
