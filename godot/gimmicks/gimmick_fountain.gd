# menuSwitch = the book fountain (set.dat class 9, create 0x82399030 (0x14c B), ctor 0x82399088, vtable 0x821e69b8, init 0x82399240,
# update 0x82399608, prompt check 0x82399550, draw 0x82399b10), docs/gimmicks/menuSwitch.md. Sprite dir data/gimmick/menu00 (+ hd_menuwords.dds).
# Init (CONFIRMED): x = +0xe4, floor = snapFloor(x, y, 0x40) +0xe8; use box x +-p0 .. y - p1 .. floor, defaults p0 = 0x30, p1 = 0x50 (set.dat params are 0, 0).
# Update: state 0 waits for its three sprite objects, then state 1; state 1 -> 2 (active). In state 2 a player inside the box posts message 0x108
# (the "Open book" prompt, text cat 12 idx 1145) to the host, which opens the settings + equipment menu on RT (FACTS). The prompt is skipped while the host state byte is 4..6.
# Look (INFERRED from frames/anims): pedestal frame 0 at (x, floor); kira anim 5 (frames 1..16, 1 tick each) sparkle once on activation and on open; book anim 1 floats
# 0x50 px above the floor (draw: sprite object 3 at y - 0x50).
# Godot (M3/05): RT inside the box sets menu mode 1 (GameInput.menu_mode, like pause: the stage keeps running), plays the open sparkle and after
# OPEN_TIME 0.6 s (states 3 + 5, 0.3 s each; the book frames between them are not timed) opens the Grimoire (ui/menus/grimoire.gd, page 0x11).
# B on its top list closes it (fountain back to state 2, the prompt returns: reopen any time). Nothing is saved in a stage; a changed
# loadout is pushed to Soma (DebugInventory.resync).
# Glyph effect (M1/48, RE of 0x82399e20 / 0x8239a2f0 / 0x8239a530 / 0x8239a828 / 0x8239a9f0 / 0x8239b650..0x8239bab0, docs/gimmicks/menuSwitch.md "Glyph effect"):
# two tumbling rings of 8x8 letters (hd_menuwords.png, 16 cells, cell = child index & 15) around the book + 5 light sparkles (p_com00 anims 0x1b / 0x1c).
# The host state machine (0x82399608: 2 idle, 3 open 0.3 s, 4 two frames, 5 fade 0.3 s, 6 menu, 7 re-open) drives both; per-frame values step at 60 Hz.
class_name GimmickFountain extends Node2D
signal opened(player)
const SE_OPEN := 0xdd
signal closed(changed: bool)
const OPEN_TIME := 0.6
static var time_left_fn: Callable = Callable()   # () -> seconds left in the stage (main/main.gd sets it from Hud.remaining)
const DIR := "res://assets/gimmicks/menu00"
const PROMPT := "Open book"                 # text cat 12 idx 1145
const DEFAULT_HALF_W := 0x30
const DEFAULT_H := 0x50
const NET_VARS := []         # online: the book is each player's own (0x821e69b8 +0x74 = the empty base slot) and the sparkle runs on each console's own random clock: nothing is compared or resynced
var half_w := DEFAULT_HALF_W
var box_h := DEFAULT_H
var players: Array = []
var active := false                           # state 2
var menu_open := false
var in_range: Node2D = null                   # player the prompt is for
var use_pressed: Callable = Callable()        # test hook: () -> bool; default = Input "interact" just pressed
var prompt: ActionPrompt
var grimoire: Grimoire = null
var _open_t := -1.0
var pedestal: Sprite2D
var kira: AnimatedSprite2D
var book: AnimatedSprite2D
const WORDS := "res://assets/gimmicks/menu00/hd_menuwords.png"
const COM_DIR := "res://assets/fx/common/com00"
const RING_N := [16, 20]                 # children per ring (0x8239a2f0: 0x10 / 0x14)
const RING_R := [16.0, 24.0]             # ring radius (0x821bdd38 / 0x821cba90)
const LETTER := 8.0                      # quad size (0x821c0328) = one 8x8 cell of hd_menuwords
const SPARKS := 5
# Draw depths (docs/gimmicks/menuSwitch.md fix 4 + 5, layer 3): pedestal + book 5000, kira burst 5032.768 (over the book, under the rings), rings 5065.536, sparkles 0 (behind all).
var z_book := DrawOrder.layer_depth(3, 5000.0)       # = ENEMY_LOW
var z_ring := DrawOrder.layer_depth(3, 5065.536) + 1  # depth 5065.536: one band above the book
var z_spark := DrawOrder.layer_depth(3, 0.0)          # = ENEMY_BACK
const KIRA_GAP := Vector2(5.0, 10.0)     # idle pedestal sparkle repeats every rand(5, 10) s (0x82399608 state 2: 0x821d8700, 0x82103b00)
class Ring:
	var n := 16
	var rad := 16.0
	var alpha := 0.0
	var fade := 0                        # 0 in, 1 full, 2 out (+0x18)
	var w1 := 0.0                        # idle spin per frame (+0x60)
	var w2 := 0.0                        # fast spin per frame (+0x64)
	var ang: Array[Vector3] = []         # per letter (+0x40)
	var r: Array[float] = []             # per letter signed radius (+0x20 lane 0)
	var arrived: Array[bool] = []        # +0xa8
class Spark:
	var fade := 0                        # 0 in, 1 hold, 2 out (+0x18)
	var alpha := 0.0
	var origin := Vector2.ZERO           # (+0x40) offset from the book centre
	var disp := Vector2.ZERO             # (+0x50)
	var vel := Vector2.ZERO              # (+0x60) px per frame
	var wide := false                    # +0x11: anim 0x1b (true) else 0x1c
	var count := 12                      # +0x24: frames left in state 1
	var t := 0.0                         # anim time in ticks
	var done := false                    # +0x12
	var spr: AnimatedSprite2D
var rng := RandomNumberGenerator.new()
var rings: Array[Ring] = []
var sparks: Array = []
var words_tex: Texture2D
var ring_node: Node2D
var fx_state := 2                        # host state +0xec (2 idle, 3..7 open sequence)
enum BookReturn { WAIT_GLYPHS, PLAYING, FINISHED }
var _book_return: BookReturn = BookReturn.WAIT_GLYPHS
var fx_ticks := 0
var kira_timer := 0.0
var kira_flag := false                   # +0x108

static func add_to(so: Node, o: Dictionary) -> GimmickFountain:
	var f := GimmickFountain.new()
	var p: Array = o.params
	if p.size() > 0 and int(p[0]) != 0:
		f.half_w = int(p[0])
	if p.size() > 1 and int(p[1]) != 0:
		f.box_h = int(p[1])
	var x := int(o.x)
	f.position = Vector2(x, so.snap_floor(x, int(o.y)) if so.hit else int(o.y))
	f.players = so.players
	so.add_child(f)
	f.build()
	return f

func build() -> void:
	prompt = ActionPrompt.new(PROMPT)                  # the selection window + confirm button (ActionPrompt)
	prompt.visible = false
	add_child(prompt)
	if FileAccess.file_exists(DIR + "/object.json"):
		var sf := OpdLoader.load_object(DIR)
		var mat := OpdLoader.make_material(DIR)
		var fr: Dictionary = JsonCache.read(DIR + "/object.json").frames[0]
		pedestal = Sprite2D.new()
		pedestal.centered = false
		pedestal.material = mat
		pedestal.texture = load(DIR + "/" + fr.png)
		pedestal.position = Vector2(fr.ox, fr.oy)
		pedestal.z_index = z_book
		pedestal.z_as_relative = false   # an absolute layer (the host's own z is not added)
		add_child(pedestal)
		kira = StepSprite.new()
		kira.sprite_frames = sf
		var add_mat := ShaderMaterial.new()   # V 2026-10-26: the sparkle frames are a dark base + cyan glint overlay, drawn ADDITIVE at alpha 0x80 (0x82399b10); normal blend turned the gold blue
		add_mat.shader = load("res://formats/palette_sprite_add.gdshader")
		add_mat.set_shader_parameter("palette", (mat as ShaderMaterial).get_shader_parameter("palette"))
		kira.material = add_mat
		kira.centered = false
		kira.modulate.a = 128.0 / 255.0
		sf.set_animation_loop("a005", false)
		kira.z_index = z_book   # depth 5032.768 (fix 5): same z band as the book, drawn after it (tree order, moved below), under the rings (z_ring)
		kira.z_as_relative = false   # an absolute layer (the host's own z is not added)
		add_child(kira)
		kira.animation_finished.connect(func():
			kira.visible = false
			kira_flag = false)
		book = StepSprite.new()
		book.sprite_frames = sf
		book.material = mat
		book.centered = false
		book.visible = false
		book.z_index = z_book
		book.z_as_relative = false   # an absolute layer (the host's own z is not added)
		add_child(book)
		sf.set_animation_loop("a001", true)
		sf.set_animation_loop("a004", false)
		book.play("a004")          # 0x82399608: first the intro anim 4 (frame 48), then anim 1 loops (the spin)
		book.animation_finished.connect(_on_book_finished)
		book.frame_changed.connect(_place_book)
		_place_book()
		move_child(kira, get_child_count() - 1)   # kira after the book in the same z band
		_play_kira()
		_build_fx()
	active = true

# ---- glyph effect ----
func _build_fx() -> void:
	rng.randomize()
	if ResourceLoader.exists(WORDS):
		words_tex = load(WORDS)
		ring_node = Node2D.new()
		ring_node.z_index = z_ring
		ring_node.z_as_relative = false   # an absolute layer (the host's own z is not added)
		add_child(ring_node)
		ring_node.draw.connect(_draw_rings)
		for g in 2:
			var rg := Ring.new()
			rg.n = RING_N[g]
			rg.rad = RING_R[g]
			var sgn: float = rg.rad if rng.randf() > 0.5 else -rg.rad          # 0x8239b760
			var base := Vector3(rng.randf_range(-PI, PI), rng.randf_range(-PI, PI), rng.randf_range(-PI, PI))
			rg.w1 = rng.randf_range(0.02, 0.04)
			rg.w2 = rng.randf_range(0.06, 0.1)
			if rng.randf() > 0.5:
				rg.w1 = -rg.w1
				rg.w2 = -rg.w2
			for i in rg.n:
				rg.ang.append(Vector3(base.x, base.y + float(i) / rg.n * TAU, base.z))   # 0x8239bab0
				rg.r.append(sgn)
				rg.arrived.append(false)
			rings.append(rg)
	if FileAccess.file_exists(COM_DIR + "/object.json"):
		var sf := OpdLoader.load_object(COM_DIR)
		var mat := OpdLoader.make_material(COM_DIR)
		for i in SPARKS:
			var sp := Spark.new()
			sp.spr = StepSprite.new()
			sp.spr.sprite_frames = sf
			sp.spr.material = mat
			sp.spr.centered = false
			sp.spr.visible = false
			sp.spr.z_index = z_spark
			sp.spr.z_as_relative = false   # an absolute layer (the host's own z is not added)
			add_child(sp.spr)
			_respawn_spark(sp)
			sparks.append(sp)

func _respawn_spark(sp: Spark) -> void:      # 0x82399fe8
	sp.fade = 0
	sp.alpha = 0.0
	sp.done = false
	sp.wide = rng.randf_range(0.0, 1.0) <= 0.4
	sp.origin = Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-10.0, 22.0))
	sp.vel = Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-2.0, -1.0))
	sp.disp = Vector2.ZERO
	sp.count = 12 + rng.randi() % 8   # 0x825c08c8(12, 20) = rand % (hi - lo) + lo: 12..19 (hi excluded)
	sp.t = 0.0

func _fx_process(dt: float) -> void:
	var k := dt * 60.0
	if _open_t > 0.0:
		var el := OPEN_TIME - _open_t
		if fx_state == 3 and el >= 0.3:
			fx_state = 4
			fx_ticks = 0
		elif fx_state == 4:
			fx_ticks += 1
			if fx_ticks >= 2:
				fx_state = 5
	elif grimoire != null and fx_state < 6:
		fx_state = 6
	if fx_state == 7:
		_step_book_return()
	if fx_state == 2 and book != null:        # idle pedestal sparkle every 5..10 s (0x82399608 state 2, draw 0x82399b10)
		if not kira_flag:
			if kira_timer == 0.0:
				kira_timer = rng.randf_range(KIRA_GAP.x, KIRA_GAP.y)
			kira_timer -= dt
			if kira_timer <= 0.0:
				kira_timer = 0.0
				kira_flag = true
				_play_kira()
	if fx_state == 2 and not _in_view() and rings.all(func(rg: Ring) -> bool: return rg.fade == 1):   # faded in and nobody sees it: rings and sparkles rest (M6/01)
		return
	for rg in rings:
		_ring_step(rg, dt, k)
	var draw_n := 5 if fx_state >= 3 and fx_state <= 6 else 3     # +0x12c
	var i := 0
	for sp in sparks:
		i += 1
		if sp.done:
			_respawn_spark(sp)
		_spark_step(sp, dt, k)
		_spark_draw(sp, i <= draw_n, k)
	if ring_node != null:
		ring_node.visible = not menu_open
		ring_node.queue_redraw()

func _in_view() -> bool:
	var cam := get_viewport().get_camera_2d() if is_inside_tree() else null
	if cam == null:
		return true
	var size := get_viewport_rect().size / cam.zoom
	return Rect2(cam.get_screen_center_position() - size * 0.5, size).grow(96.0).has_point(global_position)

func _ring_step(rg: Ring, dt: float, k: float) -> void:   # group 0x8239b650 + children 0x8239abf8
	if fx_state == 2 or fx_state == 7:
		rg.fade = 0
	elif fx_state == 5:
		rg.fade = 2
	if rg.fade == 0:
		rg.alpha += dt * 2.0
		if rg.alpha >= 1.0:
			rg.alpha = 1.0
			rg.fade = 1
	elif rg.fade == 2:
		rg.alpha -= dt * 2.0
		if rg.alpha < 0.0:
			rg.alpha = 0.0
	for i in rg.n:
		var w := rg.w1
		match fx_state:
			2:
				if rg.arrived[i]:
					rg.arrived[i] = false
					w = (rg.w2 + rg.w1) * 0.5
			3, 4, 5:
				w = rg.w2
				var step := (0.2 if fx_state == 3 else 2.0) * k
				rg.r[i] += step if rg.r[i] < 0.0 else -step     # 0x8239b3f0: towards 0, no clamp
			6:
				w = rg.w2
			7:
				w = rg.w2
				var tgt: float = rg.rad                        # 0x8239b4e8: snaps to +-radius and flags "arrived"
				if rg.r[i] < 0.0:
					tgt = -tgt
				rg.r[i] = tgt
				rg.arrived[i] = true
		var a: Vector3 = rg.ang[i]
		for c in 3:
			a[c] = fposmod(a[c] + w * k, TAU)
		rg.ang[i] = a

# Ry(a.x) * Rz(a.z) * Ry(a.y) * (r, 0, 0): 0x8239b178 applies 0x8228e308 (Ry) with a.y, 0x8223f690 (Rz) with a.z, 0x8228e308 with a.x
# (the two helpers were emulated from their VMX code: Ry = [[c,0,s],[0,1,0],[-s,0,c]], Rz = [[c,-s,0],[s,c,0],[0,0,1]]).
func _ring_point(a: Vector3, r: float) -> Vector3:
	var c0 := cos(a.x)
	var s0 := sin(a.x)
	var c1 := cos(a.y)
	var s1 := sin(a.y)
	return Vector3(r * (c0 * c1 * cos(a.z) - s0 * s1), r * c1 * sin(a.z), r * (-s0 * c1 * cos(a.z) - c0 * s1))

# Quads 0x8239ae30: letter cell (index & 15) of hd_menuwords, grey (1 + f) / 2, alpha f * ring alpha, f = 1 for z <= 0, 0 for z >= radius, else 1 - z / radius.
func _draw_rings() -> void:
	var centre := Vector2(0, -DEFAULT_H)
	for rg in rings:
		for i in rg.n:
			var p := _ring_point(rg.ang[i], rg.r[i])
			var f := 1.0
			if p.z > 0.0:
				f = 0.0 if p.z >= rg.rad else 1.0 - p.z / rg.rad
			var ab := int(f * rg.alpha * 255.0)
			if ab <= 0:
				continue
			var cb := int((f + 1.0) * 0.5 * 255.0)
			var cell := float((i & 15) * 8)
			var rect := Rect2(centre + Vector2(p.x, p.y) - Vector2(LETTER, LETTER) * 0.5, Vector2(LETTER, LETTER))
			ring_node.draw_texture_rect_region(words_tex, rect, Rect2(cell, 0, 8, 8), Color8(cb, cb, cb, ab))

func _spark_step(sp: Spark, dt: float, k: float) -> void:     # 0x8239a828
	if fx_state >= 2 and fx_state <= 7:
		sp.disp += sp.vel * k
	match sp.fade:
		0:
			sp.alpha += dt * 5.0
			if sp.alpha >= 1.0:
				sp.alpha = 1.0
				sp.fade = 1
		1:
			if sp.origin.y + sp.disp.y <= -32.0:
				sp.fade = 2
		2:
			sp.alpha -= dt * 5.0
			if sp.alpha < 0.0:
				sp.alpha = 0.0
				sp.done = true

# 0x8239a9f0: anim 0x1b (40%) or 0x1c at origin + disp, alpha byte = alpha * 255; only the first +0x12c sparks (3 idle, 5 while opening) are drawn,
# and only drawn ones count their frames down (12..20) towards the fade-out.
func _spark_draw(sp: Spark, shown: bool, k: float) -> void:
	var spr := sp.spr
	spr.visible = shown and not menu_open
	if not shown:
		return
	var anim := "a027" if sp.wide else "a028"
	var steps: Array = spr.sprite_frames.get_meta("steps")[anim]
	var length := float(steps.size() * 3 - 1)                  # 3 ticks per step; the clock 0x823d3330 wraps one tick early
	sp.t += k
	var wrapped := sp.t >= length
	if wrapped:
		sp.t = fposmod(sp.t, length)
	spr.animation = anim
	spr.frame = mini(int(sp.t / 3.0), steps.size() - 1)
	spr.stop()
	var o: Vector2 = spr.sprite_frames.get_meta("offsets")[anim][spr.frame]
	var pos := Vector2(0, -DEFAULT_H) + sp.origin + sp.disp
	spr.position = Vector2(int(pos.x), int(pos.y)) + o
	spr.modulate.a = float(int(sp.alpha * 255.0)) / 255.0
	if not wrapped and sp.fade == 1:
		sp.count -= 1
		if sp.count < 1:
			sp.fade = 2

## Initial loading can start the spin directly. On return the host resumes it
## together with the idle state on the update after the intro finishes.
func _on_book_finished() -> void:
	if _book_return == BookReturn.PLAYING:
		_book_return = BookReturn.FINISHED
	elif fx_state != 7:
		book.play("a001")

## Check both circles before their glyph updates, then replay the intro once.
func _step_book_return() -> void:
	if book == null:
		fx_state = 2
		return
	if _book_return == BookReturn.WAIT_GLYPHS:
		for ring: Ring in rings:
			if ring.arrived.has(false):
				return
		_book_return = BookReturn.PLAYING
		book.stop()
		book.play("a004")
	elif _book_return == BookReturn.FINISHED:
		book.play("a001")
		fx_state = 2

func _place_book() -> void:
	if book == null:
		return
	var o: Vector2 = book.sprite_frames.get_meta("offsets")[book.animation][book.frame]
	book.position = o + Vector2(0, -DEFAULT_H)

func _play_kira() -> void:
	if kira == null:
		return
	kira.visible = true
	kira.play("a005")
	var o: Vector2 = kira.sprite_frames.get_meta("offsets")["a005"][0]
	kira.position = o

func use_rect() -> Rect2:
	return Rect2(position.x - half_w, position.y - box_h, half_w * 2, box_h)

# 0x82399550 -> 0x82372980: the player's body centre as a point, all edges inclusive (switch.md).
func _inside(p: Node2D) -> bool:
	var r := use_rect()
	var pt: Vector2 = p.body_rect().get_center()
	return pt.x >= r.position.x and pt.x <= r.end.x and pt.y >= r.position.y and pt.y <= r.end.y

func _pressed() -> bool:
	if use_pressed.is_valid():
		return use_pressed.call()
	return InputMap.has_action("interact") and GameInput.just("interact")

func _physics_process(dt: float) -> void:
	_fx_process(dt)
	in_range = null
	if active and fx_state == 2:
		for p in players:
			if is_instance_valid(p) and p.get("dead") != true and _inside(p):
				in_range = p
				break
	if in_range != null and not menu_open and ActionPrompt.claim(in_range, ActionPrompt.KIND_BOOK, self):
		prompt.show_to(in_range)                       # the player shows it (0x108 -> 0x82461918): tail tip at his head
	else:
		prompt.visible = false
		ActionPrompt.release_all(self)
	if book != null:
		book.visible = not menu_open   # drawn all the time (0x82399b10), not only near the player
	if _open_t > 0.0:
		_open_t -= dt
		if _open_t <= 0.0:
			_show_grimoire()
	elif not menu_open and in_range != null and GameInput.menu_mode == 0 and prompt.can_confirm() and _pressed():
		open_menu(in_range)

func open_menu(p: Node2D) -> void:
	menu_open = true
	fx_state = 3
	GameInput.menu_mode = 1   # 0x82419e68: the pad drives the menu, Soma stands still; enemies, gimmicks and the clock run on
	_play_kira()
	SePlayer.play(SE_OPEN, p.position)   # SE 0xdd: the player's RT handler 0x825a1168 plays it as it sends 0x209 (not the fountain's own sound)
	_open_t = OPEN_TIME
	opened.emit(p)

func _show_grimoire() -> void:
	_open_t = -1.0
	grimoire = Grimoire.create(SaveData.current(), true, time_left_fn, SaveData.sel_char)   # V 2026-10-25: the in-stage book showed Soma for every character
	grimoire.closed.connect(close_menu)
	add_child(grimoire)

func close_menu(changed: bool = false) -> void:
	menu_open = false
	_open_t = -1.0
	grimoire = null
	fx_state = 7
	_book_return = BookReturn.WAIT_GLYPHS
	GameInput.menu_mode = 0   # restored on close (0x82417208)
	if changed:
		DebugInventory.resync()
	closed.emit(changed)
