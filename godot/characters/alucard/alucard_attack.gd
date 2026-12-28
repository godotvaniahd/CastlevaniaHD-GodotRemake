## Alucard's weapon swing (X / Y): the shared host swing (CharacterAttack) with dllAlucard's data: body anims by weapon group and posture,
## the weapon stroke pick (SS00 / SS01 sets), the cast rows (Blue Knuckles, Valmanway) and the Bare Knuckles action lock (roadmap M2/06).
## Facts and addresses: CHARACTERS.md "Alucard weapon rows" and "Code notes: AlucardAttack".
class_name AlucardAttack extends CharacterAttack
const ALUCART_SWORD := 98            # global item id, weaponset row 47 (START_EQUIPMENT hand 1)
const SWORD_ANIM := 0x79
const SWORD_RECOVERY := 0x7d
const FIST_ANIM := 0xa3
const FIST_RECOVERY := 0xa7
const TONFA := AlucardWeaponTable.TONFA
const TAKEMITSU := AlucardWeaponTable.TAKEMITSU
const BLUE_KNUCKLES := AlucardWeaponTable.BLUE_KNUCKLES
const BARE_KNUCKLES := AlucardWeaponTable.BARE_KNUCKLES
const SLIM_ROWS := AlucardWeaponTable.SLIM_ROWS
const CAST_COOLDOWN := AlucardWeaponTable.CAST_COOLDOWN   # 0x83012070: 0x830021e4 / 0x83002188 / 0x830021b0 / 0x830021ec
const KATANA_BEAM_ROWS := [6, 10, 0x8e]
const BEAM_ROWS := [6, 10, 0x10, 0x19, 0x1d, 0x20, 0x87, 0x8e]
## ES-B1 / ES-W1 Estoc (row 0x73): lunge vx 200 px/s braked by 400 px/s^2 (0x83002140 / 0x83002d88), the lunge flag lasts 0.5088 s (0x83040cd0), the weapon
## stroke clock is capped at 0.0834 s (obj+0x1f4 = 0x83040ccc) while the flag is up.
const ESTOC_BODY := 0xdf        # SSWORD_ESTOCK
const ESTOC_VX := 200.0
const ESTOC_BRAKE := 400.0
const ESTOC_TIME := 0.5088
const ESTOC_HOLD_TICKS := 0.0834168 * 60.0
const LOCK_TIME := 0.0834168      # 0x83040cdc (5 frames): Bare Knuckles vt+0x1f4
const SE_BARE := 0x1d
const ALL_IDS := [0xdf, 0x79, 0x7a, 0x7b, 0x7c, 0x7d, 0x80, 0x82, 0x84, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7, 0xa8, 0x49, 0x4a, 0x4b, 0x4c, 0x4d, 0x4e, 0x52, 0xd7, 0xd8]

var def: CharacterDef
var body_id := SWORD_ANIM          # DLL anim id of the running swing
var stroke := 0                    # weapon anim index of the running swing (rec+0x40 + vt+0x414)
var palette_row: int = 0
var anim_base := 0                 # rec+0x40 of the loaded weapon
var lock_t := 0.0                  # obj+0x1e4 action lock (Bare Knuckles)
var lunge := false                 # ES-B1 lunge flag obj+0x20
var lunge_vx := 0.0
var lunge_t := 0.0
var _wtick := 0.0                  # ES-W1 weapon anim clock (held at the thrust frame while the lunge flag is up)
var casts: Array = []              # live AlucardBlueKnuckles
var last_open_cast := -1           # cast row whose object is not built (tests)
# Host busy window for vt+0x418 == 1 (0x8246f5c0 fire / 0x8246c098 per frame): the item stays busy while the weapon part's step (vt+0xa4)
# is <= busy_steps (item +0x74 = weaponset byte +0x27, or the weapon anim's step count vt+0xa8 when that byte is 0 or, airborne, larger).
var busy_steps := 0
var busy_open := false             # busy cleared: the swing runs idle's checks (read one frame late, like the host tick)
var _open_next := false
var _w_steps := 0                  # step count of the stroke's weapon anim (vt+0xa8 = 0x823d3f90: frame changes)
# SW-B2 body progress (player update 0x824476b8; sword-alucard.md "Busy window leftovers"): +0x9b4 = steps of the current body anim, +0x9b8 = its step count, +0x9bc = steps of the
# earlier body anims since the swing, +0x7c = +0x9b4 + +0x9bc while the weapon anim runs (_bt_end); all cleared at the swing start.
var _b_anim := ""
var _b_frame := -1
var _b_step := 0
var _b_cur_steps := 0
var _b_prior := 0
var _bt_end := 0
# SW-B3 idle's stale state (Update 0x83014640, Enter 0x830145c8, AnimEnd 0x83014888): phase / timer of the last idle visit, run again by an open stand swing.
const FIDGET_AFTER := 10.0         # 0x830021dc
const FIDGET_ANIM := 5
var idle_phase := 0
var idle_timer := 0.0
var _idle_anim_t := 0.0
var _was_idle := false
var fidget_t := 0.0                # > 0: the fidget anim 5 replaces the open swing's body pose

func _init() -> void:
	char_id = PlayerOverrides.ALUCARD

func setup_alucard(p: Node2D, st: StageObjects, d: CharacterDef) -> void:
	def = d
	setup(p, "", {}, d.str_stat, [])
	stage = st
	set_default_weapon()

func _load_default() -> void:   # hand 1 empty -> the Alucart Sword (start equipment)
	var d := ItemDef.of(ALUCART_SWORD)
	if d == null:
		return
	hand_defs[0] = d
	_load_hand(0)

func set_default_weapon() -> void:
	cancel()
	hand_defs[0] = ItemDef.of(ALUCART_SWORD)
	_load_hand(0)

func _load_hand(k: int) -> void:
	super._load_hand(k)
	var d: ItemDef = hand_defs[k]
	anim_base = d.weapon_anim_base() if d != null else 0
	palette_row = d.weapon_palette_row() if d != null else 0

func weapon_palette_row() -> int:
	return palette_row

func _weapon_dir(d: ItemDef) -> String:   # rec+0x54 (o54:o56), first non-0xff byte
	var v: int = (int(d.row.get("o54", -1)) & 0xffff) << 16 | (int(d.row.get("o56", -1)) & 0xffff)
	for i in 4:
		var b := (v >> (8 * i)) & 0xff
		if b != 0xff:
			return PlayerSystems.opd_folder(PlayerOverrides.ALUCARD, d.weapon_type(), b)
	return ""

func _load_sprite(dir: String) -> void:   # ar OPDs are canvas-origin like the body: same pivot rule and origin (CharacterDef)
	super._load_sprite(dir)
	if sf != null and dir != "" and def != null and def.use_pivot:
		sf = OpdLoader.load_object(dir, true, def.sprite_origin)
		spr.sprite_frames = sf

func replay_pivot() -> Variant:   # _load_sprite above
	return def.sprite_origin if sf != null and weapon_dir != "" and def != null and def.use_pivot else null

# Group of the loaded weapon in the Enters: "sword", "knuckle" (the cestus) or "fist".
func group() -> String:
	return AlucardWeaponTable.group(weapon_type(), weapon_row)

func _resolve_body() -> void:   # default ids per stance (stand, crouch, rising air) for the start of a swing; _start picks the real one
	var sword := group() == "sword"
	var ids := [SWORD_ANIM, 0x7a, 0x7b] if sword else [FIST_ANIM, 0xa4, 0xa5]
	if weapon_row == TONFA:
		ids = [0x49, 0x4a, 0x4b]
	for i in 3:
		body_ids[i] = _opd(ids[i])
	recovery_ids = [_opd(SWORD_RECOVERY if sword else FIST_RECOVERY), _opd(0x84 if sword else 0xa8)]

func _opd(aid: int) -> int:
	return maxi(def.opd_of(aid), 0) if def != null else 0

# The Enter of the stance: {body, recovery, cast, exit}. exit = the air overlay leaves at once (cast only, no body).
func pick() -> Dictionary:
	var a := aim()
	var down := a.y > 0.0
	var mode := posture()
	var g := group()
	var row := weapon_row
	var cast := CAST_COOLDOWN.has(row)
	if row == AlucardWeaponTable.ESTOC:   # ES-B1: stand / air Enter branch; crouch on the ground = the stand lunge
		return {"body": ESTOC_BODY, "rec": SWORD_RECOVERY if mode <= 1 else 0, "cast": false}
	if mode == 0:
		if g == "sword":
			if row in SLIM_ROWS:
				return {"body": 0x7d, "rec": 0, "cast": true}
			return {"body": 0x79, "rec": 0x7d, "cast": false}
		if row == BLUE_KNUCKLES or row == 0x6e:
			return {"body": 0xd7, "rec": 0, "cast": true}
		if row == TONFA:
			return {"body": 0x49, "rec": 0x4d, "cast": false}
		if row == 0x78:
			return {"body": 0x7d, "rec": 0, "cast": true}
		return {"body": 0xa3, "rec": 0xa7, "cast": false}
	if mode == 1:
		if g == "sword":
			if row in SLIM_ROWS:
				return {"body": 0x84, "rec": 0, "cast": true}
			return {"body": 0x80 if (a.x != 0.0 and down and row != TAKEMITSU) else 0x7a, "rec": 0x84, "cast": false}
		if row == BLUE_KNUCKLES or row == 0x6e:
			return {"body": 0xd8, "rec": 0, "cast": true}
		if row == TONFA:
			return {"body": 0x4a, "rec": 0x4e, "cast": false}
		if row == 0x78:
			return {"body": 0x84, "rec": 0, "cast": true}
		return {"body": 0xa4, "rec": 0xa8, "cast": false}
	var fall := mode == 3   # 0x83012b08: the falling variants need the jump / fall state 0xf / 0x10
	var three := func(rise: int, fall_id: int, fall_down: int) -> int:
		return (fall_down if down and row != TAKEMITSU else fall_id) if fall else rise
	if cast and (g == "sword" or row in [BLUE_KNUCKLES, 0x6e, 0x78]):
		return {"body": 0, "rec": 0, "cast": true, "exit": true}
	if g == "sword":
		return {"body": three.call(0x7b, 0x7c, 0x82), "rec": 0, "cast": false}
	if row == TONFA:
		return {"body": three.call(0x4b, 0x4c, 0x52), "rec": 0, "cast": false}
	if AlucardWeaponTable.is_dagger(weapon_type()):
		return {"body": three.call(0xa5, 0xa5, 0xa6), "rec": 0, "cast": false}
	if g == "knuckle":
		return {"body": three.call(0xa5, 0xa6, 0xa6), "rec": 0, "cast": false}
	return {"body": 0xa5, "rec": 0, "cast": false}

# In-place cast (CONFIRMED code, dllAlucard 0x83012070 with arg 3 = 1 / arg 4 = 1, called by the walk / run / jump state Updates 0x83014c38,
# 0x83014d70, 0x83014ea0, 0x83015050 with the queued request kind obj+0x25c): for a cast row (7, 0x11, 0x22, 0x39, 0x6e, 0x78, 0x8b, 0x8d) the
# request is run IN PLACE, without entering the swing state 0x17: when grounded it needs a direction held (input bits 0 / 1), else horizontal
# speed (host +0x150); it sets the cooldown, pushes the cast (category 1) and leaves the overlay at once (arg 4 -> vt+0x10). No body anim, no
# rooting: Valmanway can be spammed while running. Standing still falls through to the Enter 0x83011ab8 (body 0x7d, rooted for the anim).
func _in_place_cast() -> bool:
	if not CAST_COOLDOWN.has(weapon_row) or not (group() == "sword" or weapon_row in [BLUE_KNUCKLES, 0x6e, 0x78]):
		return false
	if "on_ground" in player and not player.on_ground:
		return false   # the air Enter already casts and leaves at once (pick() "exit")
	if "crouching" in player and player.crouching:
		return false   # crouch is a different state (Enter 0x830122c8): its cast row path plays 0x84
	return aim().x != 0.0

func _start() -> void:
	if _in_place_cast():
		air = false   # the cast fields the swing start would set (Blue Knuckles reads them)
		crouch = false
		_cast()
		return
	super._start()

func _on_swing_start() -> void:
	if weapon_row == AlucardWeaponTable.ESTOC:
		crouch = false   # 0x830122c8: a crouch Estoc on the ground is the stand lunge 0x17 (the crouch rows are never used)
		lunge = true
		lunge_t = 0.0
		lunge_vx = ESTOC_VX * float(player.facing if "facing" in player else 1)
		if air and "air_ax" in player:   # ES-A1 0x83012740: the air Enter sets the body's own vx; the brake is ax, and while it runs held directions do nothing (byte +0x20)
			player.air_mvx = lunge_vx
			player.air_ax = -ESTOC_BRAKE * signf(lunge_vx)
			lunge_vx = 0.0
		_wtick = 0.0
	var p := pick()
	if p.get("exit", false):   # air cast row: the overlay leaves at once (vt+0x10), no body anim, no weapon sprite
		_cast()
		_end()
		return
	body_id = int(p.body)
	var rid := _opd(int(p.rec)) if int(p.rec) != 0 else 0
	recovery_ids = [rid, rid]
	if weapon_row == BARE_KNUCKLES:
		lock_t = maxf(lock_t, LOCK_TIME)
		SePlayer.play(SE_BARE, player.position)
	body_ticks = _measure_body()
	if sf != null:
		var names := sf.get_animation_names()
		stroke = anim_base + AlucardWeaponTable.stroke_offset(weapon_row, weapon_type(), posture(), aim())
		anim = names[stroke] if stroke < names.size() else names[0]
		_show()
	_arm_busy()
	if weapon_row in KATANA_BEAM_ROWS:   # KW-B1: the beam rows push the wave on top of the normal swing
		_katana_wave()
	elif weapon_row == 0x19 or weapon_row == 0x20:   # LV-B1 / RF-B1
		_stream()
	elif weapon_row == 0x1d:   # IL-B1
		_indras_light()
	elif weapon_row == 0x10 or weapon_row == 0x87:   # AS-S1
		_sword_sparkle()
	if p.cast:
		_cast()

## Swing length per weapon (0x8244a068, only Alucard's DLL asks for it: vt+0x384 = obj+0x18): the record's o44..o4e are the extra ticks of steps 0, 1, 2 of the body
## swing anim, the first three on the ground, the last three in the air. A mace or rod raises 7 ticks longer, so body and weapon strike together. The sprite's own frame
## durations carry them (his SpriteFrames belong to this player alone) until the swing is over.
var _stretched := {}   # anim -> its own first durations

func _stretch_body() -> void:
	_unstretch_body()
	var d: ItemDef = hand_defs[kind] if kind < hand_defs.size() else null
	if d == null or not ("spr" in player) or player.spr == null or player.spr.sprite_frames == null:
		return
	var f: SpriteFrames = player.spr.sprite_frames
	var n := "a%03d" % _opd(body_id)
	if not f.has_animation(n):
		return
	var own: Array = []
	var add := false
	for i in mini(3, f.get_frame_count(n)):
		own.append(f.get_frame_duration(n, i))
		var x := int(d.row.get("o%x" % (0x44 + 2 * (i + (3 if air else 0))), 0))
		if x != 0:
			f.set_frame(n, i, f.get_frame_texture(n, i), float(own[i]) + x)
			add = true
	if add:
		_stretched[n] = own

func _unstretch_body() -> void:
	for n in _stretched:
		var f: SpriteFrames = player.spr.sprite_frames if is_instance_valid(player) and player.spr != null else null
		if f != null and f.has_animation(n):
			for i in _stretched[n].size():
				f.set_frame(n, i, f.get_frame_texture(n, i), float(_stretched[n][i]))
	_stretched.clear()

func _measure_body() -> float:
	_stretch_body()
	return super._measure_body()

func _cast() -> void:   # 0x83012070: cooldown obj+0x1f8[kind], then the push (category 1)
	cooldowns[kind] = maxf(cooldowns[kind], float(CAST_COOLDOWN.get(weapon_row, 0.0)))
	match weapon_row:
		BLUE_KNUCKLES:
			var b := AlucardBlueKnuckles.new()
			var crouching: bool = "crouching" in player and player.crouching and not air
			b.setup(player.facing if "facing" in player else 1, crouching, _owner_point)
			b.set_meta("snap", {"kind": kind, "power": power(), "flags": flags, "rehit_time": rehit_time})
			casts.append(b)
			var w: Node = player.get_parent() if player.get_parent() != null else self
			w.add_child(b)
		0x11, 0x8b:
			_fire_slash(0, 0.0)
		7, 0x8d:
			_katana_wave()   # KW-B1
		0x6e:
			_holbein()   # HD-B1
		0x22:
			_vorpal()   # VB-B1
		0x78:
			_heavens_sword()   # HS-B1
		_:
			last_open_cast = weapon_row

func _owner_point() -> Vector2:   # 0x82448998: body box centre x, feet y
	if player.has_method("body_rect"):
		var r: Rect2 = player.body_rect()
		return Vector2(r.get_center().x, player.position.y)
	return player.position

func body_anim() -> String:
	if fidget_t > 0.0 and player.def != null and player.def.opd_of(FIDGET_ANIM) >= 0:
		return "a%03d" % player.def.opd_of(FIDGET_ANIM)   # SW-B3
	return "a%03d" % _opd(body_id)

## SW-B3: idle's own phase / timer while the player is idle (Enter: phase 0, timer 0; AnimEnd of anim 2: phase 1, timer 0; timer += dt unless phase 4; phase 1 and timer >= 10 s: the
## fidget anim 5, phase 2; its end: phase 1). Godot's idle has no fidget of its own: only the state is kept so that an open stand swing continues it.
## SW-B4: idle entry 0x83020f38 / 0x830145c8 / 0x83014888 (CONFIRMED 2026-11-27): the entry anim is the recovery id of a swing that just ran out (phase 4, timer frozen), else anim 2 (phase 0);
## the end of the recovery -> anim 2, phase 0; the end of an anim-2 pass in phase 0 / 2 -> phase 1, timer 0: the 10 s fidget timer starts after the first anim-2 pass, not at the swing end.
func _idle_track(dt: float) -> void:
	var idle: bool = "exe_state" in player and player.exe_state == 1 and player.on_ground
	if not idle:
		_was_idle = false
		return
	if not _was_idle:
		_was_idle = true
		idle_phase = 4 if (recovery != "" and recovery_left > 0.0 and not recovery_crouch) else 0   # SW-B4: entry anim = the recovery id (not DLL anim 2): phase 4
		idle_timer = 0.0
		_idle_anim_t = 0.0
	_idle_update(dt)

func _idle_update(dt: float) -> bool:   # returns true when the fidget starts
	if idle_phase == 4 and (recovery == "" or recovery_left <= 0.0):   # AnimEnd phase 4: body anim 2, phase 0 (timer stays 0)
		idle_phase = 0
		idle_timer = 0.0
		_idle_anim_t = 0.0
	if idle_phase != 4:
		idle_timer += dt
	_idle_anim_t += dt
	if (idle_phase == 0 or idle_phase == 2) and _idle_anim_t >= (player._dll_len(2, 0.5) if player.has_method("_dll_len") else 0.5):
		idle_phase = 1
		idle_timer = 0.0
		_idle_anim_t = 0.0
	if idle_phase == 1 and idle_timer >= FIDGET_AFTER:
		idle_phase = 2
		idle_timer = 0.0
		_idle_anim_t = 0.0
		return true
	return false

## An open stand swing runs idle's Update with the stale state: the fidget can replace the swing's pose; a raised shield sets anim 6, phase 0, timer 0.
func _idle_open_step(dt: float) -> void:
	if fidget_t > 0.0:
		fidget_t = maxf(fidget_t - dt, 0.0)
		if fidget_t <= 0.0:   # SW-B4: the fidget anim end calls the 0x17 Exit: idle with the recovery id (plays once, then anim 2)
			_end(true)
			return
	if not idle_cancel_open():
		return
	var sh = player.guard_shield if "guard_shield" in player else null
	if sh != null and sh.get("hand") != null and int(sh.hand) >= 0:
		idle_phase = 0
		idle_timer = 0.0
		_idle_anim_t = 0.0
		return
	if _idle_update(dt) and "def" in player and player.def != null:
		fidget_t = player._dll_len(FIDGET_ANIM, 1.0)

func body_names() -> Array:   # every swing and recovery anim of the tables: they play once
	var out := []
	for i in ALL_IDS:
		out.append("a%03d" % _opd(i))
	return out

## Fire 0x8246f5c0 (vt+0x418 == 1): busy_steps = weaponset byte +0x27 (low byte of o26); 0, or airborne (vt+0x28c 2 / 3) and larger than the
## weapon anim's step count -> that count.
func _arm_busy() -> void:
	busy_open = false
	_open_next = false
	_b_anim = body_anim()
	_b_frame = -1
	_b_step = 1
	_b_prior = 0
	_bt_end = 1
	_b_cur_steps = 0
	fidget_t = 0.0
	spr.z_index = WEAPON_Z   # weapon start 0x8246fc70: depth = body + 0.1
	_w_steps = 0
	if sf != null and sf.has_animation(anim):
		var prev: Texture2D = null
		for i in sf.get_frame_count(anim):
			var t := sf.get_frame_texture(anim, i)
			if i == 0 or t != prev:
				_w_steps += 1
			prev = t
	var d: ItemDef = hand_defs[kind]
	busy_steps = d.weapon_busy_steps() if d != null else 0
	if busy_steps == 0 or (air and _w_steps < busy_steps):
		busy_steps = _w_steps

static func _anim_steps(f: SpriteFrames, n: StringName) -> int:   # 0x823d3f90: the frame changes of an anim
	var steps := 0
	var prev: Texture2D = null
	for i in f.get_frame_count(n):
		var t := f.get_frame_texture(n, i)
		if i == 0 or t != prev:
			steps += 1
		prev = t
	return steps

## SW-B2: counts the body anim's steps (+0x9b4) and the earlier anims' steps (+0x9bc) every frame of the swing.
func _track_body() -> void:
	var s = player.spr if "spr" in player else null
	if s == null or s.sprite_frames == null or not s.sprite_frames.has_animation(s.animation):
		return
	var an := String(s.animation)
	if an != _b_anim:
		_b_prior += _b_step
		_b_anim = an
		_b_step = 1
		_b_frame = s.frame
		_b_cur_steps = _anim_steps(s.sprite_frames, s.animation)
	elif _b_frame < 0:
		_b_frame = s.frame
		_b_cur_steps = _anim_steps(s.sprite_frames, s.animation)
	elif s.frame != _b_frame:
		_b_frame = s.frame
		_b_step += 1
		if PlayerSystems.weapon_behind(overrides(), item_type):   # item update 0x8246feb0: the body sprite's step (+0x58) above 1 -> depth = body - 0.1; nothing brings it back before the next swing
			spr.z_index = s.z_index - 1

## 0x8246c098 progress: the weapon part's step while it plays, then (weapon step count - body progress at its end) + the body progress now.
func _busy_progress() -> int:
	var st := _step()
	if st >= 0:
		_bt_end = _b_step + _b_prior
		return st
	return _w_steps - _bt_end + _b_step + _b_prior

## SW-B2: once the body anim has changed since the swing (+0x9bc != 0) and the weapon anim is over, busy drops at the latest on the LAST step of the current body anim.
func _busy_limit() -> int:
	if _step() < 0 and _b_prior != 0 and _b_cur_steps > 0:
		return mini(busy_steps, _w_steps - _bt_end + _b_cur_steps + _b_prior - 1)
	return busy_steps

## SW-B1: the crouch swing 0x18 after busy dropped runs the crouch state's Update (state 8, 0x830142a0): a new press, left / right turn, jump = drop / slide, down released = stand up.
func crouch_open() -> bool:
	return attacking and busy_open and lock_t <= 0.0 and not air and crouch

func press_open() -> bool:
	return idle_cancel_open() or crouch_open()

## Stand swing 0x17 after the busy flag dropped and no action lock (vt+0x3e8 = 0x83018598: obj+0x255, lock obj+0x1e4) runs idle's Update
## (0x8301c148 -> obj+0x60 vt+4): any idle action or a new press ends it. Crouch 0x18 runs the crouched state 8 Update instead (not built);
## the air overlay 0x19 has no such path.
func idle_cancel_open() -> bool:
	return attacking and busy_open and lock_t <= 0.0 and not air and not crouch

## ES-W1: the weapon stroke's clock stops at the thrust frame while the lunge flag is up.
func _step() -> int:
	if weapon_row != AlucardWeaponTable.ESTOC:
		return super._step()
	var saved := tick
	tick = _wtick
	var r := super._step()
	tick = saved
	return r

func _end(ran_out := false) -> void:
	_unstretch_body()
	lunge = false
	super._end(ran_out)

func _lunge_step(dt: float) -> void:
	if not attacking:
		lunge = false
		return
	if weapon_row != AlucardWeaponTable.ESTOC:
		return
	var f := float(player.facing if "facing" in player else 1)
	if lunge:
		lunge_t += dt
		if lunge_t >= ESTOC_TIME:
			lunge = false   # 0x83040cd0: the flag and the cap end
		elif lunge_vx != 0.0 and "pull_acc" in player:
			player.pull_acc.x += lunge_vx * dt
			lunge_vx += -ESTOC_BRAKE * f * dt
			if lunge_vx * f <= 0.001:
				lunge_vx = 0.0   # 0x8301c840: stopped at 0, accel off
	_wtick += dt * OpdLoader.TICK_RATE
	if lunge:
		_wtick = minf(_wtick, ESTOC_HOLD_TICKS)   # obj+0x1f4 caps the weapon anim clock while the flag is up

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	_lunge_step(minf(dt, Player.DT_MAX))
	if attacking:
		_track_body()
		busy_open = _open_next
		_open_next = _busy_progress() > _busy_limit()
		_idle_open_step(minf(dt, Player.DT_MAX))
		_was_idle = false   # SW-B4: the swing state replaced idle; its end requests idle again (the Enter re-runs)
	else:
		_idle_track(minf(dt, Player.DT_MAX))
	dt = minf(dt, Player.DT_MAX)
	lock_t = maxf(0.0, lock_t - dt)
	casts = casts.filter(func(c): return is_instance_valid(c) and not c.dead)
	foe_pass.begin()
	for c in casts:
		knock_override = c.get("knock_override") if "knock_override" in c else Vector2.ZERO   # RF-H1
		_apply_boxes(c.hit_rects(), c.done, c.get_meta("snap", {}))
	foe_pass.end()
	knock_override = Vector2.ZERO

## Adds a cast object to the world with the weapon snapshot of the running hand; `casts` applies its boxes every frame.
func _spawn_cast(o: AlucardCastObject) -> void:
	o.set_meta("snap", {"kind": kind, "power": power(), "flags": flags, "rehit_time": rehit_time})
	casts.append(o)
	if not (o is AlucardStream):   # the stream itself has no box: the owner records every flame child
		AttackReplay.record_object(self, o)   # Survival online: the other consoles replay it and judge it on the victim's console (before the object enters the tree)
	var w: Node = player.get_parent() if player.get_parent() != null else self
	w.add_child(o)

## KW-B1: the katana wave (rows 6 / 7 / 10 / 0x8d / 0x8e) at the cast point.
func _katana_wave() -> void:
	var o := AlucardKatanaWave.new()
	o.setup_wave(weapon_row, player.facing if "facing" in player else 1, _cast_point_c, _cast_point())
	_spawn_cast(o)

var _cast_point_c := Callable(self, "_cast_point")

## AL-I-4 (dllAlucard vt+0x3e0 0x830118d0, ctors 0x82583438 / 0x82584c58 / 0x8258acc0): the diagonal (pi/4) cast = a press made crouching with left / right and down held,
## a weapon type other than 10 (knuckles) and a row other than 0xe / 0x73 / 0x4b; held x / y are the values latched at the press (`knock_x`, `held_y`).
static func diag_cast(crouching: bool, held_x: float, p_held_y: float, p_weapon_type: int, row: int) -> bool:
	return crouching and held_x != 0.0 and p_held_y > 0.0 and p_weapon_type != 10 and not (row in [0xe, 0x73, 0x4b])

## LV-B1 / RF-B1: Laevatain flames (row 0x19) and Rahab's Frost crystals (row 0x20) on top of the swing.
func _stream() -> void:
	var o := AlucardStream.new()
	var crouching: bool = "crouching" in player and player.crouching and not air
	o.setup_stream(weapon_row, player.facing if "facing" in player else 1, _cast_point_c, _cast_point(), crouching, diag_cast(crouching, knock_x, held_y, weapon_type(), weapon_row), Callable(self, "_spawn_cast"))
	_spawn_cast(o)

## IL-B1: Indra's Light (row 0x1d).
func _indras_light() -> void:
	var o := AlucardIndrasLight.new()
	var crouching: bool = "crouching" in player and player.crouching and not air
	o.setup_light(player.facing if "facing" in player else 1, _cast_point_c, _cast_point(), crouching, diag_cast(crouching, knock_x, held_y, weapon_type(), weapon_row))
	_spawn_cast(o)

## HD-B1: Holbein Dagger (cast row 0x6e).
func _holbein() -> void:
	var o := AlucardHolbeinDagger.new()
	var crouching: bool = "crouching" in player and player.crouching and not air
	o.setup_copy(0, player.facing if "facing" in player else 1, _cast_point_c, _cast_point(), crouching, Callable(self, "_spawn_cast"))
	_spawn_cast(o)

## VB-B1 / VB-V1: Vorpal Blade (cast row 0x22); the variant is the count of accepted attack requests & 3 (`accepted`, read when the cast is pushed).
func _vorpal() -> void:
	var o := AlucardVorpalBlade.new()
	o.setup_blade(player.facing if "facing" in player else 1, _cast_point_c, _cast_point(), accepted)
	_spawn_cast(o)

## AS-S2: the ctor adds 29 px in y when the swing was pressed crouching (posture 1) with left / right held AND Down held (vt+0x3e0 0x830118d0 clamps negative y to 0 and clears y without x; the held x / y are latched at the press, `knock_x` / `held_y`). A forced crouch without Down gets no offset.
static func sparkle_dy(crouching: bool, held_x: float, p_held_y: float) -> float:
	return 29.0 if crouching and held_x != 0.0 and p_held_y > 0.0 else 0.0

## AS-S1: the sword sparkle line (rows 0x10 / 0x87), cosmetic.
func _sword_sparkle() -> void:
	var o := AlucardSwordSparkle.new()
	var crouching: bool = "crouching" in player and player.crouching and not air
	o.setup_sparkle(player.facing if "facing" in player else 1, _cast_point() + Vector2(0.0, sparkle_dy(crouching, knock_x, held_y)), crouching)
	var w: Node = player.get_parent() if player.get_parent() != null else self
	w.add_child(o)

## HS-B1: Heaven's Sword (cast row 0x78).
func _heavens_sword() -> void:
	var o := AlucardHeavensSword.new()
	var crouching: bool = "crouching" in player and player.crouching and not air
	o.setup_sword(player.facing if "facing" in player else 1, _cast_point_c, _cast_point(), crouching)
	if stage != null and stage.hit != null:
		o.is_solid = stage.hit.point
	_spawn_cast(o)

var accepted := 0   # obj+0x280: accepted attack requests (RequestAttack vt+0x1c0 adds 1 on every accepted request: X / Y here, B spells in AlucardSpells._count_request (VB-V2); weapon arts do not count)

func request(req_kind := 0) -> bool:
	if AlucardShield._is_shield(hand_defs[req_kind]):
		return false   # the host never sends an X / Y press with a shield in that hand (0x82450860): it is the guard (AlucardShield)
	var ok := super.request(req_kind)
	if ok:
		accepted += 1
	return ok
