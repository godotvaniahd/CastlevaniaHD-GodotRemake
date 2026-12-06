# Stage-end banner (Success / Failed / You Win / You Lose / Draw): exe class ctor 0x825a2a60, update 0x825a4368, draw 0x825a44c8 (docs/menus/game-over.md).
# One 1056 x 192 row of gameover_<l>.dds per kind (here 704 x 128 at 720p, centred at (640, 360), layer 7 in the exe), normal alpha blend, no input.
#  Success-type rows 0 / 2 / 4: state 0 wait 1.8 s (row 0 only, nothing drawn), 1 appear 0.7 s (10 ghost copies), 2 hold 2.0 s, 3 out 0.2 s, 4 done.
#  Failed-type rows 1 / 3: a 70-column strip; state 1 fade-in 1.5 s, 2 hold 2.0 s, 3 melt 2.0 s, 4 done.
# The clock advances only while dt > 0 (exe: the timing routine runs only then); `done` is sent when state 4 is reached.
class_name ResultSplash extends Node2D
signal done
const TEX_PATH := "res://assets/ui/gameover/gameover_e.png"   # English (language 1); the exe picks gameover_<l> by the language setting
const HALF := Vector2(352.0, 64.0)       # band half-size 528 x 96 x 2/3
const CENTRE := Vector2(640.0, 360.0)
const WAIT := 1.8
const APPEAR := 0.7
const HOLD := 2.0
const OUT := 0.2
const FADE_IN := 1.5
const MELT := 2.0
const COLS := 70
const K := 2.0 / 3.0                     # 1080p -> 720p
const STEP := 1056.0 / 69.0 * K          # column step 10.2029
var row := 0
var state := 0
var t := 0.0
var r0: Array = []                       # per column, 720p (frand 10..150 x 2/3), drawn once at build
var r1: Array = []                       # frand 100..450 x 2/3
var tex: Texture2D = null
var finished := false

# row of the banner for a result code (stage task 0x8247b1xx): 1 Success, -1 / -2 Failed, 2 You Win, 3 Draw, other positives You Lose; -3 (Exit Game) none -> -1
static func row_for(result: int) -> int:
	if result == -3:
		return -1
	if result == 1:
		return 0
	if result == -1 or result == -2:
		return 1
	if result == 2:
		return 2
	if result == 3:
		return 4
	return 3

static func create(result: int) -> ResultSplash:
	var r := row_for(result)
	if r < 0:
		return null
	var s := ResultSplash.new()
	s.row = r
	return s

func success_type() -> bool:
	return row == 0 or row == 2 or row == 4

func _ready() -> void:
	tex = load(TEX_PATH) if ResourceLoader.exists(TEX_PATH) else null
	if success_type():
		state = 0 if row == 0 else 1   # kinds 2 / 4 start in state 1 (no wait)
	else:
		state = 1
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		for i in COLS:
			r0.append(rng.randf_range(10.0, 150.0) * K)
			r1.append(rng.randf_range(100.0, 450.0) * K)
	position = CENTRE
	queue_redraw()

func _process(dt: float) -> void:
	if dt > 0.0 and not get_tree().paused:
		advance(dt)

# length of the current state (the clock restarts at 0 in each state)
func state_length() -> float:
	if success_type():
		return [WAIT, APPEAR, HOLD, OUT][state] if state < 4 else 0.0
	return [0.0, FADE_IN, HOLD, MELT][state] if state < 4 else 0.0

func advance(dt: float) -> void:
	if dt <= 0.0 or state >= 4:
		return
	t += dt
	while state < 4 and t >= state_length():
		t -= state_length()
		state += 1
		if state >= 4:
			t = 0.0
			finished = true
			done.emit()
			break
	queue_redraw()

# ghost copy k of state 1: {scale, alpha (0..255)}
static func ghost(k: int, st: float) -> Dictionary:
	var s := clampf((st - 0.04 * k) / 0.3, 0.0, 1.0)
	return {"scale": 5.0 - 4.0 * s, "alpha": 12.75 * k * s}

func _src() -> Rect2:
	return Rect2(0.0, row * 192.0, 1056.0, 192.0)

func _quad(sc: float, a: float) -> void:
	if tex == null or a <= 0.0:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sc, sc))
	draw_texture_rect_region(tex, Rect2(-HALF, HALF * 2.0), _src(), Color(1, 1, 1, a / 255.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw() -> void:
	if tex == null or state >= 4:
		return
	if success_type():
		match state:
			1:
				for k in 10:
					var g := ghost(k, t)
					_quad(g.scale, g.alpha)
			2:
				_quad(1.0, 255.0)
			3:
				var s := clampf(5.0 * t, 0.0, 1.0)
				_quad(1.0 + 3.0 * s, (1.0 - s) * 255.0)
	else:
		_draw_strip()

# strip vertices of column i at the current state: [[x, y, v, alpha] for rows 0, 1, 2]
func column(i: int) -> Array:
	var x := STEP * i - HALF.x
	var v0 := row * 192.0 / 960.0
	var v1 := (row + 1) * 192.0 / 960.0
	var a := 255.0
	if state == 1:
		a = clampf(t * 2.0 / 3.0, 0.0, 1.0) * 255.0
		return [[x, -HALF.y, v0, a], [x, HALF.y, v1, a], [x, HALF.y, v1, a]]
	if state == 3:
		var f := clampf(t / MELT, 0.0, 1.0)
		var af := (1.0 - f) * 255.0
		return [[x, r0[i] * f - HALF.y, v0, af],
				[x, r0[i] * f + 128.0 * (1.0 - f) - HALF.y, v1 * (1.0 - f) + v0 * f, af],
				[x, (r0[i] + r1[i]) * f + HALF.y, v1, 0.0]]
	return [[x, -HALF.y, v0, a], [x, HALF.y, v1, a], [x, HALF.y, v1, a]]

func _draw_strip() -> void:
	var cols: Array = []
	for i in COLS:
		cols.append(column(i))
	for i in COLS - 1:
		var a: Array = cols[i]
		var b: Array = cols[i + 1]
		var u0 := float(i) / 69.0
		var u1 := float(i + 1) / 69.0
		for r in 2:
			var p := PackedVector2Array([Vector2(a[r][0], a[r][1]), Vector2(b[r][0], b[r][1]), Vector2(b[r + 1][0], b[r + 1][1]), Vector2(a[r + 1][0], a[r + 1][1])])
			var uv := PackedVector2Array([Vector2(u0, a[r][2]), Vector2(u1, b[r][2]), Vector2(u1, b[r + 1][2]), Vector2(u0, a[r + 1][2])])
			var c := PackedColorArray([Color(1, 1, 1, a[r][3] / 255.0), Color(1, 1, 1, b[r][3] / 255.0), Color(1, 1, 1, b[r + 1][3] / 255.0), Color(1, 1, 1, a[r + 1][3] / 255.0)])
			draw_primitive(p, c, uv, tex)
