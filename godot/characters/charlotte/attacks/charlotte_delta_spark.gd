## Charlotte's Delta Spark (learningset local 17, global 1878), CHARLOTTE.md 3b. CONFIRMED from the exe (Ghidra, gap functions created 2026-10-29):
## - wrapper 0x8248d008: spawner 0x82501960 (vtable 0x821edab0) at cast point + (25 x dir, -4) (0x821bd494, 0x821f8ae0), heading (dir, 0); damage (8, 0x11) = its row;
## - spawner 0x82501b48: n bolts by type (level - 1) from the u32 table 0x821c4ff0 = 1 2 2 2 3 3 3 3 5; bolt i heads normalize((dir, 0) + (0, t_i)) with
##   t = 0 -1 1 -1 1 (0x821c5014) and x = 0 for i = 3, 4: right, up-right, down-right, up, down; bolt i waits 0 / 0.05 / 0.05 / 0.1 / 0.1 s (0x821c5028), then flies;
## - bolt 0x82501f40 (vtable 0x821edb40, sprite `asyu` = data/opd/boss/asyu/p_asyu.opd anim 1 "triangle" on two parts, 0x82502228): fly state 0x82502a10:
##   v0 = 333.33 along the heading (0x82900594), v += heading x (333.33 x -3.333) x dt (static init 0x828428f0) for 0.3 s (0x821c1240) -> stops after 50 px,
##   scale = 1.5 x t / 0.3 (0x821c67c8, 0x821df7c8), sound 0x132 at launch; hold 0x82503058: 0.05 s (0x821bfa40), sound 0x133; fade 0x82503238: 0.3 s, alpha
##   64 / 128 x (1 - t / 0.3) on the two parts, then removed; the parts spin at +-pi and -+2 pi rad/s (0x828428f0.. static inits) from a random angle;
## - hit region every tick (0x82502720): square, half size 15 x scale (0x821c4528), centred on the bolt, through all three states; re-hit o28 = 15 f;
##   enemy hurt boxes do not stop it (vt+0x80 / +0x84 are stubs: it pierces); a tile contact or a guard box (vt+0x6c / +0x7c = 0x825026e0) turns the hit off and
##   starts the fade at once.
## DSP-F1 (CONFIRMED 2026-11-19): heading x >= 0 -> sign +1 and both parts mirrored (flip 2), x < 0 -> sign -1, unmirrored. INFERRED: part draw order.
class_name CharlotteDeltaSpark extends CharlotteSpellObj

const SPR := "res://assets/enemies/boss_asyu"
const ANIM := 1
const OFFSET := Vector2(25.0, -4.0)
const COUNT := [1, 2, 2, 2, 3, 3, 3, 3, 5]       # 0x821c4ff0 by type
const TILT := [0.0, -1.0, 1.0, -1.0, 1.0]         # 0x821c5014
const DELAY := [0.0, 0.05, 0.05, 0.1, 0.1]       # 0x821c5028
const SPEED := 1000.0 / 3.0                      # 0x82900594
const DECEL := SPEED * 10.0 / 3.0                # 333.33 x 3.3333 (0x821e004c)
const FLY := 0.3                                 # 0x821c1240
const HOLD := 0.05                               # 0x821bfa40
const FADE := 0.3
const SCALE := 1.5                               # 0x821c67c8
const HALF := 15.0                               # 0x821c4528
const PROBE := 5.0                               # tile probe +0x34 = heading x 5 x scale x scale (0x82502568)
const SE_LAUNCH := 0x132
const SE_STOP := 0x133

var heading := Vector2.RIGHT
var delay := 0.0
var state := 0          # 0 wait, 1 fly, 2 hold, 3 fade
var t := 0.0
var vel := Vector2.ZERO
var scale_v := 0.0
var spin := 1.0
var parts: Array = []
var after: AfterimageTrail = null   # +0x174
var is_solid := Callable()        # tile test, set by CharacterSpells._add_shot

## The bolts of one cast (spawner 0x82501b48).
static func make_cast(facing: int, dmg: float, cast_point: Vector2, type: int) -> Array:
	var d := -1 if facing < 0 else 1
	var at := cast_point + Vector2(OFFSET.x * d, OFFSET.y)
	var out := []
	for i in COUNT[clampi(type, 0, 8)]:
		var b := CharlotteDeltaSpark.new()
		b.dir = d
		b.power = dmg
		b.position = at
		b.heading = Vector2(0.0 if i >= 3 else float(d), TILT[i]).normalized()
		b.delay = DELAY[i]
		b.z_index = DrawOrder.FRONT   # layer 5 (0x82485f88)
		out.append(b)
	return out

func _ready() -> void:
	spin = -1.0 if heading.x < 0.0 else 1.0
	for a in [0x40, 0x80]:
		var p := make_part(SPR, ANIM)
		var s: Sprite2D = p.spr
		s.visible = false
		s.scale = Vector2.ZERO
		s.rotation = randf_range(-PI, PI)
		s.modulate.a = a / 255.0
		s.flip_h = heading.x >= 0.0   # DSP-F1: heading x >= 0 -> both parts flip 2 (mirrored), also the vertical bolts; the p_asyu triangle art faces left
		parts.append(p)

func hit_rects() -> Array:
	if state == 0 or dead or not harmful:
		return []
	var h := HALF * scale_v
	return [Rect2(position - Vector2(h, h), Vector2(h, h) * 2.0)]

## 0x82502a10 launch: an afterimage object of part 0 (anim 1, its colour, one step behind it), start (0.2, 1.0, 0.05); it follows the part's point and angle in every state.
func _start_trail() -> void:
	if get_parent() == null:
		return
	after = AfterimageTrail.new()
	after.z_index = z_index - 1
	after.material = parts[0].spr.material
	after.colour = Color8(255, 255, 255, 0x40)
	after.start(0.2, 1.0, 0.05)
	get_parent().add_child(after)

func _record_trail() -> void:
	if after != null and is_instance_valid(after) and not parts.is_empty():
		var s: Sprite2D = parts[0].spr
		after.set_frame_source(s.texture, s.offset, s.flip_h, false)
		after.record_frame(global_position, s.rotation)

func _drop_trail() -> void:   # 0x82503238 at the end of the fade: removed at once
	if after != null and is_instance_valid(after):
		after.queue_free()
	after = null

func _exit_tree() -> void:
	_drop_trail()

func step(dt: float) -> void:
	if after != null:
		_record_trail.call_deferred()   # after this step's move and turn
	if state > 0:
		parts[0].spr.rotation -= spin * PI * dt   # ROT-1
		parts[1].spr.rotation -= spin * -TAU * dt
		for p in parts:
			tick_part(p, dt)
	match state:
		0:
			t += dt
			if t > delay:
				state = 1
				t = 0.0
				vel = heading * SPEED
				for p in parts:
					p.spr.visible = true
				Player.attack_se(self, SE_LAUNCH, position)
				_start_trail()
		1:
			if t >= FLY:
				scale_v = SCALE
				vel = Vector2.ZERO
				state = 2
				t = 0.0
				Player.attack_se(self, SE_STOP, position)
			else:
				t += dt
				vel += heading * -DECEL * dt   # the launching update brakes already, the next base move uses that speed (code run 2026-12-28)
				position += vel * dt
				scale_v = SCALE * minf(t / FLY, 1.0)
				var tip := position + heading * PROBE * scale_v * scale_v
				if ShotTileHit.touch(is_solid, tip) != 0:
					ShotTileHit.once(self, tip)
					harmful = false   # 0x825026e0: hit off, fade
					state = 3
					t = 0.0
		2:
			if t >= HOLD:
				state = 3
				t = 0.0
			else:
				t += dt
		3:
			if t >= FADE:
				dead = true
				_drop_trail()
			else:
				var k := 1.0 - t / FADE
				parts[0].spr.modulate.a = 64.0 * k / 255.0
				parts[1].spr.modulate.a = 128.0 * k / 255.0
				t += dt
	for p in parts:
		p.spr.scale = Vector2(scale_v, scale_v)
