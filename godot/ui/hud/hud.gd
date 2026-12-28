# In-game HUD (docs/HUD.md): local player gauge (HP/MP + g_face portrait), comrade panels, stage clock, off-screen markers.
# All numbers are from the patched exe (HUD class 0x825a45a8, comrade panel 0x825a9c00, marker clamp 0x825adef8).
# Design space is 1920x1080 (the exe's UI coordinates); the layer scales it to the viewport.
# Players are duck-typed: hp, max_hp, mp, max_mp, dead, variant, position (+ optional skeleton, face_id, bust_dir, bust_frame).
#   add_child(Hud.create([player]))        # first entry = player controlled on this console
class_name Hud extends CanvasLayer

const UI := "res://assets/ui/menu/"
const W := 1920.0
const H := 1080.0
# Layout flag [0x8291d94e] != 0 (matches V's original screenshots): gauge (48,0), panels 576+215*s / y 44, clock x 1648.
const LX := 48.0
const LY := 0.0
const PX := 576.0
const PS := 215.0
const PY := 44.0
const CX := 1648.0
const HOLD_T := 0.2          # lag hold after a drop > 1% of max HP (0x82103d38, 0x825a5078)
const LAG_RATE := 2.0        # lag chases at 2 * max per second (0x821d8f38, 0x825a4710)
const TIME_LIMIT := 1800.0   # COOP.md
const SKELETON_PENALTY := 180.0
const PENALTY_RATE := 60.0   # HUD penalty catches up at 60 s per real second

signal time_up

var players: Array = []
var survival := false
var time_limit := TIME_LIMIT     # stage limit +0x64: 1800 s, Survival 180 s (0x821db888, SURVIVAL.md "Arena")
var running := true
var timer_started := false   # stage flag 0x40: set when the stage-intro camera ends (0x8247a84c)
var intro_cam: PlayerCamera = null   # null -> the viewport's PlayerCamera; no camera -> start at once
var elapsed := 0.0
var penalty_true := 0.0
var penalty_hud := 0.0
var _g: Array = []           # per player gauge state
var _main: _Layer
var _marks: Node2D      # off-screen markers: one _Marker (back quad, p_ui000 box + arrow, the comrade's own sprite) per comrade
var _font_frames: Array = []
var _font_mat: ShaderMaterial
var _digits: Array = []      # pooled Sprite2D
var _busts: Dictionary = {}  # player index -> Sprite2D (comrade portrait)
var _tex := {}
var _mk := {}                # player index -> _Marker (0x825adef8 state, 0x38 B)
var _ui_frames: Array = []
var _ui_mat: ShaderMaterial
var _fired := false

# ---- Survival crown (object 0x825b1ed0, vtable 0x821f46e8, created only in Survival; SURVIVAL.md "HUD: the crown") ----
# Update 0x825b21c8: leader = the first present player with the highest score (unsigned compare of the table scores); with no score above 0 the target is
# (540, -100) (0x821f8d00 / 0x821f8d10), else the leader's position (0x824488d8, design space here: the screen point of the player). The crown moves by
# (target - pos) x dt x 10 (0x821f89d0) and every 0.1 s (0x821037d8) spawns a sparkle at (x, y - 5); drawn as a quad at (x - 8, y - 23) (0x821f8e40 / 0x821f8c20).
const CROWN_PARK := Vector2(540.0, -100.0)
const CROWN_RATE := 10.0
const CROWN_SPARK_EVERY := 0.1
const CROWN_SPARK_FRAME := 488
const CROWN_DRAW := Vector2(-8.0, -23.0)
var crown := false
var crown_scores: Callable = Callable()   # () -> Array of [score, player node] of the present players, in slot order
var crown_pos := CROWN_PARK
var _crown_t := 0.0
var _crown_sparks: Array[_CrownSpark] = []
var _spark_layer: _Layer
var _spark_texture: Texture2D
var _spark_offset: Vector2
var _spark_rng := RandomNumberGenerator.new()

## Each sparkle accelerates upward and reverses its fade at full opacity.
class _CrownSpark:
	var pos: Vector2
	var speed: float
	var acceleration: float
	var fade_rate: float
	var size: Vector2
	var alpha := 0.0
	var fading := false

	func _init(origin: Vector2, rng: RandomNumberGenerator) -> void:
		speed = rng.randi_range(50, 99) * 0.1
		acceleration = rng.randi_range(500, 999) * 0.1
		fade_rate = rng.randi_range(5000, 6999) * 0.1
		size = Vector2(1.0, 0.7) * (rng.randi_range(8, 9) * 0.1)
		pos = origin + Vector2(rng.randi_range(-80, 79), rng.randi_range(-100, -1)) * 0.1

	func advance(dt: float) -> bool:
		speed += acceleration * dt
		pos.y -= speed * dt
		if fading:
			alpha = maxf(0.0, alpha - fade_rate * dt)
			return alpha > 0.0
		alpha = minf(255.0, alpha + 1.5 * fade_rate * dt)
		fading = alpha >= 255.0
		return true

func crown_target() -> Vector2:
	if not crown_scores.is_valid():
		return CROWN_PARK
	var best := -1
	var best_score := 0
	var list: Array = crown_scores.call()
	for i in list.size():
		var sc: int = int(list[i][0]) & 0xffffffff   # unsigned compare
		if best < 0 or sc > best_score:
			best = i
			best_score = sc
	if best < 0 or best_score == 0:   # no score above 0
		return CROWN_PARK
	var n = list[best][1]
	if not is_instance_valid(n):
		return CROWN_PARK
	var wp: Vector2 = n.target_point() if n.has_method("target_point") else n.position
	var vp := get_viewport()
	var sp: Vector2 = vp.get_canvas_transform() * wp
	return sp * (W / maxf(vp.get_visible_rect().size.x, 1.0))

func _step_crown(dt: float) -> void:
	crown_pos += (crown_target() - crown_pos) * dt * CROWN_RATE
	_crown_t += dt
	if _crown_t >= CROWN_SPARK_EVERY:
		_crown_t -= CROWN_SPARK_EVERY
		_crown_sparks.append(_CrownSpark.new(crown_pos + Vector2(0.0, -5.0), _spark_rng))
	for i: int in range(_crown_sparks.size() - 1, -1, -1):
		if not _crown_sparks[i].advance(dt):
			_crown_sparks.remove_at(i)
	if _spark_layer != null:
		_spark_layer.queue_redraw()

## Share one additive palette material across the crown trail. The crown itself uses plain RGBA.
func _setup_crown_sparks(parent: Node2D) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Dust.DIR + "/object.json"))
	var frame: Dictionary = data.frames[CROWN_SPARK_FRAME]
	_spark_texture = load(Dust.DIR + "/" + frame.png)
	_spark_offset = Vector2(frame.ox, frame.oy)
	var mat := OpdLoader.make_material(Dust.DIR, OpdLoader.BLEND_ADD)
	mat.set_shader_parameter("palette_offset", 6)
	mat.set_shader_parameter("shift_all", true)
	_spark_layer = _Layer.new()
	_spark_layer.fn = _draw_crown_sparks
	_spark_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_spark_layer.material = mat
	parent.add_child(_spark_layer)

func _draw_crown_sparks(c: Node2D) -> void:
	for spark: _CrownSpark in _crown_sparks:
		c.draw_set_transform(Vector2(int(spark.pos.x), int(spark.pos.y)), 0.0, spark.size)
		c.draw_texture(_spark_texture, _spark_offset, Color8(255, 255, 255, int(spark.alpha)))

func _draw_crown(c: Node2D) -> void:
	var tex := _t("SurvivalCrown")
	if tex != null:
		c.draw_texture(tex, crown_pos + CROWN_DRAW)

class _Layer extends Node2D:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)

class _Gauge:
	var hp := 0.0
	var mp := 0.0
	var hp_lag := 0.0
	var mp_lag := 0.0
	var hp_hold := 0.0
	var mp_hold := 0.0
	var inited := false

static func create(p: Array, is_survival := false) -> Hud:
	var h := Hud.new()
	h.players = p
	h.survival = is_survival
	if is_survival:
		h.time_limit = StageSession.SURVIVAL_LIMIT
		h.crown = true   # the crown object exists only in Survival (stage flow state 1)
	if is_survival:
		h.running = true
	return h

func _ready() -> void:
	layer = 50
	for i in players.size():
		_g.append(_Gauge.new())
	var root := Node2D.new()
	root.name = "Root"
	# The 1920x1080 design space is scaled to the viewport: smooth (linear) for the plain RGBA UI art so the non-integer scale does not
	# leave jagged/shimmering edges; palette-indexed sprites (digits, busts, markers) set nearest themselves, blending would break the index.
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(root)
	_main = _Layer.new()
	_main.fn = _draw_main
	root.add_child(_main)
	if crown:
		_setup_crown_sparks(root)
	_load_font()
	_load_marker_frames()
	_marks = Node2D.new()
	_marks.name = "Markers"
	_marks.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_marks.z_index = -1   # Markers draw behind both the local gauge and comrade panels (HUD.md).
	root.add_child(_marks)
	get_viewport().size_changed.connect(_fit)
	_fit()

func _fit() -> void:
	var vs := get_viewport().get_visible_rect().size
	var root := get_node("Root") as Node2D
	root.scale = Vector2(vs.x / W, vs.y / H)

func _t(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(UI + name + ".png")
	return _tex[name]

func _load_font() -> void:
	var dir := "res://assets/fx/surface/hd_hpfont0"
	var data = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))
	for f in data.frames:
		_font_frames.append(null if f.png == null else {"tex": load(dir + "/" + f.png), "ox": f.ox, "oy": f.oy})
	_font_mat = OpdLoader.make_material(dir)
	if _font_mat != null:
		_font_mat.set_shader_parameter("smooth_taps", true)   # drawn at 1.5

func _load_marker_frames() -> void:
	var dir := "res://assets/fx/surface/ui000"
	var data = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))
	for f in data.frames:
		_ui_frames.append(null if f.png == null else {"tex": load(dir + "/" + f.png), "ox": f.ox, "oy": f.oy})
	_ui_mat = OpdLoader.make_material(dir)

# ---- stage clock (COOP.md "Stage timer") ----
func remaining(use_true := false) -> float:   # 0x82592938
	var p := penalty_true if use_true else penalty_hud
	return maxf(0.0, time_limit - p - minf(elapsed, time_limit))

func add_penalty(seconds: float) -> void:   # penalty hook (+0x58 / +0x5c): the skeleton rules (M5/11) call it; the host's HUD only, clients get it in CLOCK
	if not survival:
		penalty_true += seconds

func add_skeleton_death() -> void:   # a skeleton-form player died: -3:00 (not in Survival)
	add_penalty(SKELETON_PENALTY)

# Online client (M5/25): the host owns the clock. The local clock keeps counting between messages (interpolation) and is set to the host's
# value by apply_clock(); it neither starts nor ends the stage by itself (the host sends START / penalty / time up).
var net_clock := false

func apply_clock(p_elapsed: float, p_penalty: float, p_started: bool) -> void:
	elapsed = p_elapsed
	penalty_true = p_penalty
	timer_started = p_started

func _process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)   # exe 0x82222c08 clamp
	if net_clock:
		if timer_started and running:
			elapsed += dt
	elif not timer_started:   # stage state 9 waits for the intro (0x82478cd8 == 1), state 10 sets 0x40
		var c = intro_cam if intro_cam != null else get_viewport().get_camera_2d()
		if not (c is PlayerCamera) or c.intro_state == 6:
			timer_started = true   # counts from the next frame (state 10 -> 11)
	elif running:
		elapsed += dt
	if penalty_hud < penalty_true:   # HUD value catches up at 60 s/s
		penalty_hud = minf(penalty_true, penalty_hud + PENALTY_RATE * dt)
	if (not net_clock or survival) and not _fired and (not survival or (running and timer_started)) and elapsed + penalty_true >= time_limit:   # Survival: every console ends its own round (0x825950b0); clients follow the host's clock values
		_fired = true
		time_up.emit()
	for i in players.size():
		_step_gauge(_g[i], players[i], dt)
	_main.queue_redraw()
	_step_markers(dt)
	if crown:
		_step_crown(dt)
	_update_digits()
	_update_busts()

func _step_gauge(g: _Gauge, p, dt: float) -> void:
	var hp: float = p.hp
	var mp: float = p.mp
	if not g.inited:
		g.inited = true
		g.hp = hp
		g.mp = mp
		g.hp_lag = hp
		g.mp_lag = mp
	# 0x825a5078: a drop bigger than int(max*0.01) starts a 0.2 s hold; the stored value follows at once
	if g.hp > hp and absi(int(g.hp - hp)) > int(p.max_hp * 0.01):
		g.hp_hold = HOLD_T
	g.hp = hp
	if g.mp > mp and absi(int(g.mp - mp)) > int(p.max_mp * 0.01):
		g.mp_hold = HOLD_T
	g.mp = mp
	# 0x825a4710: lag chases the value after the hold
	if g.hp_lag != g.hp:
		if g.hp_hold > 0.0:
			g.hp_hold = maxf(0.0, g.hp_hold - dt)
		else:
			var r: float = p.max_hp * dt * LAG_RATE
			g.hp_lag += clampf(g.hp - g.hp_lag, -r, r)
	if g.mp_lag != g.mp:
		if g.mp_hold > 0.0:
			g.mp_hold = maxf(0.0, g.mp_hold - dt)
		else:
			var r2: float = p.max_mp * dt * LAG_RATE
			g.mp_lag += clampf(g.mp - g.mp_lag, -r2, r2)

# ---- drawing ----
func _draw_main(c: Node2D) -> void:
	if players.is_empty():
		return
	if not MapGauges.shown_in(get_viewport()):   # Full Screen: no gauge, no panels, no clock (0x825a4860, 0x825a9f38); MapGauges draws over the players instead
		_draw_local(c)
		var slot := 0
		for i in range(1, players.size()):
			_draw_panel(c, i, slot)
			slot += 1
		_draw_clock(c)
	if crown:
		_draw_crown(c)

func _region(c: Node2D, tex: Texture2D, pos: Vector2, src: Rect2, mod := Color.WHITE) -> void:
	c.draw_texture_rect_region(tex, Rect2(pos, src.size), src, mod)

# bar = lag chunk (flat) between current and lag, then current (vertical gradient top->bottom): 0x825a5208 / 0x825aa598
func _bar(c: Node2D, x0: float, y0: float, y1: float, width: float, maxv: float, cur: float, lag: float, top: Color, bot: Color, lagc: Color) -> void:
	var rc := 0.5
	var rl := 0.5
	if absf(maxv) >= 1e-5:   # 0x8210378c
		rc = clampf(cur / maxv, 0.0, 1.0)
		rl = clampf(lag / maxv, 0.0, 1.0)
	var xc := x0 + floorf(rc * width)
	var xl := x0 + floorf(rl * width)
	c.draw_rect(Rect2(minf(xc, xl), y0, absf(xl - xc), y1 - y0), lagc)
	if xc > x0:
		var pts := PackedVector2Array([Vector2(x0, y0), Vector2(xc, y0), Vector2(xc, y1), Vector2(x0, y1)])
		c.draw_polygon(pts, PackedColorArray([top, top, bot, bot]))

const HP_TOP := Color(1, 0, 0)                       # 0xFF0000FF (RGBA)
const HP_BOT := Color8(0x82, 0x00, 0x1F)             # 0x82001FFF
const HP_LAG := Color(1, 1, 1)                       # -1
const MP_TOP := Color8(0x00, 0xF7, 0x04)             # 0x00F704FF
const MP_BOT := Color8(0x00, 0x5F, 0x4E)             # 0x005F4EFF
const MP_LAG := Color8(0xF8, 0xE1, 0x49)             # 0xF8E149FF

func _draw_local(c: Node2D) -> void:
	var p = players[0]
	var g: _Gauge = _g[0]
	var X := LX   # this[0x23]/[0x24] (0x825a45a8)
	var Y := LY
	_region(c, _t("ui_hpgage0"), Vector2(X, Y), Rect2(0, 0, 496, 192))
	var fid: int = p.get("face_id") if p.get("face_id") != null else 0
	var face := _t("g_face%02d" % [fid])
	if face != null:
		_region(c, face, Vector2(X + 16, Y), Rect2(0, 0, 144, 144))
	_bar(c, X + 240, Y + 64, Y + 76, 208, p.max_hp, g.hp, g.hp_lag, HP_TOP, HP_BOT, HP_LAG)
	_bar(c, X + 240, Y + 85, Y + 97, 208, p.max_mp, g.mp, g.mp_lag, MP_TOP, MP_BOT, MP_LAG)
	_region(c, _t("ui_hpgage10"), Vector2(X, Y), Rect2(0, 0, 176, 128))
	if SkeletonForm.holds_water(p):   # held-item icon (0x825a4860 at 0x825a4b78): item 0x927, 16x16 sheet tile drawn 32x32 at (X+137, Y+115); a skeleton never holds one
		_draw_held_icon(c, Vector2(X + 137, Y + 115), 32.0)

const DIGIT_X := [155.5, 178.0, 200.5, 223.0]   # 0x821e023c, 0x821df9c4, 0x821e0240, 0x821e0244
const DIGIT_SCALE := 1.5                         # 0x821c67c8

func _digit_codes(v: int) -> Array:   # 0x825a54b8: 4 digits, leading blanks (-1), clamp 9999
	if v > 9999:
		return [9, 9, 9, 9]
	v = maxi(v, 0)
	var out := []
	var started := false
	for k in 4:
		var d: int = (v / ([1000, 100, 10, 1][k] as int)) % 10
		if d != 0:
			started = true
		out.append(d if (started or k == 3) else -1)
	return out

func _update_digits() -> void:
	if players.is_empty() or _font_frames.is_empty():
		return
	var g: _Gauge = _g[0]
	var rows := [[int(g.hp), LY + 77.0], [int(g.mp), LY + 112.0]]   # baseline y = Y + 0x4d / Y + 0x70
	var need := 8
	while _digits.size() < need:
		var s := Sprite2D.new()
		s.centered = false
		if _font_mat != null:
			s.material = _font_mat
		get_node("Root").add_child(s)
		_digits.append(s)
	var hidden := MapGauges.shown_in(get_viewport())
	var n := 0
	for r in rows:
		var codes := _digit_codes(r[0])
		for i in 4:
			var s2: Sprite2D = _digits[n]
			n += 1
			if hidden or codes[i] < 0 or _font_frames[codes[i]] == null:
				s2.visible = false
				continue
			var f = _font_frames[codes[i]]
			s2.visible = true
			s2.texture = f.tex
			s2.scale = Vector2(DIGIT_SCALE, DIGIT_SCALE)
			var ox := floorf(LX + DIGIT_X[i])
			s2.position = Vector2(ox + f.ox * DIGIT_SCALE, r[1] + f.oy * DIGIT_SCALE)

# comrade panel (0x825a9c00): x = 621 + 196*slot, y = 52
const WATER_ITEM := 0x927
var _held_tex: Texture2D = null

func _draw_held_icon(c: Node2D, at: Vector2, size: float) -> void:
	if _held_tex == null:
		_held_tex = Pickup.icon_texture(WATER_ITEM)
	if _held_tex != null:
		c.draw_texture_rect(_held_tex, Rect2(at, Vector2(size, size)), false)

func _draw_panel(c: Node2D, i: int, slot: int) -> void:
	var p = players[i]
	var g: _Gauge = _g[i]
	var X := PX + PS * slot
	var Y := PY
	_region(c, _t("membergauge00"), Vector2(X, Y), Rect2(0, 0, 176, 64))
	_bar(c, X + 59, Y + 40, Y + 48, 112, p.max_hp, g.hp, g.hp_lag, HP_TOP, HP_BOT, HP_LAG)
	_bar(c, X + 59, Y + 50, Y + 58, 112, p.max_mp, g.mp, g.mp_lag, MP_TOP, MP_BOT, MP_LAG)
	if p.dead or SkeletonForm.is_skeleton(p):   # flag 0x50: ring above the portrait (0x825aacd8)
		_region(c, _t("membergauge03"), Vector2(X + 13, Y - 20), Rect2(0, 0, 32, 16))
	if SkeletonForm.holds_water(p) and not p.dead:   # comrade held-item icon (0x825a9f38 -> 0x825aa848 second call): 16x16 at (21, -22), not while dead
		_draw_held_icon(c, Vector2(X + 21, Y - 22), 16.0)

func _bust_of(p) -> Dictionary:   # "bust up" frame of the character OPD; record+0x294 (player_default.def +0x18)
	var dir: String = p.get("bust_dir") if p.get("bust_dir") != null else "res://assets/soma"
	var fr: int = p.get("bust_frame") if p.get("bust_frame") != null else 424
	return {"dir": dir, "frame": fr}

func _update_busts() -> void:
	var slot := 0
	for i in range(1, players.size()):
		var p = players[i]
		if not _busts.has(i):
			var b := _bust_of(p)
			var data = JSON.parse_string(FileAccess.get_file_as_string(b.dir + "/object.json"))
			var s := Sprite2D.new()
			s.centered = false
			s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # index picture at exactly x 2: one tap
			s.set_meta("o", Vector2.ZERO)
			if data != null and b.frame >= 0 and b.frame < data.frames.size():   # no bust frame (Fuma): an empty portrait box
				var f = data.frames[b.frame]
				s.texture = load(b.dir + "/" + f.png)
				# the draw subtracts the frame pivot (SPRITES.md "Frame pivot", 0x823d5008): Alucard (32, 31), Richter (64, 88), Maria (16, 26); 0 for the rest
				s.set_meta("o", Vector2(f.ox - float(f.get("px", 0)), f.oy - float(f.get("py", 0))))
			var m := OpdLoader.make_material(b.dir)
			if m != null:
				s.material = m
			get_node("Root").add_child(s)
			_busts[i] = s
		var sp: Sprite2D = _busts[i]
		sp.visible = not MapGauges.shown_in(get_viewport())
		var sc := 2.0   # 0x821d8f38
		sp.scale = Vector2(sc, sc)
		var o: Vector2 = sp.get_meta("o")
		sp.position = Vector2(PX + PS * slot + 29.0, PY + 58.0) + o * sc
		if sp.material != null:
			(sp.material as ShaderMaterial).set_shader_parameter("palette_offset", int(p.variant) if p.get("variant") != null else 0)
		slot += 1

# stage clock (0x825a5618): frame at (1600,32), digit cells from game_ui0
func _draw_clock(c: Node2D) -> void:
	var X := CX
	var Y := 32.0
	var ui := _t("game_ui0")
	_region(c, ui, Vector2(X, Y), Rect2(0, 80, 208, 80))
	var cs := clampi(int(remaining(false) * 100.0), 0, 599999)
	var alert := false
	if survival or cs >= 30000:
		alert = penalty_hud < penalty_true
	else:
		alert = true
	var t1 := cs / 10
	var t2 := cs / 100
	_glyph(c, ui, Vector2(X + 162, Y + 33), cs % 10, false, alert)
	_glyph(c, ui, Vector2(X + 140, Y + 33), t1 % 10, false, alert)
	_region(c, ui, Vector2(X + 133, Y + 53), Rect2(160, 432.0 if alert else 272.0, 16, 16))
	_glyph(c, ui, Vector2(X + 107, Y + 21), t2 % 10, true, alert)
	var t3 := t2 / 10
	_glyph(c, ui, Vector2(X + 77, Y + 21), t3 % 6, true, alert)
	var mins := t3 / 6
	_region(c, ui, Vector2(X + 65, Y + 37), Rect2(160, 448.0 if alert else 288.0, 16, 32))
	_glyph(c, ui, Vector2(X + 38, Y + 21), mins % 10, true, alert)
	if mins / 10 > 0:
		_glyph(c, ui, Vector2(X + 7, Y + 21), (mins / 10) % 10, true, alert)

func _glyph(c: Node2D, ui: Texture2D, pos: Vector2, d: int, big: bool, alert: bool) -> void:   # 0x825a5558
	d = clampi(d, 0, 9)
	var h := 48.0 if big else 32.0
	var v := (160.0 if big else 256.0) + float(d / 5) * h + (160.0 if alert else 0.0)
	_region(c, ui, pos, Rect2(float(d % 5) * 32.0, v, 32.0, h))

# ---- off-screen markers (docs/HUD.md "Off-screen markers") ----
# One marker object per player host (host init 0x82445d78: class vtable 0x821f451c, state 0x38 B, two p_ui000 sprites on layer 7).
#   clamp 0x825adef8 (called from the player draw 0x824476b8 with the world position, anchor offset from 0x825ae580),
#   update 0x825ada70 (open / close timers, scale s, enable = Screen Settings "Member Windows"), draw 0x825adc08 (back quad, box, arrow),
#   comrade sprite 0x825ae620 (the player's own body sprite, current frame, drawn at the marker instead of in the world).
# Every length is in 1920x1080 UI px; s = UI px per world px (zoom x 1920 / screen width, 0x825ada70) scales the margins, the inset and the art.
const MK_SHOW_M := 48.0        # 0x821c0324: margin outside the screen while hidden
const MK_HIDE_M := 32.0        # 0x821bf808: margin while shown (hysteresis)
const MK_INSET := Vector2(56.0, 52.0)   # 0x821037c4 / 0x821037c8: clamp rect inset
const MK_CORNER := 32.0        # 0x821bf808: corner rounding radius (not scaled by s)
const MK_DIAG_Y := 0.5625      # 0x821df9b4 = 9 / 16 and 0x821df970 = 16 / 9: the corner blend lines from the screen centre
const MK_DIAG_X := 1.7777778
const MK_OPEN_T := 0.1         # 0x821037d8 open time, 0x82902cc8 close time
const MK_DROP := 24.0          # 0x821cba90: the box centre starts 24 s above the marker and drops while it opens
const MK_BG := 50.0            # 0x821c4524: back quad side
const MK_BG_COL := Color(0.0, 0.0, 0.0, 192.0 / 255.0)   # state +0x2c = 0x000000c0 (RGBA): black, alpha 192
const MK_ANCHOR_Y := -23.0     # 0x821037a8 (0x825ae580): anchor = body rect (centre x, bottom y) - 23 px
const MK_WIN_ANIM := 0         # table 0x821037a0: p_ui000 anim 0 WIN1 = frame window0 (window1 / anim WIN2 is never used here)
const MK_ARROW_ANIM := 2       # table 0x821037a4: anim 2 ARROW = frame 2

class _Marker:
	var on := false            # +0x34: shown (set by the clamp)
	var enabled := true        # +0x35: save byte +0x25 (options +0x103d) "Member Windows"
	var t_show := -1.0         # +0x1c: open timer (-1 = not opening)
	var t_hide := 0.1          # +0x20: close timer (starts closed)
	var pos := Vector2.ZERO    # +0x00 / +0x04: marker centre
	var anchor := Vector2.ZERO # the comrade's anchor point P on screen (UI px)
	var angle := 0.0           # +0x24
	var s := 1.0               # +0x28
	var root: Node2D
	var quad: Node2D
	var box: Node2D
	var spr: Sprite2D

## The "Member Windows" option (Screen Settings; save block byte 0x25 = options +0x103d, read by 0x825ada70 into marker +0x35).
static func markers_enabled() -> bool:
	return SaveData.current().byte_at(SaveData.O_MEMBER_WINDOWS) != 0

func _marker(i: int) -> _Marker:
	if _mk.has(i):
		return _mk[i]
	var mk := _Marker.new()
	mk.root = Node2D.new()   # tree order = draw order: markers of later slots on top (depth slot x 10, 0x825ada70)
	mk.root.name = "Marker%d" % i
	_marks.add_child(mk.root)
	var q := _Layer.new()   # back quad, depth -0.01 (plain colour: no palette material)
	q.fn = func(c: Node2D) -> void: _draw_marker_quad(c, mk)
	mk.root.add_child(q)
	var b := _Layer.new()   # window0 (depth 0) then ARROW (+0.01), indexed art
	b.fn = func(c: Node2D) -> void: _draw_marker_box(c, mk)
	if _ui_mat != null:
		b.material = _ui_mat
	mk.root.add_child(b)
	var sp := Sprite2D.new()   # the comrade's sprite, depth +0.02 (0x825ae620)
	sp.centered = false
	sp.visible = false
	mk.root.add_child(sp)
	mk.quad = q
	mk.box = b
	mk.spr = sp
	_mk[i] = mk
	return mk

func _ui_scale() -> Vector2:   # screen px -> UI px
	var vs := get_viewport().get_visible_rect().size
	return Vector2(W / maxf(vs.x, 1.0), H / maxf(vs.y, 1.0))

func _ui_from_world() -> Transform2D:   # world -> 1920x1080 UI px
	var k := _ui_scale()
	return Transform2D(Vector2(k.x, 0.0), Vector2(0.0, k.y), Vector2.ZERO) * get_viewport().get_canvas_transform()

# Anchor (0x825ae580 with the body rect +0x980..+0x98c from 0x824476b8): x = (x1 + x2) / 2, y = y2 - F - 23 added to the sprite point (feet + F,
# 0x82449c30), so the anchor is the feet + (rect centre x, rect bottom - 23): 24 px above the feet for every character's standing / low rect.
# F = 0x8244a350(host, 1): the skeleton term cancels; during Julius's magnet swing (vt+0x428(0x200)) F(1) = F(0) - 16 puts it 16 px lower (not modelled).
func _anchor_world(p) -> Vector2:
	var r := Rect2(-4, -40, 8, 39)   # Player.BODY_BOX
	if p.has_method("_posture_box"):
		r = p.call("_posture_box")
	return (p as Node2D).global_position + Vector2(r.position.x + r.size.x * 0.5, r.end.y + MK_ANCHOR_Y)

func _step_markers(dt: float) -> void:
	if players.size() < 2:
		return
	var en := markers_enabled()
	var w2ui := _ui_from_world()
	var s := w2ui.x.length()
	for i in range(1, players.size()):   # comrades (the local player's own marker exists too, but its camera keeps it on screen)
		var p = players[i]
		var mk := _marker(i)
		# update 0x825ada70
		mk.enabled = en and (not p is CanvasItem or (p as CanvasItem).visible)   # the hidden copy of a member that left
		mk.s = s
		if mk.t_show >= 0.0:
			mk.t_show = minf(mk.t_show + dt, MK_OPEN_T)
		if mk.t_hide >= 0.0:
			mk.t_hide = minf(mk.t_hide + dt, MK_OPEN_T)
		# player draw 0x824476b8: skipped while the player is down (DLL vt+0xa0); the marker keeps its last state then
		var down: bool = p.get("down") == true
		if not down and p is Node2D:
			_clamp_marker(mk, w2ui * _anchor_world(p))
		_place_marker_sprite(mk, p, w2ui, down)
		mk.quad.queue_redraw()
		mk.box.queue_redraw()

# 0x825adef8: hysteresis test, then the marker point on a rect inset (56, 52) x s, blended toward the screen edges near the corners and
# rounded with a 32 px radius; angle = atan2 from the marker to the anchor.
func _clamp_marker(mk: _Marker, a: Vector2) -> void:
	var s := mk.s
	mk.anchor = a
	var m := (MK_HIDE_M if mk.on else MK_SHOW_M) * s
	var in_x := a.x >= -m and a.x <= W + m
	var in_y := a.y >= -m and a.y <= H + m
	var shown := mk.enabled and not (in_x and in_y)
	if shown != mk.on:   # fade fields switch only on a change
		if shown:
			mk.t_show = 0.0
			mk.t_hide = -1.0
		else:
			mk.t_hide = 0.0
			mk.t_show = -1.0
	mk.on = shown
	if not shown:
		return
	var ix := MK_INSET.x * s
	var iy := MK_INSET.y * s
	var xr := W - ix
	var yb := H - iy
	var cx := W * 0.5
	var cy := H * 0.5
	var x := a.x
	var y := a.y
	var ray := true
	if in_x:
		if a.x >= ix and a.x <= xr:   # straight above / below: on the top / bottom line
			ray = false
			y = iy if a.y < cy else yb
	elif in_y and a.y >= iy and a.y <= yb:   # straight left / right
		ray = false
		x = ix if a.x < cx else xr
	if ray:
		y = iy if a.y < cy else yb
		x = _mk_div((y - cy) * (a.x - cx), a.y - cy) + cx
		if x < ix or x > xr:
			x = ix if a.x < cx else xr
			y = _mk_div((x - cx) * (a.y - cy), a.x - cx) + cy
			if y >= iy and y <= yb:
				if a.y >= iy:
					if a.y > yb:
						var e := absf(cx - a.x) * MK_DIAG_Y + cy
						y = (y - yb) * _mk_blend(a.y - yb, e - yb) + yb
				else:
					var e2 := cy - absf(cx - a.x) * MK_DIAG_Y
					y = (y - iy) * _mk_blend(a.y - iy, e2 - iy) + iy
		elif a.x >= ix:
			if a.x > xr:
				var e3 := absf(cy - a.y) * MK_DIAG_X + cx
				x = (x - xr) * _mk_blend(a.x - xr, e3 - xr) + xr
		else:
			var e4 := cx - absf(cy - a.y) * MK_DIAG_X
			x = (x - ix) * _mk_blend(a.x - ix, e4 - ix) + ix
	var r := MK_CORNER
	var ccx := 0.0
	var side := false
	if x < ix + r:
		ccx = ix + r
		side = true
	elif x > xr - r:
		ccx = xr - r
		side = true
	if side:
		var ccy := 0.0
		var corner := false
		if y < iy + r:
			ccy = iy + r
			corner = true
		elif y > yb - r:
			ccy = yb - r
			corner = true
		if corner:
			var d := Vector2(x - ccx, y - ccy)
			if d.length() > 0.0:
				d *= r / d.length()
			x = ccx + d.x
			y = ccy + d.y
	mk.pos = Vector2(x, y)
	mk.angle = atan2(a.y - y, a.x - x)   # 0x825c0408 (atan2(y, x)); layer 7 is y-down, so a positive angle turns clockwise

static func _mk_div(n: float, d: float) -> float:
	if d == 0.0:
		return INF if n >= 0.0 else -INF
	return n / d

static func _mk_blend(n: float, d: float) -> float:   # clamp(n / d, 0, 1), 0.5 when |d| < 1e-5 (0x8210378c)
	if absf(d) < 1e-5:
		return 0.5
	return clampf(n / d, 0.0, 1.0)

# 0x825adc08: drawn while enabled and not fully closed; t = open fraction (vertical scale of the quad, box and arrow)
func _marker_open(mk: _Marker) -> float:
	if not mk.enabled or mk.t_hide >= MK_OPEN_T:
		return -1.0
	var f := (MK_OPEN_T - mk.t_hide) if mk.t_hide >= 0.0 else mk.t_show
	return clampf(f / MK_OPEN_T, 0.0, 1.0)

func _marker_point(mk: _Marker, t: float) -> Vector2:   # draw point: (int x, int(y - (1 - t) x 24 s))
	return Vector2(float(int(mk.pos.x)), float(int(mk.pos.y - (1.0 - t) * mk.s * MK_DROP)))

func _draw_marker_quad(c: Node2D, mk: _Marker) -> void:
	var t := _marker_open(mk)
	if t < 0.0:
		return
	var o := _marker_point(mk, t)
	var hx := mk.s * MK_BG * 0.5
	var hy := mk.s * t * MK_BG * 0.5
	c.draw_rect(Rect2(o.x - hx, o.y - hy, 2.0 * hx, 2.0 * hy), MK_BG_COL)

func _draw_marker_box(c: Node2D, mk: _Marker) -> void:
	var t := _marker_open(mk)
	if t < 0.0 or _ui_frames.size() <= MK_ARROW_ANIM or _ui_frames[MK_WIN_ANIM] == null:
		return
	var o := _marker_point(mk, t)
	var sc := Vector2(mk.s, mk.s * t)
	var win = _ui_frames[MK_WIN_ANIM]
	c.draw_set_transform(o, 0.0, sc)
	c.draw_texture(win.tex, Vector2(win.ox, win.oy))
	var arrow = _ui_frames[MK_ARROW_ANIM]
	if arrow != null:
		c.draw_set_transform(o, mk.angle, sc)   # scale then turn about the draw point (0x823d6bc8)
		c.draw_texture(arrow.tex, Vector2(arrow.ox, arrow.oy))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# 0x825ae620: while shown, the player's body sprite (host +0x2c, current anim frame and palette) is drawn on layer 7 at the marker point minus the
# anchor offset, at its own scale x s (not x t: it appears and goes at once while the box opens / closes), in front of the box (depth +0.02).
# = the sprite exactly as on screen, moved by (marker - anchor). Only the body sprite: weapons, effects and the skeleton's extras are separate objects.
func _place_marker_sprite(mk: _Marker, p, w2ui: Transform2D, down: bool) -> void:
	var src = p.get("spr") if p is Node2D else null
	var ok: bool = mk.on and not down and src is AnimatedSprite2D and (src as AnimatedSprite2D).sprite_frames != null \
		and (src as AnimatedSprite2D).is_visible_in_tree()
	mk.spr.visible = ok
	if not ok:
		return
	var a := src as AnimatedSprite2D
	mk.spr.texture = a.sprite_frames.get_frame_texture(a.animation, a.frame)
	mk.spr.flip_h = a.flip_h
	mk.spr.flip_v = a.flip_v
	mk.spr.offset = a.offset
	mk.spr.centered = a.centered
	if mk.spr.material != a.material:
		mk.spr.material = a.material
	mk.spr.modulate = (p as Node2D).modulate * a.modulate
	mk.spr.self_modulate = a.self_modulate
	mk.spr.transform = Transform2D(0.0, mk.pos - mk.anchor) * w2ui * a.global_transform
