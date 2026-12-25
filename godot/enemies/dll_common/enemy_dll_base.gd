# Shared host side of the DLC `DLL_*` enemy classes (docs/DLC_ENEMIES.md): the exe wrapper 0x821e1960 forwards damaged-alive to DLL vt+0x7c (flag +0x44d2) and
# death to vt+0x80 (flag +0x44d3), integrates the velocity the DLL Update writes, draws part 0 (the enemy's OPD) and part 1 (FCcommon anim 3, the death flame).
# Subclasses implement `_run(dt)` (their state functions), set `dying_state` and keep the state machine of their DLL.
class_name EnemyDllBase extends EnemyBase
# Part 0 draw fields (docs/DLC_ENEMIES.md "Part record draw fields", read 2026-11-08): the wrapper Load 0x822510c8 copies the DLL part record (0x84 B at DLL
# +0x2b8) into the host part through the DLL getters: vt+0x3d0 (+0x14 depth) -> part vt+0x78, vt+0x3d4 (+0x18 layer) -> vt+0xb0, vt+0x3fc (+0x5c) ->
# vt+0x6c = sprite +0x54 palette shift, vt+0x3b4 (+0xc colour) -> vt+0x8c. Record ctor defaults: layer 3, depth 25000, palette 0, colour 0xffffffff.
# Each class sets the values its DLL Init writes (depth = u16 +0x43fe x 0.002 + base; the per-instance term only orders instances of one class: tree order).
var part_layer := 3
var part_depth := 25000.0
var pal_row := 0

# First-frame drop (read 2026-11-08): the base first update 0x82240cb0 runs Init (vt+0x68 = wrapper 0x822524a8, which ends with the sync-out 0x822555b8(9):
# every category, so host +0x11d = DLL +0x229 (vt+0x294) and the probe lists are registered) and then drops only when +0x11d is set and the feet list is
# not empty (+0x1b0). GRAVITY DEFAULT (corrected 2026-11-09, Ryukotsu): the enemy base ctor 0x8223fbb0 sets +0x11d = 1 and the Init starts with the sync-in
# 0x82254f80(9), whose category 2 hands the HOST value to the DLL (`vt+0x28c(+0x11d)`, so the DLL ctor's +0x229 = 0 is overwritten first); the wrapper Load 0x822510c8
# is also sync-in(9) -> DLL Load -> sync-out(9), so a vt+0x28c call in Load, Init or Update persists (sync-out writes it to +0x11d). So gravity starts ON for every class that does not lower it in its Init / Update,
# and it acts only when probe lists are registered (+0x125): fliers register none, so they never fall or drop.
func _init() -> void:
	terrain.gravity_on = true

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	z_index = DrawOrder.layer_depth(part_layer, part_depth)
	if pal_row != 0:
		set_palette_row(pal_row)

# Part record +0x5c -> sprite +0x54: the palette shift on every pixel (palette_sprite.gdshaderinc shift_all).
func set_palette_row(n: int) -> void:
	pal_row = n
	if spr != null and spr.material is ShaderMaterial:
		var m := spr.material as ShaderMaterial
		m.set_shader_parameter("palette_offset", n)
		m.set_shader_parameter("shift_all", n != 0)
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const FX_ANIM := "a003"          # part 1 anim id 3 of the common OPD: frames 6, 7, 4, 5 (4 / 4 / 5 / 3 ticks), played once
var param := 0                   # set.dat param (vt+0x4c -> DLL vt+0x10)
var fx_anim := FX_ANIM           # part 1 anim id (FCbigbat Load: vt+0x388(4, 0, 1) = FCcommon anim 4 "bossfire")
var room_at: Callable = Callable()   # +0x221 / +0x220 / +0x21f: the room id of a point
var dir := 1.0                   # +0x44cc (bat) / +0x44cc: +1 = toward the right
var clock := 0.0
var entered := false             # the DLL's "state entered" byte
var done := false                # DLL finished flag (+0x44d1)
var hit_flag := false            # +0x44d2 (vt+0x7c, damaged but alive)
var death_flag := false          # +0x44d3 (vt+0x80, death request)
var flags := 0x40000029          # +0x1dc: vt+0x220 hit flags (bit 0 = hurt box)
var dying_state := 4
var wake_state := 1              # damaged while in `wake_from` -> this state
var wake_from := 0
var fx: AnimatedSprite2D = null  # part 1: the death flame (child node: freed with the enemy)
var fx_mirror := false           # part 1 flip: rand(0, 1000) < 500 at Init (rec1 +0x30 = 2)
var fx_done := false             # rec1 +0x28: set by the host when the anim has ended
var fx_off := Vector2.ZERO       # part 1 record +0x40 / +0x44: draw offset (FCzombi Init: (0, -16))
var off_y := 0.0                 # part record +0x44: sprite offset

# ---- ground walkers (docs/DLC_ENEMIES.md "Host protocol for ground DLL enemies" + "How to build a walker / zone DLL enemy") ----
# `walker = true` switches on the exe order Update (mover vt+0x74) -> Think (sync-in, probes, DLL Update) -> base resolve 0x82243ea8 (EnemyTerrain:
# tile push-out and the airborne gravity, g = +0xe8 = 1). The fliers (walker = false) keep the older "integrate after Think" order (one frame apart).
var walker := false
var terrain := EnemyTerrain.new()    # host +0x58.. / lists +0x130..+0x1b0 / +0x125, +0x126, +0x11d (terrain.gravity_on)
var airborne := false                # DLL +0x43 (sync-in category 0x10): terrain.in_air once the lists are registered, else floor_ofs(x, y + 1) >= 0 (0x82240348)
var has_zone := false                # DLL +0x4460 (the zone rect handed to vt+0x148 at Init, wrapper +0xf384 = 1): set by StageObjects._add_zone
var zone_rect := Rect2()             # DLL +0x4464..+0x4470 = x0 y0 x1 y1 of the zone
var drop_done := false               # DLL +0x44ce: the DLL spawn drop (vt+0x14) has finished
var scale_y := 1.0                   # part record +0x3c
var p_floor := false                 # host probe slots (DLL +0x268.. enable, +0x238.. offset, +0x258.. result), wrapper Think 0x82252e88
var p_floor_ofs := Vector2.ZERO
var r_floor := 0
var p_ceil := false
var p_ceil_ofs := Vector2.ZERO
var r_ceil := 0
var p_wall_l := false
var p_wall_l_ofs := Vector2.ZERO
var r_wall_l := 0
var p_wall_r := false
var p_wall_r_ofs := Vector2.ZERO
var r_wall_r := 0
var _prev_pos := Vector2.INF
var _dropped := false

# ---- player record list (docs/DLC_ENEMIES.md "Player record list"; wrapper Think 0x82252e88, before the DLL Update) ----
# When the DLL's byte +0x4484 is set (vt+0x4a4), the host clears the DLL vector +0x448c (vt+0x4a8 = this + 0x4488) and pushes one 16-byte record per
# live player slot ([[0x8291d968]+0x14], 6 slots): {+0 player handle, +4 / +8 body middle (0x82448730, the same point as host +0x60), +0xc player DLL
# vt+0xa8 (skeleton), +0xd vt+0x9c (dead), +0xe room id of the point (0x823c3150)}. vt+0x4ac stores the host's target handle (+0x2c, 0 -> -1) in +0x44bc
# every Think (sync-in category 0x20). DLL helpers: find (0x88a95148), has (0x88a951e0), point (0x88a95258), room (0x88a952d8).
var want_players := false            # DLL +0x4484
var players: Array = []              # the stage's player nodes (StageObjects hands them to every EnemyDllBase)
var player_recs: Array = []          # DLL +0x448c..+0x4490: [{id, pos, room, dead, skel, body}] (body = the player-side body region, used by searches)

func _target_id() -> int:   # +0x44bc: the host's target handle, -1 when none
	return target.get_instance_id() if target != null else -1

func _fill_players() -> void:
	player_recs.clear()
	if not want_players:
		return
	var src: Array = players if not players.is_empty() else ([target] if target != null else [])
	for p in src:
		if p == null or not is_instance_valid(p):
			continue
		var pt: Vector2 = p.target_point() if p.has_method("target_point") else p.position
		var body: Rect2 = p.body_rect() if p.has_method("body_rect") else Rect2(pt, Vector2.ZERO)
		player_recs.append({"id": p.get_instance_id(), "pos": pt, "room": _room(pt), "dead": bool(p.get("dead")) if "dead" in p else false,
			"skel": SkeletonForm.is_skeleton(p), "body": body})

func _rec(id: int) -> Dictionary:   # 0x88a95148: the record with this handle, {} when absent (or id -1)
	if id == -1:
		return {}
	for r in player_recs:
		if r.id == id:
			return r
	return {}

func _rec_pos(id: int, fallback: Vector2) -> Vector2:   # 0x88a95258 (the callers fall back to +0x9c, the target point)
	var r := _rec(id)
	return r.pos if not r.is_empty() else fallback

func _pivot_x() -> float:
	return 0.0

func _tp() -> Vector2:   # +0x9c / +0xa0: the target player's position (+0x60)
	return target.target_point() if target != null and target.has_method("target_point") else (target.position if target != null else position)

func _room(p: Vector2) -> int:
	return room_at.call(p) if room_at.is_valid() else 0

func _anim(a: int, speed: float) -> void:   # part record +0x00 (anim id) and +0x10 (anim speed; the record default is 1.0)
	var n := "a%03d" % a
	if spr.animation != n or not spr.is_playing():   # a sprite set selects its first animation without starting it: anim 0 of Load (vt+0x388(0, 1, 0)) never ran
		sf.set_animation_loop(n, true)
		spr.play(n)
	spr.speed_scale = speed
	_place_sprite()

func _set_off(y: float) -> void:   # part record +0x40 / +0x44: sprite offset (0, y)
	off_y = y
	origin_shift = Vector2(0.0, y)
	_place_sprite()

func _face_dir(d: float) -> void:   # dir sign + record flip (2 = mirrored when facing right, art faces left)
	dir = d
	facing = int(d)

func _place_sprite() -> void:   # part record +0x3c: a y scale about the part's draw point (0x8225c688 -> 0x823d31c8 -> sprite matrix 0x823d69e0; part 0 = the object point)
	super()
	if spr.sprite_frames == null:
		return
	if scale_y != 1.0:
		spr.scale.y = scale_y
		spr.position.y *= scale_y
	elif spr.scale.y != 1.0:
		spr.scale.y = 1.0

# DLL vt+0x28c (-> host +0x11d): gravity / first-frame drop on or off. DLL vt+0xa4: the home room.
func set_gravity(on: bool) -> void:
	terrain.gravity_on = on

# The flag +0x2b0 of the DLL Init (0x885117a0 / 0x88411678): rect = the first box of the part's current frame, (int x0, int y0 + 1, int x1, int y1 + 1) ->
# host 0x82243b90 (EnemyTerrain.register_rect). Frame boxes are x, y, w, h (OPD space, relative to the pivot = the object point).
# `top_add`: FCskl / FCzombi add 1 to y0; FCbonep Init 0x88111710 stores int y0 as is (top_add 0).
# `pivot`: the frame pivot (px, py) of a canvas-origin OPD (PSanfauglir (60, 128)): the box is relative to it (docs/SPRITES.md "Frame pivot"); 0 for the feet-origin OPDs.
func register_body_from_frame(anim := "a000", step := 0, top_add := 1, pivot := Vector2.ZERO) -> void:
	var bs := HitCheck.frame_boxes(sf, anim, step)
	if bs.is_empty():
		return
	var b = bs[0]
	terrain.register_rect(int(b.x - pivot.x), int(b.y - pivot.y) + top_add, int(b.x + b.w - pivot.x), int(b.y + b.h - pivot.y) + 1)

# The snap list of the DLL Init (flag +0x2af, short +0x298 = a FRAME number; Ryukotsu 1, PSfishh): the host sync-out calls 0x82243b08(host, frame), which takes part 0
# of the wrapper list +0x108 and asks it (vt+0xe4 = 0x8225d078 -> 0x823d34e0) for box 0 of that frame of the sprite (corners x0 y0 x1 y1, the frame pivot
# subtracted, the part flip applied) and registers it with the SAME routine as the +0x2b0 path (0x82243b90), but with the box as is: no +1 on top / bottom that the
# DLL +0x2b0 path adds. READ 2026-11-09 (the older "frame 2 box" was the first frame of anim 14; the frame number is the OPD frame index).
# `mirrored` = part flip bit 1 (x): the box is mirrored about the frame pivot (0x823d34e0: x0 = (pivot x + draw offset) - box x - w).
func register_snap_frame(frame: int, pivot := Vector2.ZERO, mirrored := false) -> void:
	var frames: Array = sf.get_meta("frames") if sf != null and sf.has_meta("frames") else []
	if frame < 0 or frame >= frames.size() or frames[frame].boxes.is_empty():
		return
	var b = frames[frame].boxes[0]
	var x0 := int(b.x - pivot.x)
	var x1 := int(b.x + b.w - pivot.x)
	if mirrored:
		x1 = int(pivot.x - b.x)
		x0 = x1 - int(b.w)
	terrain.register_rect(x0, int(b.y - pivot.y), x1, int(b.y + b.h - pivot.y))

func _floor_airborne() -> bool:   # 0x82240348(host, 1, 0)
	if terrain.registered:
		return terrain.in_air
	return hit == null or hit.floor_ofs(int(position.x), int(position.y) + 1, false, true) >= 0

# Think 0x82252e88, before the DLL Update: sync-in (positions, rooms, the airborne flag) and the DLL's terrain probe slots at the integer point
# host position + offset (floor 0x823c2d80, ceiling 0x823c29c8, left wall 0x823c2468, right wall 0x823c2720; "result != 0" is what the DLL reads).
func _sync_in() -> void:
	airborne = _floor_airborne()
	if hit == null:
		return
	var x := position.x
	var y := position.y
	if p_floor:
		r_floor = hit.floor_ofs(int(x + p_floor_ofs.x), int(y + p_floor_ofs.y), false, true)
	if p_ceil:
		r_ceil = hit.ceil_ofs(int(x + p_ceil_ofs.x), int(y + p_ceil_ofs.y), true)
	if p_wall_l:
		r_wall_l = hit.edge_l(int(x + p_wall_l_ofs.x), int(y + p_wall_l_ofs.y), true)
	if p_wall_r:
		r_wall_r = hit.edge_r(int(x + p_wall_r_ofs.x), int(y + p_wall_r_ofs.y), true)

# DLL vt+0x14 (event 4, run until the DLL clears its mask): the spawn drop, +8 px per call; the call that finds the object not airborne finishes it
# (FCzombi 0x884119b0, FCskl 0x88511a20). Not for the flyers: they never raise +0x229.
func _spawn_drop() -> void:
	if drop_done:
		return
	airborne = _floor_airborne()
	if not airborne:
		drop_done = true
		# The cleared event mask suppresses the final local increment.
		return
	position.y += 8.0

# Base first update 0x82240cb0 (+0x11d on, feet registered): the 100 px ray drop (BodyProbe.exe_drop), probe point = feet[0].
func _first_drop() -> void:
	if _dropped:
		return
	_dropped = true
	if hit != null and terrain.registered and not drop_done:
		terrain.in_air = true   # The first snap preserves the constructor latch.
	if hit != null and terrain.gravity_on and terrain.n_feet != 0:
		position.y = BodyProbe.exe_drop(hit, position, terrain.feet[0].y + 1.0)

# ---- DLL boss music hook (CONFIRMED 2026-11-15, FACTS "DLL boss music"): the wrapper ctor stores the DLL +0x3d flag at host +0xec (`boss`), and the wrapper Update
# 0x82252a68 of a boss-flagged object starts the boss cue (0x82599f08(0): BgmPlayer.boss_start) the first frame the DLL byte +0x3e (fight started: its pre-think latch
# "a target is in my room") is set, and sets the music stop byte [0x8291d9d0]+0x24 (BgmPlayer.stop_music) the first frame +0x3f (defeated) is set. Each boss class
# reports its two bytes through fight_started_3e() / defeated_3f(); both signals fire once (BgmPlayer.watch connects them).
signal boss_fight_started
signal boss_music_stop
var _bm_started := false
var _bm_stopped := false

func fight_started_3e() -> bool:   # DLL byte +0x3e
	return false

func defeated_3f() -> bool:   # DLL byte +0x3f
	return false

func _boss_music_poll() -> void:
	if not boss:
		return
	if not _bm_started and fight_started_3e():
		_bm_started = true
		boss_fight_started.emit()
	if not _bm_stopped and defeated_3f():
		_bm_stopped = true
		boss_music_stop.emit()

func _physics_process(dt: float) -> void:
	_physics_dll(dt)
	_boss_music_poll()

func _physics_dll(dt: float) -> void:
	if not walker:
		super._physics_process(dt)
		return
	own_move = true
	var d := minf(dt, Player.DT_MAX)
	if not removed and not puppet:
		_ensure_init()
		if active and not petrified and not done:
			_first_drop()
			_spawn_drop()
			terrain.pos = position   # vt+0x74 0x82241f10 (Update, before the Think): pos += v dt, the step capped at 8 px per 1/60 s
			terrain.vel = vel
			terrain.movable = true
			terrain.move(d)
			position = terrain.pos
	super._physics_process(dt)
	if not removed and not puppet and active and not petrified:
		_terrain_step(d)

# 0x822417e0 after the Think: the base resolve when lists are registered (+0x125).
func _terrain_step(dt: float) -> void:
	if _prev_pos == Vector2.INF:
		_prev_pos = position
	if hit != null and terrain.registered and not done:
		terrain.pos = position
		terrain.prev = _prev_pos
		terrain.vel = vel
		terrain.resolve(hit, dt)
		position = terrain.pos
		vel = terrain.vel
	_prev_pos = position

func _init_common() -> void:
	dir = 1.0 if facing >= 0 else -1.0
	fx_mirror = rng.randi_range(0, 999) < 500   # Init: the callback +0x43f4 (0, 1000) < 500
	_anim(0, 1.0)

func _init_state() -> void:
	_init_common()

func _on_hit_alive() -> void:
	hit_flag = true

func _on_death() -> void:
	death_flag = true

func _enter(s: int) -> void:
	state = s
	entered = false

func _think(dt: float) -> void:
	if walker:
		_sync_in()
	_fill_players()
	if done:
		return
	if death_flag:
		death_flag = false
		_enter(dying_state)
	elif hit_flag and state == wake_from:
		_enter(wake_state)
	hit_flag = false
	if state == dying_state:
		_dying()
	else:
		_run(dt)

func _run(_dt: float) -> void:
	pass

func _place_fx() -> void:
	if fx != null and fx.sprite_frames != null:
		var o: Vector2 = fx.sprite_frames.get_meta("offsets")[fx.animation][fx.frame]
		SpriteFlip.place(fx, o + fx_off, fx_mirror, 0.0)

func _dying() -> void:   # death state: part 0 hidden, part 1 (the flame) shown; finished when the host reports the anim end (rec1 +0x28)
	if not entered:
		vel = Vector2.ZERO
		clock = 0.0
		spr.visible = false
		fx = DllPuff.new()   # co-op: a DllPuff child streams to clients as a world sprite (NetVisuals _world_root_ok)
		var fsf := OpdLoader.load_object(COMMON_DIR)
		fsf.set_animation_loop(fx_anim, false)
		fx.sprite_frames = fsf
		fx.material = OpdLoader.make_material(COMMON_DIR)
		fx.centered = false
		fx.z_index = 1
		add_child(fx)
		fx.frame_changed.connect(_place_fx)
		fx.animation_finished.connect(func() -> void: fx_done = true)
		fx.play(fx_anim)
		_place_fx()
		entered = true
	elif fx_done:
		fx.visible = false
		done = true
		removed = true

# Body = hurt + contact (one OPD box, 0x82245af8) while the flags have bit 0.
func boxes() -> Array:
	if not spr.visible or state == dying_state:
		return []
	return super.boxes()

func hurt_boxes() -> Array:
	return [] if (flags & 1) == 0 else super.hurt_boxes()

func _reset() -> void:
	_bm_started = false
	_bm_stopped = false
	state = 0
	entered = false
	done = false
	hit_flag = false
	death_flag = false
	spr.visible = true
	if fx != null:
		fx.queue_free()
		fx = null
	fx_done = false
	off_y = 0.0
	origin_shift = Vector2.ZERO
	position = spawn_pos
	_first = true

# Effect record of a DLL (0x58-byte record in the DLL vector +0x17c, consumed by host 0x82259bf0): {name index into the DLL string table, anim id, layer 5, life mode 1 =
# the anim length} -> a stage-level sprite of the OPD `dir_path` that frees itself when its anim ends (docs/EFFECTS.md "p_com00"-style effect object 0x821e08c8).
func spawn_effect(dir_path: String, anim: String, at: Vector2) -> AnimatedSprite2D:
	var host := get_parent()
	if host == null:
		return null
	return DllPuff.spawn(host, dir_path, anim, at, DrawOrder.EFFECT)   # an enemy-script node: the co-op world source streams it
