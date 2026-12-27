# Money / heart pickups and the candle drop roll (docs/ATTACK_AND_CANDLES.md "What drops", COMBAT.md "Pickups").
# Pickup ids: 1..7 money (gold), 0x29 / 0x2a hearts (5 / 15 MP). Collected when Soma's body rect touches it.
# Motion/lifetime from the original update functions (docs/STAGES.md "setItem" pickup flags, COMBAT.md "Pickups"): generic fall 0x82374718, small heart wave 0x82374440.
# Look: money / hearts = p_com00 anim + palette from the 7-byte tables 0x821d7da4 / 0x821d7d94 (draw 0x82373ea0), items = 16x16 icon tile (0x82373fb8).
# Gap: item icon quad placement (INFERRED: tile centred, bottom on the floor).
class_name Pickup extends Node2D
const GOLD := {1: 1, 2: 10, 3: 50, 4: 100, 5: 500, 6: 1000, 7: 2000}    # 0x823c9c98
const HEART_MP := {0x29: 5, 0x2a: 15}                                     # 0x8245bca8
const GOLD_MAX := 99999999                                                # 0x5f5e0ff
const GRAVITY := 500.0                                                    # 0x821cbb08 (state 2 of 0x82374718)
const MAX_STEP := 12.0                                                    # 0x821bf80c: fall per frame clamp
const LIFE := 5.0                                                         # 0x821d8700 (flag 4: 30 s 0x821bfa84, flag 8: 2.5 s 0x821d4ac4)
const FADE_RATE := 2.0                                                    # 0x821d8f38: alpha = 1 - t * 2, so 0.5 s fade, then removed
const HEART_SMALL := 0x29                                                 # item index 0 of category 2: wave update 0x82374440 (the large heart falls like every other pickup)
const WAVE_PERIOD := 2.0                                                  # sin(2 pi frac(t * 0.5)) * 16 (0x82103838, 0x828f7350, 0x821bdd38), descent 16 px/s
const WAVE_AMP := 16.0
const SE_MONEY := 0x124
const SE_TREASURE := 0xb7      # use sound of a category 14 treasure (0x8245b100)
# Konami Man and Vic Viper (update 0x82374bb8, set by the ctor 0x82373940): they cross the map at one height, through terrain, to the far edge.
const FLYERS := [7321, 7325]
const FLY_ACC := 300.0         # 0x821d9470
const FLY_STEP := 8.0          # 0x821c0328: px per update at most
const FLY_PAST := 32.0
const COM := "res://assets/fx/common/com00"
# Money rows (ids 1..7, table 0x821d7da4): [anim, palette shift, rect half width, y offset byte 6, rect bottom byte 5]; anim 39 = ani_coin, 38 = ani_dol (bag). Hearts (table 0x821d7d94): 0x29 anim 42, 0x2a anim 41.
const MONEY_LOOK := [[39, 2, 8, 4, 6], [39, 4, 8, 4, 6], [39, 6, 8, 4, 6], [39, 0, 8, 4, 6], [38, 0, 10, -1, 0], [38, 3, 10, -1, 0], [38, 254, 10, -1, 0]]
const HEART_LOOK := {0x29: [42, 0, 8, 4, 6], 0x2a: [41, 0, 10, 5, 8]}
# Icon sheets by category (0x82595a68): weapon 3, armour 4, 5..12 sub sheet, rest item sheet; icon index = record field (0x823c9448)
const ICON_FIELD := {3: "o2c", 4: "o40", 5: "o16", 6: "o30", 7: "o2e", 8: "o2e", 9: "o2e", 10: "o2e", 11: "o2e", 12: "o2c", 13: "o30", 14: "o30"}   # cat 14 case 0xe of 0x823c9448 reads rec+0x30
static var _com: SpriteFrames
static var _com_mat: ShaderMaterial
var _look: Array = []
var _spr: AnimatedSprite2D
var _icon: Sprite2D

var id := 0
var players: Array = []               # all players that may collect it (first touch in slot order is credited)
var player: Node2D                    # needs: position (feet), gold, mp, max_mp, mp_recovery
var local_only_of: Node = null        # StageObjects: online (net_act set) only this console's local player can take it (0x82374ed0 applies the pickup message to the local player only)
var hit: StageHit
var vy := 0.0
var done := false
var persistent := false               # spawn flag bit 0 (placed items, setItem): never expires
var flags := 0                        # spawn flags +0x30: 4 = 30 s life, 8 = 2.5 s, 2 = not collectible until it has landed
var _rise := 0.0                      # display pickup (flag 8): px risen so far
var _y0 := 0.0
var _flick := false
var _state := 0                       # 0 fall / wave, 4 rest, 5 fade (original states)
var _t := 0.0
var _x0 := 0.0
var _landed := false
var _fly_dir := 0                     # FLYERS: +1 / -1, taken from the half of the map it starts in
var _fly_v := 0.0
signal collected(pickup, player)

func _init() -> void:
	z_index = DrawOrder.PICKUP   # over the characters, behind the other layer-5 objects (formats/draw_order.gd)

func _ready() -> void:
	_build_look()
	if local_only_of == null:   # M5/34: every pickup under an online stage (candle, break wall, enemy drops) is made per console for its own player and the collect
		var a := get_parent()   # handler 0x82374ed0 applies to the local player only: a remote copy touching it must not take this console's player's item
		while a != null and not ("net_act" in a):
			a = a.get_parent()
		local_only_of = a

# Hurt gold drop 0x82452df0 (SO-P4, Mimic): n coins (id 1, flags 2) around the point: x = px + (i x 2L) / (n - 1) - L (integer steps, L = 4 for n < 4 else 8; the single
# coin of n = 1 at px), y = py + a random int in -8..7 (0x825c08c8(-8, 8)). Returns at once in Survival (0x82223348 mode 2). The point is the player effect point (+0x8ec / +0x8f0, INFERRED = the body centre).
static func spawn_hurt_coins(parent: Node, owner_player: Node2D, n: int, at: Vector2) -> Array:
	var out: Array = []
	if n <= 0 or parent == null or StageSession.survival():
		return out
	var l := 4 if n < 4 else 8
	for i in n:
		var x := int(at.x)
		if n > 1:
			x += (i * 2 * l) / (n - 1) - l
		var pk := Pickup.new()
		pk.id = 1
		pk.flags = 2
		pk.position = Vector2(x, int(at.y) + randi_range(-8, 7))
		pk.player = owner_player
		pk.players = parent.players if "players" in parent else [owner_player]
		if "hit" in parent:
			pk.hit = parent.hit
		parent.add_child(pk)
		if "pickups" in parent:
			parent.pickups.append(pk)
		out.append(pk)
	return out

static func icon_texture(item_id: int) -> Texture2D:
	var cat := GimmickChest.category(item_id)
	if not ICON_FIELD.has(cat):
		return null
	var d := ItemDef.of(item_id)
	if d == null:
		return null
	var sheet := "weapon" if cat == 3 else ("armor" if cat == 4 else ("item" if cat == 13 or cat == 14 else "sub"))
	var path := "res://assets/gimmicks/icon/icon00_%s.png" % sheet
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path)
	var idx := int(d.row.get(ICON_FIELD[cat], 0))
	var cols := int(tex.get_width()) / 16
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2((idx % cols) * 16, (idx / cols) * 16, 16, 16)
	return at

func _build_look() -> void:
	_look = []
	if GOLD.has(id):
		_look = MONEY_LOOK[id - 1]
	elif HEART_LOOK.has(id):
		_look = HEART_LOOK[id]
	if not _look.is_empty():
		if not FileAccess.file_exists(COM + "/object.json"):
			return
		if _com == null:
			_com = OpdLoader.load_object(COM)
			_com_mat = OpdLoader.make_material(COM)
		_spr = AnimatedSprite2D.new()
		_spr.sprite_frames = _com
		_spr.material = _com_mat.duplicate()
		_spr.material.set_shader_parameter("palette_offset", int(_look[1]))
		_spr.centered = false
		add_child(_spr)
		_spr.frame_changed.connect(_place)
		_spr.play("a%03d" % int(_look[0]))
		_place()
		return
	var tex := icon_texture(id)
	if tex != null:
		_icon = Sprite2D.new()
		_icon.texture = tex
		_icon.centered = false
		_icon.position = Vector2(-8, -16)
		add_child(_icon)

func _place() -> void:   # sprite origin = pickup point lifted by the table's y offset (probe offset +0x60, 0x82374e30)
	_spr.position = Vector2(0, -float(_look[3])) + _com.get_meta("offsets")[_spr.animation][_spr.frame]

# Candle drop decision 0x82382ca0. heart_mode = flags&4 == 0 and MP < max MP. rings/brooches = equipped Gold Ring / Heart Brooch counts.
static func roll(flags: int, heart_mode: bool, rings: int, brooches: int, rng: RandomNumberGenerator) -> int:
	if heart_mode:
		return 0x2a if rng.randi() % 1000 < 250 * brooches else 0x29
	var v: int
	if flags & 2:        # 0x82382ca0: flags bit 1 -> 7; bit 0 -> rings + 4 (no random term); else rings + ((rand >> 4) & 0xff) % 3 + 1
		v = 7
	elif flags & 1:
		v = rings + 4
	else:
		v = rings + ((rng.randi() >> 4) & 0xff) % 3 + 1
	return clampi(v, 1, 7)

# Collect effect on the player object.
static var on_collect: Callable = Callable()   # score hook (stage_session.gd: gold score 0x8246113c)

static func apply(p: Object, pid: int) -> void:
	if on_collect.is_valid():
		on_collect.call(pid, p)
	if GOLD.has(pid):
		p.gold = clampi(p.gold + GOLD[pid], 0, GOLD_MAX)
	elif GimmickChest.category(pid) == 13 and p is Node2D and ItemDef.of(pid) != null:
		UseItem.collect(p, ItemDef.of(pid))   # message byte +0x18 = 1 for categories 2 / 13 / 14 (0x82374ed0): used at once, never stored (0x82460f40 -> 0x8245b100(inv, id, 0))
	elif GimmickChest.category(pid) == 14 and p.get("save") is SaveData:   # +5000 score (on_collect) and nothing else: every effect field of the 12 records is 0
		p.save.mark_seen(pid)
		SePlayer.play(SE_TREASURE, p.position if p is Node2D else null)
	elif not HEART_MP.has(pid) and p.get("save") is SaveData:
		p.save.acquire(pid, 1)    # item pickup: save byte 0x1400 + id (0x82459050 -> 0x82224b48, docs/SAVE.md)
	elif not HEART_MP.has(pid) and "inventory" in p:
		p.inventory.append(pid)   # test stubs without a save
	elif HEART_MP.has(pid):
		var amount := int(HEART_MP[pid] * (1.0 + p.mp_recovery * 0.01))
		p.mp = minf(p.mp + amount, p.max_mp)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)   # measured frame time clamped to 2/59.94 (exe 0x82222c08, roadmap M1/08)
	if done:
		return
	if flags & 8:   # flag 8 = the display pickup of the chest delivery (update 0x82374960): no fall, no collect call
		_step_display(dt)
		return
	if _state == 0:
		if id in FLYERS and hit != null:
			_step_fly(dt)
		elif hit == null:
			_land()
		elif id == HEART_SMALL:   # 0x82374440 state 1: sway x +-16 over 2 s, sink 16 px/s, rest on the first floor (jump-through floors too)
			if _t == 0.0:
				_x0 = position.x
			_t += dt
			var ph := _t / WAVE_PERIOD
			var to := Vector2(_x0 + sin((ph - floorf(ph)) * TAU) * WAVE_AMP, position.y + WAVE_AMP * dt)
			var lift := hit.floor_ofs(int(to.x), int(to.y), false, true)
			position = to if lift == 0 else Vector2(position.x, to.y + lift)   # the x of the landing update is not taken over
			if lift != 0:
				_land()
		else:   # 0x82374718 state 2: vy += 500 dt, step = vy dt clamped to 12 px; the floor probe 0x823c2d80 counts jump-through floors and room objects, and lifts it out
			vy += GRAVITY * dt
			position.y += minf(vy * dt, MAX_STEP)
			var lift := hit.floor_ofs(int(position.x), int(position.y), false, true)
			position.y += lift
			if lift != 0:
				_land()
	elif _state == 4 and not (persistent or flags & 1):   # rest: life 5 s (flag 4 30 s, flag 8 2.5 s), then fade
		_t += dt
		if _t >= _life():
			_state = 5
			_t = 0.0
	elif _state == 5:   # alpha = 1 - t * 2; removed when it reaches 0 (still collectible while fading)
		_t += dt
		if _t * FADE_RATE >= 1.0:
			done = true
			queue_free()
			return
		modulate.a = 1.0 - _t * FADE_RATE
	if flags & 2 and not _landed:   # flag 2: collectible only after landing
		return
	var cands: Array = players if not players.is_empty() else ([player] if player != null else [])
	if local_only_of != null and local_only_of.net_act.is_valid():   # each console keeps its own copy; only its own player takes it
		var lp: Node2D = local_only_of.local_player()
		cands = [lp] if lp != null else []
	for q in cands:
		var cb: Rect2 = q.col_box() if is_instance_valid(q) and q.has_method("col_box") else Rect2(-4, -44, 8, 43)   # a stand-in without a collision rect (tests) gets the default body
		if is_instance_valid(q) and q.get("dead") != true and not SkeletonForm.is_skeleton(q) and Rect2(q.position + cb.position, cb.size).intersects(pick_rect()):
			apply(q, id)
			collect_sound(id, position)
			PhraseBubble.show_item(q, id)
			collected.emit(self, q)
			done = true
			queue_free()
			return

# Update 0x82374960 (read for treasureBox, docs/gimmicks/treasureBox.md): rises with speed (30 - rise) x 2.5 for 0.4 s, opaque; then the alpha flickers 1 / 0.5 per
# frame until 0.4 s before the end of its 2.5 s life, then fades smoothly (alpha = time left x 2.5), then freed. No collect call (display only, INFERRED from the listing: no player test).
const DISPLAY_LIFE := 2.5
const DISPLAY_RISE_TIME := 0.4
const DISPLAY_RISE := 30.0
const DISPLAY_RATE := 2.5
func _step_display(dt: float) -> void:
	if _t == 0.0:
		_y0 = position.y
	_t += dt
	if _t >= DISPLAY_LIFE:
		done = true
		queue_free()
		return
	if _t < DISPLAY_RISE_TIME:
		_rise += (DISPLAY_RISE - _rise) * DISPLAY_RATE * dt
		position.y = _y0 - _rise
		return
	if _t >= DISPLAY_LIFE - 0.4:
		modulate.a = (DISPLAY_LIFE - _t) * DISPLAY_RATE
		return
	_flick = not _flick
	modulate.a = 0.5 if _flick else 1.0

func _step_fly(dt: float) -> void:
	var w := float(hit.w * 16)
	if _fly_dir == 0:
		_fly_dir = 1 if position.x < w * 0.5 else -1
	_fly_v += FLY_ACC * dt
	position.x += minf(_fly_v * dt, FLY_STEP) * _fly_dir
	if position.x > w + FLY_PAST if _fly_dir > 0 else position.x < -FLY_PAST:
		_state = 5
		_t = 0.0

func _land() -> void:
	vy = 0.0
	_landed = true
	_state = 4
	_t = 0.0

func _life() -> float:
	return 30.0 if flags & 4 else (2.5 if flags & 8 else LIFE)

# Collect sound by category (0x82374ed0): money 0x124, hearts 0x23, cat 3-4 0x27, cat 5-12 0x29, use items 0x28, cat 14 0x25, else 0x26.
static func collect_se(item_id: int) -> int:
	var cat := GimmickChest.category(item_id)
	if cat == 1:
		return SE_MONEY
	if cat == 2:
		return 0x23
	if cat == 3 or cat == 4:
		return 0x27
	if cat >= 5 and cat <= 12:
		return 0x29
	if cat == 13:
		return 0x28
	if cat == 14:
		return 0x25
	return 0x26

static func collect_sound(item_id: int, pos = null) -> void:
	SePlayer.play(collect_se(item_id), pos)

func _draw() -> void:
	if _spr != null or _icon != null:
		return
	draw_circle(Vector2(0, -8), 6.0, Color(1, 0.85, 0.2) if GOLD.has(id) else Color(0.9, 0.2, 0.3))

func pick_rect() -> Rect2:   # collect box (0x82374ed0): look table bytes 2..5 about the sprite point (this node's point minus the y offset), items 16 x 16; the F3 overlay draws it
	if _look.is_empty():
		return Rect2(position + Vector2(-8, -16), Vector2(16, 16))
	var hw := float(_look[2])
	return Rect2(position + Vector2(-hw, -16.0 - float(_look[3])), Vector2(hw * 2.0, 16.0 + float(_look[4])))
