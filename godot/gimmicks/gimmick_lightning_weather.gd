# lightningWeather (00_08, one object; create 0x82396888, ctor 0x823968e0, vtable 0x821e6860, Update 0x82396db8, Draw 0x82397860, message 0x82396d88;
# docs/gimmicks/lightningWeather.md "RE" + "Godot build list"). Storm sky: three clouds, random lightning, thunder; child of searchSwitch 30.
# - Update states (+0xe4): 0 -> 1 (load the 7 textures, queue the fixed intro pattern, strike timer 0, interval 3.0..6.0 s) -> 2 (every frame: new random
#   pattern (rand % 4) when the step list is empty and active; every step's clock += dt and its kind routine runs; the cloud mover; the rain loop).
# - Steps {kind, a = delay, b = duration}: 0 flash (thunder_white, silhouette flag = stage intro running), 1 bolt (lightning00 / 01, random x / y), 2 clap (SE 0x171).
# - Message 0x209 (the parent searchSwitch): active = 0 once. New patterns and the rain loop stop; queued steps finish; the clouds hold 3 s, fade over 12 s
#   while growing to 1.5x and drift to x 2311 / 216 / 2280.
# - Draw: clouds + the brightest step on the far backdrop layer (a CanvasLayer just above the _far picture, the stage picture stretched onto the screen),
#   the silhouette (thunder_black) as a world sprite at (0, 0) in front of players and enemies.
# INFERRED: the runtime depth globals (clouds / flash above the far picture, silhouette above the fg tiles). Stage flag 0x1000 = the stage SE enable (CONFIRMED: every SE play entry
# 0x82599310.. mutes without it; set at the intro start, cleared at the teardown; always on here); stage flag 0x20 = stage intro running (CONFIRMED, only reader = this flash;
# here the viewport camera's intro_state != 6); the rain loop (AudioStreamPlayer2D) follows the view centre (non-positional in the exe).
class_name GimmickLightningWeather extends Node2D

const NET_VARS := ["active"]   # online: every console runs its own random strikes (+0x74 = the empty base slot); only "switched off" is shared
const DIR := "res://assets/gimmicks/thunder/"
const TEX := ["thunder_white", "thunder_black", "lightning00", "lightning01", "clowd00", "clowd01", "clowd02"]   # 0x821d669c
const SE_RAIN := 0x170         # SE_BG_THUNDER1
const SE_CLAP := 0x171         # SE_BG_THUNDER2
const FAR_LAYER := -9          # just above the StageLoader far layer (-10)
const SIL_Z := 55              # in front of the effects band (DrawOrder.EFFECT 50): above players, enemies and the fg tiles
const CLOUD_START := [Vector2(1311, -511), Vector2(1216, -518), Vector2(1280, -438)]   # 0x821d66bc..
const CLOUD_END_X := [2311.0, 216.0, 2280.0]    # 0x821df704.. (inactive targets, y unchanged)
const CLOUD_SPEED := [0.1, 0.2, 0.3]            # px per frame (no dt), 0x821d66d4..
const CLOUD_MAX := 15.0
const CLOUD_FADE := 12.0
const FPS := 60.0
const INTRO := [[0, 3.4, 0.6], [0, 4.0, 0.6], [1, 4.8, 1.0], [2, 5.0, 0.0]]   # {kind, a, b} fixed intro pattern

var state := 0                 # +0xe4
var strike_t := 0.0            # +0xe8
var strike_interval := 0.0     # +0xec
var cloud_t := CLOUD_MAX       # +0xf0
var active := true             # +0xf4
var rain_handle: AudioStreamPlayer2D = null   # +0xf8
var rain_logical := false      # handle != -1
var sound_on := true           # stage flag 0x1000 = stage SE enable (CONFIRMED; always on here)
var steps: Array = []          # +0x144 list of {sub, clock, a, b, kind, sil, tex, x, y, alpha}
var clouds: Array = []         # +0x150 {x, y, alpha (int), scale}
var textures: Array = []
var pic_size := Vector2(3712, 2112)   # 0x82592800 / 0x82592868: the stage bg picture
var intro_running: Callable = Callable()   # test hook; default: the viewport camera's intro_state != 6
var view_size: Callable = Callable()       # test hook; default: the viewport rect
var patterns_made := 0
var claps := 0
var last_pattern := -1
var layer: CanvasLayer = null
var overlay: Node2D = null
var silhouette: Sprite2D = null
var _frac := 0.0

static func add_to(so: Node, o: Dictionary) -> GimmickLightningWeather:
	var g := GimmickLightningWeather.new()
	g.position = Vector2(int(o.x), int(o.y))   # not used
	var par := so.get_parent()
	if par != null:
		for c in par.get_children():   # the stage picture: the bg sprite the StageLoader added before the objects
			if c is Sprite2D and c.z_index == DrawOrder.STAGE_BG and c.texture != null:
				g.pic_size = Vector2(c.texture.get_width(), c.texture.get_height())
	so.add_child(g)
	g.build()
	return g

func build() -> void:
	for i in 3:
		clouds.append({"x": CLOUD_START[i].x, "y": CLOUD_START[i].y, "alpha": 255, "scale": 1.0})
	for n in TEX:
		textures.append(load(DIR + n + ".png"))
	layer = CanvasLayer.new()
	layer.layer = FAR_LAYER
	overlay = FarOverlay.new()
	overlay.g = self
	layer.add_child(overlay)
	add_child(layer)
	silhouette = Sprite2D.new()
	silhouette.texture = textures[1]
	silhouette.centered = false
	silhouette.position = -position   # world (0, 0)
	silhouette.z_index = SIL_Z
	silhouette.z_as_relative = false
	silhouette.visible = false
	add_child(silhouette)

class FarOverlay extends Node2D:
	var g: GimmickLightningWeather
	func _draw() -> void:
		var vs: Vector2 = g.screen()
		var k := Vector2(vs.x / g.pic_size.x, vs.y / g.pic_size.y)
		for i in 3:   # clouds: textures 4..6, centred, scaled, white x cloud alpha
			var c: Dictionary = g.clouds[i]
			var tex: Texture2D = g.textures[4 + i]
			if int(c.alpha) <= 0 or tex == null:
				continue
			var sz := Vector2(tex.get_width() * k.x, tex.get_height() * k.y) * float(c.scale)
			var centre := Vector2(float(c.x) * k.x, -float(c.y) * k.y)
			draw_texture_rect(tex, Rect2(centre - sz * 0.5, sz), false, Color(1, 1, 1, float(c.alpha) / 255.0))
		var s = g.brightest()   # of all queued steps only the one with the largest alpha (ties: the first)
		if s != null:
			var t: Texture2D = g.textures[int(s.tex)]
			var m := 2.0 if int(s.tex) == 0 else 1.0   # 0x821d8f38: the 1856 x 1056 white fills the screen
			var sz2 := Vector2(t.get_width() * k.x, t.get_height() * k.y) * m
			draw_texture_rect(t, Rect2(Vector2(float(s.x) * k.x, -float(s.y) * k.y), sz2), false, Color(1, 1, 1, float(s.alpha) / 255.0))

func screen() -> Vector2:
	if view_size.is_valid():
		return view_size.call()
	var vp := get_viewport()
	return vp.get_visible_rect().size if vp != null else Vector2(1280, 720)

func message(_b = null) -> void:   # 0x209 (handler 0x82396d88): active = 0, nothing turns it back on
	stop()

func stop() -> void:
	active = false

# the step with the largest alpha > 0 (ties: the first), or null
func brightest() -> Variant:
	var best = null
	for s in steps:
		if int(s.alpha) > 0 and (best == null or int(s.alpha) > int(best.alpha)):
			best = s
	return best

func sil_alpha() -> int:   # the largest alpha among the steps with the silhouette flag
	var a := 0
	for s in steps:
		if s.sil and int(s.alpha) > a:
			a = int(s.alpha)
	return a

func _intro_flag() -> bool:   # stage flag 0x20 = stage intro running (CONFIRMED)
	if intro_running.is_valid():
		return intro_running.call()
	var vp := get_viewport()
	var c = vp.get_camera_2d() if vp != null else null
	return c != null and "intro_state" in c and c.intro_state != 6

func _new_step(kind: int, a: float, b: float) -> void:
	steps.append({"sub": 0, "clock": 0.0, "a": a, "b": b, "kind": kind, "sil": false, "tex": 0, "x": 0.0, "y": 0.0, "alpha": 0})

func _r(n: int) -> int:   # r % n of a fresh random uint
	return int(randi() % n)

func queue_intro() -> void:
	for s in INTRO:
		_new_step(s[0], s[1], s[2])

# the four random patterns (Update state 2; each r a fresh random uint, "r % n" x 0.1)
func queue_pattern(p: int) -> void:
	last_pattern = p
	patterns_made += 1
	match p:
		0:
			_new_step(0, 0.0, 0.4 + 0.1 * _r(9))
			_new_step(1, 1.2, 0.3 + 0.1 * _r(5))
			_new_step(2, 1.2 + 0.1 * _r(5), 0.0)
		1:
			_new_step(0, 0.0, 0.2 + 0.1 * _r(11))
			_new_step(0, 0.4, 0.2 + 0.1 * _r(11))
			_new_step(1, 1.6 + 0.1 * _r(5), 0.2 + 0.1 * _r(7))
			_new_step(2, 2.2 + 0.1 * _r(5), 0.0)
		2:
			_new_step(1, 0.0, 0.2 + 0.1 * _r(5))
			_new_step(2, 1.0 + 0.1 * _r(5), 0.0)
		3:
			_new_step(1, 0.0, 0.2 + 0.1 * _r(5))
			_new_step(1, 0.7, 0.4 + 0.1 * (randi() & 3))
			_new_step(2, 1.0 + 0.1 * _r(5), 0.0)
			_new_step(2, 1.7 + 0.1 * _r(5), 0.0)

func _interval() -> float:
	return _r(31) * 0.1 + 3.0

# step kinds 0x823985f0 / 0x823986e0 / 0x823988e8: sub-state 0 waits until clock >= a; returns true when the step is done
func _run_step(s: Dictionary, dt: float) -> bool:
	s.clock += dt
	if s.sub == 0:
		if s.clock < s.a:
			return false
		s.clock = 0.0
		s.sub = 1
		match int(s.kind):
			0:   # 0x823985f0 flash: thunder_white at (0, 0), alpha 255, silhouette flag = stage intro
				s.tex = 0
				s.x = 0.0
				s.y = 0.0
				s.alpha = 255
				s.sil = _intro_flag()
			1:   # 0x823986e0 bolt: texture 2 / 3, x = r % (P_w - 320), y = -(r % trunc(P_h x 0.3))
				s.tex = 2 + int(randi() & 1)
				s.x = float(randi() % int(pic_size.x - 320.0))
				s.y = -float(randi() % int(pic_size.y * 0.3))
				s.alpha = 255
				s.sil = false
			2:   # 0x823988e8 thunder clap: SE_BG_THUNDER2 if the stage sound flag is on
				claps += 1
				if sound_on:
					SePlayer.play(SE_CLAP)
				return true
		return false
	if int(s.kind) == 2:
		return true
	if s.clock >= s.b:   # the linear fade (b - clock) / b x 255 (0x821ddf30)
		s.alpha = 0
		return true
	s.alpha = int((s.b - s.clock) / s.b * 255.0)
	return false

# cloud mover 0x823983f8 (every frame in state 2)
func _move_clouds(dt: float) -> void:
	if active:
		cloud_t = minf(cloud_t + dt, CLOUD_MAX)
	else:
		cloud_t = maxf(cloud_t - dt, 0.0)
	_frac += dt * FPS   # the 0.1 / 0.2 / 0.3 px steps are per frame (no dt)
	var n := int(_frac)
	_frac -= n
	for i in 3:
		var c: Dictionary = clouds[i]
		var tx: float = CLOUD_START[i].x if active else CLOUD_END_X[i]
		var ty: float = CLOUD_START[i].y if active else float(c.y)
		var st: float = CLOUD_SPEED[i] * n
		c.x = move_toward(float(c.x), tx, st)
		c.y = move_toward(float(c.y), ty, st)
		c.alpha = int(minf(cloud_t, CLOUD_FADE) / CLOUD_FADE * 255.0)
		if cloud_t <= CLOUD_FADE:
			c.scale = 1.0 + 0.5 * (CLOUD_FADE - cloud_t) / CLOUD_FADE

func _rain(_dt: float) -> void:   # the rain loop, every state
	if active:
		var alive := rain_logical and (not SePlayer.enabled or (rain_handle != null and is_instance_valid(rain_handle) and rain_handle.playing) or (SePlayer.cue(SE_RAIN) == ""))
		if sound_on and not alive:
			SePlayer.stop(rain_handle)
			rain_handle = SePlayer.play_loop(SE_RAIN)
			rain_logical = true
		var vp := get_viewport()
		if rain_handle != null and is_instance_valid(rain_handle) and vp != null:   # non-positional in the exe: follow the view centre
			rain_handle.global_position = vp.get_canvas_transform().affine_inverse() * (vp.get_visible_rect().size * 0.5)
	elif rain_logical:   # inactive: a playing handle is stopped (0x82591ab8)
		SePlayer.stop(rain_handle)
		rain_handle = null
		rain_logical = false

func update(dt: float) -> void:   # 0x82396db8
	match state:
		0:   # -> 1
			state = 1
		1:   # 0x82396b50: textures resident (always here) -> intro pattern, strike timer 0, interval, -> 2
			steps.clear()
			queue_intro()
			strike_t = 0.0
			strike_interval = _interval()
			state = 2
		2:
			if steps.is_empty():
				if active:
					strike_t += dt
					if strike_t >= strike_interval:
						queue_pattern(randi() % 4)   # 0x825c08c8(0, 4)
						strike_t = 0.0
						strike_interval = _interval()
			else:
				var keep := []
				for s in steps:
					if not _run_step(s, dt):
						keep.append(s)
				steps = keep
			_move_clouds(dt)
	_rain(dt)
	if silhouette != null:
		var a := sil_alpha()
		silhouette.visible = a > 0
		silhouette.modulate = Color(1, 1, 1, a / 255.0)
	if overlay != null:
		overlay.queue_redraw()

func _physics_process(dt: float) -> void:
	update(minf(dt, Player.DT_MAX))

func _exit_tree() -> void:   # 0x82396d18 release: the rain loop stops
	SePlayer.stop(rain_handle)
	rain_handle = null
