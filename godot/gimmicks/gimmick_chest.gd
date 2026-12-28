# treasureBox (set.dat class; init 0x823a87a0, vtable 0x821e7700). docs/STAGES.md "treasureBox".
# Placement, RT open (interact), contents roll (0x823aa600 / 0x823a9cd0 / 0x823aa6d8), item to the opener (message 0x104).
#   GimmickChest.add_to(stage_objects, set_dat_object)   # one per set.dat treasureBox, joins group "chests"
# States (+0xe4, 0x823a8f78, docs/gimmicks/treasureBox.md): 2 hidden (boss chest, alpha 0), 3 fade in 2 s in the air, 4 fall (200 px/s^2, cap 400), 5 closed (glint, prompt),
# 6 opening (open anim, then the delivery), 7 open_end 3 s, 8 Mimic, 9 done. Appear ring + burst: ChestAppearRing (trail ribbon renderer + sprite sheet of id 0x25 INFERRED).
class_name GimmickChest extends Node2D

const BASE := [0, 1, 41, 51, 551, 1551, 1651, 1851, 1861, 2061, 2161, 2211, 2221, 2321, 7321, 8321, 8331]   # 0x821d4878
const PALETTE := [0, 0, 1, 2, 3, 4, 0]           # 0x821d57b8 byte 0 per type -> sprite palette shift (+0x148)
const SCORE := [200, 500, 300, 500, 1000, 800, 200]   # 0x82224060(n) on open, opener only (INFERRED score counter)
const WATER_OF_LIFE := 0x927                     # co-op blue chest (cat 13 idx 0x16)
const FALLBACK_ITEM := 7                         # empty pool: money id 7 (2000 gold)
const BOSS := 4
const MIMIC := 6                                 # type 6: init 0x823a87a0 spawns the Mimic ("mimi00") at the chest point, handle +0x160
const SE_OPEN := 0x24                            # SE_SYS_GET_TRESURE, open handler 0x823a9c20 (every chest, every console)
const SE_APPEAR := 0x214                         # state 2: looping SE while the boss chest appears / waits, stopped by the open
const PALETTE_GLINT := [6, 5, 5, 5, 5, 5, 6]     # 0x821d57b8 byte 1 per type: the glint palette
const S_HIDDEN := 2
const S_FADE := 3
const S_FALL := 4
const S_CLOSED := 5
const S_OPENING := 6
const S_OPEN_END := 7
const S_MIMIC := 8
const S_DONE := 9
const FADE_TIME := 2.0                           # state 3: alpha = int(t x 127.5), 255 at 2.0 s
const FALL_ACC := 200.0                          # state 4: v += 200 dt, clamped 0..400
const FALL_MAX := 400.0
const GLINT_WAIT := 3.0                          # state 5: wait before the glint palette (3.0 s; 0.5 s while the camera is in Full Screen = [0x8291d9cc]+0x10, evaluated every frame: GLINT_WAIT_FIT)
const GLINT_WAIT_FIT := 0.5
const GLINT_TOGGLE := 0.05
const GLINT_LEN := 0.2
const IDLE_TIME := 3.0                           # state 7: open_end drawn for 3 s, then state 9
const LOOP_REFRESH := 1.0                        # the looping SE position follows the chest every 1.0 s
const BLUE := 3
# Set-group pool tables, scan order of 0x823a9cd0: [category, group field, enable field]. cat 7 / 12 files INFERRED (record size + group values).
# The rows are ItemCatalog.table(category): base rows then the installed DLC rows at their local index (the exe walks the count of 0x8246d6a8).
const GROUP_TABLES := [[3, "o00", "o02"], [4, "o08", "o0a"], [5, "o3c", "o3e"], [6, "o36", "o38"], [7, "o34", "o36"], [12, "o32", "o34"], [13, "o08", "o0a"]]
# Character mask (u32 BE, bit kind-1) per category, 0x823c98b0: [hi field, lo field].
const MASKS := {3: ["o34", "o36"], 4: ["o10", "o12"], 5: ["o1e", "o20"], 6: ["o08", "o0a"], 7: ["o2a", "o2c"], 8: ["o2a", "o2c"], 9: ["o2a", "o2c"],
	10: ["o2a", "o2c"], 11: ["o2a", "o2c"], 12: ["o28", "o2a"]}

var type := 0
var p2 := -1
var p3 := -1
var pairs: Array = []                            # [[packed hi=category lo=index, weight], ...]
var flip := false                                # p1 -> +0xf4 = 2 (INFERRED: draw flip)
var opened := false                              # +0x128
var mimic: Node = null                           # +0x160 (type 6)
var dormant := false                             # boss chest before a player reaches the arena (DECISIONS 2026-10-24): hidden, not openable
var opener: Node2D                               # +0x168
var item := -1                                   # rolled item id
var coop := false                                # 0x8243f6d0: the online / co-op mode flag (2+ players here, StageSession.coop)
var state := S_CLOSED                            # +0xe4 (boss chest: S_HIDDEN until appear())
var floor_probe: Callable = Callable()           # (x, y) -> first solid floor y below, any distance (snapFloor 0x82377178 range 0)
var fall_target := 0.0                           # +0x170 / +0x174 y: max(y, floor_probe)
var _t := 0.0                                    # state timer +0xf8
var _v := 0.0                                    # fall speed +0x178
var _glint_t := 0.0
var _glint_on := false
var _loop: AudioStreamPlayer2D = null            # looping SE handle +0x19c
var _loop_t := 0.0
var _pending: Array = []                         # [[player, item id]] delivered when the open anim has ended (state 6)
var spr: AnimatedSprite2D
var prompt: ActionPrompt
const PROMPT := "Open chest"
var players: Array = []
var rng := RandomNumberGenerator.new()
var net_open: Callable = Callable()             # online (net/net_session.gd): (chest, player) -> true = open here; false = the host decides (solo: unset)
signal chest_opened(chest, player, item_id)
signal mimic_opened(chest: GimmickChest, player: Node2D)
signal boss_chest_opened(chest)                  # stage flag 0x100 -> result 1 (clear), COOP.md

static func add_to(so: Node, o: Dictionary) -> GimmickChest:
	var c := GimmickChest.new()
	var f: Dictionary = o.fields
	c.type = int(f.type)
	c.flip = bool(f.p1)
	c.p2 = int(f.p2)
	c.p3 = int(f.p3)
	c.pairs = f.pairs
	c.players = so.players
	var x := int(o.x)
	if c.type == BOSS:   # Init: position = (x, y) as placed (in the air), hidden; the fall target is the floor below (snapFloor range 0)
		c.position = Vector2(x, int(o.y))
		if so.hit:
			c.floor_probe = func(px: int, py: int) -> int: return so.snap_floor_bottom(px, py)
		c.fall_target = c.target_y()
		c.state = S_HIDDEN
		c.dormant = true
		c.visible = false
	else:
		c.position = Vector2(x, so.snap_floor(x, int(o.y)) if so.hit else int(o.y))   # snapFloor 0x82377178(x, y, 0x40), types 0..3, 5, 6
	c.z_index = DrawOrder.layer_depth(3, 14934.464 if c.type == BOSS else 5131.072)   # [0x82923730] = 5131.072 (behind enemies and players); type 4 = 15000 - 65.536 (just behind the players); read 2026-11-16
	so.add_child(c)
	c.build()
	return c

func build() -> void:
	add_to_group("chests")
	prompt = ActionPrompt.new(PROMPT)            # "Open chest" (text cat 12 idx 1141): the action window like "Open book"; shown on the press target only
	prompt.visible = false
	add_child(prompt)
	var dir := "res://assets/gimmicks/coffer"
	if not FileAccess.file_exists(dir + "/object.json"):
		return
	var sf := OpdLoader.load_object(dir)
	spr = StepSprite.new()
	spr.sprite_frames = sf
	spr.material = OpdLoader.make_material(dir)
	spr.material.set_shader_parameter("palette_offset", PALETTE[type] if type < PALETTE.size() else 0)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place)
	_play(anim_base())

# Boss chest without the boss (DECISIONS 2026-10-24): StageObjects keeps it hidden (state 2) and calls appear() when the boss has finished (message 0x215)
# or, without a boss, when a player enters its room.
func target_y() -> float:   # +0x174: max(y, floor below); the exe reads it in Init, Godot at the appear (the arena floors Gergoth breaks are gone by then; whether 0x82377178 sees them is open)
	if floor_probe.is_valid():
		return maxf(position.y, float(floor_probe.call(int(position.x), int(position.y))))
	return maxf(position.y, fall_target)

func falling() -> bool:
	return state == S_FADE or state == S_FALL

# State 2 -> 3 (0x823a8f78): looping SE 0x214, then the fade in the air and the fall.
func appear() -> void:
	if state != S_HIDDEN:
		return
	fall_target = target_y()
	state = S_FADE
	_t = 0.0
	_v = 0.0
	dormant = true
	visible = true
	modulate.a = 0.0
	_loop = SePlayer.play_loop(SE_APPEAR, position)
	_loop_t = 0.0
	_start_appear_fx()

# Appear effects (0x823aa948 two ring spawners at (x, y - 16) spinning +-1.8 pi/s, 0x823aaaf0 burst emitter radius 8, duration = fall time + 2 s, count trunc(duration x 20)).
# Burst objects (fix 13): see _burst_spark.
func fall_time() -> float:   # v += 200 dt capped at 400: sqrt(d / 100) while d <= 400, then 400 px/s
	var d := maxf(fall_target - position.y, 0.0)
	var cap_d := FALL_MAX * FALL_MAX / (2.0 * FALL_ACC)
	if d <= cap_d:
		return sqrt(2.0 * d / FALL_ACC)
	return FALL_MAX / FALL_ACC + (d - cap_d) / FALL_MAX

func _start_appear_fx() -> void:
	var host := get_parent()
	if host == null:
		return
	var at := position + Vector2(0.0, -16.0)
	for sgn in [1.0, -1.0]:
		rings.append(ChestAppearRing.spawn(host, at, ChestAppearRing.SPIN * sgn))
	var dur := fall_time() + FADE_TIME
	burst = FxBurst.start(host, at, 8.0, dur, int(dur * 20.0), _burst_spark)

const BURST_ANIMS := [0x1f, 0x1b, 0x23, 0x24]   # kind {0, 1, 2, 7} of the table 0x8222db70 {1f, 1b, 23, 1e, 1c, 25, 28, 24, 1d}: 25 % each
const BURST_SPEED := 64.0                       # 0x821d6c94
func _burst_spark(at: Vector2) -> void:   # appear-burst object (factory 0x8222a788, batch 5 read, fix 13): p_com00 anim of BURST_ANIMS, palette 6, layer 5
	var host := get_parent()
	if host == null:
		return
	var anim: int = BURST_ANIMS[randi() % 4]
	var sp := FxSprite.spawn_from(host, ChestAppearRing._frames if ChestAppearRing._frames != null else OpdLoader.load_object(FxSprite.DIR), Dust.shift_material(ChestAppearRing.PALETTE), anim, at, false)
	if sp == null:
		return
	var a := randf_range(1.0, 2.0) * PI / 3.0   # 60..120 deg: rising fan, no acceleration
	sp.vel = Vector2(cos(a), -sin(a)) * BURST_SPEED
	var s0 := randf_range(1.5, 2.0)
	sp.scale = Vector2.ONE * s0
	sp.grow = 0.5 / 0.5   # tween 0x822338e0(0.5, mode 5): grows by 0.5 (s0 -> s0 + 0.5) and fades out over 0.5 s
	sp.life = 0.5
	sp.fade_out = true
	sp.z_index = DrawOrder.FRONT

func _end_appear_fx() -> void:   # removed at the landing, and when the chest is freed
	for r in rings:
		if is_instance_valid(r):
			r.queue_free()
	rings = []
	if burst != null and is_instance_valid(burst):
		burst.queue_free()
	burst = null

var rings: Array = []
var burst: FxBurst = null

func _exit_tree() -> void:
	_end_appear_fx()

# Debug / legacy: straight to the closed state on the floor (no appear sequence).
func set_dormant(on: bool) -> void:
	if on:
		state = S_HIDDEN
		dormant = true
		visible = false
		return
	if state <= S_FALL:
		fall_target = target_y()
		if type == BOSS:
			position.y = fall_target
		_enter_closed()
	visible = true

func _enter_closed() -> void:
	state = S_CLOSED
	_end_appear_fx()
	dormant = false
	visible = true
	modulate.a = 1.0
	_t = 0.0
	_glint_t = 0.0
	_glint_on = false

# Anim +0x13c: 0 (small chest, palette 0 cells) for types 0/6, else 4 (big chest); +1 = open, +3 = open_end.
func anim_base() -> int:
	return 0 if type == 0 or type == 6 else 4

func _play(a: int) -> void:
	if spr == null:
		return
	var n := "a%03d" % a
	spr.sprite_frames.set_animation_loop(n, false)
	spr.play(n)
	_place()

func _place() -> void:
	SpriteFlip.place(spr, spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame], flip)   # mirrored about the chest origin (task 65; was flipped in place)

# Open area +0x118..+0x124 (Init 0x823a87a0): (x - 26, floor - 32) .. (x + 26, floor). The prompt range (region slot 0x823a8cd0, state 5).
func area() -> Rect2:
	return Rect2(position + Vector2(-26, -32), Vector2(52, 32))

# Feet-point test (stand-ins without a body box): a standing player's feet are exactly on the floor line (y == chest y), which Rect2.has_point
# excludes (end is exclusive): inclusive on every edge.
func in_area(pt: Vector2) -> bool:
	var r := area()
	return pt.x >= r.position.x and pt.x <= r.end.x and pt.y >= r.position.y and pt.y <= r.end.y

# Region slot test 0x82372980: the local player's body CENTRE (0x82448730) as a point in the open area, all edges inclusive (switch.md),
# the player not dead (vt+0x9c) and able to act (the 0x10e handler's gate 0x82449450(p, 1, 0, 1): `Player.exe_can_act()`, not a skeleton (vt+0xa8), no art, swap,
# grab or possession). A stand-in without body_rect (tests) uses its position as the point.
## A remote press can precede the latest movement update. Translate only the
## reach probe to the reported position, leaving the player's transform intact.
func reaches(p: Node2D, offset: Vector2 = Vector2.ZERO) -> bool:
	if p.get("dead") == true:
		return false
	if p.has_method("exe_can_act") and not p.exe_can_act():
		return false
	if p.has_method("body_rect"):
		return in_area(p.body_rect().get_center() + offset)
	return in_area(p.position + offset)

# RT press: one press opens at most one chest, the closest chest with a player inside its area (rule not in the docs: task 37 open questions).
static var _press_latched := false               # a press already opened a chest; cleared when RT is released

# Prompt: only the press target shows it, so one prompt at a time; hidden when the player leaves the area or the chest is opened.
# The live Mimic of a type 6 chest (+0x160; the handle is dropped when the Mimic is gone, 0x823a94d0: then it is an ordinary chest).
func _mimic_alive() -> bool:
	return mimic != null and is_instance_valid(mimic) and not mimic.removed

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))   # measured frame time clamped to 2/59.94 (exe 0x82222c08)
	if state != S_CLOSED:
		prompt.visible = false
		return
	var best := press_target_cached(get_tree()) if not opened else []
	if not best.is_empty() and best[0] == self:
		prompt.show_to(best[1])
	else:
		prompt.visible = false
		ActionPrompt.release_all(self)
	if not InputMap.has_action("interact"):
		return
	if not GameInput.held("interact"):
		_press_latched = false
		return
	if _press_latched or not prompt.can_confirm() or not GameInput.just("interact"):
		return
	_press_latched = true
	try_open(best[1])

# Update 0x823a8f78 (state +0xe4). The prompt / press stay in _physics_process (region slot).
func step(dt: float) -> void:
	if _loop != null:   # the looping SE follows the chest every 1.0 s
		_loop_t += dt
		if _loop_t >= LOOP_REFRESH:
			_loop_t = 0.0
			SePlayer.move_loop(_loop, SePlayer.cue(SE_APPEAR), global_position)
	if type == MIMIC and _mimic_alive() and visible and mimic.state != EnemyMimic.S_HIDDEN and state <= S_MIMIC:   # state 8: Mimic state != 0 -> u16 +0xe = 0, state 9
		visible = false
		dormant = true
		state = S_DONE
		return
	match state:
		S_FADE:   # alpha = int(t x 127.5); 255 at 2.0 s -> fall
			_t += dt
			if _t >= FADE_TIME:
				modulate.a = 1.0
				state = S_FALL
				_v = 0.0
			else:
				modulate.a = float(int(_t * 127.5)) / 255.0
		S_FALL:   # v += 200 dt, 0..400; y += v dt; at the target: position = target, closed
			_v = clampf(_v + FALL_ACC * dt, 0.0, FALL_MAX)
			position.y += _v * dt
			if position.y >= fall_target:
				position.y = fall_target
				_enter_closed()
		S_CLOSED:
			if not opened:
				_glint(dt)
		S_OPENING:   # the open anim has ended: the delivery (score / roll / pickup / SE, here the item to the player), then open_end
			_t += dt
			if _t >= _anim_len(anim_base() + 1):
				for d in _pending:
					_give(d[0], d[1])
				_pending = []
				state = S_OPEN_END
				_t = 0.0
				_play(anim_base() + 3)
		S_OPEN_END:
			_t += dt
			if _t >= IDLE_TIME:
				state = S_DONE

# Wait +0x158 re-evaluated every frame (0x823a93c4..0x823a93f8): 0.5 s while the camera is in Full Screen mode (fit flag), else 3.0 s (no controller = 3.0).
var fit_override = null   # tests: bool replaces the camera's fit flag
func glint_wait() -> float:
	var fit := false
	if fit_override != null:
		fit = bool(fit_override)
	elif is_inside_tree():
		var c := get_viewport().get_camera_2d()
		fit = c is PlayerCamera and c.fit
	return GLINT_WAIT_FIT if fit else GLINT_WAIT

# State 5 glint (0x823a93b0): after the wait the glint palette; from 0.05 s on the two palettes swap on every update; at 0.2 s the first one is back and the wait restarts.
func _glint(dt: float) -> void:
	_t += dt
	if not _glint_on:
		if _t >= glint_wait():
			_glint_on = true
			_glint_t = 0.0
			_set_palette(true)
		return
	_glint_t += dt
	if _glint_t >= GLINT_LEN - 0.001:
		_glint_on = false
		_t = 0.0
		_set_palette(false)
	elif _glint_t >= GLINT_TOGGLE - 0.001:
		_set_palette(not glint_palette)

var glint_palette := false                      # the palette shown now (true = glint pair)
func _set_palette(glint: bool) -> void:
	glint_palette = glint
	if spr != null and spr.material != null:
		var i := mini(type, PALETTE.size() - 1)
		spr.material.set_shader_parameter("palette_offset", PALETTE_GLINT[i] if glint else PALETTE[i])

# Seconds of an animation of the chest OPD (frame durations / tick rate); 0 without the sprite (tests without assets).
func _anim_len(a: int) -> float:
	if spr == null:
		return 0.0
	var sf := spr.sprite_frames
	var n := "a%03d" % a
	if not sf.has_animation(n):
		return 0.0
	var ticks := 0.0
	for i in sf.get_frame_count(n):
		ticks += sf.get_frame_duration(n, i)
	return maxf(ticks - 1.0, 0.0) / sf.get_animation_speed(n)   # 0x823d3330 / 0x823d3460

# One prompt slot per player (+0xb98, treasureBox.md "Chest choice", fix 12): the chest whose 0x10e created the player's prompt keeps it while the player still reaches
# its area (the closing state 5 / 6 is INFERRED = the player left the area); otherwise the first chest in object order (the group order) that the player reaches takes it.
static var _owner := {}   # player -> chest that holds its prompt

# press_target() once per physics frame for all chests (M6/01: every closed chest called it each frame, chests x chests x players; ~1 ms per step
# with ~20 chests). Only cached inside an engine physics frame, so tests that call _physics_process by hand still get a fresh answer.
static var _pt_frame := -1
static var _pt_best := []
static func press_target_cached(tree: SceneTree) -> Array:
	if not Engine.is_in_physics_frame():
		return press_target(tree)
	var f := Engine.get_physics_frames()
	if f != _pt_frame or (not _pt_best.is_empty() and not is_instance_valid(_pt_best[0])):
		_pt_frame = f
		_pt_best = press_target(tree)
	return _pt_best

# [chest, player] of the chest that has the prompt of a player reaching its open area (the closest such player when several), or [].
static func press_target(tree: SceneTree) -> Array:
	var best := []
	var best_d := INF
	var seen := {}
	var chests := tree.get_nodes_in_group("chests")
	for c in chests:
		if c.opened or c.state != S_CLOSED:
			continue
		for p in c.players:
			if not is_instance_valid(p) or seen.has(p):
				continue
			seen[p] = true
			var own = _owner.get(p)
			if own == null or not is_instance_valid(own) or own.opened or own.state != S_CLOSED or not own.reaches(p):
				own = null
				for c2 in chests:
					if not c2.opened and c2.state == S_CLOSED and p in c2.players and c2.reaches(p):
						own = c2
						break
			if own == null:
				_owner.erase(p)
				continue
			_owner[p] = own
			if not ActionPrompt.claim(p, ActionPrompt.KIND_CHEST, own):   # another kind of prompt (a lever) holds the player's slot
				continue
			var d: float = p.position.distance_to(own.position)
			if d < best_d:
				best_d = d
				best = [own, p]
	return best

# Open handler 0x823a9c20 (first 0x209 only): SE 0x24 at the chest on every console, opener, the loop SE stopped, the open anim, the boss flag.
func open_state(p: Node2D) -> void:
	opened = true
	opener = p
	ActionPrompt.release_all(self)   # the prompt closes with the chest
	SePlayer.play(SE_OPEN, position)
	SePlayer.stop(_loop)
	_loop = null
	if type == BOSS:
		boss_chest_opened.emit(self)
	state = S_OPENING
	_t = 0.0
	_play(anim_base() + 1)

# The item for this console's player, delivered when the open anim has ended (state 6).
func queue_give(p: Object, id: int) -> void:
	if state == S_OPENING:
		_pending.append([p, id])
	else:
		_give(p, id)

## Wake the linked enemy without emitting an item or score event. A puppet
## snapshot may already have hidden the chest when the opener arrives.
func open_mimic(p: Node2D) -> bool:
	if type != MIMIC or not _mimic_alive() or opened:
		return false
	opened = true
	opener = p
	SePlayer.play(SE_OPEN, position)
	if state != S_DONE:
		state = S_MIMIC
	mimic.wake()
	mimic_opened.emit(self, p)
	return true


## The first opener wins. Online, wait for the host before waking a Mimic or rolling loot.
func try_open(p: Node2D, char_kind := 1, lck := -1.0, thief := -1, soul_eater := -1) -> bool:
	if opened or state != S_CLOSED or not reaches(p):
		return false
	if net_open.is_valid() and not net_open.call(self, p):
		return false
	if open_mimic(p):
		return true
	var equip: Variant = p.get("equip_stat")
	var st: Dictionary = equip if equip is Dictionary else {}
	if lck < 0.0:   # opener's LCK (base + armour bonus), Thief Ring (stat 0x0e) and Soul Eater Ring (0x0a) counts, read when the chest is set up (0x823a8cd0 tail)
		lck = float(p.get("lck")) + float(p.get("lck_bonus")) if p.get("lck") != null and p.get("lck_bonus") != null else 0.0
	if thief < 0:
		thief = int(st.get(0x0e, 0))
	if soul_eater < 0:
		soul_eater = int(st.get(0x0a, 0))
	if type == BLUE and coop:
		item = WATER_OF_LIFE                     # state 1: message 0x927 path, no roll
	else:
		item = roll(char_kind, lck, thief, soul_eater)
	open_state(p)
	_pending.append([p, item])
	chest_opened.emit(self, p, item)             # score + the online relay at once; the player sees the item at the delivery
	return true

# Chest item SE (state 6): money 0x124, cat 3-4 0x27, cat 5-12 0x29, any other (0, 2, 13, 14) 0x26.
static func chest_se(id: int) -> int:
	var c := category(id)
	if c == 1:
		return Pickup.SE_MONEY
	if c == 3 or c == 4:
		return 0x27
	if c >= 5 and c <= 12:
		return 0x29
	return 0x26

# Delivery (state 6, opener's console): the item to the player, its SE at the chest, the display pickup rising from (x, y - 16), the name notice.
func _give(p: Object, id: int) -> void:
	SePlayer.play(chest_se(id), position)
	PhraseBubble.show_item(p, id)                   # name notice above the opener (0x82460f40)
	if is_inside_tree() and get_parent() != null:
		var pk := Pickup.new()                   # 0x82377e78(x, y - 16, item, 8): display only (update 0x82374960)
		pk.id = id
		pk.flags = 8
		pk.position = position + Vector2(0, -16)
		get_parent().add_child(pk)
	if id == WATER_OF_LIFE:
		CoopDeath.pick_up(p as Node2D, id)       # 0x82460f40: a held flag, never an inventory entry; a skeleton's pickup is lost (M5/10)
	elif Pickup.GOLD.has(id) or Pickup.HEART_MP.has(id):
		Pickup.apply(p, id)
	elif p.get("save") is SaveData:
		p.save.acquire(id, 1)                    # save byte 0x1400 + id (docs/SAVE.md)
	elif "inventory" in p:
		p.inventory.append(id)                   # test stubs without a save

# ---- contents
static func category(id: int) -> int:
	for i in 16:
		if id < BASE[i + 1]:
			return i
	return 0

# 0x823c98b0(item, character kind).
static func allowed(id: int, kind: int) -> bool:
	var c: int = category(id)
	if c <= 2 or c == 14:
		return true
	if c == 13:
		return id - BASE[13] != 0x3e or kind == 8 or kind == 9
	if not MASKS.has(c):
		return false                             # personal skills (cat 15) have no mask column
	var m: Array = MASKS[c]
	var recs := ItemCatalog.table(c)
	var i: int = id - BASE[c]
	if i < 0 or i >= recs.size() or recs[i].is_empty():   # empty = a DLC row whose package is not installed
		return false
	var mask: int = (int(recs[i][m[0]]) & 0xffff) << 16 | (int(recs[i][m[1]]) & 0xffff)
	return mask & (1 << (kind - 1)) != 0

# Pool, built when the open anim ends (state 1): weighted set.dat pairs (0x823aa600, weight x10), then every item of
# set group p2 then p3 (0x823a9cd0, weight 0); empty pool -> item 7.
func pool(kind: int) -> Array:
	var out := []
	for pr in pairs:
		var w: int = int(pr[0])
		var id: int = BASE[(w >> 16) & 0xffff] + (w & 0xffff) if ((w >> 16) & 0xffff) < BASE.size() else 0
		if allowed(id, kind) and int(pr[1]) != 0:
			out.append([id, int(pr[1]) * 10])
	var weighted := out.size()
	for g in [p2, p3]:
		if g < 0:
			continue
		for t in GROUP_TABLES:
			var recs := ItemCatalog.table(t[0])
			for i in recs.size():
				if int(recs[i].get(t[1], -1)) == g and int(recs[i].get(t[2], 0)) != 0 and allowed(BASE[t[0]] + i, kind):
					out.append([BASE[t[0]] + i, 0])
	if out.is_empty():
		out.append([FALLBACK_ITEM, 0])
	return [out, weighted]

# Roll 0x823aa6d8. thief = Thief Ring count (+0x12c), soul_eater = Soul Eater Ring count (+0x130), both capped 2; lck clamped 0..300 (+0x134).
func roll(kind: int, lck: float, thief: int, soul_eater: int) -> int:
	var pl := pool(kind)
	var entries: Array = pl[0]
	var weighted: int = pl[1]
	thief = mini(thief, 2)
	soul_eater = mini(soul_eater, 2)
	var luck := clampi(int(lck), 0, 300)
	var div := 1 if thief + soul_eater == 0 else (2 if thief + soul_eater == 1 else 4)
	var ws := []
	var total := 0
	for i in weighted:
		var w: int = entries[i][1]
		var c: int = category(entries[i][0])
		if c in [1, 2, 13, 14]:
			w = maxi(w / div, 1)                 # money / hearts / consumables get rarer with the rings
		else:
			w += luck
			for k in (soul_eater if c == 6 else thief):
				w = (w + 20) * 12 / 10
		ws.append(w)
		total += w
	var r := rng.randi_range(0, maxi(total, 10000) - 1)   # 0x825c08c8(0, max(sum, 10000)); value % n: the end is exclusive (CONFIRMED)
	var cum := 0
	for i in weighted:
		cum += ws[i]
		if cum > r:
			return entries[i][0]
	if entries.size() > weighted:
		return entries[weighted + rng.randi_range(0, entries.size() - weighted - 1)][0]
	return entries[0][0] if entries[0][0] != 0 else FALLBACK_ITEM
