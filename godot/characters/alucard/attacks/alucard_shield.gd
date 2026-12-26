## Alucard's shield guard (SH-G1 / SH-B1, docs/attacks/weapon-type/shield.md; host `0x82450658` / `0x82450708`, DLL vt+0x220, effect event 0xb `0x82469d18`).
## Holding X (hand 0) or Y (hand 1) with a weapon type 0xe item in that hand raises the shield: the idle / landing / stand-up body anim is 6 (stand) and the crouch
## 0xd8; the shield sprite (arsh OPD) follows the body, its current frame box is the guard region (flag 0x10) and, when the shield record has ATK > 0, also a bash
## attack region. No MP, no state of its own; blocked while dead / hurt / knocked back / petrified / in the Mist form.
## Sprite anim machine (AL-I-6, CONFIRMED update 0x82469598 / sprite step 0x824699b8, shield.md "Shield sprite anim machine"): `_machine`; only anim 4 loops, the rest hold
## their last frame. SH-D1: the Dark Shield (row 98) face is a palette-row cycle of the shield sprite.
class_name AlucardShield extends Node

const BODY_STAND := 6
const BODY_CROUCH := 0xd8
const ANIM_STAND := 5      # SH01_SET_UE: standing start
const ANIM_CROUCH := 6     # SH01_SET_SHITA
const ANIM_WALK := 4       # SH01_ARUKI_ROOP (the only looping anim)
const ANIM_AIR := 7        # SH01_J_UTN: the held pose in every posture
const ANIM_TURN := 0
const ANIM_WALK_START := 1
const ANIM_JUMP_WALK := 8  # SH01_J_NANAME: the jump with a direction
const ANIM_STOP := 9
const FLAG_GUARD := 0x80000010
const DARK_SHIELD_ROW := 98
const FACE_STEP := 0.02     # 0x821c2cb4

var player: Player
var atk: AlucardAttack
var hand := -1             # -1 = no shield raised
var item: ItemDef = null
var sf: SpriteFrames = null
var spr := StepSprite.new()
var anim_index := -1       # +0x3c: -1 at the raise
var last_facing := 1       # +0x44: the facing drawn last
var _clock := 0.0
var _loaded_id := -1
# SH-B2: the bash re-hit is the timed per-target list of the hand (atk.rehit_of), not a once-per-hold set.
## Tests: hand held (0 = X, 1 = Y), -1 = none.
var script_hold := -1
# SH-D1 face animation (0x8246a0c8 / 0x8246a138): state 0 idle, 1 flash, 2 up, 3 down; `face_offset` = the sprite's palette row.
var face_state := 0
var face_offset := 0
var face_t := 0.5 + randf()
var face_k := 0

func setup_shield(p: Player, a: AlucardAttack) -> void:
	player = p
	atk = a
	spr.centered = false
	spr.visible = false
	spr.z_index = CharacterAttack.WEAPON_Z
	p.add_child(spr)

## DLL ability bit 0x100 query + the host hand pick `0x82450708`: X for hand 0, Y for hand 1 (Y read last, so it wins), the item in that hand is type 0xe.
func _held_hand() -> int:
	if player.dead or player.hurt_t > 0.0 or player.knock or player.stone:
		return -1
	if player.skill != null and player.skill.busy():
		return -1
	var x_down := script_hold == 0 if player.use_script else (InputMap.has_action("attack") and GameInput.held("attack"))
	var y_down := script_hold == 1 if player.use_script else (InputMap.has_action("attack2") and GameInput.held("attack2"))
	var pick := -1
	if x_down and _is_shield(atk.hand_defs[0]):
		pick = 0
	if y_down and _is_shield(atk.hand_defs[1]):
		pick = 1
	return pick

static func _is_shield(d: ItemDef) -> bool:
	return d != null and d.weapon_type() == WeaponTypes.SHIELD

## The body anim (DLL id) the raised shield imposes: 6 standing, 0xd8 crouching; 0 = the player keeps its own (walking, air, swings ...).
func body_id() -> int:
	if player.exe_state in [4, 5]: return 0 # Preserve stop/turn completion.
	if hand < 0 or not player.on_ground or player.slide_t >= 0.0 or player.dash_t >= 0.0:
		return 0
	if atk.attacking and not (atk.idle_cancel_open() or atk.crouch_open()):   # SW-B1 / SW-B3: an open swing that runs idle's / the crouch checks shows the shield pose
		return 0
	if player.moving:
		return 0
	return BODY_CROUCH if player.crouching else BODY_STAND

func pose() -> String:
	var id := body_id()
	return "a%03d" % maxi(player.def.opd_of(id), 0) if id != 0 else ""

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	var h := _held_hand()
	if h != hand:
		hand = h
		_clock = 0.0
		anim_index = -1
		if h >= 0:
			_load(atk.hand_defs[h])
	if hand < 0 or sf == null:
		spr.visible = false
		return
	_machine()
	_clock += dt * OpdLoader.TICK_RATE
	_face(dt)
	_show()
	var r := guard_rect()
	if r.size != Vector2.ZERO and bash_power() > 0.0:
		var snap := {"kind": hand, "power": bash_power(), "flags": atk.flags, "rehit_time": bash_rehit()}
		atk.skip_pvp = AttackReplay.record_region(player, AttackReplay.Region.SHIELD, [r], snap.power, snap.flags, snap.rehit_time)   # Survival online: replayed and judged on the victim's console
		atk.hit_targets([r], {}, snap.power, snap.flags, atk.rehit_of(hand), snap.rehit_time, true)   # re-hit 0x8246c910(row, 0), CONFIRMED 2026-11-27
		atk.skip_pvp = false

## SH-D1: advances the Dark Shield face timer; the offset is 0 for any other shield.
func _face(dt: float) -> void:
	if item == null or item.local_index() != DARK_SHIELD_ROW:
		face_offset = 0
	else:
		face_step(dt)
	if spr.material is ShaderMaterial:
		(spr.material as ShaderMaterial).set_shader_parameter("palette_offset", face_offset)

func face_step(dt: float) -> void:
	face_t -= dt
	if face_t > 0.0:
		return
	match face_state:
		0:   # idle ends: pick an event (rand % 3)
			var ev := randi() % 3
			if ev == 0:
				face_state = 1
				face_offset = 1
				face_t = 0.01 + randf() * 0.01
			else:
				face_state = 1 + ev   # 2 up, 3 down
				face_k = randi() % 13
				face_offset = face_k + 2
				face_t = FACE_STEP
		1:   # flash over
			_face_idle()
		2:
			face_k += 1
			if face_k > 12:   # offset 14 (k = 12) is the last one shown
				_face_idle()
			else:
				face_offset = face_k + 2
				face_t = FACE_STEP
		3:
			if face_k <= 0:
				_face_idle()
			else:
				face_k -= 1
				face_offset = face_k + 2
				face_t = FACE_STEP

func _face_idle() -> void:
	face_state = 0
	face_offset = 0
	face_t = 0.5 + randf()

## Posture (DLL vt+0x28c): 0 stand, 1 crouch, 2 air.
func _posture() -> int:
	if not player.on_ground:
		return 2
	return 1 if player.crouching else 0

## The shared-core DLL state (vt+0x3c0) the machine reads, from the Godot Player: walk start 2 / walk 3 / turn 5 / landing walk 0x15 = `exe_state`; walk stop 4 =
## the stop timer `_stop_t` (exe_state reports 1 there); every other state (idle 1, crouch 7 / 8 / 9, slide, dash, air ...) as exe_state.
func _dll_state() -> int:
	if player._stop_t > 0.0 and player.exe_state == 1:
		return 4
	return player.exe_state

## The DLL speed vt+0x274: the Godot ground walk moves by walk_dir x walk_speed (vel.x stays 0 on the ground), the air / slide / dash by their own vx.
func _speed_x() -> float:
	if player.on_ground and player.slide_t < 0.0 and player.dash_t < 0.0:
		return float(player.walk_dir) * player.walk_speed()
	return player.vel.x

func _set_anim(i: int) -> void:
	if i != anim_index:
		anim_index = i
		_clock = 0.0

## 0x82469598: one step of the arsh anim index (`ended` = the non-looping anim reached its last frame, the sprite draw 0x823d31c8 returned 0).
func _machine() -> void:
	var pos := _posture()
	var turned := player.facing != last_facing
	last_facing = player.facing
	var ended := _ended()
	if _jumps_with_direction():   # looked at first, before the index
		_set_anim(ANIM_JUMP_WALK)
	match anim_index:
		-1:
			_set_anim(ANIM_CROUCH if pos == 1 else ANIM_STAND)
		ANIM_STAND:
			if ended or pos == 1:
				_set_anim(ANIM_AIR)
		ANIM_CROUCH:
			if ended or pos != 1:
				_set_anim(ANIM_AIR)
		ANIM_TURN:
			if pos == 0 and turned:
				_clock = 0.0   # +0x40 restart
			elif ended or pos != 0:
				_set_anim(ANIM_AIR)
		ANIM_WALK_START, ANIM_WALK, ANIM_AIR, ANIM_STOP:
			if pos != 0:
				_set_anim(ANIM_AIR)
			elif turned:
				_set_anim(ANIM_TURN)
			else:
				match _dll_state():
					2:
						if anim_index == ANIM_WALK_START or anim_index == ANIM_WALK:
							if ended:
								_set_anim(ANIM_WALK)
						else:
							_set_anim(ANIM_WALK_START)
					3, 5, 0x15:
						_set_anim(ANIM_WALK if _speed_x() != 0.0 else ANIM_AIR)
					4:
						_set_anim(ANIM_STOP)
					_:
						_set_anim(ANIM_AIR)
		ANIM_JUMP_WALK:
			if pos != 2:
				_set_anim(ANIM_AIR)
		# any other index is kept

## The body plays anim 0x1f (player +0x38), the jump started with a direction.
func _jumps_with_direction() -> bool:
	return player._last_dll_anim_id == 0x1f and player.jump_walk and not player.on_ground and player.air == Player.Air.RISE

func _anim_total() -> float:
	var n := sf.get_frame_count(_anim_name())
	var total := 0.0
	for i in n:
		total += sf.get_frame_duration(_anim_name(), i)
	return maxf(total - 1.0, 0.0)

func _ended() -> bool:
	if anim_index < 0 or anim_index == ANIM_WALK or sf == null:
		return false
	return _clock >= _anim_total()

func _load(d: ItemDef) -> void:
	item = d
	if d == null or d.id == _loaded_id:
		return
	_loaded_id = d.id
	sf = null
	spr.sprite_frames = null
	var dir := atk._weapon_dir(d)
	if dir == "":
		return
	sf = OpdLoader.load_object(dir, true, player.def.sprite_origin) if player.def.use_pivot else OpdLoader.load_object(dir)
	if sf.get_animation_names().is_empty():
		sf = null
		return
	spr.sprite_frames = sf
	spr.material = OpdLoader.make_material(dir)

func _anim_name() -> StringName:
	var names := sf.get_animation_names()
	return names[anim_index] if anim_index < names.size() else names[0]

## Step of the shield anim at the clock: anim 4 loops, every other anim holds its last frame (0x824699b8 loop flag).
func _step() -> int:
	var n := sf.get_frame_count(_anim_name())
	var total := _anim_total()
	if n == 0 or total <= 0.0:
		return 0
	if anim_index != ANIM_WALK and _clock >= total:
		return n - 1
	var t := fposmod(_clock, total)
	var acc := 0.0
	for i in n:
		acc += sf.get_frame_duration(_anim_name(), i)
		if t < acc:
			return i
	return n - 1

func _show() -> void:
	var a := _anim_name()
	var st := _step()
	spr.visible = true
	spr.animation = a
	spr.frame = st
	var o: Vector2 = sf.get_meta("offsets")[a][st]
	SpriteFlip.place(spr, o, player.facing < 0)
	var behind := anim_index == ANIM_STAND or anim_index == ANIM_CROUCH   # anims 5 / 6 draw at the owner's layer - 1, the rest + 1
	spr.z_index = player.spr.z_index - 1 if behind else CharacterAttack.WEAPON_Z

## The guard region: the current OPD frame box at the owner (flag 0x80000010), an empty Rect2 without a raised shield.
func guard_rect() -> Rect2:
	if hand < 0 or sf == null:
		return Rect2()
	var bs := HitCheck.frame_boxes(sf, _anim_name(), _step())
	if bs.is_empty():
		return Rect2()
	return SpriteFlip.box(bs[0], player.position, player.facing < 0)

## SH-B1: the shield's own ATK as a bash (0 for every chapter row).
func bash_power() -> float:
	if hand < 0:
		return 0.0
	return atk.hand_power(hand) if float(item.row.get("o1c", 0)) > 0.0 else 0.0

func is_guarding() -> bool:
	return hand >= 0

## SH-B2: bash re-hit time per target = byte 0 of the shield record's o28 over 59.94 (30 / 59.94 = 0.5005 s); 0xff = no timer, treated as -1 (0x8246c910 -> the 0.25 s clamp).
func bash_rehit() -> float:
	if item == null:
		return -1.0
	var b := (int(item.row.get("o28", 0)) >> 8) & 0xff
	return -1.0 if b == 0xff else float(b) / 59.94
