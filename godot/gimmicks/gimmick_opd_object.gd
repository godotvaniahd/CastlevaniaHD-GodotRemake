# opdObject (DLC stages 00_03 / 00_09 / 00_10; create 0x8239f680, vtable 0x821e6fd8, Init 0x8239f7a0, Load 0x8239f858, Update 0x8239f970, Draw 0x8239fa70;
# docs/gimmicks/opdObject.md "RE" + "Godot build list"). A generic animated OPD prop: p_opdobj%02d_%02d (p0, p1), anim p2 looped forever at the set.dat point.
# - Init (0x8239f7a0): x, y -> +0xe8 / +0xec (no snap); p3 layer code 0 -> layer 0 STATICBG, 2 -> layer 5 FRONT, else layer 2 BG; p4 depth (f32); p5 anim start offset (f32, s);
#   p6 flip code 1 / 2 / 3 kept, else 0; p7 scale (f32); p8 angle (f32).
# - State 0 (Update 0x8239f970), once the OPD is loaded: layer, depth, start offset = max(p5, 0), frame 0, loop = 1, scale = p7, angle = p8 -> state 1 (no more updates).
# - Draw (0x8239fa70): 0x823d31c8(part 0, anim p2, x, y, flip code, play = vt+0x50 == 0 (held until the stage start), -1, 0): the anim loops at its own step times; identical props placed side by side run out of phase by p5.
# No collision, no hit (not breakable: rule 9), no sound, no save, no sync.
# Flip code bits CONFIRMED (value 1 = vertical flip, 2 = horizontal mirror, frame draw 0x823d2648; no placement uses a code != 0). INFERRED: p5 in seconds; p8 in radians
# (Godot rotation = -p8); the depth -> z mapping (layer 2: below 15065.536 the BG bands, 15065.536..20589.8 just behind the candles, above that just in front of them).
class_name GimmickOpdObject extends Node2D

const NET_VARS := []         # online: decoration, its animation step differs by a frame
const DIR := "res://assets/gimmicks/opdobj/"
const FG_DEPTH := 15065.536
const CANDLE_DEPTH := 20589.824

var set_id := 0              # +0xf0
var file_id := 0             # +0xf4
var anim := 0                # +0xf8
var layer := 2               # +0xfc (render layer 0 / 2 / 5)
var depth := 0.0             # +0x100
var start_offset := 0.0      # +0x104 (clamped at 0 in state 0)
var flip := 0                # +0x108
var prop_scale := 1.0        # +0x10c
var angle := 0.0             # +0x110
var state := 0               # +0xe4
var clock := 0.0             # anim clock (s)
var started := false         # stage_start() called: Draw play flag = vt+0x50 == 0 (the clock holds at the start offset until then)
var sprite: Sprite2D = null
var frames: SpriteFrames = null
var anim_name := ""
var steps_s: Array = []      # seconds per step
var total := 0.0
var step_index := 0

static func layer_of(code: int) -> int:   # Init: 0 -> 0, 2 -> 5, anything else -> 2
	if code == 0:
		return 0
	if code == 2:
		return 5
	return 2

# Godot z for a render layer / depth (draw_order.gd; layer 2 sorts with the candles at 20589.824 and the fg tiles at 15065.536)
static func z_of(lay: int, dep: float) -> int:
	if lay == 0:
		return DrawOrder.STATIC_BG
	if lay == 5:
		return DrawOrder.FRONT
	if dep < FG_DEPTH:
		return DrawOrder.layer_depth(2, dep)
	return DrawOrder.BG_OBJECT - 1 if dep < CANDLE_DEPTH else DrawOrder.BG_OBJECT + 1

static func add_to(so: Node, o: Dictionary) -> GimmickOpdObject:
	var p: Array = o.params
	var g := GimmickOpdObject.new()
	g.position = Vector2(int(o.x), int(o.y))
	g.set_id = int(p[0])
	g.file_id = int(p[1])
	g.anim = int(p[2])
	g.layer = layer_of(int(p[3]))
	g.depth = GimmickPendulum._f32(p[4])
	g.start_offset = GimmickPendulum._f32(p[5])
	var fl := int(p[6])
	g.flip = fl if fl >= 1 and fl <= 3 else 0
	g.prop_scale = GimmickPendulum._f32(p[7])
	g.angle = GimmickPendulum._f32(p[8])
	so.add_child(g)
	g.build()
	if so.has_method("on_stage_start"):
		so.on_stage_start(g.stage_start)   # Draw 0x8239fa70: play = vt+0x50 ? 0 (hold) : 1 (advance)
	else:
		g.stage_start()                     # a test parent without the hook: started at once
	return g

func stage_start() -> void:   # 0x8247c3b0 clears vt+0x50
	started = true

func dir_path() -> String:
	return DIR + "p_opdobj%02d_%02d" % [set_id, file_id]

func build() -> void:
	z_index = z_of(layer, depth)
	z_as_relative = false
	var d := dir_path()
	if not FileAccess.file_exists(d + "/object.json"):
		return
	frames = OpdLoader.load_object(d)
	anim_name = "a%03d" % anim
	if not frames.has_animation(anim_name):
		return
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.material = OpdLoader.make_material(d)
	sprite.flip_h = (flip & 2) != 0
	sprite.flip_v = (flip & 1) != 0
	add_child(sprite)
	scale = Vector2(prop_scale, prop_scale)
	rotation = -angle
	for i in frames.get_frame_count(anim_name):
		var s: float = frames.get_frame_duration(anim_name, i) / OpdLoader.TICK_RATE
		steps_s.append(s)
		total += s
	_load_state()

# Update state 0 -> 1: the start offset max(p5, 0) becomes the anim clock
func _load_state() -> void:
	clock = maxf(start_offset, 0.0)
	state = 1
	_show()

func step_at(t: float) -> int:   # the looped anim's step at clock t
	if total <= 0.0 or steps_s.is_empty():
		return 0
	var period := total - 1.0 / OpdLoader.TICK_RATE   # the clock 0x823d3330 wraps one tick before the last step is over
	if period <= 0.0:
		return 0
	var m := fposmod(t, period)
	var acc := 0.0
	for i in steps_s.size():
		acc += steps_s[i]
		if m < acc:
			return i
	return steps_s.size() - 1

func _show() -> void:
	if sprite == null:
		return
	step_index = step_at(clock)
	var tex: Texture2D = frames.get_frame_texture(anim_name, step_index)
	sprite.texture = tex
	var off: Vector2 = frames.get_meta("offsets")[anim_name][step_index]
	var w := tex.get_width() if tex != null else 0
	var h := tex.get_height() if tex != null else 0
	sprite.position = Vector2(SpriteFlip.mirror_x(off.x, w, (flip & 2) != 0), SpriteFlip.mirror_x(off.y, h, (flip & 1) != 0))

func step(dt: float) -> void:
	if started:   # play flag: hold the start-offset step until the stage start
		clock += dt
	_show()

func _physics_process(dt: float) -> void:
	if sprite != null:
		step(minf(dt, Player.DT_MAX))
