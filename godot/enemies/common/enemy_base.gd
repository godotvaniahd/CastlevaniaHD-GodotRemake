# Base enemy per docs/ENEMY_AI.md (vtable 0x821e1500). Subclasses override _init_state (vt+0x68), _think (vt+0x70),
# _on_hit_alive (vt+0x84), _on_death (vt+0x88), _reset (vt+0x78). Units: px, px/s, dt seconds.
# Boxes: box 0 = body, box 1 = contact (1 box = both), see hurt_boxes() / contact_boxes().
class_name EnemyBase extends Node2D
signal died(enemy)

var asset_dir := ""
var stats: Dictionary = {}            # enemy.json "stats" (EnemyParam row)
var boss := false                     # +0xec
var max_hp := 1.0                     # +0x9c
var hp := 1.0                         # +0x98
var min_rehit := 0.0                  # DLC DLL `vt+0x2a4(t, 1)`: the shortest re-hit time (s) a player attack gets on this enemy (host 0x82254240; CharacterAttack._rehit_for)
var atk := 0.0                        # +0xa8 contact damage power
var def := 0.0                        # +0xb0
var resist: Array = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]   # rec+0x30.. s16 x11, filled in setup
var origin_shift := Vector2.ZERO     # art-space shift to the feet-centre anchor for OPDs whose frames use a canvas origin (ya_skl)
var art_dir := -1                     # direction the OPD art faces (V: zombies walked backwards with right-facing art; enemy art faces left)
var hit: StageHit = null              # stage collision for ground walkers
var is_solid: Callable = Callable()  # stage point probe (StageHit.point, set by stage_objects; tests inject their own)
var fall_v := 0.0
var fall_t := 0.0                     # base fall timer T (0x82244bbc)
# BT-1 (docs/ENEMY_AI.md "Base terrain per class"): the base collision `0x82243ea8` has one caller, the base Tick, so every class that registers probes goes
# through this one path. A class sets `exe_terrain` (EnemyTerrain, probes from its Init: add_foot / add_wall / add_head / register_frame_box) and `exe_pt`
# (the exe object point = position + exe_pt); the frame is then mover vt+0x74 (exe_terrain.move, 8 px cap) -> Think -> exe_terrain.resolve (while registered and not
# petrified) -> exe_terrain.clear() when removed and not visible. exe_terrain.gravity_on mirrors +0x11d, exe_terrain.g is +0xe8.
var exe_terrain: EnemyTerrain = null
var touch_players: Array = []          # stage hook: every player (touch_switch)
var touch_attacks: HitCheck.PlayerAttacks = null   # stage hook: the players' attack regions
var _touch_hit := false                # a player attack landed on a registered box since the last touch_switch
var exe_pt := Vector2.ZERO
var _terr_prev := Vector2.INF         # +0x70 / +0x74: the object point at the end of the last update
var own_move := false                # the subclass runs the exe mover itself (Gergoth: vt+0x74 before Think, EnemyTerrain)
var wall_stop := false               # other walkers (Minotaur): walls stop the sideways move, y moves freely (V 2026-10-24)
var wall_hw := 6.0                   # half width of the wall probe (_body_blocked); Minotaur 16 from its 33 px body box (INFERRED)
var blocked_x := false               # last ground move stopped by a wall (zombie +0x115, INFERRED)
var vel := Vector2.ZERO               # +0x80 px/s
var facing := 1:                      # +1 right, -1 left; a change re-places the sprite at once (mirror about the frame pivot, _pivot_x)
	set(v):
		if v != facing:
			facing = v
			_place_sprite()
		else:
			facing = v
var state := 0                        # +0xf3a4
var active := true                    # +0x117
var hit_at := Vector2.INF               # feedback point of the coming hit (HitCheck.mark_contact), INF = none
var removed := false                # +0x1d2 as this port uses it: set when the class's own removal / death end runs
var killed := false                   # +0x1d2 as the exe sets it: at the killing blow (0x82246df0 / Kill 0x822404d8); the zone manager (0x82249ef8) starts the 3..5 s respawn wait when it sees it
var zone_wait_from_kill := false      # opt-in (classes that never free themselves, e.g. mum): the zone wait starts at `killed`, not at `removed`
var petrified := false:               # +0x220: no Think, no movement, every part held on its frame in grey
	set(v):
		if v == petrified:
			return
		petrified = v
		if v:
			_stone_parts = StoneLook.on(self)
		else:
			StoneLook.off(_stone_parts)
			_stone_parts = []
var _stone_parts: Array = []
var status_look: EnemyStatusLook = null   # +0x224
var poison_t := 0.0                   # +0x20c flag / +0x210 30 s timer (ailment 0x4000)
var poison_tick := 0.0                # +0x214 time to the next bite (1 s period)
var curse_t := 0.0                    # +0x218 flag / +0x21c 30 s timer (ailment 0x2000): ATK/DEF halved
var base_atk := 0.0                   # +0xac / +0xb4: ATK/DEF restored when the curse ends
var base_def := 0.0
var hard := false
var stat_f: Array = [1.0, 1.0, 1.0]   # set.dat stat floats [hp, atk, def] (0x82240538): the boss floats [3..5] for boss-flag enemies, set by StageObjects (statScale / statScaleHard)
var n_players := 1                    # session player count: HP/ATK scaling (CvDamage.enemy_stats)
var scaling_fn := Callable()           # () -> int: the count now; zone enemies read it again at each respawn (reset)
# The attacker record of the coming hit (HitCheck.mark_attack), source of +0x1b4 / +0x1cc.
var hit_from := Vector2.INF           # attacker region centre
var hit_knock := 0.0                  # the attack object's +0x18 (weapon rec +0x0c, skill / subweapon |o08|)
var hit_vec := Vector2.ZERO           # the attacking region's own vector +0x20
var hit_attacker: Node2D = null       # set by HitCheck.mark_attack for the coming receive_hit: the attacking player (null = unknown / remote)
var target: Node2D = null             # +0x2c player
var spawn_pos := Vector2.ZERO         # +0x50
var spr := StepSprite.new()
var sf: SpriteFrames
var rng := RandomNumberGenerator.new()
var _first := true
# Online copy of a host-owned enemy (net/net_session.gd, docs/COOP.md "Prototype"): no AI or movement here, the fields come from the host's
# net_snapshot(); player hits go to the host through net_hit(enemy, power, flags, net_hit_info()) (forward_hit). Solo never sets it.
var puppet := false
var own_hit := false              # the LAST hit on this enemy was this console's own player's = who gets the kill credit when it dies (M5/35 MA-2; exe: the recorded attacker `+0x23c` is a player with `+0x930==1`, docs/NETCODE.md 4 "Kill credit")
var remote_hitter := -1           # slot of the other member whose hit was the last one (host only), -1 = own player or no hit
static var remote_slot := -1      # >= 0 while the host applies that member's HIT (net_session.gd): parts and wrapped forms hit inside the call see it too
var net_hit: Callable = Callable()
var _net_dead := false                # puppet: the host's copy has died (death presentation already played here)

func camera_focus() -> Array:   # vt+0x7c 0x822434e8: [point the stage-intro camera holds on, hold seconds] = (position +0x58 / +0x5c, 2.0 s)
	return [position, 2.0]

# Boss "Target" label offset +0x8c / +0x90 (PS3 name TargetUIOffset, EnemyDll_DllBase::Set/GetTargetUIOffset): base ctor 0x8223fbb0 sets (0, 0);
# the boss classes write their own (docs/CAMERA.md "Boss Target label"). The label's arrow tip sits on target_ui_point() (draw 0x825b2fa8).
var target_ui_offset := Vector2.ZERO

func target_ui_point() -> Vector2:   # +0x58 + +0x8c; classes whose node position is not the exe +0x58 override it
	return position + target_ui_offset

func _tp() -> Vector2:   # +0x60: the target player's body middle (own position without a target); classes with another fallback override it
	if target == null:
		return position
	return target.target_point() if target.has_method("target_point") else target.position

func _pt_of(p: Node2D) -> Vector2:   # the body middle of any player (the one the class locked on)
	return p.target_point() if p.has_method("target_point") else p.position

## Where effects are added so that they outlive this enemy: its parent (itself without one, in a test).
func _fx_parent() -> Node:
	return get_parent() if get_parent() != null else self

## The set.dat point -> the Godot position, before the exe's first-frame drop. A class whose exe point is not its Godot position (the feet) overrides it.
func place_at(set_point: Vector2) -> void:
	position = set_point

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	asset_dir = dir
	z_index = DrawOrder.ENEMY   # ORTHO2D layer, depth 10000: behind Soma, in front of the tile atlas (formats/draw_order.gd)
	var st = enemy_json.get("stats", null)
	stats = st if st != null else {}
	target = p_target
	hard = is_hard
	rng.randomize()
	var s := _scaled_stats(n_players)
	max_hp = s.max_hp
	hp = max_hp
	atk = s.atk
	def = s.def
	base_atk = s.atk_full
	base_def = s.def_full
	var rec := param_record()
	for i in 11:   # element resist rec+0x30..0x3e (8), ailment resist rec+0x40..0x44 (3), s16 (COMBAT.md EnemyParam)
		resist[i] = int(rec.get("o%02x" % (0x30 + 2 * i), 0))
	sf = OpdLoader.load_object(dir)
	spr.sprite_frames = sf
	spr.material = OpdLoader.make_material(dir)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place_sprite)
	spr.animation_changed.connect(_place_sprite)
	_place_sprite.call_deferred()   # the first picture: anim 0 is current from the start, so playing it changes no animation and no frame (before the first draw; also for online copies)
	spawn_pos = position

func param_record() -> Dictionary:   # the EnemyParam record of the stats JSON ({} without one)
	return stats.get("record", {})

func _scaled_stats(members: int) -> Dictionary:
	var rec := param_record()
	return CvDamage.enemy_stats(_s32(rec, "o04", "o06"), _s32(rec, "o0c", "o0e"), _s32(rec, "o10", "o12"), boss, members, stat_f, hard)

# A zone respawn runs the stat setup again with the members of that moment (0x82240538 from 0x822498e8 / 0x823287f0, COOP.md "Enemy stat scaling").
# A value a class replaced after setup (its own HP, a DLL's ATK) is left as the class set it.
func _rescale() -> void:
	if not scaling_fn.is_valid():
		return
	var members := int(scaling_fn.call())
	if members == n_players:
		return
	var old := _scaled_stats(n_players)
	var now := _scaled_stats(members)
	n_players = members
	if is_equal_approx(max_hp, old.max_hp):
		max_hp = now.max_hp
	if is_equal_approx(base_atk, old.atk_full):
		atk = now.atk
		base_atk = now.atk_full

# EnemyParam s32 = (hi u16 << 16) | lo u16 (DATA_TABLES.md section 3).
static func _s32(rec: Dictionary, hi: String, lo: String) -> int:
	return ((int(rec.get(hi, 0)) & 0xffff) << 16) | (int(rec.get(lo, 0)) & 0xffff)

# The part anim speed (part vt+0xec 0x8225d170, +0x50): the anim start 0x8225cec0 does not write it, so it persists across play() until a class
# sets it again (FACTS "Sprite part slot vt+0xec"; docs/ENEMY_AI.md "Part anim speed"). `speed` >= 0 is a vt+0xec write made together with
# the start; the default (-1) keeps it. A hold (spr.speed_scale = 0, the exe's play mode +0x4c = 0) is not part of it: the start restores the speed.
var part_speed := 1.0

func set_part_speed(s: float) -> void:   # vt+0xec(s)
	part_speed = s
	spr.speed_scale = s

func play(anim: int, loop := true, speed := -1.0) -> void:
	var n := "a%03d" % anim
	if speed >= 0.0:
		part_speed = speed
	if spr.animation == n and spr.is_playing():
		if speed >= 0.0:
			spr.speed_scale = part_speed
		return
	if spr.ended and spr.animation == n:
		spr.stop()   # ended: starts again from the first picture, also with restart 0
	sf.set_animation_loop(n, loop)
	spr.speed_scale = part_speed
	_pass_now = false
	_pass_first = false
	spr.backwards = false   # every start writes the play mode +0x4c
	spr.play(n)
	_place_sprite()   # a000 is already the current animation at setup: no animation_changed, so a still first frame was never placed

## A start with the restart flag (0x8225cec0 r6 = 1): from the first frame, although the same clip is running (play() leaves that one alone, r6 = 0).
func replay(anim: int, loop := true) -> void:
	spr.stop()
	play(anim, loop)

## A start followed by part +0x4c = 0: the clip stands in its first frame until the next start.
func play_still(anim: int) -> void:
	replay(anim)
	spr.pause()

## Mode 2 of the anim start: once, from the last frame to the first.
func play_back(anim: int) -> void:
	var n := "a%03d" % anim
	sf.set_animation_loop(n, false)
	spr.speed_scale = part_speed
	_pass_now = false
	_pass_first = false
	spr.play_from_end(n)
	_place_sprite()

# The part's advance bytes (0x8225c688): +0x4a = 0 in the frame an animation ends or wraps, +0x49 = 0 from its first end on. A looped animation (start argument 4 = 1) keeps moving
# while a state waits for a timer, and the state goes on only at a wrap. For classes that call track_passes() in setup.
var _pass_now := false
var _pass_first := false

func track_passes() -> void:
	if spr.animation_looped.is_connected(_on_pass):   # a zone enemy that comes back (reset) is wired already
		return
	spr.animation_looped.connect(_on_pass)
	spr.animation_finished.connect(_on_pass)

func _on_pass() -> void:
	_pass_now = true
	_pass_first = true

func pass_end() -> bool:      # +0x4a == 0
	return _pass_now or not spr.is_playing()

func pass_over() -> bool:     # +0x49 == 0
	return _pass_first or not spr.is_playing()

func anim_finished() -> bool:
	return not spr.is_playing()

func _place_sprite() -> void:
	if spr.sprite_frames == null or not sf.get_meta("offsets").has(spr.animation):
		return
	if spr.frame >= sf.get_meta("offsets")[spr.animation].size():
		return
	var o: Vector2 = sf.get_meta("offsets")[spr.animation][spr.frame]
	SpriteFlip.place(spr, o + origin_shift, facing != art_dir, _pivot_x())

# Mirror axis of the sprite and all boxes in art space, relative to the enemy position: the part point, where the exe puts the frame pivot (draw 0x823d69e0, boxes 0x823d34e0).
# `origin_shift` is minus that pivot. Until 2026-12-25 this was the body box's centre, a stand-in from before the pivots were known (docs/ENEMY_AI.md "Flip pivot").
func _pivot_x() -> float:
	return 0.0

# Boxes of the current frame as world Rect2 (mirrored by facing about the frame pivot).
func boxes() -> Array:
	var out := []
	var px := _pivot_x()
	for b in HitCheck.frame_boxes(sf, spr.animation, spr.frame):
		out.append(SpriteFlip.box(b, position, facing != art_dir, px, origin_shift))
	return out

func _solid(p: Vector2) -> bool:   # stage point probe, false without a stage
	return is_solid.is_valid() and is_solid.call(p)

## Horizontal CheckWall for walkers. Test the starting floor before the mode-3 segment and cell walk.
func _walk_ray_clear(start: Vector2, distance: float) -> bool:
	var end: Vector2 = start + Vector2(distance, 0)
	if hit != null:
		return hit.floor_ofs(int(start.x), int(start.y), false, true) == 0 and not hit.ray_hit(start, end, 3)
	# Callback-only fixtures have no segment geometry. Sample cells and the clamped endpoint.
	for offset: int in range(0, int(absf(distance)), 16):
		if _solid(start + Vector2(signf(distance) * offset, 0)):
			return false
	return not _solid(end)

func _ensure_init() -> void:   # Init runs once, on the first frame or the first query that needs its data (player contact / overlay can come first)
	if _first:
		_first = false
		_init_state()
		_place_sprite()

func _physics_process(dt: float) -> void:   # vt+0x10 / vt+0x1c
	dt = minf(dt, Player.DT_MAX)   # measured frame time clamped to 2/59.94 (exe 0x82222c08, roadmap M1/08)
	if puppet:   # online copy: the host runs the AI; only the local death scatter moves
		_update_scatter(dt)
		_puppet_step(dt)
		return
	if removed:
		_clear_terrain_hidden()
		return
	_ensure_init()
	_tick_ailments(dt)
	if removed:
		return
	if exe_terrain != null:
		_terrain_frame(dt)
		_update_scatter(dt)
		return
	_think_gated(dt)
	_update_scatter(dt)
	if petrified:   # the update 0x82241300 returns before the mover vt+0x74
		return
	if wall_stop and hit != null:
		position = Vector2(_step_x(vel.x * dt), position.y + vel.y * dt)
	elif not own_move and active:   # the whole routine is gated on +0x117 (0x82241f10 line 23969)
		# vt+0x74 Move 0x82241f10: step capped at dt x 60 x 8 (0x821c0328 = 8.0) = 480 px/s; v itself is not changed (FD-1)
		var cap := dt * 60.0 * 8.0
		var l := vel.length()
		if l * dt <= cap:
			position += vel * dt
		elif l > 0.0:
			position += vel / l * cap

func _think_gated(dt: float) -> void:   # Think runs while the enemy is active (+0x117) and not petrified (+0x220)
	if active and not petrified:
		_think_scoped(dt)

func _clear_terrain_hidden() -> void:   # 0x822417e0: removed and not visible clears +0x125
	if exe_terrain != null and not visible:
		exe_terrain.clear()

# The exe frame of a probed enemy: mover vt+0x74, Think, base collision 0x82243ea8 (only while +0x125 is set and the enemy is not petrified).
func _terrain_frame(dt: float) -> void:
	var o := position + exe_pt
	if _terr_prev == Vector2.INF:
		_terr_prev = o
	exe_terrain.pos = o
	exe_terrain.vel = vel
	exe_terrain.movable = active   # 0x82241f10 gates the capped mover on +0x117.
	if not petrified:   # the update 0x82241300 returns before the mover on +0x220
		exe_terrain.move(dt)
	position = exe_terrain.pos - exe_pt
	_think_gated(dt)
	if removed:
		return
	o = position + exe_pt
	if hit != null and exe_terrain.registered and not petrified:
		exe_terrain.pos = o
		exe_terrain.prev = _terr_prev
		exe_terrain.vel = vel
		exe_terrain.resolve(hit, dt)
		position = exe_terrain.pos - exe_pt
		vel = exe_terrain.vel
		o = exe_terrain.pos
	_terr_prev = o

# Ground walker vs the stage hit map (same rules as the player): walls block (front probes), slopes climbed up to 2 px per step,
# stick to the floor over slopes (3 px), otherwise fall. Half width 6 px, height 40 px are estimates.
func _body_blocked(x: int, y: int) -> bool:
	var w := int(wall_hw)
	return hit.solid(x - w, y - 1) or hit.solid(x + w, y - 1) or hit.solid(x - w, y - 24) or hit.solid(x + w, y - 24) or hit.solid(x, y - 40)

# Sideways move of a set.dat walker, pixel by pixel: a wall (_body_blocked) stops it, 1-2 px steps (slopes) are climbed.
# Returns the new x; position.y follows a climbed step. INFERRED: the exe's walker wall probe is not traced (same body probe as the zombie).
func _step_x(dx: float) -> float:
	var tx := position.x + dx
	var x := int(floor(position.x))
	var y := int(floor(position.y))
	blocked_x = false
	while int(floor(tx)) != x:
		var nx := x + (1 if tx > x else -1)
		if not _body_blocked(nx, y):
			x = nx
		elif not _body_blocked(nx, y - 1):
			x = nx; y -= 1
		elif not _body_blocked(nx, y - 2):
			x = nx; y -= 2
		else:
			blocked_x = true
			break
	if y != int(floor(position.y)):
		position.y = float(y)
	return float(x) + (tx - floor(tx)) if not blocked_x else float(x) + (position.x - floor(position.x))

# Base fall 0x82244bbc (CONFIRMED): per frame T += dt; vy += g*(600*dt + pi*T^2), g = +0xe8 = 1, no cap. The pi*T^2 term is per 60 Hz frame,
# scaled by dt*60 here (exact at 60 Hz): 600 + 188.5*T^2 px/s^2. Caller advances T before the call.
# NOTE 2026-11-05 (gergoth.md "Closing pass 2" item 2): the listing reads lane 0 of 0x821c497c = 0.8 (x 0.5), i.e. 0.4 T^2, not pi; fix pending
# for all enemies (roadmap M4/ENEMY_ROUTINES "Base fall"); Gergoth already uses the exe value through EnemyTerrain.
static func fall_step(vy: float, t: float, dt: float) -> float:
	return vy + 600.0 * dt + 0.4 * t * t   # 0x82244bbc: + 0.8 x T^2 x 0.5 per update

# OPD box rule for enemies (0x82245af8, PLAYER_PHYSICS.md "Hitboxes", CONFIRMED): 1 box = body AND contact; 2+ boxes = box 0 body only,
# box 1 contact only (boxes beyond index 1 are never read).
func hurt_boxes() -> Array:   # where the player's attacks land
	return boxes().slice(0, 1)

func contact_boxes() -> Array:   # what damages the player on touch
	var bs := boxes()
	return bs if bs.size() <= 1 else bs.slice(1, 2)

# The regions the hit tests use (HitCheck): the boxes above, or HitQuad regions for enemies that register turned boxes (exe region class
# 0x821e1948, e.g. Spittle Bone vt+0x9c 0x822f9c18). hurt_boxes / contact_boxes stay Rect2 (bounding rects) for overlays, spark points, aim.
func hurt_shapes() -> Array:
	return hurt_boxes()

func contact_shapes() -> Array:
	return contact_boxes()

# Contact damage: enemy ATK on a contact box touching the player rect (COMBAT.md Enemy -> player). 0 if no contact.
func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], flags := 0x40000009) -> float:
	if removed or not visible or hp <= 0.0:
		return 0.0
	if HitCheck.any(contact_shapes(), player_rect):
		return CvDamage.enemy_hits_player(atk, flags, player_def, player_mnd, player_max_hp, p_resist)
	return 0.0

# vt+0x48: may the host's nearest-player pick replace the target now? Base 0x8223fb70 always stores it.
func accepts_target() -> bool:
	return true

# ---- two or more players: some bosses choose their player themselves (docs/ENEMY_AI.md "Bosses that choose their own player")
func session_players() -> Array:
	return here(touch_players)

# The members still in the session: a player who left stays in the stage's list as a hidden, parked copy.
static var present_fn := Callable()   # stage hook: (player node) -> bool
static func here(ps: Array) -> Array:
	return ps.filter(func(p): return is_instance_valid(p) and (not present_fn.is_valid() or present_fn.call(p)))

func in_coop() -> bool:   # 0x8243f6d0
	return session_players().size() >= 2

func player_busy(p: Node2D) -> bool:   # player vt+0x9c dead, vt+0xa8 skeleton, +0x93c possessed
	return bool(p.get("dead")) or SkeletonForm.is_skeleton(p) or p.get("possessed_by") != null

func player_room_point(p: Node2D) -> Vector2:   # whole pixels, 16 up: the point every co-op routine asks the room for
	return Vector2(int(p.position.x), int(p.position.y) - 16)

# 0x822ec0d0 (Nova Skeleton, Persephone): with 2+ players the target counts only within 500 px of `at`; farther away there is none this update.
func drop_far_target(at: Vector2) -> void:
	if in_coop() and is_instance_valid(target) and _pt_of(target).distance_to(at) > 500.0:
		target = null

# 0x82334a50 (Aliorumnas) / 0x822ec240 (Nova Skeleton): who draws the glyph in (Shanoa holding Up, player vt+0x254). Alone: within `reach` of `at`. With 2+
# players: the one who has it already while he holds on, else the nearest one at any distance.
func glyph_absorber(at: Vector2, current: Node2D, reach: float) -> Node2D:
	var ps := session_players() if in_coop() else [target]
	var best: Node2D = null
	var bd := INF if in_coop() else reach
	for p: Variant in ps:
		if not is_instance_valid(p) or not p.has_method("absorbs_glyphs") or not p.absorbs_glyphs():
			continue
		if p == current and in_coop():
			return p
		var d: float = (p.target_point() if p.has_method("target_point") else p.position).distance_to(at)
		if d < bd:
			bd = d
			best = p
	return best

# 0x8229cb18 (Gergoth) / 0x822ab0c0 (Menace): of the given players the only one; of several one at random, the busy ones only when all are; of none anybody.
func pick_player(from: Array, r: RandomNumberGenerator) -> Node2D:
	if from.size() == 1:
		return from[0]
	if from.is_empty():
		from = session_players()
	else:
		var able := from.filter(func(p): return not player_busy(p))
		if not able.is_empty():
			from = able
	return from[r.randi_range(0, from.size() - 1)] if not from.is_empty() else null

# The touch switch of the joint enemies (0x82360348 Fire / Thunder Demon, 0x8230e108 Treant, 0x8235a538 Man-eating Plant, 0x82302190 Dullahan, 0x82367100
# Gurkha Master), run at the start of every update: engaged stays on while an accepted player attack lands on a registered box (query mask 1), else it is
# "the sensor meets a player region" (mask 0x40000003 -> pair test 0x823c4ec8: any player's body, guard region or attack region). Recomputed, never a latch.
func touch_switch(engaged: bool, sensor: Rect2) -> bool:
	var held := engaged and _touch_hit
	_touch_hit = false
	return held or player_region_in(sensor)

func player_region_in(sensor: Rect2) -> bool:
	if not sensor.has_area():
		return false
	var ps: Array = touch_players if not touch_players.is_empty() else [target]
	for p: Variant in ps:
		if not is_instance_valid(p):
			continue
		var body: Rect2 = p.body_rect() if p.has_method("body_rect") else Rect2(p.position - Vector2(6, 40), Vector2(12, 40))   # bare test node
		if _touch_sees(sensor, body):
			return true
		var g: Variant = p.get("guard_shield")
		if is_instance_valid(g) and g.has_method("guard_rect") and _touch_sees(sensor, g.guard_rect()):
			return true
	return touch_attacks != null and touch_attacks.touches(sensor, hit)

func _touch_sees(sensor: Rect2, r: Rect2) -> bool:
	return r.has_area() and sensor.intersects(r, true) and (hit == null or hit.scope_sees_px(sensor.get_center(), r.get_center()))

# Who struck last (kill credit). Every receive_hit path calls it before the damage, so a killing blow is credited to its own player.
func mark_hit() -> void:
	own_hit = remote_slot < 0
	remote_hitter = remote_slot

# Online client: a hit on a puppet goes to the host with what the attack walk marked for it (HitCheck.mark_part / mark_attack), and the host's
# copy runs the class's own hit rule on that part (apply_net_hit). The exe runs the hit rule on the attacker's console and pools only the HP
# result once a second (ch 3, NETCODE.md 4; Gergoth applies the sum itself at 0x8228fd28 with the 50 % floor, Menace at 0x8229e898; leg / weak
# part rules stay on the attacker's side), so the host applying the client's hit with its part gives the same HP and part outcome.
# EVERY receive_hit override must start with `if puppet: return forward_hit(power, flags)` before it reads or clears hit_part or touches HP
# (docs/COOP.md "What a full enemy port must replicate"; tests/net/puppet_hit_forward_test.gd checks every enemy script).
func forward_hit(power: float, flags: int) -> float:
	if removed or hp <= 0.0:
		return 0.0
	mark_hit()
	return net_hit.call(self, power, flags, net_hit_info()) if net_hit.is_valid() else 0.0

# [part, attacker centre, knock speed, attacker region vector] of the coming hit; the part is consumed like the class's own receive_hit does.
func net_hit_info() -> Array:
	var part := -1
	if "hit_part" in self:
		part = int(get("hit_part"))
		set("hit_part", -1)
	return [part, hit_from, hit_knock, hit_vec]

# Host: a client's forwarded hit (NetSession HIT). Restores the part and attacker record the client's walk marked, then the normal hit.
static func apply_net_hit(e: EnemyBase, power: float, flags: int, info: Array = [], attacker: Node2D = null) -> float:
	if info.size() >= 4:
		HitCheck.mark_part(e, int(info[0]))
		var from: Vector2 = info[1]
		var vec: Vector2 = info[3]
		if from != Vector2.INF or vec != Vector2.ZERO:
			HitCheck.mark_attack(e, from, float(info[2]), vec, attacker)
		elif attacker != null and "hit_attacker" in e:
			e.hit_attacker = attacker
	return e.receive_hit(power, flags)

# vt+0x30 hit received. Returns damage dealt. Player attack hooks are not wired yet.
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if removed or hp <= 0.0:
		return 0.0
	if puppet: return forward_hit(power, flags)   # online copy: the host applies the damage
	mark_hit()
	_touch_hit = true
	var d := CvDamage.player_hits_enemy(power, flags, def, max_hp, resist, dragon_helm, berserker, petrified)
	hp = clampf(hp - d, 0.0, max_hp)
	if int(d) > 0:   # 0x82246df0: hit spark + sound + damage number for every damaging hit (docs/ENEMY_AI.md "Hit feedback", COMBAT.md "Hit spark")
		_hit_feedback(d, flags)
	if hp > 0.0:
		_apply_ailments(flags)
	if hp <= 0.0:
		kill()
	else:
		_hit_alive_scoped()
	hit_from = Vector2.INF   # the attacker record belongs to this hit only
	hit_knock = 0.0
	hit_vec = Vector2.ZERO
	return d

# The hit feedback of 0x82246df0 for a damaging hit: damage number, Grimoire damage record, element hit sound, blood or hit spark.
## A hit on a protected enemy (+0x221: 0x82246df0 -> 0x82228d38 mode 2): GUARD text, guard spark (p_com00 anim 0x3e) and SE 0x31 at the contact point, no damage.
func _armor_feedback(at: Vector2) -> void:
	if get_parent() == null:
		return
	GuardText.spawn(get_parent(), at)
	FxSprite.spawn(get_parent(), 0x3e, at)
	SePlayer.enemy_play(self, 0x31, at)

## The point of the hit that a protected enemy is refusing now: the attack walk's contact point, else the centre of hurt box 0.
func _refused_hit_point() -> Vector2:
	var at := hit_at
	hit_at = Vector2.INF
	if at.is_finite():
		return at
	var hb := hurt_boxes()
	return hb[0].get_center() if not hb.is_empty() else position + Vector2(0, -40)

## +0x1b4 of the coming hit (0x82246df0): unit(the attacking region's own vector), without one unit(victim centre - attacker centre).
func hit_direction(hb: Array) -> Vector2:
	var v := hit_vec
	if v == Vector2.ZERO and hit_from.is_finite() and not hb.is_empty():
		v = hb[0].get_center() - hit_from
	if v == Vector2.ZERO:   # no record (tests)
		v = Vector2(1.0 if target == null or position.x >= target.position.x else -1.0, 0.0)
	return v.normalized()

func _hit_feedback(d: float, flags: int) -> void:
	flags = CvDamage.hit_look(flags, resist, int(param_record().get("o4a", -1)))   # a resisted hit, or a blade on an enemy without blood, looks and sounds neutral
	var hb := hurt_boxes()
	var at := position + Vector2(0, -40)
	if not hb.is_empty():
		at = Vector2(hb[0].get_center().x, hb[0].position.y)
	var contact := hit_at   # the attack walk's contact point on the struck part (HitCheck.mark_contact), else hurt box 0
	hit_at = Vector2.INF
	if contact.is_finite():
		at = contact
	if contact.is_finite():
		DamageNumber.spawn_hit(get_parent(), contact, int(d))
	else:
		DamageNumber.spawn(get_parent(), at, int(d))
	SaveData.record_damage(int(d))   # Grimoire "Damage Dealt": every hit's damage number (0x82248e90)
	SePlayer.play_cue(SePlayer.hit_cue(flags), at)   # element table 0x821de560, else SE_HIT_NL 0x2a
	var hp_at: Vector2 = contact if contact.is_finite() else (hb[0].get_center() if not hb.is_empty() else at)
	var hdir := hit_direction(hb) * BloodEffect.HIT_SPEED
	# 0x82228938: slash / spear first and blood index o4a >= 0 -> blood instead of the spark (BloodEffect)
	if BloodEffect.spawn(get_parent(), hp_at, hdir, flags, int(param_record().get("o4a", -1))) == null:
		HitSpark.spawn_hit(get_parent(), hp_at, flags)

# Hit handler 0x82247194..0x822473d0 (CONFIRMED): each ailment bit that lands (resist rec+0x40/42/44 = resist[8..10], COMBAT.md:
# 0x2000 -> [8], 0x8000 -> [9], 0x4000 -> [10]) and is not already active starts it. 0x4000 poison 30 s (0x821bfa84); 0x2000 curse 30 s,
# ATK and DEF x0.5 (0x82247398); 0x8000 stone: DEF = 0, +0x220 set (Think skipped, x2 damage). Poison and curse show the look
# 0x8222c8f8 for the length of the timer (_show_look). Most bosses have resist 0 = never.
func _apply_ailments(flags: int) -> void:
	if flags & 0x4000 and poison_t <= 0.0 and CvDamage.ailment_lands(resist[10], rng):
		poison_t = 30.0
		_show_look(1, poison_t)
	if flags & 0x2000 and curse_t <= 0.0 and CvDamage.ailment_lands(resist[8], rng):
		curse_t = 30.0
		_show_look(2, curse_t)
		atk *= 0.5
		def *= 0.5
	if flags & 0x8000 and not petrified and CvDamage.ailment_lands(resist[9], rng):
		petrified = true
		def = 0.0

# A look that still lives takes the new colour and fades in again (its life stays), else a new one is made.
func _show_look(type: int, seconds: float) -> void:
	if status_look != null and is_instance_valid(status_look) and not status_look.is_queued_for_deletion():
		status_look.restart(type)
	else:
		status_look = EnemyStatusLook.spawn(self, type, seconds)

func heal_look() -> void:   # a negative damage (0x82246df0, 0x822bb528): type 0 for 1.5 s (0x821c67c8)
	_show_look(0, 1.5)

func look_sprite() -> AnimatedSprite2D:   # 0x8222cfa0: animated part 0 (list +0x108) while shown, else still part 0 (list +0xf8); classes with such a part override it
	return spr

# Tick 0x822417e0 (CONFIRMED, ENEMY_AI.md): poison -1 HP each 1 s with a damage number, death via vt+0x5c; curse end restores ATK/DEF.
func _tick_ailments(dt: float) -> void:
	poison_tick -= dt   # runs down on every update, poisoned or not; only a bite sets it: the first point goes on the first update after the hit
	if poison_t > 0.0:
		poison_t -= dt
		if poison_t >= 0.0 and poison_tick < 0.0:
			poison_tick = 1.0
			hp = maxf(hp - 1.0, 0.0)
			DamageNumber.spawn_hit(get_parent(), EnemyAimPoint.of(self), 1)   # +0xf37c / +0xf380
			if hp <= 0.0:
				poison_t = 0.0
				kill()
				return
	if curse_t > 0.0:
		curse_t -= dt
		if curse_t <= 0.0:
			atk = base_atk
			def = base_def

func clear_ailments() -> void:   # OnDeath 0x82247990 / reset
	if curse_t > 0.0 or petrified:
		atk = base_atk
		def = base_def
	poison_t = 0.0
	curse_t = 0.0
	petrified = false
	if status_look != null and is_instance_valid(status_look):
		status_look.queue_free()
	status_look = null

func kill() -> void:   # vt+0x5c
	hp = 0.0
	killed = true
	clear_ailments()
	_on_death()
	died.emit(self)

# Death part scatter (0x82247d00 per part: random angle/speed, 50 % mirrored, faded). The death frame's parts are re-cut from the
# baked frame PNG (parts = [[ox, oy, w, h], ...] from the OPD frame). No enemy calls `scatter` any more (each has the original part flight; the fan 60..140 px/s is ours); `_update_scatter` stays the per-frame hook,
# gravity 600; overlapping parts duplicate the pixels of the part drawn above them.
var _scatter: Node2D = null
var _scatter_v: Array = []
func scatter(frame: int, parts: Array) -> void:
	var f = sf.get_meta("frames")[frame]
	var tex := OpdLoader.held("%s/frames/%03d.png" % [asset_dir, frame]) as Texture2D
	if tex == null:
		return
	spr.visible = false
	_scatter = Node2D.new()
	_scatter.scale.x = -1.0 if facing != art_dir else 1.0
	_scatter.position.x = 2.0 * _pivot_x() if facing != art_dir else 0.0
	add_child(_scatter)
	for p in parts:
		var s := Sprite2D.new()
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(p[0] - f.ox, p[1] - f.oy, p[2], p[3])
		s.texture = at
		s.material = spr.material
		s.centered = false
		s.position = Vector2(p[0], p[1]) + origin_shift
		s.flip_h = rng.randi() % 2 == 0
		_scatter.add_child(s)
		var a := deg_to_rad(rng.randf_range(-150.0, -30.0))
		_scatter_v.append(Vector2.from_angle(a) * rng.randf_range(60.0, 140.0))

func _update_scatter(dt: float) -> void:
	if _scatter == null:
		return
	for i in _scatter.get_child_count():
		_scatter_v[i].y += 600.0 * dt
		_scatter.get_child(i).position += _scatter_v[i] * dt

func _clear_scatter() -> void:
	if _scatter != null:
		_scatter.queue_free()
		_scatter = null
		_scatter_v.clear()
	spr.visible = true

func reset() -> void:   # vt+0x78
	_clear_scatter()
	_terr_prev = Vector2.INF
	clear_ailments()
	_rescale()
	hp = max_hp
	removed = false
	killed = false
	own_hit = false
	remote_hitter = -1
	visible = true
	vel = Vector2.ZERO
	_reset()

# ---- online replication (net/net_session.gd, docs/COOP.md "Prototype"). The host sends the generic body; a puppet takes it. The current
# animation frame carries the hurt / contact boxes, so hits and contact damage on a puppet use the same boxes() as the host.
func net_snapshot() -> Array:
	return [position.x, position.y, String(spr.animation), spr.frame, facing, hp, max_hp, visible, state, removed, modulate.a, net_extra(), net_skeleton(), spr.visible]

# What the player sees of this enemy, for the puppet audit (tests/tools/puppet_audit.gd compares host and client): the body animation, the
# visibility switches and the skeleton's anim / flip / visibility. Frames are left out (a snapshot is up to 33 ms old).
## The player `p` left the session: an enemy that holds it lets go. Overridden by the holders (Imp, Succubus, Asyu).
func let_go(_p: Node) -> void:
	pass

func visual_state() -> Dictionary:
	var d := {"anim": String(spr.animation), "spr_visible": spr.visible, "visible": visible, "facing": facing, "alpha": snappedf(modulate.a, 0.01)}
	var jp = get("jp")
	if jp != null and jp is JntPlayer:
		d["jp_anim"] = jp.anim
		d["jp_flip"] = jp.flip
		d["jp_visible"] = jp.visible
		d["jp_overrides"] = jp.frame_override.size()
		d["jp_finished"] = jp.finished
	return d

# Joint-skeleton enemies (JntPlayer in `jp`: Gergoth, Treant, Menace, ...) draw their body from the skeleton, not from `spr`, and the AI that
# calls jp.play() / sets flip / speed runs on the host only: a puppet would show pose 0 and glide (V play-test 2026-11-08, Gergoth). The skeleton's
# play state rides in snapshot field 12 and is re-applied when the puppet's own tick has drifted (JntPlayer.net_state / net_apply).
func net_skeleton() -> Array:
	var jp = get("jp")
	if jp == null or not (jp is JntPlayer):
		return []
	return jp.net_state()

func _net_apply_skeleton(a: Array) -> void:
	var jp = get("jp")
	if jp == null or not (jp is JntPlayer):
		return
	jp.net_apply(a)

# Class state that decides the boxes or the drawing beyond the body frame (a neck chain, parts, a phase): a subclass returns it here and takes
# it back in net_apply_extra() on the puppet. Empty = the generic body is enough. (COOP.md "What a full enemy port must replicate" 4.)
## Secondary animated parts have their own clocks. Freeze them at the host
## frame, including hidden parts whose frame still selects a hit region.
static func net_part(p: AnimatedSprite2D) -> Array:
	return [String(p.animation), p.frame, p.visible, p.modulate]

static func net_apply_part(p: AnimatedSprite2D, a: Array) -> void:
	p.visible = bool(a[2])
	p.modulate = a[3]
	if p.sprite_frames.has_animation(a[0]):
		p.animation = a[0]
		p.pause()
		p.frame = int(a[1])

func net_extra() -> Array:
	return []

func net_apply_extra(_a: Array) -> void:
	pass

## Co-op: true for a class whose host think adds part sprites after _ready (Persephone, Sniper, Spittle Bone head, Imp smoke, Merman spit holder) that its puppet
## never builds; NetVisuals' world source then streams them (M5/34 `_late_part`). Classes whose puppet builds its own parts (the plant, LastBomb) stay false.
func streams_late_parts() -> bool:
	return false

func apply_snapshot(s: Array) -> void:
	var dead_now := float(s[5]) <= 0.0 or bool(s[9])
	if _net_dead and not dead_now:   # respawned on the host (zone reset): clear the local death presentation first
		_net_dead = false
		reset()
	position = Vector2(float(s[0]), float(s[1]))
	facing = int(s[4])
	max_hp = float(s[6])
	state = int(s[8])
	if not _net_dead and dead_now and visible and spr.visible:   # the host's kill: play the death here (OnDeath sounds, scatter, died)
		_net_dead = true
		kill()
	_net_dead = _net_dead or dead_now
	hp = 0.0 if dead_now else float(s[5])
	if not _net_dead or not bool(s[9]):
		var a := StringName(s[2])
		if sf != null and not sf.has_animation(a) and String(a).length() == 4 and String(a).begins_with("f") and String(a).substr(1).is_valid_int():
			var fr := String(a).substr(1).to_int()   # a fixed-frame animation the host's AI made at run time (show_frame): make it here too
			if fr < (sf.get_meta("frames") as Array).size():
				ensure_frame_anim(fr)
		if sf != null and sf.has_animation(a):
			if spr.animation != a:
				spr.animation = a
			spr.pause()
			spr.frame = int(s[3])
	visible = bool(s[7]) and not bool(s[9])   # `removed` stays false on a puppet: the local zone never respawns it (the host does)
	modulate.a = float(s[10])
	if s.size() > 11 and not (s[11] as Array).is_empty():
		net_apply_extra(s[11])
	if s.size() > 12 and not _net_dead and not (s[12] as Array).is_empty():
		_net_apply_skeleton(s[12])
	if s.size() > 13 and not _net_dead and not dead_now:   # classes that draw their own parts hide the OPD body (mimic chest, plant, Gergoth): the copy must too
		spr.visible = bool(s[13])

func _init_state() -> void: pass
func _think(_dt: float) -> void: pass
## While an enemy's _think runs (any console) the tree carries meta THINK: NetVisuals (host) streams the enemy-script nodes added in that window (M5/34 "world nodes").
const THINK := "enemy_think"
func _think_scoped(dt: float) -> void:
	var tr := Engine.get_main_loop() as SceneTree   # null while a test script still runs in _init
	if tr == null:
		_think(dt)
		_pass_now = false
		return
	tr.set_meta(THINK, int(tr.get_meta(THINK, 0)) + 1)
	SePlayer.enemy_scope += 1
	_think(dt)
	_pass_now = false
	SePlayer.enemy_scope -= 1
	tr.set_meta(THINK, int(tr.get_meta(THINK)) - 1)
## Puppet only: the cosmetic clocks the host's think advances (a plant's sway, a death timer) run here too; state, facing and anim come from the snapshot.
## Nothing made here may be a node the host also streams (NetVisuals world source): no effects, no shots.
func _puppet_step(_dt: float) -> void: pass
func _on_hit_alive() -> void: pass
func _hit_alive_scoped() -> void:   # its sounds are the enemy's (SePlayer.enemy_scope)
	SePlayer.enemy_scope += 1
	_on_hit_alive()
	SePlayer.enemy_scope -= 1
func _on_death() -> void: pass
func _reset() -> void: pass

func _tick() -> int:   # anim time in 60 Hz ticks ([sprite+4]+0x14)
	var a := spr.animation
	var n := 0.0
	for i in spr.frame:
		n += sf.get_frame_duration(a, i)
	if spr.frame < sf.get_frame_count(a):
		n += spr.frame_progress * sf.get_frame_duration(a, spr.frame)
	return int(n)

func _snap_floor() -> void:   # base drop-to-floor 0x82243b08 / 0x82243b90 (probe INFERRED)
	position.y = BodyProbe.drop_to_floor(_solid, position)

func _face_target() -> void:   # toward the player; right on equal x
	if target:
		facing = 1 if target.position.x >= position.x else -1

# Fixed OPD frame as a one-step animation "fNNN" (classes whose sprite call sets a frame index, not an OPD anim: nirus 6..10).
func ensure_frame_anim(frame: int) -> String:
	var n := "f%03d" % frame
	if not sf.has_animation(n):
		var f = sf.get_meta("frames")[frame]
		sf.add_animation(n)
		sf.add_frame(n, OpdLoader.held(asset_dir + "/" + f.png) if f.png != null else null)
		sf.get_meta("offsets")[n] = [Vector2(f.ox, f.oy)]
		sf.get_meta("steps")[n] = [frame]
	return n

# Init probes from a part frame box (0x82243b08(this, n): box 0 of frame n, relative to the exe point) through EnemyTerrain.register_rect; dy_top / dy_bottom are
# the class adjustments before the 0x82243b90 call (minotaur / yorick +3 down, creature -44 ...). Needs exe_terrain and exe_pt.
func register_frame_box(n: int, dy_top := 0, dy_bottom := 0) -> void:
	var bs: Array = sf.get_meta("frames")[n].boxes
	if bs.is_empty():
		return
	var b: Dictionary = bs[0]
	exe_terrain.register_frame_box({"x": b.x + origin_shift.x - exe_pt.x, "y": b.y + origin_shift.y - exe_pt.y, "w": b.w, "h": b.h}, dy_top, dy_bottom)

func show_frame(frame: int) -> void:
	var n := ensure_frame_anim(frame)
	if spr.animation != n:
		spr.play(n)
