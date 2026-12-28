## Weapon swing host shared by every character: X swings hand 1, Y hand 2. Request gate, hands, weapon sprite and hit boxes, the target
## re-hit list per hand, the recovery anim, the landing cut and the host weapon cast objects (common/weapons/). Add as a child of Player.
## A character extends this and overrides the `_` hooks (ARCHITECTURE.md "CharacterAttack"); rules: ATTACK_AND_CANDLES.md 1b-1d, 3b.
class_name CharacterAttack extends Node2D

## After every enemy hit of a swing or of one of its cast objects.
signal hit_enemy(enemy, damage)

const BODY_TICKS := 68.0   ## body swing length used when the player sprite is not loaded (tests)
const WEAPON_Z := DrawOrder.WEAPON   # weapon depth = player depth + 0.1 (0x8246fc70); larger depth draws on top (STAGES.md "Draw order") -> in front of the player

var player: Node2D                    # Player (position = feet, `facing`)
var enemies: Array = []               # EnemyBase nodes to test (static list, tests)
var stage: StageObjects = null        # live game: zone enemies and candles are read from here each tick
var weapon_dir := ""
var atk_min := 0.0                    # weaponset.dat rec 0x1c
var atk_max := 0.0                    # rec 0x1e
var mp_cost := 0.0                    # rec 0x24 (u16)
var strength := 0.0                   # STR (player_default.json)
var flags := 0                        # element/type flags of the weapon (attack info)
var air := false                      # swing started airborne (overlay 0x19)
var crouch := false                   # swing is state 0x18
var from_dash := false                # swing came out of a back-dash (previous state 6)
var attacking := false
var replayed := false                 # this swing / art was recorded for the other consoles (AttackReplay): no attacker-side PvP hits
var skip_pvp := false                 # the walk running now belongs to a recorded object (cast object snap "replayed", kick, art): no attacker-side PvP hits
var item_type := -1                   # weaponset item type (rec+4); only the shared layer and the per-character tables read it
var char_id := 0                      # character id for the PlayerOverrides record; 0 = taken from `def` when the subclass has one, else Soma
var locks_movement := false           # a swing that lands keeps the player rooted to its end: rec+8 bit 0x4000 clear (PlayerSystems.locks_movement); with it the swing is cut at landing
var weapon_row := -1                  # weaponset row (= DLL weapon id obj+0x138)
var recovery := ""                    # body anim of the recovery after a swing that ran out (played in idle / crouched), "" = none
var recovery_crouch := false
var recovery_left := 0.0              # ticks of that anim still to play
var recovery_ids: Array = [0, 0]      # stand, crouch OPD anim of the weapon's recovery (0 = none)
var body_ids: Array = [0, 0, 0]       # OPD anim of the swing: stand, crouch, air (set by _resolve_body)
var body_clock_owned := false          # Player dispatches the actual body animation completion
var body_ticks := BODY_TICKS          # length of the current body swing anim (measured from the player sprite at swing start)
var no_swing := false                 # the weapon row casts instead of swinging (_is_no_swing, _fire_no_swing)
var slashes: Array = []               # live WeaponSlash objects (Valmanway / row 0x8b slash chain)
var slash_dir := 1                    # chain facing: fixed at the cast (dir +0x174), children copy it
var thrown: Array = []                # live WeaponThrown objects (cast objects of rows 0x43 / 0x45)
var weapon_se := 0                    # weaponset rec+0x2e = the weapon's sound id (Axe 31 SE_PL_ATK_AXE, swords 29, knuckles 172...), played at the swing start
var two_handed := false               # rec+8 bit 0x2000
var voice_chance := 0.3               # AC3D8 voice roll: `rand % 100 < 30` (Function_830AC3D8, CONFIRMED)
var kind := 0                         # request kind of the loaded weapon: 0 = X (hand 1, weapon slot 0), 1 = Y (hand 2, weapon slot 1); the hit key of the re-hit list
var hand_defs: Array = [null, null]   # item of each hand: ItemDef; hand 1 null = the character's start weapon (_load_default), hand 2 null = empty (a Y press does nothing)
var cooldowns: Array = [0.0, 0.0]     # obj+0x1f8[kind] seconds left (set by cast rows)
var cooldown: float:                  # kind 0
	get: return cooldowns[0]
	set(v): cooldowns[0] = v
var weapon_id := 0                    # global item id of the loaded weapon (0 = the start weapon of _load_default)
var fresh := false                    # set at swing start, Player restarts the body anim
var tick := 0.0                       # OPD clock ticks since the swing's first update (60 per second)
var spr := AnimatedSprite2D.new()
var sf: SpriteFrames
var anim := ""
var _hit: Dictionary = {}             # candles, walls, bones: once per swing (their own rules)
# Target re-hit list (filter 0x8224e4e8, insert 0x8224aea0, countdown 0x8224ae48; ATTACK_AND_CANDLES.md 1c): enemy -> seconds left for the X-hand key
# (weapon attack object +0x68 = host request kind: X 0 = `rehit`, Y 1 = `rehit1`, so the two hands hit the same target independently). The list
# belongs to the target: it survives a swing restart and a weapon change. A hit sets it to rehit_time (rec+0x28 byte 0 / 59.94, TargetRehit.clamp_time);
# it counts down by dt before the frame's hit checks.
var rehit_time := 0.0
var rehit := {}
var rehit1 := {}
#8244a450/8224e4e8: body channel4/key0 is distinct from either hand.
var rehit_body := {}   # 0x8224e4e8 channel 4, key 0 for both the kick and Spiked Mail
## Third list: the martial arts (BelmontArts), independent of the two hands.
var rehit_art := {}
## Fourth list: the held whip's rope links (BelmontHeldWhip).
var rehit_chain := {}
## Re-hit list key of the held whip links.
const CHAIN_KIND := 3

## Attaches the swing to its player. `dir` = weapon OPD folder ("" = none), `rec` = weaponset record fields (JSON keys o1c, o1e, o24, o06,
## row, o2e, raw_flags, o0c, o28; missing keys read as 0, row as -1).
func setup(p: Node2D, dir: String, rec: Dictionary, str_stat: float, foes: Array) -> void:
	player = p
	enemies = foes
	weapon_dir = dir
	atk_min = float(rec.get("o1c", 0))
	atk_max = float(rec.get("o1e", 0))
	mp_cost = float(rec.get("o24", 0))
	strength = str_stat
	item_type = int(rec.get("o06", -1))   # weaponset rec+4 (JSON o06): axes 9, katanas 8, swords 4, knuckles 10
	weapon_row = int(rec.get("row", -1))
	weapon_se = int(rec.get("o2e", 0))
	_apply_flags(int(rec.get("raw_flags", 0)), int(rec.get("o0c", 0)))
	rehit_time = PlayerSystems.rehit_seconds(int(rec.get("o28", 0)), overrides())
	spr.centered = false
	spr.visible = false
	spr.z_index = WEAPON_Z
	add_child(spr)
	_load_sprite(dir)
	_resolve_body()

## The PlayerOverrides record of this character (what its DLL overrides in the generic systems).
func overrides() -> Dictionary:
	return PlayerOverrides.of(_char_id())

func _char_id() -> int:
	var id := char_id
	if id == 0 and "def" in self and get("def") != null:
		id = int(get("def").char_id)
	return id if id != 0 else PlayerOverrides.SOMA

## Sets the type of the loaded weapon (a default weapon that is not read from a record).
func set_weapon_type(t: int) -> void:
	item_type = t

## Type of the loaded weapon (weaponset rec+4).
func weapon_type() -> int:
	return item_type

## The loaded weapon is a whip (the Belmonts' stroke pick).
func is_whip() -> bool:
	return item_type == WeaponTypes.WHIP

## Virtual: the empty hand 1 loads the character's start weapon (fields as in _load_hand).
func _load_default() -> void:
	pass

## Virtual: fills body_ids (stand, crouch, air) and recovery_ids for the loaded weapon.
func _resolve_body() -> void:
	pass

## Virtual: the loaded weapon row casts instead of swinging (no body anim, no weapon sprite).
func _is_no_swing() -> bool:
	return false

## Virtual: what a no-swing row does at the press (cooldown, cast object).
func _fire_no_swing() -> void:
	pass

## Virtual: weapon OPD folder of an item for this character, "" = none.
func _weapon_dir(_d: ItemDef) -> String:
	return ""

## Virtual: called at the end of a swing start (stance fields set, weapon sprite shown).
func _on_swing_start() -> void:
	pass

# Weapon OPD (single anim, the first one). dir "" = the weapon has no OPD (knuckles / fists: no weapon sprite and no weapon hit boxes).
func _load_sprite(dir: String) -> void:
	weapon_dir = dir
	sf = null
	anim = ""
	spr.sprite_frames = null
	if dir != "":
		sf = OpdLoader.load_object(dir)
		var names := sf.get_animation_names()
		if names.is_empty():   # frame-only OPD (Alucard's Valmanway / row 0x8b slash set arsw01: the cast object uses its frames, the swing has no weapon sprite)
			sf = null
			return
		anim = names[0]
		spr.sprite_frames = sf
		spr.material = OpdLoader.make_material(dir)

var knock_speed := 0.0   # weapon rec+0x0c (HitCheck.mark_attack)
var knock_x := 0.0       # held x obj+0x270 latched at the accepted press (0x82451610)
var held_y := 0.0        # held y obj+0x274 latched at the same press (0x82451610; -1 up / +1 down)

## The swing's region knock vector (+0x20, 0x8244a450 <- DLL vt+0x3e0, Soma 0x830a6318): (held x at the press, 0), (+1 / -1 along the facing, 0) when none was held.
## A cast object with its own region knock vector (Rahab crystals, (0, -1)): set by the owner around the target walk.
var knock_override := Vector2.ZERO

func knock_vec() -> Vector2:
	if knock_override != Vector2.ZERO:
		return knock_override
	if knock_x != 0.0:
		return Vector2(knock_x, 0.0)
	return Vector2(-1.0 if ("facing" in player and float(player.facing) < 0.0) else 1.0, 0.0)

# Attack flags from rec+8 (table 0x821ca1e4; rec+0x0c != 0 adds 0x20000) and the landing rule from bit 0x4000.
func _apply_flags(raw: int, knockback: int) -> void:
	flags = 0
	for i in 12:
		if raw & (1 << i):
			flags |= int(ItemDef.WEAPON_FLAG_TABLE[i])
	# Hand regions suppress negative blow speeds but still flag any nonzero blow.
	knock_speed = float(maxi(knockback, 0))
	if knockback != 0:
		flags |= 0x20000
	locks_movement = PlayerSystems.locks_movement(raw)
	two_handed = PlayerSystems.is_two_handed(raw)

## Equips a weapon row (ItemDef kind 3) in hand 1 (X). Cancels a swing in progress. Returns false when the item is not a weapon.
func set_weapon(d: ItemDef) -> bool:
	if d == null or d.kind != ItemDef.KIND_WEAPON:
		return false
	cancel()
	hand_defs[0] = d
	_load_hand(0)
	cooldowns[0] = 0.0
	return true

## Both hands at once (debug inventory / save equip words): d0 = weapon slot 0 (X, null = the start weapon), d1 = weapon slot 1 (Y, null = empty).
## A two-hander is in both hands (EQUIP_RULES.md 5). Nothing changes (a swing keeps running) when both hands already hold these items.
func set_hands(d0: ItemDef, d1: ItemDef) -> void:
	if d0 != null and d0.kind != ItemDef.KIND_WEAPON:
		d0 = null
	if d1 != null and d1.kind != ItemDef.KIND_WEAPON:
		d1 = null
	if _hand_id(hand_defs[0], 0) == _hand_id(d0, 0) and _hand_id(hand_defs[1], 1) == _hand_id(d1, 1):
		return
	cancel()
	hand_defs = [d0, d1]
	_load_hand(0)

## Back to the start weapon in hand 1.
func set_default_weapon() -> void:
	cancel()
	hand_defs[0] = null
	_load_hand(0)

func _hand_id(d: ItemDef, hand: int) -> int:
	return d.id if d != null else (0 if hand == 0 else -1)

# Loads the weapon of a hand into the swing fields (hand 1 null = the start weapon; hand 2 must hold an item).
func _load_hand(k: int) -> void:
	kind = k
	var d: ItemDef = hand_defs[k]
	if d == null:
		_load_default()
		return
	atk_min = float(d.weapon_attack())
	atk_max = float(d.weapon_attack_max())
	mp_cost = float(d.mp_cost())
	item_type = d.weapon_type()
	weapon_row = d.local_index()
	weapon_se = d.weapon_se()
	_apply_flags(d.weapon_flags_raw(), d.weapon_knockback())
	rehit_time = PlayerSystems.rehit_seconds(d.weapon_rehit_raw(), overrides())
	weapon_id = d.id
	_load_sprite(_weapon_dir(d))
	_resolve_body()
	no_swing = _is_no_swing()

## Weapon sprite y offset from the player origin for the current stance (0 unless the character's swing states write one).
func weapon_offset_y() -> float:
	return 0.0

## Held direction at the swing start in tests (player.use_script): x, y (+1 = down).
var script_aim := Vector2.ZERO

## Posture obj+0x134 at the swing start: 0 stand, 1 crouch, 2 rising (jump states), 3 falling (0xf / 0x10).
func posture() -> int:
	if not air:
		return 1 if crouch else 0
	return 3 if falling() else 2

## The player is in a falling state (fall, cut fall, kick).
func falling() -> bool:
	if not ("air" in player):
		return false
	return int(player.air) in [Player.Air.FALL, Player.Air.CUT_FALL, Player.Air.KICK]

## Held direction obj+0x270 / 0x274: x -1 / 0 / +1, y +1 = down.
func aim() -> Vector2:
	if "use_script" in player and player.use_script:
		return script_aim
	var x := GameInput.axis("left", "right")
	var y := 1.0 if GameInput.held("down") else (-1.0 if GameInput.held("up") else 0.0)
	return Vector2(signf(x), y)

## Body anim name of the current swing (Player plays it).
func body_anim() -> String:
	return "a%03d" % body_ids[2 if air else (1 if crouch else 0)]

## Swing and recovery anims: Player plays them once (no loop).
func body_names() -> Array:
	var out: Array = body_ids.map(func(i: int) -> String: return "a%03d" % i)
	for i: int in recovery_ids:
		if i != 0:
			out.append("a%03d" % i)
	return out

var hit_partner: Node2D = null   # second attacker of the running target walk (Dual Crush object +0xa8), else null

## Weapon ATK with its growth (WeaponGrowth, 0x8245d178) and player ATK.
func power() -> float:
	return weapon_power(_grown(weapon_row, atk_min, atk_max))

func _grown(row: int, lo: float, hi: float) -> float:
	var sv: Variant = get("save") if "save" in self else null
	if sv == null and player != null:
		sv = player.get("save")
	return WeaponGrowth.atk(sv as SaveData, _char_id(), row, lo, hi)

## Player ATK of a weapon ATK w, the same for every character (0x824519c8): w + (w/64 + 0.25) * STR + the Miser Ring bonus.
func weapon_power(w: float) -> float:
	var stat: Variant = player.get("equip_stat") if player != null else null
	var bonus := EquipStats.gold_atk(stat, int(player.get("gold"))) if stat is Dictionary and stat.has(EquipStats.MISER_T) else 0.0
	return w + (w / 64.0 + 0.25) * strength + bonus

## Ticks of the weapon anim (Axe 59).
func weapon_ticks() -> float:
	if sf == null:
		return 0.0
	var t := 0.0
	for i in sf.get_frame_count(anim):
		t += sf.get_frame_duration(anim, i)
	return t

func _step() -> int:   # weapon anim step at the current tick, -1 after its last step (or without weapon OPD)
	if sf == null:
		return -1
	if tick >= maxf(weapon_ticks() - 1.0, 0.0):
		return -1   # native weapon clock has reached its endpoint
	var t := 0.0
	for i in sf.get_frame_count(anim):
		t += sf.get_frame_duration(anim, i)
		if tick < t:
			return i
	return -1

## State vtable slot 3 (0x830acc10 / 0x830ab468): the player's state accepts an attack request.
func state_accepts() -> bool:
	if "dead" in player and player.dead:
		return false
	if ("hurt_t" in player and player.hurt_t > 0.0) or ("knock" in player and player.knock):
		return false
	if "slide_t" in player and player.slide_t >= 0.0:
		return false
	if "stone" in player and player.stone:
		return false   # state 0x1e (petrified): no attack request
	if "skill" in player and player.skill != null and player.skill.busy():
		return false   # a personal-skill state (Guard) accepts no attack request
	if player.has_method("hard_landing") and player.hard_landing() and not player.down_input:
		return false   # hard landing 0x13/0x14: only crouch attack 0x18 (PLAYER_AUDIT.md)
	if "air" in player and "on_ground" in player and not player.on_ground and int(player.air) == Player.Air.KICK:
		return false
	return true

## Host side of the Y press (0x82450860, bit 6): hand 2 holds an item that is not type 0xe and its MP cost is covered.
func y_ready() -> bool:
	var d: ItemDef = hand_defs[1]
	if d == null or PlayerSystems.press_refused(d.weapon_type()):
		return false
	return not player.has_method("mp_available") or player.mp_available() >= float(d.mp_cost())

## RequestAttack: refused in non-accepting states or without MP; refused while a swing runs; otherwise starts the swing at once, no buffer.
## `req_kind` 0 = X (hand 1), 1 = Y (hand 2): its own weapon record, cooldown and re-hit key; the busy flag (a swing runs) is shared.
func request(req_kind := 0) -> bool:
	if player.soul != null and player.soul.cast_busy():
		return false   # a spell cast runs: every new attack is refused (busy check 0x830a6520, SOULS.md "B cast in the DLL")
	if cooldowns[req_kind] > 0.0:
		return false   # obj+0x1f8[kind] > 0 refuses the request (RequestAttack 0x830a50b8)
	if attacking and not press_open():
		return false   # a swing in progress plays to the end, a new press is refused (V, 2026-10-23); see idle_cancel_open
	if not state_accepts():
		return false
	if req_kind == 1 and not y_ready():
		return false
	if req_kind != kind:
		_load_hand(req_kind)
	if "mp_available" in player or player.has_method("mp_available"):
		if player.mp_available() < mp_cost:
			return false
		player.spend_mp(mp_cost)
	_attack_voice()
	knock_x = aim().x   # 0x82450860 -> 0x82451610: the held direction obj+0x270 is latched when the press is accepted
	held_y = aim().y    # obj+0x274, latched with it (AL-I-4)
	if no_swing:
		_fire_no_swing()   # Function_830A19F8: cast pushed, state exited at once, no body anim, no weapon sprite
		return true
	if PlayerSystems.plays_sound(overrides(), weapon_row):
		player.se(weapon_se)   # weapon sound id rec+0x2e at the swing start; art hit-object spawns play it too (art_start, 0x82450fa8)
	_start()
	return true

func _start() -> void:
	var on_floor: bool = player.on_ground if "on_ground" in player else true
	air = not on_floor
	var down: bool = (player.down_input if "down_input" in player else (player.down_held if "down_held" in player else false))
	var room: bool = player.can_stand() if player.has_method("can_stand") else true
	crouch = on_floor and (down or not room) and ("crouching" in player and (player.crouching or (player.has_method("hard_landing") and player.hard_landing())))   # 0x18 if down held (or no room), else 0x17
	from_dash = "dash_t" in player and player.dash_t >= 0.0 and not air
	attacking = true
	body_clock_owned = false
	body_change_pending = false
	recovery = ""
	fresh = true
	body_ticks = _measure_body()
	tick = 0.0
	_hit.clear()
	spr.visible = true
	_show()
	_on_swing_start()
	_apply_weapon_palette()
	replayed = AttackReplay.record_swing(self)   # Survival online: the other consoles replay and judge this swing (RP-1 / RP-2)

## Virtual: the swing's boxes are the plain weapon-frame boxes of boxes() at replay_offset() (ReplaySwing), or the body box (replay_body); false = not replayed.
func replayable() -> bool:
	return true

## Virtual: the weapon frame offset from the player's feet of the current stance (boxes() and the drawn weapon).
func replay_offset() -> Vector2:
	return Vector2(0.0, weapon_offset_y())

## Virtual: the weapon OPD is loaded with its canvas pivot at this origin (null = plain load).
func replay_pivot() -> Variant:
	return null

## Virtual: the swing's hit region is the body animation's box 1 (ReplayBody), not the weapon frame.
func replay_body() -> bool:
	return false

## The recorded swing ends: a cut (hurt, landing, back-dash, weapon change) is announced so the copies cut their replay; a run-out ends on its own there (same weapon animation).
func _end_replay(ran_out: bool) -> void:
	if replayed and not ran_out and attacking:
		AttackReplay.record_cut(player as Player, ReplayKinds.Cut.SWING)
	replayed = false
	spr.remove_meta(AttackReplay.OWNED)   # the VIS stream draws the weapon sprite again (no-op when it was not marked)

## Attack voice (0x830a19f8 -> 0x830ac3d8 random 1..4; the swing Enters roll 6 for the default / knuckle class and 5 for two-handers).
## Each roll clears the pending variant first, then sets its own with 30 %, so the last roll wins. Override for another voice rule.
func _attack_voice() -> void:
	var v := 0
	if randf() < voice_chance:
		v = 1 + randi() % 4
	var listed: Array = overrides().get("voice_listed", [])
	if not no_swing and not listed.is_empty():
		if item_type == WeaponTypes.CESTUS or not (item_type in listed):
			v = 6 if randf() < voice_chance else 0
		if two_handed:
			v = 5 if randf() < voice_chance else 0
	SePlayer.voice(v, player.position, player)

func _measure_body() -> float:
	if not ("spr" in player) or player.spr == null or player.spr.sprite_frames == null:
		return BODY_TICKS
	var f: SpriteFrames = player.spr.sprite_frames
	var n := body_anim()
	if not f.has_animation(n):
		return BODY_TICKS
	var t := 0.0
	for i in f.get_frame_count(n):
		t += f.get_frame_duration(n, i)
	return t

func _end(ran_out := false) -> void:
	_end_replay(ran_out)
	attacking = false
	body_clock_owned = false
	body_change_pending = false
	spr.visible = false
	recovery = ""
	if ran_out and "on_ground" in player and player.on_ground:
		var id: int = recovery_ids[1 if crouch else 0]   # stand 0x17 exit -> idle 1, crouch 0x18 exit -> crouched 8 with the recovery id
		if id != 0:
			recovery = "a%03d" % id
			recovery_crouch = crouch
			recovery_left = maxf(_anim_ticks(recovery) - 1.0, 0.0)

## An air swing that lands is cut (instead of carrying on as a stand swing): weapons that do not lock movement, swing_mode 1; Julius also when
## GetLandAttackAnime gives 0 for the running lash.
func _landing_cuts_swing() -> bool:
	return not locks_movement or int(overrides().get("swing_mode", 0)) == 1

## Landing helper 0x830abc10 switches the current state directly to 0x17.
## 830abc10 preserves the body clock after phase1; weapon timing is independent.
func _land_as_stand_swing() -> void:
	air = false
	crouch = false
	body_ticks = _measure_body()
	body_change_pending = true

# Body selection changed; the next draw retains its clock unless the swing is fresh.
var body_change_pending := false

func body_animation_finished() -> void:
	if attacking and body_clock_owned:
		_end(true)

func _anim_ticks(n: String) -> float:
	if not ("spr" in player) or player.spr == null or player.spr.sprite_frames == null:
		return 0.0
	var f: SpriteFrames = player.spr.sprite_frames
	if not f.has_animation(n):
		return 0.0
	var t := 0.0
	for i in f.get_frame_count(n):
		t += f.get_frame_duration(n, i)
	return t

## Player asks each frame in idle / crouched: play the recovery anim? Any other action (walk, jump, dash, slide, landing, hurt, new swing) drops it.
func recovering(is_crouching: bool, idle_ok: bool) -> bool:
	if recovery == "" or attacking:
		return false
	if not idle_ok or is_crouching != recovery_crouch or recovery_left <= 0.0:
		recovery = ""
		return false
	return true

## Back-dash cancel (0x830aab60): stand swing only, any frame, not a swing that came out of a back-dash; crouch swing never.
func can_dash_cancel() -> bool:   # a landed air swing counts as a ground swing (V-OBSERVED rule; DLL side INFERRED)
	var grounded: bool = player.on_ground if "on_ground" in player else true
	return not crouch and not from_dash and (not air or grounded)

## A running stand swing that idle actions (walk / turn, jump, crouch, look up) and a new press may cut. Default: never (the shared rule is
## the host busy gate on the swing anim set, ATTACK_AND_CANDLES.md 1b). Characters whose DLL vt+0x418 is 1 override it (AlucardAttack).
func idle_cancel_open() -> bool:
	return false

## SW-B1: a running swing a new press may replace (a stand swing that runs idle's checks; Alucard's crouch swing that runs the crouch state's Update).
func press_open() -> bool:
	return idle_cancel_open()

## Ends a running swing (hurt, back-dash, weapon change).
func cancel() -> void:
	if attacking:
		_end()

func _facing() -> int:
	return player.facing if "facing" in player else 1

func _show() -> void:
	var st := _step()
	if st < 0:
		spr.visible = false   # weapon anim over (Axe 59 ticks); the body anim runs on (68)
		return
	spr.animation = anim
	spr.frame = st
	var o: Vector2 = sf.get_meta("offsets")[anim][st] + Vector2(0.0, weapon_offset_y()) + _draw_off()
	SpriteFlip.place(spr, o, _facing() < 0)   # player origin + the per-stance offset

## Number of weapon palette rows per player colour variant.
func palette_interval() -> int:
	return 0

## Alucard overrides this with a fixed row from the equipped weapon.
func weapon_palette_row() -> int:
	return palette_interval() * int(player.variant) if player is Player else 0

## The host selects the row once on weapon creation, after the swing has chosen its sprite set.
func _apply_weapon_palette() -> void:
	var material := spr.material as ShaderMaterial
	if material != null:
		material.set_shader_parameter("palette_offset", weapon_palette_row())

## World hit boxes of the current weapon frame (all boxes; x mirrored by facing).
func boxes() -> Array:
	var out := []
	if not attacking:
		return out
	var st := _step()
	if st < 0:
		return out
	var dy := weapon_offset_y()
	for b in HitCheck.frame_boxes(sf, anim, st):
		out.append(SpriteFlip.box(b, player.position, _facing() < 0, 0.0, Vector2(0.0, dy)))
	return out

## 0x8224ae48 (target Tick): the entry counts down by dt and is cleared at <= 0; runs before the frame's hit checks.
func tick_rehit(dt: float) -> void:
	for lst: Dictionary in [rehit, rehit1, rehit_art, rehit_chain]:
		for e in lst.keys():
			if not is_instance_valid(e):
				lst.erase(e)
				continue
			lst[e] -= dt
			if lst[e] <= 0.0:
				lst.erase(e)
	for e in rehit_body.keys():
		var left := TargetRehit.remaining(rehit_body[e], dt)
		if not is_instance_valid(e) or left <= 0.0:
			rehit_body.erase(e)
		else:
			rehit_body[e] = left

## --- Weapon art hit object (docs/attacks/art/README.md state 0x25 / 0x27: the hand's weapon object in mode 1 = shown without damage, mode 2 = art damage) ---
var art_mode := 0                  ## 0 off, 1 shown (no boxes), 2 art damage
var art_snap := {}                 ## {kind, power, flags, rehit_time, knock} of the art (WeaponArts.hit_object_snap)
var art_speed := 1.0               ## weapon anim speed (row 3: 2.0, row 4: 1.5)
var art_loop := false              ## the weapon anim loops (row 4)
var art_tick := 0.0
var _art_hit: Dictionary = {}

## Starts the hand's weapon object of a weapon art: loads the hand's weapon, shows its swing anim (from its first frame) and, in mode 2, applies its frame boxes with the art numbers.
func art_start(hand: int, mode: int, snap: Dictionary, speed := 1.0, loop := false) -> void:
	if attacking:
		_end()
	if hand != kind or sf == null:
		_load_hand(hand)
	if sf != null and PlayerSystems.plays_sound(overrides(), weapon_row):
		player.se(weapon_se)   # rec+0x2e at every art hit-object spawn, modes 1 and 2 (0x82450fa8 has no mode test; SO-P8-5)
	art_mode = mode
	art_snap = snap
	art_speed = speed
	art_loop = loop
	art_tick = 0.0
	_art_hit.clear()
	air = false
	crouch = false
	if sf != null:
		spr.visible = true
		_apply_weapon_palette()
		if mode == 2:   # the art's weapon object hits: the other consoles replay it and judge it on the victim's console
			replayed = AttackReplay.record_art(self, snap, speed, loop)

## Weapon object off (mode 0).
func art_stop() -> void:
	if art_mode == 2 and replayed and not attacking:
		AttackReplay.record_cut(player as Player, ReplayKinds.Cut.SWING)
		replayed = false
		spr.remove_meta(AttackReplay.OWNED)
	art_mode = 0
	spr.visible = false

func _art_step(dt: float) -> void:
	if art_mode == 0 or attacking:
		return
	var total := maxf(weapon_ticks() - 1.0, 0.0)
	if sf == null or total <= 0.0:
		return
	if art_loop and total > 0.0 and art_tick >= total:
		art_tick = fmod(art_tick, total)
	tick = art_tick
	_show()
	if art_mode == 2 and spr.visible:
		_apply_boxes(boxes_at_art(), _art_hit_dict(), art_snap, null, player.position)
	art_tick += dt * OpdLoader.TICK_RATE * art_speed
	if not art_loop and art_tick >= total:
		spr.visible = false

func _art_hit_dict() -> Dictionary:
	return _art_hit

## World boxes of the weapon frame at the art tick (boxes() needs `attacking`).
func boxes_at_art() -> Array:
	var out := []
	var st := _step()
	if st < 0:
		return out
	var dy := weapon_offset_y() + _draw_off().y
	for b in HitCheck.frame_boxes(sf, anim, st):
		out.append(SpriteFlip.box(b, player.position, _facing() < 0, 0.0, Vector2(0.0, dy)))
	return out

## Re-hit list of a request kind (0 = X hand, 1 = Y hand, 2 = martial art).
func rehit_of(k: int) -> Dictionary:
	return rehit_chain if k == CHAIN_KIND else (rehit_art if k == 2 else (rehit1 if k == 1 else rehit))

## Full attack power of the weapon in hand `k` (0 = X, 1 = Y), 0 for an empty hand (`0x82451908`). Characters with weapon growth override it.
func hand_power(k: int) -> float:
	var d: ItemDef = hand_defs[k]
	if d == null:
		return 0.0 if k == 1 else power()
	return weapon_power(_grown(d.local_index(), float(d.weapon_attack()), float(d.weapon_attack_max())))

func _targets() -> Array:
	var out := enemies.duplicate()
	if stage != null:
		out.append_array(stage.all_enemies())
	if replayed or skip_pvp:   # a recorded swing / object is judged on the victim's console (RP-2): the attacker-side PvpTarget path is off for it
		out = out.filter(func(e): return not (e is PvpTarget))
	return out

var foe_pass := TargetPass.new()   # open while a loop applies the boxes of many objects
var _body_done := false   # body_contacts() already ran for this frame

## DLL state 0x16 (dive kick) or 0xa (slide).
func _kicking() -> bool:
	return ("air" in player and player.air == Player.Air.KICK) or ("slide_t" in player and player.slide_t >= 0.0)

## Re-hit timers and the Spiked Mail region of this frame. The dive kick (Player._kick_touches) runs it first: 0x8244a450 registers the mail with box 0, the kick with
## box 1, and a query returns the first match. Returns true when the mail touched something.
func body_contacts(dt: float) -> bool:
	_body_done = true
	tick_rehit(dt)
	var mail := _mail_contact()
	_pose_contact()
	return mail

const POSE_REHIT := 0.5        # vt+0x3e4 out[2] for every anim but the dive kick
const SLIDE_FLAG := 0x100000   # 0x8244a450: anim ids 0x17..0x1b
## OPD box 1 of a body pose while no hand is in use (0x8244a450 -> DLL vt+0x3e4, e.g. Soma 0x830a63d0): the slide of everybody who has the box (Maria has none) and
## the raised blade of Fuma's look-up pose (anim 6, 0x83641238). Power int((1 + 0.01 Spiked Boots, slide only) x (0.25 STR + 1)), blow 50 along the facing.
func _pose_contact() -> void:
	var p := player as Player
	if p == null or p.attack != self or p.dead or attacking or not p.is_physics_processing() or p.spr == null:
		return
	var fuma := p.def != null and p.def.key == "Fuma" and not SkeletonForm.is_skeleton(p)
	var slide := p.slide_t >= 0.0
	if not slide and not (fuma and p.look_up and String(p.spr.animation) == "a%03d" % p.def.opd_of(6)):
		return
	var box: Variant = p.attack_rect()
	if box == null:
		return
	var boots := 1.0 + 0.01 * float(p.equip_stat.get(3, 0)) if slide else 1.0
	var pw := float(int(boots * (0.25 * strength + 1.0)))
	var fl := (Player.FUMA_BODY_FLAGS if fuma else Player.KICK_FLAGS) | (SLIDE_FLAG if slide else 0)
	var was := skip_pvp
	skip_pvp = AttackReplay.record_body(p, pw, fl, POSE_REHIT)
	hit_targets([box], {}, pw, fl, rehit_body, POSE_REHIT, true, null, p.position, Player.BODY_BLOW, Vector2(p.facing, 0))
	skip_pvp = was

## The body is registered a second time with stat 32, even when no weapon
## is active and the wearer took no damage (0x8244ae68 / 0x8244afe8).
func _mail_contact() -> bool:
	var p := player as Player
	if p == null or p.attack != self or p.dead or not p.is_physics_processing():
		return false
	var touched := false
	var stat := float(p.equip_stat.get(32, 0))
	if stat > 0.0:
		const MAIL_FLAGS := 0x80000084
		const MAIL_TIME := 0.5
		var shapes := [p.armor_contact_shape()]
		var was := skip_pvp
		skip_pvp = AttackReplay.record_region(p, AttackReplay.Region.MAIL, shapes, int(stat), MAIL_FLAGS, MAIL_TIME)
		touched = hit_targets(shapes, {}, int(stat), MAIL_FLAGS, rehit_body, MAIL_TIME, true, p, p.position, 0.0)
		skip_pvp = was
	return touched

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if not _body_done:
		body_contacts(dt)
	_body_done = false
	cooldowns = cooldowns.map(func(c): return maxf(0.0, c - dt))
	# 0x82450860: bit 6 (Y) is read after bit 5 (X) and overrides it when its conditions hold.
	if InputMap.has_action("attack2") and GameInput.just("attack2") and y_ready():
		request(1)
	elif InputMap.has_action("attack") and GameInput.just("attack"):
		request(0)
	if recovery != "":
		recovery_left -= dt * OpdLoader.TICK_RATE
	_slash_hits()
	WeaponThrown.hits(self)
	WeaponCasts.hits(self)
	_art_step(dt)
	if not attacking:
		return
	# Hurt (FUN_830ab088) and the back-dash (Player -> cancel()) end a swing early. An air swing that lands: weapons without rec+8 bit 0x4000 (axes, great swords,
	# maces, spears, guns ...) carry on as a rooted stand swing 0x17 (Function_830ABC10, V-OBSERVED for the axe); weapons with it (swords, katanas, knives,
	# knuckles, rapiers) leave the overlay in the landing helper 0x830abb10, i.e. the swing is cut (below). Floor loss does not cut (V-OBSERVED).
	if ("hurt_t" in player and player.hurt_t > 0.0) or ("knock" in player and player.knock) or ("dead" in player and player.dead):
		_end()
		return
	if air and _landing_cuts_swing() and "on_ground" in player and player.on_ground:
		_end()
		return
	if air and locks_movement and "on_ground" in player and player.on_ground:
		_land_as_stand_swing()
	if not body_clock_owned and tick >= maxf(body_ticks - 1.0, 0.0):
		_end(true)
		return
	_show()
	var swing_boxes := boxes()
	if not swing_boxes.is_empty() and "knock_field" in player:
		player.knock_field = knock_speed if knock_speed > 0.0 else 0.0   # AL-P2-4: player +0x18 (0x8244a450): the hand weapon's rec+0x0c knock when > 0, kept until the next such attack
	_apply_boxes(swing_boxes, _hit, {}, null, player.position)
	free_partner_stone(swing_boxes, power())
	tick += dt * OpdLoader.TICK_RATE   # native clock rate; physics remains 60 Hz

# Candles, bones and enemies against a list of world attack boxes. `done` holds the candles / bones this attack already hit (once per swing / slash);
# enemies go through the shared target re-hit list. `snap` = the weapon fields a cast object kept from its cast (kind, power, flags, rehit_time).
func _apply_boxes(bs: Array, done: Dictionary, snap := {}, source: Node = null, region_pt := Vector2.INF) -> bool:
	var was := skip_pvp
	skip_pvp = was or snap.has("replayed")   # a recorded cast object / art: judged on the victim's console
	var hand_knock := knock_speed
	knock_speed = snap.get("knock", knock_speed)   # a weapon art's own blow
	var touched := hit_targets(bs, done, snap.get("power", power()), snap.get("flags", flags), rehit_of(snap.get("kind", kind)), snap.get("rehit_time", rehit_time), false, source, region_pt)
	knock_speed = hand_knock
	skip_pvp = was
	return touched

# The one target walk of every player attack (weapon swing, slash, spell, dive kick, Fuma's spin): the host hit code 0x8244b258 tests the attack boxes against
# every registered region whose flags carry 0x8 / 0x10 ("can be hit": enemy hurt boxes, candles, breakable shots, and the hit boxes of enemy attacks, which
# all carry 0x8 in 0x40000009) and reports the contact to the attacker (the dive kick bounces on it, vt+0x1d4(1)). Damage goes to what has HP
# (candle take_hit, shot take_player_hit, enemy receive_hit under the re-hit list `lst`). Returns true when any such region was touched, damaged or not.
# `timed`: candles and shots too hit again after the re-hit time (the kick / spin box stays on them), else once per `done`.
func hit_targets(bs: Array, done: Dictionary, pw: float, fl: int, lst: Dictionary, rehit_t: float, timed := false, source: Node = null, region_pt := Vector2.INF, contact_speed := -1.0, contact_vec := Vector2.ZERO) -> bool:
	var touched := false
	if bs.is_empty():
		return false
	if stage != null and stage.player_attacks != null:
		stage.player_attacks.register(source if source != null else self, bs)
	var qpt: Vector2 = bs[0].get_center() if bs[0] is Rect2 or contact_speed >= 0.0 else _cast_point()
	var speed := contact_speed if contact_speed >= 0.0 else knock_speed
	var direction := contact_vec if contact_speed >= 0.0 else knock_vec()
	var reg: Vector2 = region_pt if region_pt.is_finite() else qpt   # where the attack region is registered (STAGES.md "Stage values settled"): the player for frame boxes, else the shot
	if stage != null:
		for c in stage.candles:   # any player attack box breaks a candle (ATTACK_AND_CANDLES.md)
			if is_instance_valid(c) and not c.broken and in_room_scope(qpt, HitCheck.rects_of(c)[0].get_center() if not HitCheck.rects_of(c).is_empty() and HitCheck.rects_of(c)[0] is Rect2 else c.position) and HitCheck.any_of(bs, HitCheck.rects_of(c)):
				touched = true
				if _fresh(c, done, lst, timed):
					_mark(c, done, lst, rehit_t, timed)
					TargetPass.strikes += 1
					if "next_rehit" in c:
						if "next_flags" in c: c.next_flags = fl
						HitCheck.mark_object_contact(c, bs)
						c.next_rehit = rehit_t   # the break wall's cool-down = the hitting region's re-hit time (0x8237bc68 state 2)
					GimmickCell.note_attack(c, bs, direction, speed)   # cell, break wall and candle take their hit direction from the attack (0x82227f00)
					if stage.has_method("hit_candle"):
						stage.hit_candle(c, pw, player)
					else:
						c.take_hit(pw, player)
		for b in stage.bones:   # enemy shots: deflect or break (EnemyBone.struck, 0x8249e568), take a hit (breakable shots, rule 9), or just be a contact target
			if not is_instance_valid(b) or not in_room_scope(b.position if "position" in b else qpt, reg):   # the shot is the query, the attack the region
				continue
			if b.has_method("struck") and HitCheck.first_hurt(bs, b.shapes() if b.has_method("shapes") else [b.rect()]) >= 0:
				touched = true
				if _fresh(b, done, lst, timed):
					_mark(b, done, lst, rehit_t, timed)
					TargetPass.strikes += 1
					HitCheck.mark_attack(b, qpt, speed, direction)
					b.struck()
			elif b.has_method("take_player_hit") and not b.dead and HitCheck.any(bs, b.hurt_rect()):
				touched = true
				if _fresh(b, done, lst, timed):
					_mark(b, done, lst, rehit_t, timed)   # Yorick's skull: 10 HP target (enemy_yorick_skull.gd, 0x824f97a8)
					HitCheck.mark_attack(b, qpt, speed, direction)
					HitCheck.mark_object_contact(b, bs)
					TargetPass.strikes += 1
					b.take_player_hit(pw, fl, player.position, _kicking())   # the kick / slide sends the skull away first
			elif "harmful" in b and b.harmful and not b.dead and (int(b.get("flags")) & 0x8) != 0 and b.has_method("hit_rects") and HitCheck.first(b.hit_rects(), bs[0]) != null:
				touched = true   # a hit box with flag 8 and no HP of its own (the Axe Knight's axe): a contact target only
	var in_pass := foe_pass.ready(_targets, replayed or skip_pvp)
	var list: Array = foe_pass.targets if in_pass else _targets()
	var bounds: Array = foe_pass.bounds
	var span := TargetPass.bounds_of(bs) if in_pass else Rect2()
	var at := TargetPass.strikes
	for i in list.size():
		if in_pass and at == TargetPass.strikes and not span.intersects(bounds[i], true):   # far away; after a strike of this walk everything is asked again
			continue
		var e: Variant = list[i]
		if not is_instance_valid(e) or e.removed or not e.visible or e.hp <= 0.0 or (e.has_method("hittable") and not e.hittable()):
			continue
		var split_queries: bool = e.has_method("weapon_query_parts")
		var parts := {}
		if split_queries:
			var room := stage.hit.room_px(player.position.floor()) if (fl & 4) != 0 and stage != null and stage.hit != null else 0
			parts = e.weapon_query_parts(bs, room)
			if int(parts.armor) >= 0:
				touched = true
				if float(lst.get(e.armor_hit_target, 0.0)) <= 0.0:
					lst[e.armor_hit_target] = _rehit_for(e, rehit_t)
					TargetPass.strikes += 1
					e.armor_weapon_feedback(bs, int(parts.armor), fl)
			if int(parts.head) < 0: continue
		var bi := int(parts.head) if split_queries else first_hurt_in_scope(bs, e, reg)
		if bi >= 0:
			touched = true
			if lst.get(e, 0.0) > 0.0:
				continue
			if e.has_method("hittable_by") and not e.hittable_by(player):   # room lock (DLL_FCfranc +0x44b9, host 0x82254240 / 0x8225afa0): a hit from another room is dropped
				continue
			HitCheck.mark_part(e, bi)   # Gergoth: the box hit decides the leg armour (enemy_gergoth.gd)
			HitCheck.mark_contact(e, bs, bi)   # spark / number at the struck part
			HitCheck.mark_attack(e, qpt, speed, direction, player)
			lst[e] = _rehit_for(e, rehit_t)
			var dealt := HitCheck.strike(e, pw, fl, [player, hit_partner])
			HitCheck.mark_contact(e, bs, -1)   # a stale point never leaks into another source's hit
			hit_enemy.emit(e, dealt)
			if dealt > 0.0 and player.has_method("on_dealt_damage"):
				player.on_dealt_damage()   # SO-P3 Succubus (message 0x114)
	return touched

# AIL-6 (PLAYER_AILMENTS.md 3, resolver 0x8244bf10): in Co-op another player's WEAPON swing region (weapon object flags 0x80000001 | elements; the held-whip
# links too) touching a stoned player's body frees the stone at the first touch (power > 0, victim not untouchable); nothing else happens to the victim.
# Shots, spells, souls, glyphs, subweapons, arts and kicks never call this. In Survival the PvP report path clears it (Pvp.victim_hit).
func free_partner_stone(bs: Array, pw: float) -> void:
	if stage == null or bs.is_empty() or pw <= 0.0 or StageSession.survival():
		return
	for p in stage.players:
		if p == player or not is_instance_valid(p) or p.get("dead") == true or p.get("ailments") == null or not p.ailments.has[PlayerAilments.STONE]:
			continue
		if HitCheck.any(bs, p.body_rect()):
			p.ailments.free_by_partner(pw)

# Room scope of the box search 0x823c4e00 (STAGES.md "Stage values settled"): a query box only meets regions registered in its own room, the rooms of that room's .hit2
# list and room 0. For a player attack the victim's box is the query, the attack the region (player position for frame boxes, the shot's own place else).
# Touching rooms are always in the list, so only overlaps between boxes of non-touching rooms are dropped. Without list data (a hit map built by hand) everything is in scope.
func in_room_scope(query_pt: Vector2, region_pt: Vector2) -> bool:
	if stage == null or stage.hit == null:
		return true
	return stage.hit.scope_sees_px(query_pt, region_pt)

## First hurt box of `e` the attack boxes overlap whose own room (the enemy's box is the query) sees the attack's region point; -1 when none.
func first_hurt_in_scope(bs: Array, e: Object, region_pt: Vector2) -> int:
	var hurt: Array = e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes()
	return HitCheck.first_hurt_by(hurt, func(hb) -> bool: return HitCheck.any(bs, hb) and in_room_scope(hb.get_center(), region_pt))

func _fresh(o: Object, done: Dictionary, lst: Dictionary, timed: bool) -> bool:
	return lst.get(o, 0.0) <= 0.0 if timed else not done.has(o)

# The target's re-hit time for this attacker: the weapon's clamped time, raised to the enemy's own floor when it has one (DLL `vt+0x2a4(t, 1)` -> host `0x82254240`:
# `if hitrecord[+0x1c] < vt+0x2ac() then hitrecord[+0x1c] = vt+0x2ac()`, DLC_ENEMIES.md "Hit floor").
func _rehit_for(e: Object, rehit_t: float) -> float:
	var t := TargetRehit.clamp_time(rehit_t)
	if "min_rehit" in e:
		t = maxf(t, float(e.min_rehit))
	return t

func _mark(o: Object, done: Dictionary, lst: Dictionary, rehit_t: float, timed: bool) -> void:
	if timed:
		lst[o] = _rehit_for(o, rehit_t)
	else:
		done[o] = true

# Cast point of the slash chain: the body centre (0x82448730), like the spell casts.
func _cast_point() -> Vector2:
	return player.target_point() if player.has_method("target_point") else player.position

# Builds one stage of the Valmanway / 0x8b slash chain (WeaponSlash). Stage 0 takes the facing at the cast; each stage asks for the next
# one through its next_requested signal.
func _fire_slash(stg: int, excess: float) -> void:
	if stg == 0:
		slash_dir = player.facing if "facing" in player else 1
	var s := WeaponSlash.new()
	s.setup(slash_dir, stg, excess)
	s.position = Vector2(WeaponSlash.place_x(_cast_point().x, slash_dir), _cast_point().y)
	s.next_requested.connect(func(ex: float) -> void: _fire_slash(stg + 1, ex))
	s.set_meta("snap", {"kind": kind, "power": power(), "flags": flags, "rehit_time": rehit_time})   # the cast keeps its weapon when the other hand swings
	slashes.append(s)
	var w: Node = player.get_parent() if player.get_parent() != null else self
	w.add_child(s)
	AttackReplay.record_cast(self, ReplayKinds.Cast.SLASH, s, [slash_dir, stg, s.position])

# Slashes: hit tests every frame (their own box list, shared re-hit list); freed ones drop out.
func _slash_hits() -> void:
	slashes = slashes.filter(func(s): return is_instance_valid(s) and not s.dead)
	foe_pass.begin()
	for s in slashes:
		_apply_boxes(s.hit_rects(), s.done, s.get_meta("snap", {}))
	foe_pass.end()

## The owner's draw offset (Player.draw_offset: weapon art row 4's hop), zero for other owners.
func _draw_off() -> Vector2:
	return player.get("draw_offset") if player != null and "draw_offset" in player else Vector2.ZERO
