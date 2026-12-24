# Soma (and any character through `def`, roadmap M2/05): walk / jump / crouch with pixel-exact collision against StageHit.
# Units: px and px/s, dt = 1/60. Movement values from dllSoma.dll, see docs/PLAYER_PHYSICS.md.
class_name Player extends Node2D
signal loop_made(id: int, cue: String, offset: Vector2, start: bool)   # a looping cue of this player's attack started / stopped (NetSession relays it, M5/34)
var _loop_seq := 0
signal phrase_said(index: int)   # this console's player sent a phrase-wheel line (StageMenu.say); NetSession sends it on (PHRASE)
signal sound_made(cue: String, offset: Vector2)   # offset = where the sound was made relative to the player (shots, spells); a sound this player's console made (NetSession relays it so the other consoles' copies play it, M5/34)
const DT := 1.0 / 60.0   # nominal physics step
const DT_MAX := 2.0 / 59.94   # exe main loop 0x82222c08 clamps the measured frame time to this (roadmap M1/08)
const WALK := 90.0       # px/s
const JUMP_V := -290.0   # px/s, state 0xb Enter ctrl+0x1c (overwrites the -300 of 0x830ae0d8; INFERRED, roadmap M1/06)
const GRAVITY := 580.0   # px/s^2
# jump states 0xb..0xe, jump block ctor 0x830ad490 (docs/PLAYER_PHYSICS.md "Jump behaviour", CHARACTER_PHYSICS.md "Double jump")
const CUT_TIME := 0.45   # ctrl+0x14: releasing jump before this -> state 0xe
const CUT_VY := -50.0    # ctrl+0x28: state 0xe caps the rise
const CUT_GRAVITY := 630.0  # ctrl+0x2c: state 0xe gravity
const FALL_VY := -8.0    # ctrl+0x20: rise ends (-> fall) once vy >= this
const DJ_VY := -203.0    # ctrl+0x24: double jump (state 0xc)
const DAMP_VY := -32.0   # DAT_83092218: state 0xd damps only while vy < this
const DAMP_RATE := 12.0  # DAT_830921f8: vy -= vy * 12 * dt
const DJ_HOLD := 0.05   # ctrl+0x18: state 0xc keeps vy while jump is held this long
enum Air { NONE, RISE, CUT, DOUBLE, FALL, KICK, CUT_FALL, DAMP }   # 0xb, 0xe, 0xc, 0xf, 0x16, 0x10, 0xd
const CUT_FALL_GRAVITY := 627.2   # DAT_830921ec: state 0x10 Enter 0x830ad380 (after a cut); 0x10 always lands light 0x11
# dive kick = state 0x16 (air, down + jump after the double jump), Enter 0x830adec0 / Update 0x830ae0d8
const KICK_VX := 260.0     # DAT_830921b0, digital direction (analog stick scaling not built)
const KICK_VY := 450.0   # Native normal dive-kick vertical speed.
const KICK_BOUNCE_HOLD := 0.5   # 0x830ae0d8: the bounce rise counts as held for 0.5 s (past CUT_TIME, so it is never cut)
const KICK_BOUNCE_VY := -300.0  # DAT_830921c0: kick hit something (obj+0x27c set by the exe hit code 0x8244b258) -> state 0xb
# slide = state 0xa (crouch + jump on solid floor), Enter 0x830acc18 / Update 0x830acd70 (CHARACTER_PHYSICS.md "Slide")
const SLIDE_SPEED := 3.0   # x base speed P+0x13c (x (1 + 0.01*Slick Boots %) P+0x18c, not built)
const SLIDE_DECEL := 6.0   # x base speed, against the slide
const SLIDE_TIME := 0.6    # s, DAT_83092284
# back-dash, shared by all characters: Enter 0x830ac838 / Update 0x830ac970 (CHARACTER_PHYSICS.md "Back-dash")
const DASH_SPEED := 3.0    # x base speed, backwards; x (1 + 0.01*Moonwalkers P+0x190, not built)
const DASH_BRAKE := 9.0    # x base speed
const DASH_TIME := 0.4     # s
const DASH_ATTACK_BRAKE := 24.0   # x base speed (DAT_830921fc): brake once a swing starts in the dash
const DASH_JUMP_AX := 12.0  # x base speed (DAT_830921f8): jump out of a dash, ax toward facing
const MAX_FALL := 480.0  # px/s
# Soma OPD animation indices (see docs/SPRITES.md; guessed from preview contact sheet)
const A_IDLE := 0
const A_WALK := 1
const A_CROUCH := 5
# Axe swing body anims: DLL anim ids 0x91/0x92/0x93 -> p_soma 54/55/56 "yoko", 68 ticks each, no recovery anim (ATTACK_AND_CANDLES.md 1c, CONFIRMED)
const A_ATTACK := 54
const A_CROUCH_ATTACK := 55
const A_ATTACK_AIR := 56
# Body box, px from the feet: the character DLL's default rect (vt+0x290, copied to +0x980..+0x98c; PLAYER_PHYSICS.md "Hitboxes", CONFIRMED). It is both the hurt
# box and the tile collision box (the mover adds it to the probe position). Per character in CharacterDef.body_box / low_box; these are Soma's.
const BODY_BOX := Rect2(-4, -40, 8, 39)
const LOW_BOX := Rect2(-4, -16, 8, 15)
# MP regeneration (COMBAT.md "MP", P::Update 0x830a7e40): base 1.0 MP/s; equipment adds 0.2*v, 1/3*v while walking
const MP_REGEN := 1.0
const A_JUMP := 11       # "suityoku" = vertical jump, 6 steps, last one held
const A_DOUBLE_JUMP := 10   # "nida" second-jump flip (CHARACTER_PHYSICS.md; DLL anim id 0x20 -> OPD mapping open)
# Hurt anims: DLL anim ids 0x32 (hit type 1) / 0x36 (flinch 0x1a) / 0x38 (hop 0x1c) -> p_soma 30 / 32 / 33 via animmap.json (table 0x830922e0, CONFIRMED), mode 0 = no loop
const A_HURT_T1 := 30
const A_HURT := 32
const A_HURT_HOP := 33
# Hit types 3 / 4 = state 0x1b (Enter 0x830a8bd0): anim 0x37 -> p_soma 31, motion mode 1 (low posture: low body box) for the same flinch time; its Update
# 0x830a8cf0 then clears the hit type and enters the crouch state 8 (0x1a's 0x830a8b68 enters idle 1). CONFIRMED (characters/soma.md step 5).
const A_HURT_LOW := 31
const HURT_IDS := {A_HURT_T1: 0x32, A_HURT: 0x36, A_HURT_LOW: 0x37, A_HURT_HOP: 0x38}
# Death = DLL state 0x1f (Enter 0x830a93b0, Update 0x830a9668, landing 0x830a9708; dllSoma TU, docs/PLAYER_DEATH.md): anim 0x46 -> p_soma 35
# "yarare" (mode 0, held on its last step); every character's table maps 0x46, the remap picks its own OPD anim.
const A_DEATH := 35
const DEATH_VX := 24.0        # DAT_830921fc: odd hit types away from facing, even toward it, other types 0
const DEATH_VY := -64.0       # DAT_83092220
const DEATH_GRAVITY := 78.4   # UNK_83092254
const A_SLIDE := 22    # Soma OPD 22 `sura` = his DLL anim 0x17 (flat slide; the other characters reach their own flat slide anim through soma_remap); his 0x18 = OPD 23 is the steep-downhill slope anim (SLOPE_SLIDE_ANIM)
## Slope slide anim (characters/soma.md "Slope slide", FACTS): DLL anim id of the steep-downhill slide per character key (Soma 0x18 = OPD 23, Julius 0x1b = OPD 29, Yoko 0x1b = OPD 21, Maria 0x1b);
## Jonathan, Charlotte, Shanoa, Alucard, Richter, Simon, Fuma have no switch in their slide Update.
const SLOPE_SLIDE_ANIM := {"Soma": 0x18, "Julius": 0x1b, "Yoko": 0x1b, "Maria": 0x1b}
const SLOPE_LIMIT := PI * 0.125   # 0.125 x obj+0x2c8 (= pi)
# landing states 0x11..0x14, picked by state 0xf Update 0x830ad220 (PLAYER_AUDIT.md rows 20, 21, 30, 35; CONFIRMED)
const LAND_MID_VY := 200.0    # DAT_830921e4: vy at touch-down >= this -> 0x12
const LAND_HARD_VY := 400.0   # DAT_830921e8: >= this -> hard landing 0x13 / 0x14
const LAND_FAST_VX := 135.0   # 1.5 x walk: |vx| above -> 0x14
const LAND_BRAKE := 480.0     # 0x13 brake, px/s^2 (0x830ae630)
const LAND_BRAKE_FAST := 960.0   # 0x14 brake (0x830ae918)
const LAND_LOCK := 21.0 / 60.0   # 0x13 ends with anim 0x26 (21 ticks)
const LAND_LOCK_FAST := 36.0 / 60.0   # 0x14 ends with anim 0x27 "kaitenn" (36 ticks)
const KICK_LAND_LIGHT := 0.1  # dive kick shorter than this lands in 0x11
const KICK_LAND_MID := 0.15   # shorter than this -> 0x12, else 0x13 / 0x14
# landing anims: DLL anim ids 0x23 / 0x25 / 0x26 / 0x27 -> p_soma 19 / 12 / 13 / 36 via animmap.json
const A_LAND := 19
const A_LAND_MID := 12
const A_LAND_HARD := 13
const A_LAND_ROLL := 36
# DLL anim 0x22, CONFIRMED (title-update dllSoma; dllFuma the same): written by the 0xb -> 0xd change 0x830ad6c8, the 0xe -> 0x10 change
# 0x830ad790 and every 0xf Update (0x830ad128), each only while no attack request runs (obj+0x260 == 6). The 0xd Enter (0x830a2a90,
# dllFuma 0x836493e0) and Update write no anim, and 0xc -> 0xd is a plain ChangeState: after a double jump anim 0x20 keeps running in 0xd.
const A_FALL := 9
const A_JUMP_WALK := 8    # DLL anim 0x1f: state 0xb Enter 0x830ad788 with a direction / velocity (else 0x1c = A_JUMP)
const A_KICK := 40        # DLL anim 0x2d (straight down), animmap Soma[0x2d] = OPD 40 (Enter 0x830adec0)
const A_KICK_ANGLED := 39 # DLL anim 0x2e (angled), animmap Soma[0x2e] = OPD 39
const A_BACKDASH := 21    # DLL anim 0x2a (back-dash Enter 0x830ac838 writes obj+0x248 = 0x2a, CONFIRMED); animmap Soma[0x2a] = OPD 21, plays once. (0xe9/0xea = OPD 85/86 are a different state)
const A_TURN := 3        # DLL anim 0x11, state 5 (0x830ab7d0), 26 ticks, cancellable

var hit: StageHit
var vel := Vector2.ZERO
var fx := 0.0            # sub-pixel position of feet (bottom centre)
var fy := 0.0
var on_ground := false
var facing := 1
var crouching := false
var down_held := false
var down_input := false   # real down input (down_held is forced during a crouch swing)
var spr := AnimatedSprite2D.new()
var _body := PlayerBodyAnim.new(spr)   # advances spr on the physics step (player_body_anim.gd)
var cur_anim := ""
var jump_held := false
var air := Air.NONE
var air_t := 0.0         # time in the current jump state (obj+0x238)
# In water (live Xenia log 2026-10-24, docs/gimmicks/sluice.md "Soma in water"): DLL flag +0x2d4. Walk 45 (half), falling speed halved on entry and capped 240,
# gravity about half (held jump rises ~140 px vs 72), jump impulses unchanged, air jump repeatable (0x830aba30), dive kick refused (0x830ab978).
# Flag writer read 2026-11-15 (0x82446ad8 -> DLL vt+0x1b4 -> 0x823c2340): the probe point is the body-box centre (0x82448730), tile water (bit 0x08) or a sluiceWater volume; run speed halving untested (walk only).
const WATER_MAX_FALL := 240.0
const WATER_GRAVITY := 0.5
var in_water_at: Callable = Callable()   # stage hook: point -> bool (GimmickSluiceWater.is_water)
var water := false
var water_rects: Callable
var _water_effects: Array[WaterSplash] = []
var _water_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var air_jump_used := false   # obj+0x256, cleared on landing
var gravity := GRAVITY   # P+0x15c
var slide_t := -1.0      # >= 0 while sliding
var slide_vx := 0.0
var drop_y := -1         # feet row of the one-way platform being dropped through (obj+0x30c); its tiles are ignored
var kick_vx := 0.0
var dash_t := -1.0       # >= 0 while back-dashing
var dash_vx := 0.0
var dash_held := false
var script_dash := false
var kick_bounced := false   # obj+0x27c; set by kick_hit()
var rise_hold := 0.0     # state 0xb treats jump as held while air_t < this (kick bounce 0.5 s)
var jump_walk := false   # 0xb entered with a direction / vx (anim 0x1f)
var turn_t := 0.0        # > 0 while turn state 5 is active; completion comes from the body clock
var _turn_request := 0   # ground animation request (+0x244), consumed next update
var _turn_input_dir := 0
var land := 0           # landing state 0x11..0x14, 0 = none
var land_t := 0.0
var land_len := 0.0      # lock (0x13/0x14) or anim length (0x11/0x12)
var land_vx := 0.0       # 0x13/0x14 keep vx and brake it
var air_mvx := 0.0       # air vx P+0x150, px/s (air control 0x830ab2e8)
var air_ax := 0.0        # air ax P+0x158 (back-dash jump), cleared when vx reaches 0
var air_vx := 0.0        # horizontal speed of the last airborne frame, px/s

func kick_hit() -> void:   # call when the dive kick's attack box hits a target (exe 0x8244b258 -> vt+0x1d4(1))
	if air == Air.KICK:
		kick_bounced = true
		kick_hits = mini(kick_hits + 1, 100)
var variant := 0
## Comrade panel portrait (HUD.md): the "bust up" frame of this character's sprite set; the HUD reads bust_dir / bust_frame by name.
var bust_dir: String:
	get:
		return def.sprite_dir if def != null else "res://assets/soma"
var bust_frame: int:
	get:
		return def.bust_frame if def != null else 424
## HUD portrait g_faceNN: the character id - 1 (HUD.md); the HUD reads it by name.
var face_id: int:
	get:
		return maxi(def.char_id - 1, 0) if def != null else 0
# scripted input for --selftest (dir, jump, down)
var script_in := Vector3.ZERO
var use_script := false
var hp := 300.0          # player_default.def Soma (COMBAT.md table)
var max_hp := 300.0
var con := 5.0           # CON -> DEF = 0.5*CON
var mnd := 5.0
var lck := 5.0           # player_default Soma LCK (COMBAT.md table; label INFERRED); block roll and drops
var equip_def := 0.0     # 0x8245aa88: weapons (rec+0x20, both hands) + armour (rec+0x3c); EquipStats.fold "def"
var con_bonus := 0.0     # armour o32 / o34 / o36 -> vt+0x314 / 0x318 / 0x31c (bonus half of CON, MND, LCK)
var mnd_bonus := 0.0
var lck_bonus := 0.0
var hurt_anim := 32      # OPD anim of the running flinch (A_HURT; type 1 -> A_HURT_T1)
var hurt_t := 0.0       # remaining flinch lock (player_damage.gd)
var hurt_low := false   # the running flinch is state 0x1b (hit types 3 / 4): low posture
var in_maiden := false     # DLL +0x2c (vt+0x3b0 / 0x3b4): inside an iron maiden: not drawn (0x824476b8), no damage (0x8244bf10 returns -1), not targeted (gimmick_iron_maiden.gd)
var held_by: Node = null # host +0x97c: held by an enemy (Succubus kiss, 0x82449328: DLL state 0x20, input lock vt+0x218(1)); no input / motion until released (0x824493f0)
var look_up_t := 0.0     # time in state 0x21 (obj+0x238): the PROVOC voice fires once at CharacterDef.look_up_voice_time
var look_up := false     # DLL state 0x21 (shared core Enter 0x8325e8c8 in dllShanoa): idle with Up held, anim id 6; Up released -> idle
var script_up := false   # tests / scripts: Up held
var vacuum := false      # DLL state 0x1d: caught by Persephone's vacuum (host 0x8244b018 sends hit type 0xd, enemies/pros.md "Suction"); no input / motion
var vacuum_hold := false # state 0x1d Update: the host's 0xd of the last frame is cleared first, so the player leaves one update after the last catch
var held_hit_t := 0.0    # state 0x20: a hit while held plays anim 0x32 for 0.2 s (timer state +0x14), then 0xfc again
var possessed_by: Node = null   # host +0x93c: an Imp controls this player (docs/enemies/imp.md, state 6 sub 5/6); cleared by the Imp
var ailments: PlayerAilments = null   # poison / curse / stone (docs/PLAYER_AILMENTS.md), host bits behind DLL vt+0x140 / 0x148
var _forcing_input := false
var pull_acc := Vector2.ZERO    # host +0x9d8 / +0x9dc: summed message 0x205 vectors (Gergoth's vacuum), added to the position once per frame by 0x82458448 and cleared
var forced_dir := 0             # host +0x940 forced left / right input bit (control object 0x822e9f58): -1 / +1 replaces the stick x, 0 = none
var forced_jump := 0            # forced Jump bit (0x824495e8 bit 0x10): 0 none, 1 pressed this tick (becomes 2), 2 held (warpMirror state 5)
# --- hurt: state 0x1c knockback hop (Enter 0x830a8c08, velocity 0x830ab498, Update 0x830a8cc8; launch dllSoma) ---
var knock := false       # in state 0x1c: no control until landing
var knock_vx := 0.0
var knock_field := 0.0   # object +0x18 (0x825bd588 = 0; written by box-1 weapon and animation attacks 0x8244a450): read by the guard reactions that rescale a velocity (AL-P2-4, shield.md "Own handlers")

func knockback(hit_type: int) -> void:   # hit types 5..10 only; others do nothing (FUN_830ab498 returns)
	if hit_type < 5 or hit_type > 10:
		return
	var v := 128.0 if hit_type <= 6 else 96.0   # DAT_83092224 / DAT_8309221c
	vel.y = -128.0 if hit_type <= 6 else -64.0   # DAT_83092228 / DAT_83092220
	# odd types: away from facing; even: toward facing (obj+0x250 == 0 is +x = our facing 1)
	knock_vx = (-v if hit_type % 2 == 1 else v) * facing
	knock = true
	slide_t = -1.0; dash_t = -1.0
	on_ground = false
	_air(Air.FALL)
	gravity = GRAVITY   # Enter leaves P+0x15c as it was (INFERRED: the normal 580)
# --- end hurt ---
var dead := false        # DLL vt+0x9c: P+0x134 != 0 (set when HP drops below 1, 0x830a8378)
var down := false        # DLL vt+0xa0: P+0x134 == 2, the death hop has landed (co-op grave / skeleton timer starts here, COOP.md)
var death_vx := 0.0

# State 0x1f Enter 0x830a93b0. The hurt check every state runs first (0x830ab1b0) sends a dead player here instead of a hurt state.
func die(hit_type: int) -> void:
	# grounded in a motion-mode-1 state (crouch 8, slide 0xa, hard landing 0x13 / 0x14) and obj+0x254 clear (INFERRED: always): no hop
	var still := on_ground and (crouching or slide_t >= 0.0 or hard_landing())
	if stone:   # state 0x1f Enter: event 6 off (the dust of the break), the stone anim clock is released
		StoneDust.burst(self, true)
		spr.speed_scale = 1.0
	if ailments != null:   # AIL-3: the three ailment bits are cleared silently at death (P+0x130 = 0)
		ailments.clear_at_death()
	dead = true
	down = false
	if _is_local():
		ErrorLog.event("death", "hit type %d" % hit_type)
	hurt_t = 0.0
	knock = false; knock_vx = 0.0
	slide_t = -1.0; dash_t = -1.0; land = 0
	air_ax = 0.0; air_mvx = 0.0
	if attack != null:
		attack.cancel()
	if soul != null:
		soul.cancel()
	spr.modulate.a = 1.0
	death_vx = 0.0
	if hit_type >= 1 and hit_type <= 12:   # obj+0x2b4 switch: odd 1..0xb away from facing (obj+0x250 == 0 is +x), even 2..0xc toward it
		death_vx = DEATH_VX * (-facing if hit_type % 2 == 1 else facing)
	if SkeletonForm.is_skeleton(self):   # 0x830a93b0, skeleton: no hop, down at once, event 7: it falls apart
		bones_side = int(signf(death_vx))
		death_vx = 0.0
		vel = Vector2.ZERO
		down = true
		fall_apart()
		return
	if still:
		death_vx = 0.0
		vel = Vector2.ZERO
	else:   # P+0x134 = 3: velocity (vx, -64), acceleration (0, 78.4)
		vel = Vector2(death_vx, DEATH_VY)
		gravity = DEATH_GRAVITY
		on_ground = false
		air = Air.FALL
		air_t = 0.0

var bones_side := 0   # sign of the hit speed a skeleton died with (sent to the other consoles)

func fall_apart() -> void:   # also for a copy (NetSession._apply_player)
	spr.visible = false      # 0x824476b8: the body is not drawn while down
	SkeletonBones.spawn(self, bones_side)

# State 0x1f Update 0x830a9668: no control; once vy >= 0 on the ground, 0x830a9708 zeroes the velocity and sets P+0x134 = 2 (down).
func _dead_step(dt: float) -> void:
	var x := int(floor(fx))
	var y := int(floor(fy))
	if not down:
		var target := fx + death_vx * dt
		while int(floor(target)) != x:
			var nx := x + (1 if target > x else -1)
			if _blocked(nx, y):
				target = x; death_vx = 0.0
				break
			x = nx
		fx = target
		if on_ground and not _floor_below(x, y, true):
			on_ground = false
		if not on_ground:
			var ty := fy + vel.y * dt
			vel.y = minf(vel.y + gravity * dt, MAX_FALL)
			var ny := y
			while int(floor(ty)) != ny:
				if ty > ny:
					ny += 1
					if _floor_below(x, ny, true):
						on_ground = true; ty = ny
						break
				else:
					if _ceiling_blocked(x, ny - 1):
						vel.y = 0.0; ty = ny
						break
					ny -= 1
			y = ny
			fy = ty
		if on_ground and vel.y >= 0.0:
			down = true
			vel = Vector2.ZERO
			death_vx = 0.0
			fy = float(y)
	position = Vector2(x, y)
	_play_dll(0x46, A_DEATH)
	_place_sprite()
var save: SaveData = SaveData.new()   # this player's save (docs/SAVE.md); main.gd sets SaveData.current() for the local player
var gold: int:                        # save +0x348c (block +0x2474), clamp 0..99 999 999
	get: return save.gold()
	set(v): save.set_gold(v)
var mp := 100.0          # stand-in Soma start values (COMBAT.md table); equipment/save not built
var max_mp := 100.0
var mp_recovery := 0.0   # GetStat 0x1f (scales heart pickups only, NOT the per-second regen)
var mp_regen_equip := 0.0    # block[1] of the equipment regen (Sage Ring 1, Chaos Ring / Robe Decollete 2 each) -> x0.2 MP/s
var mp_regen_walk := 0.0     # block[3] -> x1/3 MP/s while walking
var equip_stat := {}         # EquipStats.fold(worn armour)["stat"]: effect type t -> value (EQUIPMENT_EFFECTS.md 3); set by apply_equip
var hp_regen_equip := 0.0    # block[0] (t 7) -> x0.2 HP/s (no item has it)
var enchant_stat := {}       # Soma's enchant soul (SomaSouls.enchant_stats(): S+0x50 / 54 resist, 0x60 / 0x64 regen, 0x70 Succubus, 0x74 Mimic), added by apply_equip (SO-P1..P4)
var succubus_heal := 0.0     # P+0xb6c: HP per damaging hit (message 0x114, 0x82460b38)
var hurt_coins := 0          # P+0xb70: coins dropped on every hurt (0x82452df0)
var _last_fold := {}
var hp_regen_walk := 0.0     # block[2] (t 9, Healing Mail 1) -> x1/3 HP/s while walking
var kick_hits := 0           # obj+0x258: kick hits since leaving the ground (cap 100), Combo Boots
var astral_ring := false     # GetStat 0x0f: 'MP' is HP-1 and costs are paid in HP, never below 1 HP
var moving := false          # obj+0x2ed: walk state and x changed this frame
var exe_state := 1          # DLL state vt+0x3c0 (+0x23c) of the shared ground / air states, tracked by _track_exe_state (diffusionFloor reads it, docs/gimmicks/diffusionFloor.md pass 2)
var exe_prev_state := 0     # vt+0x3c8 (+0x240): the state before the current one
var exe_req_state := 0      # vt+0x3c4 (+0x244): the requested state; 0xb for one tick when a ground jump is pressed from idle (diffusionFloor strength 3)
var _exe_t := 0.0           # time in the current exe state
var walk_dir := 0           # walking state held (state 0x3c0 = 2 / 3 / 0x15 in the exe) even when a wall blocks x: the PushBox push sender 0x82458d18 reads it (gimmick_push_box.gd)
var damage: PlayerDamage
var attack: CharacterAttack   # optional weapon swing (X / Y); while swinging, the player stands still (state 0x25 is ground-only)
var soul: CharacterSpells   # optional B-button casts (souls, dark magic, ...): cast state stand 0x17 / air overlay 0x19 with a spell kind

var def: CharacterDef = null   # character data (roadmap M2/05, CHARACTERS.md "Godot"); the kit's def is set before _ready; a bare Player (tests, tools) gets soma.tres there
var _remap := {}               # Soma OPD anim name -> this character's (CharacterDef.soma_remap)
var _colour_off := {}         # own OPD names drawn with palette row 0 (CharacterDef.colour_off_opds)
var _colour_shown := true     # the running anim uses the colour (DLL vt+0x3a0)
var skill: CharacterSkill = null   # RB personal skill that owns the frame while busy (Alucard's Mist)
var dual: Node = null             # the stage's DualCrush (co-op only; stage/dual_crush.gd): runs the Dual Crush states 0x22..0x24 of this player
var guard_shield: Node = null   # SH-O1: a raised shield (AlucardShield) the damage entry asks for guard_rect() before the body query
var replay: AttackReplay = null # Survival online: this console's attack replay (own player only, set by NetSession.attach); null = nothing is recorded
var remote_guard := Rect2()     # a copy: the sender's shield guard region (PLAYER packet, Survival only); size 0 = none

## The shield guard region of this player (SH-G1): the raised shield's own on the owner's console, the sent one on a copy. Size 0 = none.
func guard_region() -> Rect2:
	if guard_shield is AlucardShield:
		return (guard_shield as AlucardShield).guard_rect()
	if skill is CharlotteBound and (skill as CharlotteBound).active:   # the Bound Spells field: a guard-type box (0x80000010) registered every frame while the state runs (BS-F1)
		return (skill as CharlotteBound).field_rect()
	return remote_guard

func _casting() -> bool:
	return soul != null and soul.casting

func _swinging() -> bool:   # weapon swing or soul cast: the attack states 0x17 / 0x18 / 0x19
	return (attack != null and attack.attacking) or _casting()

func _crouch_turn(dir: int, locked: bool) -> void:
	if crouching and slide_t < 0.0 and dir != 0 and not locked:
		facing = dir   # crouch update 0x830aec60 writes facing +0x250 from left / right while +0x22c == 1 (no turn state), BEFORE the jump / slide check: crouch + opposite side + jump slides toward the new side

func action_facing_locked() -> bool:
	# dllSoma move helper FUN_830ab410 writes facing (+0x250) only while +0x260 == 6 (no attack / soul running), so the lock holds for every character (CONFIRMED (code), 0x830ab410).
	# Attack/cast timers include endlag. Skills run their own states and are not covered.
	# An explicit weapon cancel window releases its busy/endlag lock.
	return (attack != null and attack.attacking and not attack.press_open()) or (soul != null and soul.cast_busy())

func _ready() -> void:
	if def == null:
		def = load("res://characters/soma/soma.tres") as CharacterDef
	var dir := def.sprite_dir
	_remap = def.soma_remap()
	_colour_off = def.colour_off_opds()
	hp = def.hp; max_hp = def.hp; mp = def.mp; max_mp = def.mp
	con = def.con; mnd = def.mnd; lck = def.lck
	var sf := OpdLoader.load_object(dir, def.use_pivot, def.sprite_origin)
	spr.sprite_frames = sf
	spr.material = OpdLoader.make_material(dir)
	spr.centered = false
	add_child(spr)
	spr.frame_changed.connect(_place_sprite)
	spr.animation_changed.connect(_place_sprite)
	_play_dll(0x02, A_IDLE)
	ailments = PlayerAilments.new()
	ailments.setup(self)
	add_child(ailments)

## Puts the playing anim at `ticks` OPD ticks from its start (clamped to the last frame).
func _body_clock_ticks() -> float:
	var clock := 0.0
	for i in spr.frame:
		clock += spr.sprite_frames.get_frame_duration(spr.animation, i)
	return clock + spr.sprite_frames.get_frame_duration(spr.animation, spr.frame) * spr.frame_progress

func _seek_ticks(ticks: float) -> void:
	var n: StringName = spr.animation
	var left := ticks
	var count: int = spr.sprite_frames.get_frame_count(n)
	for i in count:
		var d: float = spr.sprite_frames.get_frame_duration(n, i)
		if left < d or i == count - 1:
			spr.set_frame_and_progress(i, clampf(left / d, 0.0, 1.0) if d > 0.0 else 0.0)
			return
		left -= d

# Colour variant 0-7 (palette rows 0-7 of the character's .col; CharacterDef "Colour variants"): host +0x58, set at the player spawn 0x8247b9d0
# from the character select (solo: save byte 0x42e0 + char id) or the lobby entry byte +2; Axe Armor is forced to 0.
func set_variant(n: int) -> void:
	variant = posmod(n, CharacterDef.COLOURS)
	if def != null and def.char_id == CharacterDef.AXE_ARMOR_ID:
		variant = 0
	_apply_colour()

func _apply_colour() -> void:   # 0x82449c30: sprite +0x54 = host +0x58 when vt+0x3a0(anim), else 0; a skeleton always takes row 0
	var m := spr.material as ShaderMaterial
	if m != null:
		m.set_shader_parameter("palette_offset", variant if _colour_shown and not SkeletonForm.is_skeleton(self) else 0)

func _set_colour_shown(on: bool) -> void:
	if on != _colour_shown:
		_colour_shown = on
		_apply_colour()

## Raw attack, cast and skill poses have their own OPD names and playback rules.
func _play(n: String, raw: bool) -> void:
	if raw and not _remap.is_empty():   # Soma's table is the identity (empty remap): raw and remapped names are the same anim, one path
		if cur_anim == "!" + n:
			return
		cur_anim = "!" + n
		spr.sprite_frames.set_animation_loop(n, not (attack != null and n in attack.body_names()) and not (soul != null and n == soul.body_anim()))
		_set_colour_shown(not _colour_off.has(n))
		_body.play(n)
		return
	if cur_anim == n:
		return
	cur_anim = n
	var loop := not (attack != null and n in attack.body_names()) and not n in CharacterSpells.cast_anim_names() and not n in ["a%03d" % A_JUMP, "a%03d" % A_DOUBLE_JUMP, "a%03d" % A_ATTACK, "a%03d" % A_CROUCH_ATTACK, "a%03d" % A_ATTACK_AIR, "a%03d" % A_HURT, "a%03d" % A_HURT_T1, "a%03d" % A_HURT_HOP, "a%03d" % A_DEATH, "a%03d" % A_LAND, "a%03d" % A_LAND_MID, "a%03d" % A_LAND_HARD, "a%03d" % A_LAND_ROLL, "a%03d" % A_TURN, "a%03d" % A_JUMP_WALK, "a%03d" % A_BACKDASH]
	# A raw Soma pose can also name the fall OPD, which has always held its last step.
	if n == "a%03d" % A_FALL:
		loop = def.mode_of(0x22) == 2
	spr.sprite_frames.set_animation_loop(n, loop)
	_set_colour_shown(not _colour_off.has(n))
	_body.play(n)

## Host floor angle 0x824553f0 (obj+0x50): floor pushes (0x823c2d80) at (x + rect x1, feet + rect y2 + 1) and (x + rect x2, same y) of the standing rect,
## dh = (-push right) - (-push left) (> 0 = the floor is higher on the right), atan2(dh, x2 - x1), 0 when |dh| > 2 (x2 - x1) (a step).
func floor_angle() -> float:
	if hit == null:
		return 0.0
	var r := _stand_box()
	var y := int(position.y + r.end.y + 1.0)
	var pl := hit.floor_ofs(int(position.x + r.position.x), y)
	var pr := hit.floor_ofs(int(position.x + r.end.x), y)
	var dh := float((-pr) - (-pl))
	var w := r.end.x - r.position.x
	if absf(dh) > 2.0 * w:
		return 0.0
	return atan2(dh, w)

## Slide Update anim pick (every update): the slope anim while the floor falls away in the facing direction by more than pi/8, else the flat slide anim.
func slope_slide() -> bool:
	if def == null or not SLOPE_SLIDE_ANIM.has(def.key):
		return false
	var ang := floor_angle()
	return ang <= -SLOPE_LIMIT if facing > 0 else ang >= SLOPE_LIMIT

func _play_slide_anim() -> void:
	if slope_slide():
		_play_dll(int(SLOPE_SLIDE_ANIM[def.key]))
	else:
		_play_dll(0x17 if def != null and def.opd_of(0x17) >= 0 else 0x18)

# DLL vt+0x254: true only for Shanoa (dllShanoa 0x832514b0: current state obj+0x23c == 0x21), 0 for every other character: the
# player an enemy glyph (Aliorumnas's spell object 0x82230150) flies to.
func absorbs_glyphs() -> bool:
	return look_up and def != null and def.key == "Shanoa"

var _last_dll_anim_id := -1   # the DLL anim id behind cur_anim: two ids can share the same art (Fuma walk freeze)

## Sprite selection shared by playback and timing. Skeletons map the DLL id directly.
func _dll_opd(id: int) -> int:
	if SkeletonForm.is_skeleton(self):
		return SkeletonForm.skl_anim(id)
	if def != null:
		return def.opd_of(id)
	var m: Array = CharacterDef.animmap().get("Soma", {}).get("map", [])
	return int(m[id][0]) if id >= 0 and id < m.size() and m[id] != null else -1

## Keep the existing Soma name in cur_anim for states whose transitions compare that name.
func _play_dll(id: int, soma_opd: int = -1) -> void:
	var d: CharacterDef = def
	var skeleton := SkeletonForm.is_skeleton(self)
	var o := _dll_opd(id)
	if o < 0 or spr.sprite_frames == null:
		return
	var n := "a%03d" % o
	var key: String = "#" + n if soma_opd < 0 else "a%03d" % soma_opd
	if cur_anim == key and _last_dll_anim_id == id:
		return
	var same_art_new_state: bool = cur_anim == key and _last_dll_anim_id != id
	_last_dll_anim_id = id
	cur_anim = key
	# Player::GetSkeletonAnimeLoop / 0x82447840. Only the bone throw plays once.
	var loop := id != 0x49 if skeleton else (d.mode_of(id) if d != null else 0) == 2
	spr.sprite_frames.set_animation_loop(n, loop)
	_set_colour_shown(d.colour_on(id) if d != null else not (id >= 0x40 and id <= 0x45))
	_body.play(n)
	if same_art_new_state:
		spr.set_frame_and_progress(0, 0.0)   # Host 0x82449c30 resets when the DLL id changes, even for the same OPD.

func _air(s: Air) -> void:   # ChangeState for the jump family
	air = s
	air_t = 0.0
	rise_hold = 0.0
	if s == Air.RISE or s == Air.DOUBLE:
		gravity = GRAVITY

## Player sound: plays it at the player (or `pos`) and announces the cue for the net relay.
func se(id: int, pos: Variant = null) -> void:
	se_cue(SePlayer.cue(id), pos)

func se_cue(cue_name: String, pos: Variant = null) -> void:
	if cue_name == "":
		return
	SePlayer.play_cue(cue_name, position if pos == null else pos)
	sound_made.emit(cue_name, (pos - position) if pos is Vector2 else Vector2.ZERO)

## Sound of an attack object (shot, spell, effect) of the player this console runs: plays it and announces it like Player.se (M5/34). The object has no owner
## reference, so the owner is the Player in its own ancestry or else the one under its level that runs here (copies have physics off; their console runs the attacks).
static func attack_se(n: Node, id: int, pos: Variant = null) -> void:
	attack_cue(n, SePlayer.cue(id), pos)

static func attack_cue(n: Node, cue_name: String, pos: Variant = null) -> void:
	if AttackReplay.in_replay(n):   # a recorded object (its copy plays the cue on every other console) or a replayed copy (this console's own): local only, never announced
		SePlayer.play_cue(cue_name, pos)
		return
	if _streamed(n):
		return
	var p := _sound_owner(n)
	if p != null:
		p.se_cue(cue_name, pos)
	else:
		SePlayer.play_cue(cue_name, pos)

## Looping cue of an attack object (Bible, Persephone): starts it here and announces start / stop (SOUND_LOOP) under a per-owner handle id. Always returns a handle
## (a bare node when this console has no audio) so attack_loop_stop can announce the stop; stop it only through attack_loop_stop.
static func attack_loop(n: Node, id: int, pos: Variant = null) -> AudioStreamPlayer2D:
	if _streamed(n):
		return null
	var cue_name := SePlayer.cue(id)
	var h := SePlayer.play_loop_cue(cue_name, pos)
	if AttackReplay.in_replay(n):   # as attack_cue: local only
		return h
	var p := _sound_owner(n)
	if p == null or cue_name == "":
		return h
	if h == null:
		h = AudioStreamPlayer2D.new()
	p._loop_seq += 1
	h.set_meta("net_loop", [p, p._loop_seq])
	p.loop_made.emit(p._loop_seq, cue_name, (pos - p.position) if pos is Vector2 else Vector2.ZERO, true)
	return h

static func attack_loop_stop(h: Variant) -> void:   # untyped: a handle freed meanwhile is fine
	if h == null or not is_instance_valid(h):
		return
	if h.has_meta("net_loop"):
		var info: Array = h.get_meta("net_loop")
		h.remove_meta("net_loop")
		if is_instance_valid(info[0]):
			info[0].loop_made.emit(int(info[1]), "", Vector2.ZERO, false)
	SePlayer.stop(h)

## An effect built from another console's visual stream: silent, its owner announces the sound (SOUND). A replayed attack is not one, it sounds by itself.
static func _streamed(n: Node) -> bool:
	return n.has_meta(NetVisuals.REPLICA) and not AttackReplay.in_replay(n)

static func _sound_owner(n: Node) -> Player:
	var a := n
	while a != null:
		if a is Player:
			return a
		a = a.get_parent()
	a = n.get_parent()
	while a != null:
		for c in a.get_children():
			if c is Player and c.is_physics_processing():
				return c
		a = a.get_parent()
	return null

func _land(vy: float) -> void:   # touch-down: state 0xf Update 0x830ad220 picks the landing state, FUN_830aba10
	se(0xe)   # SE_PL_LANDING: INFERRED (the DLL only queues landing effect type 1, 0x830ad068; host consumer not found)
	var st := 0x11
	if knock:   # 0x1c landing 0x830a8cc8: vx kept, 0x13 (0x12 if vt+0xa8: not built)
		st = 0x13
	elif air == Air.CUT_FALL:   # 0x10 Update 0x830ad3d0
		st = 0x11
	elif air == Air.KICK:   # 0x830ae0d8: by kick time
		st = 0x11 if air_t < KICK_LAND_LIGHT else (0x12 if air_t < KICK_LAND_MID else (0x13 if kick_vx == 0.0 else 0x14))   # 0x830ae1a8: the angled kick (anim 0x2e, started with vx != 0) lands in 0x14
	elif vy >= LAND_HARD_VY:
		st = 0x13 if abs(air_vx) <= LAND_FAST_VX else 0x14
	elif vy >= LAND_MID_VY:
		st = 0x12
	if st == 0x13 and not knock and not water and _is_local():   # host 0x824480dc: heavy landing 0x13, not the 0x1c hop, not in water
		Rumble.hit(2)
	_set_land(st, knock_vx if knock else air_vx)
	air_ax = 0.0; air_mvx = 0.0
	air = Air.NONE
	air_jump_used = false
	gravity = GRAVITY
	drop_y = -1

const Rumble := preload("res://input/rumble.gd")

## A remote copy on the host: () of the enemy that drains it (NetSession): its own console takes the damage. Not set on any other player.
var net_drain := Callable()

func _is_local() -> bool:   # host +0x930 == 1: same test as PlayerDamage._local()
	return damage == null or damage._local()

func _set_land(st: int, vx: float) -> void:
	land = st
	land_t = 0.0
	land_vx = vx if st >= 0x13 else 0.0   # 0x11/0x12 zero vx and vy
	land_len = _dll_len(_landing_anim_id(st))
	if st == 0x13 or st == 0x14:
		_dust_start(st)   # Enters 0x830ae700 / 0x830ae9b8: effect event 0xc param 0 -> dust kind 5 / 6

func _landing_anim_id(st: int) -> int:
	# 83013dc8 selects23 normally and24 for floor result3/4.
	# Floor-result selection is not yet represented here;25 is absent.
	if def != null and def.key == "Alucard" and st <= 0x12:
		return 0x23
	return [0x23, 0x25, 0x26, 0x27][clampi(st - 0x11, 0, 3)]

func _anim_len(n: String) -> float:
	n = _remap.get(n, n)
	var sf := spr.sprite_frames
	if sf == null or not sf.has_animation(n) or sf.get_animation_speed(n) <= 0.0:
		return 0.0
	var t := 0.0
	for i in sf.get_frame_count(n):
		t += sf.get_frame_duration(n, i)
	return maxf(t - 1.0, 0.0) / sf.get_animation_speed(n)

# Length in s of a DLL anim id through this character's table (the host's anim-ended flag, PLAYER_PHYSICS.md "Anim end -> state change"); fallback when unknown.
func _dll_len(id: int, fallback := 0.0) -> float:
	var o := _dll_opd(id)
	var sf := spr.sprite_frames if spr != null else null
	var n := "a%03d" % o
	if o < 0 or sf == null or not sf.has_animation(n) or sf.get_animation_speed(n) <= 0.0:
		return fallback
	var t := 0.0
	for i in sf.get_frame_count(n):
		t += sf.get_frame_duration(n, i)
	return maxf(t - 1.0, 0.0) / sf.get_animation_speed(n)

# Ground animation states use the DLL request/Enter/Update/AnimEnd order.
# These compatibility fields are active-state markers, not elapsed-time cutoffs.
var _stop_t := 0.0
var _cin_t := 0.0
var _cout_t := 0.0
var _ground_anim_state := 0
var _ground_anim_id := 2
var _ground_anim_phase := 0
var _ground_animation_refresh := false
var _movement_end_request := Vector2i.ZERO
const GROUND_ANIMS := {1: 2, 2: 9, 3: 0xc, 4: 0xd, 5: 0x11, 7: 0x14, 8: 0x15, 9: 0x16, 0x15: 0xb, 0x21: 6}

func _ground_posture_anims(_crouch_now: bool, _walk_now: bool, free: bool, _dir: int) -> void:
	if not free or not on_ground:
		_ground_anim_state = 0
		_turn_request = 0
	_stop_t = 1.0 if _ground_anim_state == 4 else 0.0
	_cin_t = 1.0 if _ground_anim_state == 7 else 0.0
	_cout_t = 1.0 if _ground_anim_state == 9 else 0.0

# Soma TU2 state dispatcher 0x830a42e8 consumes the prior request before Enter
# and Update. Same-state re-entry resets state time but preserves the selected
# animation clock unless the host's explicit restart flag is set.
func _ground_animation_begin(dt: float) -> void:
	var next := _turn_request
	_turn_request = 0
	if _ground_anim_state == 0 and next == 0:
		# Landing helper 0x830abb10 picks the walk-out state when the
		# facing direction is held, rather than replaying walk-start 9.
		var raw := _raw_input_vec()
		if exe_state in [0x11, 0x12] and int(signf(raw.x)) == facing:
			next = 0x15
		else:
			next = 8 if crouching else 1
	if next != 0:
		exe_prev_state = exe_state
		_ground_anim_state = next
		exe_state = next
		_exe_t = 0.0
		_ground_anim_id = int(GROUND_ANIMS[next])
		_ground_anim_phase = 0
		_ground_animation_refresh = false
		if next == 5:
			facing = -facing   # turn Enter 0x830af570
		if next in [1, 8] and attack != null and attack.recovering(next == 8, true):
			_play(attack.recovery, true)
		else:
			_play_dll(_ground_anim_id)
	else:
		_exe_t += dt
		exe_state = _ground_anim_state
		if _ground_animation_refresh:
			_ground_animation_refresh = false
			_play_dll(_ground_anim_id)
	turn_t = 1.0 if _ground_anim_state == 5 else 0.0
	_ground_animation_update()

func _ground_animation_update() -> void:
	var raw := _raw_input_vec()
	var dir := int(signf(raw.x))
	var down := raw.z > 0.5
	# StartPose and StartBackDash reject skeletons before requesting a new state.
	var skeleton := SkeletonForm.is_skeleton(self)
	var up := not skeleton and (script_up if use_script else GameInput.held("up"))
	var jump := (raw.y > 0.5 and not jump_held) if use_script else GameInput.just("jump")
	var dash := (script_dash and not dash_held) if use_script else GameInput.just("backdash")
	# Jump / back-dash and attack states are owned by their movement/action paths.
	# Do not leave a lower-priority posture request behind when they take over.
	if jump or (dash and not skeleton):
		return
	match _ground_anim_state:
		7, 8:   # 0x830aec60 / 0x830aef08
			if dir != 0:
				facing = dir
			if not down and can_stand():
				_turn_request = 9
		5:   # 0x830af638: reversal precedes down / look-up
			if dir != 0 and dir != facing:
				_turn_request = 5
			elif down:
				_turn_request = 7
			elif up:
				_turn_request = 0x21
		2, 0x15:   # 0x830af9c0: losing the facing direction requests walk-stop
			if dir != facing:
				_turn_request = 4
			elif down:
				_turn_request = 7
		3:   # 0x830afc30
			if dir != 0 and dir != facing:
				_turn_request = 5
			elif dir == 0:
				_turn_request = 4
			elif down:
				_turn_request = 7
		4:   # 0x830afdf0
			if dir != 0:
				_turn_request = 2 if dir == facing else 5
			elif down:
				_turn_request = 7
			elif up:
				_turn_request = 0x21
		1, 9, 0x21:   # idle Update 0x830af2f8; stand-up shares it
			if down:
				_turn_request = 7
			elif dir != 0:
				_turn_request = 2 if dir == facing else 5
			elif up and _ground_anim_state != 0x21:
				_turn_request = 0x21
			elif not up and _ground_anim_state == 0x21:
				_turn_request = 1

## PB-2b (piercing-beam.md): the beam origin takes the body-centre-x / feet point (0x82448998) instead of the body centre while the DLL state is 7 crouch-in, 8 crouch, 0xa slide,
## 0x13 heavy landing (vy >= 400, |vx| <= 135), 0x18 crouching swing / cast or 0x1b crouching hurt. Not in the list: crouch walk 0x15, stand-up 9, 0x14 / 0x11 / 0x12 landings, Bound Spells' 0x26.
func beam_feet_state() -> bool:
	if crouching or land == 0x13:   # `crouching` = states 7 / 8 / 0xa (slide included)
		return true
	if attack != null and attack.attacking and attack.crouch:
		return true
	return hurt_t > 0.0 and hurt_low

## PB-2b: x of the feet point = the body box centre x, y = the feet (position).
func beam_feet_point() -> Vector2:
	return Vector2(body_rect().get_center().x, position.y)

## BA-L1: art touch-down landing SE (DLL 0x8337ce10 / 0x8313d118, heavy 0): floor kind obj+0x2d8 = 3 when standing and the feet point is water
## (host 0x8244db98) -> SE_PL_LAND_4 (0xb), else 0 -> SE_PL_LAND_1 (8). The heavy SE_PL_LANDING (0xe) is out of water only; the arts push heavy 0.
func art_landing_se() -> int:
	if on_ground and _water_at(beam_feet_point()):
		return 0xb
	return 8

func hard_landing() -> bool:   # 0x13 / 0x14: locked squat
	return land >= 0x13

# --- body / attack boxes (PLAYER_PHYSICS.md "Hitboxes", CONFIRMED): OPD box 0 = body, box 1 = attack; frames without boxes use the default rect ---
func _frame_boxes() -> Array:
	return HitCheck.frame_boxes(spr.sprite_frames, spr.animation, spr.frame)

func _world_box(b: Dictionary) -> Rect2:
	return SpriteFlip.box(b, position, mirrored())

func _air_swing() -> bool:   # while the air attack overlay 0x19 runs, double jump and dive kick are blocked (obj+0x260 != 6)
	return (attack != null and attack.attacking and attack.air) or (_casting() and soul.cast_air)

# Enemy target point (+0x60, written each frame by 0x82448730): player position + centre of the default body rect copied to
# +0x980..+0x98c ((l+r)/2, (t+b)/2, const 2.0 at 0x821f8940): standing 20.5 px above the feet, low posture 8.5 (CONFIRMED).
func target_point() -> Vector2:
	return position + _posture_box().get_center() + draw_offset

## Box zero in SetCollision. Julius's hanging frames are relative to the grip,
## including the unrotated frame at the bottom of the swing (0x8244a350).
func armor_contact_shape() -> Variant:
	var r := body_rect()
	var pivot := position
	if attack is JuliusAttack and attack.swing != null and attack.swing.busy():
		pivot.y -= JuliusSwing.TOP
		if not _frame_boxes().is_empty():
			r.position.y -= JuliusSwing.TOP
	if spr.rotation == 0.0:
		return r
	var corners := PackedVector2Array()
	for corner: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		corners.append(pivot + (corner - pivot).rotated(spr.rotation))
	return HitQuad.new(corners)

func body_rect() -> Rect2:
	var bs := _frame_boxes()
	if bs.size() > 0:
		return _world_box(bs[0])
	var r := _posture_box()
	return Rect2(position + r.position, r.size)

# The host gate 0x82449450(p, 1, 0, 1) (chest prompt, Soma Puppet Master): false when dead / dying (vt+0x9c), a skeleton (vt+0xa8), the body is hidden by an art (vt+0x3b4)
# or drawn offset (vt+0x3b8), a swap runs, grabbed (+0x97c), possessed (+0x93c), petrified (state 0x1e), or the DLL state is above 0x1d other than 0x21: the weapon art (0x25)
# and the RB holds (0x26 / 0x27) = a busy / rooted skill (the art wrapper, Guard, Puppet swap). Hurt, attacks, casts, jumps, slides, landings and looking up pass.
func exe_can_act() -> bool:
	if dead or SkeletonForm.is_skeleton(self) or body_hidden or draw_offset != Vector2.ZERO:
		return false
	if held_by != null or possessed_by != null or stone:
		return false
	return skill == null or not (skill.busy() or skill.rooted())

# Motion mode 1 (obj+0x134 == 1, vt+0x28c): crouch 7/8, crouch attack 0x18, slide 0xa, hurt 0x1b, hard landing 0x13/0x14. Read by the body rect and by
# the hit-type resolver 0x8244c6f8 (a non-strong hit in mode 1 is type 3 / 4 = state 0x1b).
func low_posture() -> bool:
	return crouching or hard_landing() or (hurt_t > 0.0 and hurt_low) or (skill != null and skill.low_posture())

# Default body rect for the current posture; low posture: crouch 7/8, crouch attack 0x18, slide 0xa, hurt 0x1b, hard landing 0x13/0x14 (motion mode 1, obj+0x134 == 1).
func _posture_box() -> Rect2:
	var low := low_posture()
	if def == null:
		return LOW_BOX if low else BODY_BOX
	return def.low_box if low else def.body_box

# Tile collision box, px from the feet. Same rect as the body box; slide counts as low posture (crouching includes slide_t >= 0).
# How the game applies the x edges to the floor / wall probes is not read yet (M1/64), so the edges are probed as x1, centre, x2 (INFERRED).
func col_box() -> Rect2:
	return _posture_box()

func attack_rect() -> Variant:   # OPD box 1 (slide / dive kick frames); null without one. Dive kick damage: _kick_touches()
	var bs := _frame_boxes()
	return _world_box(bs[1]) if bs.size() > 1 else null

# Dive kick hit (exe 0x8244b258: attack box vs target, sets obj+0x27c): the kick's attack box (OPD box 1 of anim 40 / 39) overlaps an enemy
# hurt box or a candle. Which target classes count (hit-flag 0x18 test) is INFERRED: enemies and candles. Damage: kick_power(), flags KICK_FLAGS,
# re-hit 0.1 s per target (attack info 0x830a63d0, CHARACTER_PHYSICS.md "Dive kick"); every overlapped target is hit, the first hit bounces.
const BODY_BLOW := 50.0   # GetAnimeAtkParam +0x14, 0x830a63d0
const FUMA_BODY_FLAGS := 0x80020024   # 0x83641238: slash for spin and both kicks outside skeleton form
const KICK_FLAGS := 0x80020044   # attack-info element bit 1 -> table 0x821ca1e4[1] = 0x40; out[5] = 0x32 != 0 adds 0x20000 (like a weapon's rec+0x0c)
## Fuma's double-jump spin (dllFuma vt+0x3e4 filter 0x83641238: anim id 0x20 = OPD 7 "jump 2", frames with a 32x32 box 1): attack info power = int(STR) + 1
## (CONFIRMED: f1 is the host's STR, 0x82452658 = vt+0x30c + vt+0x2c4, host call 0x8244a450 line `Function_82452658; vt+0x3e4`; NOT the kick power), re-hit 0.1668 s
## (CONFIRMED constant). V 2026-10-28: Fuma's jump does damage.
const SPIN_REHIT := 0.1668
const KICK_REHIT := 0.1              # DAT_83092230, attack-info out[2]

func kick_power() -> float:   # 0x830a63d0: int((1 + 0.01 k) x (0.25 STR + 1)), k = s3 + s4 x kick hits (kick_equip_mult)
	return float(int(kick_equip_mult() * (0.25 * attack.strength + 1.0)))

func spin_power() -> float:   # 0x83641238: (int) f1 + 1, f1 = STR
	return float(int(attack.strength)) + 1.0

func _kick_touches(spin := false) -> bool:   # the shared target walk (CharacterAttack.hit_targets): the contact is the bounce (0x8244b258)
	var a = attack_rect()
	if a == null or attack == null:
		return false
	var pw := spin_power() if spin else kick_power()
	var rehit := SPIN_REHIT if spin else KICK_REHIT
	var fl := FUMA_BODY_FLAGS if def != null and def.key == "Fuma" and not SkeletonForm.is_skeleton(self) else KICK_FLAGS
	var direction := Vector2(facing, 0) if spin else Vector2(0 if kick_vx == 0.0 else facing, 1)
	knock_field = BODY_BLOW
	attack.skip_pvp = AttackReplay.record_body(self, pw, fl, rehit)   # Survival online: the other consoles replay the kick / spin box and judge it on the victim's console
	var touched := attack.hit_targets([a], {}, pw, fl, attack.rehit_body, rehit, true, null, position, BODY_BLOW, direction)
	attack.skip_pvp = false
	return touched

# --- MP (COMBAT.md "MP: cost, regeneration"): vt+0x90 / vt+0x94 ---
func mp_available() -> float:
	return maxf(hp - 1.0, 0.0) if astral_ring else mp

func spend_mp(c: float) -> void:   # accepted attack: cost is taken at once
	if dead:
		return
	if astral_ring:
		hp = maxf(hp - c, 1.0)
	else:
		mp = clampf(mp - c, 0.0, max_mp)

func _regen_mp(dt: float) -> void:   # every frame while alive, no delay: MP += (1.0 + 0.2*b1 + (walking ? b3/3 : 0)) * dt, clamp 0..max
	if dead:
		return
	mp = clampf(mp + (MP_REGEN + mp_regen_equip * 0.2 + (mp_regen_walk / 3.0 if moving else 0.0)) * dt, 0.0, max_mp)

func _regen_hp(dt: float) -> void:   # P::Update 0x830a8228: HP += (S+0x28 base 0 + 0.2*b0 + (walking ? b2/3 : 0)) * dt, clamp to max HP
	if dead or (hp_regen_equip == 0.0 and hp_regen_walk == 0.0):
		return
	hp = clampf(hp + (hp_regen_equip * 0.2 + (hp_regen_walk / 3.0 if moving else 0.0)) * dt, 0.0, max_hp)

var _equip := PlayerEquip.new(self)   # PlayerEquip (player_equip.gd): moved code, forwarders below
func apply_equip(fold: Dictionary) -> void:
	_equip.apply_equip(fold)
func on_dealt_damage() -> void:
	_equip.on_dealt_damage()
func heal_int(amount: int) -> void:
	_equip.heal_int(amount)
func _boost(t: int) -> float:
	return _equip._boost(t)
func walk_speed() -> float:
	return _equip.walk_speed()
## Base speed P+0x13c: WALK, uniformly x0.5 in water (PS3-sluice-inwater-1; walk 90->45, dash / backdash / slide / brakes scale with it).
func base_speed() -> float:
	return WALK * (0.5 if water else 1.0)
func damage_taken_mult() -> float:
	return _equip.damage_taken_mult()
func elem_resist() -> Array:
	return _equip.elem_resist()
func resisted_flags() -> int:
	return _equip.resisted_flags()

func defense() -> float:
	return _equip.defense()
func magic_defense() -> float:
	return _equip.magic_defense()
func block_threshold() -> int:
	return _equip.block_threshold()
func ancient_damage() -> float:
	return _equip.ancient_damage()
func berserker_taken_mult() -> float:
	return _equip.berserker_taken_mult()
func damage_dealt_mult() -> float:
	return _equip.damage_dealt_mult()
func enemy_def_mult() -> float:
	return _equip.enemy_def_mult()
func kick_equip_mult() -> float:
	return _equip.kick_equip_mult()


## Draw offset (obj+0x2d / +0x30 / +0x34, weapon art row 4's hop): added to the body sprite point, the target point and the weapon object; the body, feet and hurt box stay put.
var draw_offset := Vector2.ZERO

## DLL obj+0x2c (weapon art row 6): the body sprite is not drawn and the damage path takes no hit while it is set; the DLL state-change reset clears it (WeaponArts._finish_art / _abort).
var body_hidden := false:
	set(v):
		body_hidden = v
		if spr != null:
			spr.visible = not v

## What another console must show of this player (tests / tools/puppet_audit.gd: owner vs its copy, like EnemyBase.visual_state()).
func visual_state() -> Dictionary:
	var m := spr.material as ShaderMaterial
	return {"anim": String(spr.animation), "frame": spr.frame, "facing": facing, "visible": spr.visible, "modulate": spr.modulate.to_html(),
		"rotation": snappedf(spr.rotation, 0.001), "draw_offset": draw_offset, "palette": int(m.get_shader_parameter("palette_offset")) if m != null and m.get_shader_parameter("palette_offset") != null else 0,
		"invis": snappedf(invis_fade, 0.01), "skeleton": SkeletonForm.is_skeleton(self), "dead": dead, "down": down, "low": low_posture(),
		"ailments": ailments.has.duplicate() if ailments != null else [], "exe_state": exe_state, "walk_dir": walk_dir, "pos": Vector2i(position.round())}

func _place_sprite() -> void:
	_sprite_placed = true
	var offs: Array = spr.sprite_frames.get_meta("offsets")[spr.animation]
	if spr.frame >= offs.size():   # a frame set swapped under a running anim (SkeletonForm.become during the death anim): the frame is clamped and placed again
		return
	var o: Vector2 = offs[spr.frame]
	SpriteFlip.place(spr, o + draw_offset, mirrored())

## The body's mirror byte 0x82449f80: facing left, the other way round for the skeleton form (vt+0xa8) and Axe Armor (id 0x10), whose sheets look to the left.
func mirrored() -> bool:
	return (facing < 0) != (SkeletonForm.is_skeleton(self) or (def != null and def.char_id == CharacterDef.AXE_ARMOR_ID))

func _stand_box() -> Rect2:
	return def.body_box if def != null else BODY_BOX

func stand_box() -> Rect2:   # the standing body box (warpMirror / ironMaiden placement)
	return _stand_box()

## Knockback hop with no speed (DLL state 0x1c entered with velocity 0, ironMaiden release 0x82395288(.., 0)): plays the hop and lands into the landing as after a hit.
func knock_still() -> void:
	knock = true
	knock_vx = 0.0
	slide_t = -1.0; dash_t = -1.0
	start_fall()
	gravity = GRAVITY

## Airborne in the fall state with no speed (warpMirror move 0x823c66d8: the player is put into the fall state).
func start_fall() -> void:
	vel = Vector2.ZERO
	on_ground = false
	_air(Air.FALL)

var stone_anim := 0x41   # DLL anim id of the running stone look
var stone: bool:   # DLL ailment bit 2 (state 0x1e)
	get:
		return ailments != null and ailments.has[PlayerAilments.STONE]

## Apply gate 0x82455910 for the stone (= can_stand, AIL-1).
func stone_room() -> bool:
	return can_stand()

## State 0x1e Enter 0x830a8ea8: speeds and accelerations 0, hit type 0, no swing / cast / skill; in the air the fall goes on straight down (gravity 580).
func begin_stone() -> void:
	if attack != null:
		attack.cancel()
	if soul != null:
		soul.cancel()
	vel.x = 0.0
	air_mvx = 0.0
	air_ax = 0.0
	slide_t = -1.0; dash_t = -1.0; land = 0
	crouching = false
	hurt_t = 0.0
	knock = false; knock_vx = 0.0
	if damage != null:
		damage.hit_type = 0
	stone_anim = 0x41
	if def != null and def.key == "Alucard":   # his Enter 0x83014ae8 / 0x83021490 picks the look: host random >> 3, 1/64 stone3 (0x45), else 50 / 50 stone2 (0x43) or stone1 (0x41)
		var r := ailments.rng.randi() >> 3
		if r & 0x3f == 0:
			stone_anim = 0x45
		elif r & 1 == 0:
			stone_anim = 0x43
	if not on_ground:
		gravity = GRAVITY
		if air == Air.NONE or air == Air.KICK:
			_air(Air.FALL)

var _vacuum := PlayerVacuum.new(self)   # PlayerVacuum (player_vacuum.gd): moved code, forwarders below
func _vacuum_step() -> bool:
	return _vacuum._vacuum_step()


const VACUUM_VOICE := {"Charlotte": 0x48, "Yoko": 0x4a, "Maria": 0x46, "Shanoa": 0}   # DLL vt+0x478 (cue tables read 2026-11-15: ETC3 / ETC5 / ETC1)

## Room to stand (obj+0x254, the stone apply gate, ...): the exe test 0x82455910 (PLAYER_AILMENTS.md 2a, CONFIRMED). One tile column at int(x); rows from the
## current rect top - 1 up to the standing rect top in 1 px steps, clamped at the standing top (standing = the single head point).
func can_stand() -> bool:
	var x := int(position.x)
	var y := int(position.y)
	var top := y + int(_stand_box().position.y)
	var yy := y + int(col_box().position.y) - 1
	while true:
		yy = maxi(yy, top)
		var t: int = hit.tile_px(x, yy)
		if t & 2 != 0:
			if t & 0xc0 == 0 or hit.ceil_ofs(x, yy) != 0:
				return false
		elif t & 1 == 0 and hit.ceil_ofs(x, yy) != 0:
			return false
		if yy <= top:
			return true
		yy -= 1
	return true

func _blocked(x: int, y: int, box := Rect2()) -> bool:   # collision box with feet at (x,y) overlaps solid geometry
	var b := col_box() if box.size == Vector2.ZERO else box
	var x1 := x + int(b.position.x)
	var x2 := x + int(b.end.x)
	var top := y + int(b.position.y)
	var yy := y - 1
	while yy > top:
		if hit.solid(x1, yy) or hit.solid(x2, yy):
			return true
		yy -= 8
	return hit.solid(x1, top) or hit.solid(x2, top) or hit.solid(x, top)

# Upward tile probe 0x824556b8 -> 0x824557e8, called by mover 0x824571b0.
# Sample the head row minus one, inset one pixel from each horizontal edge,
# in 16-pixel steps including the right endpoint. Floor-only slopes do not
# obstruct ascent. A full-body overlap wrongly treats the uphill floor as a ceiling.
func _wall_ahead(nx: int, y: int, step: int) -> bool:
	var b := col_box()
	var ex := nx + int(b.end.x if step > 0 else b.position.x)
	var rise: int = -mini(hit.floor_ofs(ex, y - 1), 0)
	if rise > 6:
		return true
	var yy := y - 1 - rise
	var top := y - rise + int(b.position.y)
	while yy > top:
		if hit.solid(ex, yy):
			return true
		yy -= 8
	return hit.solid(ex, top)

# GF-2 (mover 0x824571b0 step 1, CONFIRMED PLAYER_PHYSICS.md "Ground follow and ledges"): when the centre column is slope or no floor, probe 16 px below the
# body bottom at the next column and put the feet on the hit (drops up to 15 px per pixel moved, also lifts uphill). Flat floor under the centre never snaps.
# Returns the new feet row; GF-3 ground check at the new column: no floor under centre / both edges -> the ground is lost.
func _ground_follow(x: int, nx: int, y: int) -> int:
	var t: int = hit.tile_px(x, y)
	var c: int = hit.floor_ofs(x, y)
	if (c == 0 and not hit.oneway_floor(x, y)) or ((t & 0xc0) != 0 and (t & 2) == 0 and c != 0):
		var d: int = hit.floor_ofs(nx, y + int(col_box().end.y) + 16)
		if d < 0:
			y += 16 + d
	if not _floor_below(nx, y, true):
		y = _lose_ground(nx, y)
	return y

# The ground is lost (exe: floor result 0 -> fall state 0xf next update). GF-5: from low posture without room to stand the fall Enter 0x830ad068 shifts y
# 24 px down (32 when the ceiling test 0x824556b8 at y - 1 touches), dllSoma, so the head stays where it was.
func _lose_ground(x: int, y: int) -> int:
	if low_posture():
		position = Vector2(x, y)
		if not can_stand():
			y += 32 if _blocked(x, y - 1) else 24
	on_ground = false
	fy = float(y)
	_air(Air.FALL)   # walked off a ledge: double jump still available
	return y

# Horizontal push-out (exe 0x82456EF8, run every frame after the vertical move; docs/gimmicks/furiko.md "Side contact"): the wall test 0x82455AD0
# checks the right body edge first -> push left (0x82456280), else the left edge -> push right (0x82456668), at most 16 px per frame; the column
# test covers tiles and solid room boxes (line probe mask 0x203) but not a box met only at the feet row. Godot runs it for solid movers only
# (tiles never move into the body) on the body rows above the feet, the same rows as `_blocked`. INFERRED: when the push lands in a wall the exe
# (0x82377470, unread) may push the other way; Godot tries the other side and stays put if both are blocked.
const PUSH_MAX := 16
func _mover_edge(col: int, y: int) -> bool:
	var top := y + int(col_box().position.y)
	var yy := y - 1
	while yy > top:
		if hit.mover_solid(col, yy):
			return true
		yy -= 8
	return hit.mover_solid(col, top)

func _mover_push_out(x: int, y: int) -> int:
	if hit == null or hit.movers.is_empty() or dead:
		return x
	var b := col_box()
	var r := _mover_edge(x + int(b.end.x), y)
	if not r and not _mover_edge(x + int(b.position.x), y):
		return x
	var order := [-1, 1] if r else [1, -1]
	for s in order:
		var k := 1
		while k < PUSH_MAX and _mover_edge(x + s * k + int(b.end.x if s < 0 else b.position.x), y):
			k += 1
		if k == PUSH_MAX or not _blocked(x + s * k, y):   # deeper than 16 px: the 16 px step anyway (exe clamp -0x10), the rest next frame
			return x + s * k
	return x

func _floor_below(x: int, y: int, check_oneway: bool) -> bool:  # support directly under feet row y
	var b := col_box()
	for dx in [int(b.position.x), 0, int(b.end.x)]:   # the same edge columns as _blocked: an inset probe let an edge resting on a ledge's last column fall past it into the ledge (bug report 2026-12-01)
		if hit.solid(x + dx, y):
			return true
		if check_oneway and y > drop_y and hit.oneway_floor(x + dx, y):   # tiles + one-way movers (stage_hit.gd)
			return true
	return false

func _on_oneway(x: int, y: int) -> bool:   # standing on a jump-through floor only (FUN_830abed0: floor type 2/7/8)
	return not _floor_below(x, y, false) and _floor_below(x, y, true)

func _input_vec() -> Vector3:
	if dead or hurt_t > 0.0 or knock or stone:
		return Vector3.ZERO
	if skill != null and skill.rooted():
		return Vector3.ZERO   # e.g. Jonathan's Guard: stands still, no walk / jump / crouch
	if attack != null and attack.attacking and attack.has_method("crouch_open") and attack.crouch_open():
		var raw := _raw_input_vec()
		var down_on: bool = raw.z > 0.5
		var jump_press: bool = (raw.y > 0.5 and not jump_held) if use_script else GameInput.just("jump")
		if jump_press and down_on:   # SW-B1: platform drop on a jump-through floor else the slide (the crouch Update below does both), the swing is left
			attack.cancel()
			return Vector3(0.0, raw.y, raw.z)
		if not down_on:   # down released: stand up (state 9), ends the swing
			attack.cancel()
			return raw
		if raw.x != 0.0 and not action_facing_locked():   # turn only once the action's endlag lock has opened
			facing = 1 if raw.x > 0.0 else -1
		return Vector3.ZERO
	if attack != null and attack.attacking and (not attack.air or (attack.locks_movement and on_ground)):
		if not (attack.idle_cancel_open() and _idle_action()):
			return Vector3.ZERO   # ground swing, or a locking weapon (axe) air swing that has landed: no steering/jump/crouch/walk; airborne swings keep air control
		attack.cancel()   # the swing ran idle's checks (Alucard 0x8301c148 -> obj+0x60 vt+4) and an idle action took over
	if _casting() and not soul.cast_air:
		return Vector3.ZERO   # stand soul cast 0x17: rooted, stands up from a crouch (0x830a1bc8 -> 0x17); the air cast keeps air control
	return _raw_input_vec()

func _raw_input_vec() -> Vector3:
	if use_script:
		return script_in
	var d := GameInput.axis("left", "right")   # Imp possession: GameInput returns the forced side only (poll 0x824495e8 replaces the whole input)
	return Vector3(d, 1.0 if GameInput.held("jump") else 0.0, 1.0 if GameInput.held("down") else 0.0)

## Idle's input checks (dllAlucard idle Update 0x83014640 -> 0x83021098) as run from a cancellable swing: down held -> crouch 7 (0x8301cd88),
## jump pressed -> 0xb (0x8301cd20), a held direction -> walk 2 / turn 5, up held -> look up 0x21 (0x8301d2f8). The back-dash has its own path.
func _idle_action() -> bool:
	if use_script:
		return script_in.x != 0.0 or script_in.z > 0.5 or (script_in.y > 0.5 and not jump_held) or script_up
	return GameInput.axis("left", "right") != 0.0 or GameInput.held("down") or GameInput.just("jump") or GameInput.held("up")

const AIR_STATE := {Air.RISE: 0xb, Air.CUT: 0xe, Air.DOUBLE: 0xc, Air.FALL: 0xf, Air.KICK: 0x16, Air.CUT_FALL: 0x10, Air.DAMP: 0xd}

func _request_jump() -> void:   # the ground jump `0x830ab810` requests 0xb from idle; _track_exe_state clears it next tick
	if exe_state == 1:
		exe_req_state = 0xb

func _ground_animation_free() -> bool:
	return on_ground and land == 0 and slide_t < 0.0 and dash_t < 0.0 and not _swinging() and not dead and not stone and hurt_t <= 0.0 and not knock

func _track_exe_state(dt: float) -> void:
	exe_req_state = 0
	if _ground_animation_free():
		_ground_animation_begin(dt)
		return
	_ground_anim_state = 0
	_turn_request = 0
	var s := 1
	if not on_ground:
		s = AIR_STATE.get(air, 0xf)
	elif land != 0:
		s = land
	elif slide_t >= 0.0:
		s = 10
	elif dash_t >= 0.0:
		s = 6
	elif crouching:
		s = 8
	_exe_t += dt
	if s != exe_state:
		exe_prev_state = exe_state
		exe_state = s
		_exe_t = 0.0

# Host 0x824476b8 calls DLL vt+0x188 AFTER advancing the body clock.
# The active state's slot 2 queues its successor only if Update queued nothing.
func _turn_animation_end() -> void:
	if _ground_anim_state == 0 or not _ground_animation_free():
		return
	var o := def.opd_of(_ground_anim_id) if def != null else -1
	if o < 0 or spr.animation != "a%03d" % o or (_body.playing and not _body.completed):
		return
	# Alucard 0x83014de8: state 2 first selects id 0xa and sets phase 1;
	# only its next completion queues state 3. State 0x15 shares the final handler.
	if _ground_anim_state == 2 and def != null and def.key == "Alucard" and _ground_anim_phase == 0:
		_ground_anim_phase = 1
		_ground_anim_id = 0xa
		_ground_animation_refresh = true
		return
	if _turn_request != 0:
		return
	match _ground_anim_state:
		2, 0x15: _turn_request = 3   # 0x830afad0
		4, 9: _turn_request = 1      # 0x830a2c08
		7: _turn_request = 8         # 0x830aeda8
		5: _turn_request = 3 if _turn_input_dir == facing else 1   # 0x830af760

# Non-ground-state completion callbacks queue a successor for the next update.
# Soma: 0x830a2c08 (light land), 0x830ae930 (hard land),
# 0x830acfc8 (slide), 0x830accc0 (back-dash). An action taking over wins.
func _movement_animation_end() -> void:
	if not on_ground or _swinging() or dead or stone or hurt_t > 0.0 or knock:
		return
	var state := land if land != 0 else 10 if slide_t >= 0.0 else 6 if dash_t >= 0.0 else 0
	if state == 0:
		return
	var id := _landing_anim_id(state) if land != 0 else _last_dll_anim_id
	var opd := def.opd_of(id) if def != null else -1
	var missing_landing := land != 0 and (opd < 0 or not spr.sprite_frames.has_animation("a%03d" % opd))
	# Native missing OPD draw returns0, publishing completion rather than
	# waiting forever on the unrelated animation that was previously selected.
	if _body.playing and not _body.completed and not missing_landing:
		return
	if land == 0 and ((state == 10 and not id in [0x17, 0x18]) or (state == 6 and id != 0x2a)):
		return
	if not missing_landing and def != null and spr.animation != "a%03d" % def.opd_of(id):
		return
	_movement_end_request = Vector2i(state, 8 if state in [10, 0x13, 0x14] else 1)

func _consume_movement_animation_end() -> void:
	var request := _movement_end_request
	_movement_end_request = Vector2i.ZERO
	var state := land if land != 0 else 10 if slide_t >= 0.0 else 6 if dash_t >= 0.0 else 0
	if request.x == 0 or request.x != state or not on_ground or _swinging() or dead or stone or hurt_t > 0.0 or knock:
		return
	land = 0
	slide_t = -1.0
	dash_t = -1.0
	land_vx = 0.0
	slide_vx = 0.0
	dash_vx = 0.0
	_ground_anim_state = 0
	_turn_request = request.y
	crouching = request.y == 8

# Shared dust (DLL effect event 0xc with param 0, EFFECTS.md "Player DLL effect events", CONFIRMED 2026-11-15 in dllSoma): the back-dash (state 6),
# slide (0xa) and heavy landing (0x13 / 0x14) Enters push it; the host picks the kind by the DLL state (6 -> 2, 0xa -> 1, 0x13 -> 5, 0x14 -> 6) and
# the emitter fades out and stops when the owner's state changes (fade flag 1).
const DUST_KIND := {6: 2, 0xa: 1, 0x13: 5, 0x14: 6}
var _dust: PlayerDust = null
var _dust_state := -1

func _dust_start(state: int) -> void:
	if _dust != null and is_instance_valid(_dust):
		_dust.stop()
	_dust = PlayerDust.spawn(self, int(DUST_KIND[state]))
	_dust_state = state

func _dll_ground_state() -> int:   # the DLL state of the dust users (else -1)
	if dash_t >= 0.0:
		return 6
	if slide_t >= 0.0:
		return 0xa
	if on_ground and (land == 0x13 or land == 0x14):
		return land
	return -1

## A copy has no states of its own: its dust follows the state its owner sends (NetSession._apply_player).
func copy_dust(state: int) -> void:
	if state == _dust_state:
		return
	if DUST_KIND.has(state):
		_dust_start(state)
		return
	_dust_state = -1
	if _dust != null and is_instance_valid(_dust):
		_dust.stop()

func _dust_watch() -> void:
	if _dust != null and is_instance_valid(_dust) and not _dust.stopped and _dll_ground_state() != _dust_state:
		_dust.stop()

# Body afterimage trail (DLL effect event 1, EFFECTS.md "Player DLL effect events", CONFIRMED 2026-11-15): with ability bit 2 (Soma, Alucard) the idle
# Enter (dllSoma 0x830af1b0) and the 0x10 Enter (0x830ad068) push it on and nothing pushes it off; the host (0x82452f48) only turns it off while the
# Cape of Invisibility fade (host +0x6c, effect type 0x23, +-1.5 / s) is at 1.0 and on again at 0. The record gate 0x82464e20 also stops it while dead
# (vt+0xa0) or a skeleton (vt+0xa8). Life 0.4 s, sample every 0.1 s, ghosts fade toward blue (tint 0x0000ff00). V to confirm in play (roadmap M2/23).
static var body_trail_enabled := true
var body_trail: AfterimageTrail = null
var _sprite_placed := false   # BT-F1: the exe samples after the host sprite is drawn; no sample until `_place_sprite()` has run once

# BA-T1: the Cape of Invisibility fade (host +0x6c, 0x82452f48; sprite +0x4c = clamp 0..1): rises at 1.5 / s to 1.0 while equipment effect type 0x23 is active
# (GetStat 35 > 0, the worn Cape), else falls at 1.5 / s to 0. The look (CI-1): sprite +0x4c = this fade drives the optcam shader (index 5) on the body, power 0.5 (0x825ae620 -> 0x823d6ed0).
const INVIS_RATE := 1.5
var invis_fade := 0.0
var _trail_cape_off := false   # the host pushes event 1 off at fade 1.0 and on again at 0 (ability bit 2 characters)

var _look := PlayerLook.new(self)   # PlayerLook (player_look.gd): moved code, forwarders below
func _invis_step(dt: float) -> void:
	_look._invis_step(dt)



var _invis_mat: ShaderMaterial = null    # CI-1: the optcam body material while invis_fade > 0
var _plain_body_mat: Material = null


func _process(_dt: float) -> void:
	if _invis_mat != null:
		Optcam.update_quad(spr, _invis_mat)   # c5 each draw

func _body_trail_step() -> void:
	_look._body_trail_step()


func _sync_forced_input() -> void:
	if possessed_by == null and not _forcing_input:
		return
	_forcing_input = possessed_by != null   # host +0x93c: the Imp's control object owns the input words (+0x940 forced bit, +0x944 = 0)
	GameInput.forced_active = _forcing_input
	GameInput.forced_side = forced_dir if _forcing_input else 0
	GameInput.forced_jump = forced_jump if _forcing_input else 0   # 1 = pressed this tick, 2 = held
	if forced_jump == 1:
		forced_jump = 2   # pressed for this tick only, then held

func _physics_process(delta: float) -> void:
	_body.begin_frame()
	var old_point: Vector2 = position
	_player_update(delta)
	if in_water_at.is_valid() and old_point != position:
		_water_crossing(old_point)
	_body.end_frame(minf(delta, DT_MAX))   # display current frame, advance clock, then dispatch completion
	if attack != null and attack.attacking and attack.body_clock_owned and _body.completed:
		attack.body_animation_finished()   # host vt+0x188 -> active attack state's AnimEnd
	if _casting() and soul.body_clock_owned and _body.completed:
		soul.body_animation_finished()
	_movement_animation_end()
	_turn_animation_end()

## Keep water queries safe in rooms without stage water bindings.
func _water_at(point: Vector2) -> bool:
	return in_water_at.is_valid() and in_water_at.call(point)

## Splash at the lower edge of the current posture on entry or exit.
## The movement flag uses the body centre and can change on a different tick.
func _water_crossing(old_point: Vector2) -> void:
	var box: Rect2 = _posture_box()
	var foot: Vector2 = Vector2(box.get_center().x, box.end.y)
	var now: Vector2 = position + foot
	var prev: Vector2 = old_point + foot
	var entering: bool = _water_at(now.floor())
	if entering == _water_at(prev.floor()):
		return
	var wet: Vector2 = now if entering else prev
	var pools: Array = water_rects.call() if water_rects.is_valid() else []
	var kind: int = 2
	if not pools.is_empty():
		var bounds: Rect2 = Rect2(wet - Vector2(box.size.x * 0.5, box.size.y), box.size)
		kind = 0 if pools[0] != null and bounds.intersects(pools[0]) else 1
		if pools[kind] == null:
			return
		var bottom: float = pools[kind].end.y
		if minf(now.y, prev.y) <= bottom and bottom < maxf(now.y, prev.y):
			return
	# Three live handles per player. Sound is independent of slot availability.
	for i: int in range(_water_effects.size() - 1, -1, -1):
		if not is_instance_valid(_water_effects[i]):
			_water_effects.remove_at(i)
	if _water_effects.size() < 3:
		var surface: float = WaterSplash.tile_surface(hit, now) if kind == 2 else 0.0
		var splash: WaterSplash = WaterSplash.spawn(get_parent(), now.x, kind, surface, water_rects, _water_rng)
		if splash != null:
			_water_effects.append(splash)
	var deep: bool = _water_at((wet + Vector2(0.0, box.size.y)).floor())
	se(0x10 if deep else 0x0f)

## A live holder owns the frame. If it disappears, resume normal input immediately.
func _held_step(dt: float) -> bool:
	if held_by == null:
		return false
	if not is_instance_valid(held_by) or held_by.get("removed") == true:
		held_by = null
		return false
	vel = Vector2.ZERO
	if held_hit_t > 0.0:
		held_hit_t -= dt
		_play_dll(0x32)
	else:
		_play_dll(0xfc)
	_regen_mp(dt)
	return true


func _player_update(delta: float) -> void:
	_dust_watch()
	_body_trail_step()
	_sync_forced_input()
	var dt := minf(delta, DT_MAX)   # measured frame time clamped (roadmap M1/08)
	_invis_step(dt)
	if ailments != null:
		ailments.tick(dt)   # 0x8244df80 every update, also while dead / held
	if dead:
		_dead_step(dt)
		return
	if stone:   # state 0x1e Update: ten fresh presses free the player; the bit cleared from outside ends it the same way
		ailments.stone_step(dt, not use_script)
	var was_up := look_up
	look_up = false
	if _held_step(dt):
		return
	if dual != null and dual.player_update(self, dt):   # Dual Crush DLL states 0x22 / 0x23 / 0x24 own the frame (stage/dual_crush.gd; MP regen inside)
		jump_held = not dead and (script_in.y > 0.5 if use_script else GameInput.held("jump"))
		return
	if skill != null and skill.update(dt):   # e.g. Alucard's Mist (states 0x25 / 0x26) moves the player itself
		jump_held = not dead and (script_in.y > 0.5 if use_script else GameInput.held("jump"))
		vacuum = false
		_regen_mp(dt)
		return
	if _vacuum_step():
		if skill != null:
			skill.after_hurt_update()
		_regen_mp(dt)
		return
	if not use_script and not dead and not stone and GameInput.just("item") and UseItem.use(self, save, SaveData.sel_char):   # LT: use one Item-slot item (M3/05)
		var m = DebugInventory.model
		if m != null:
			m.reload()
	_consume_movement_animation_end()
	_track_exe_state(dt)
	var inp := _input_vec()
	var dir := int(inp.x)
	var want_jump := inp.y > 0.5
	down_held = inp.z > 0.5
	down_input = not dead and (script_in.z > 0.5 if use_script else GameInput.held("down"))   # real input, even while a swing roots Soma
	if attack != null and attack.attacking and attack.crouch:
		down_held = true   # crouch swing: stay crouched until it ends
	var was_water := water
	water = _water_at(position + _posture_box().get_center())   # body-box centre (0x82448730 -> 0x823c2340)
	if water and not was_water and vel.y > 0.0:
		vel.y *= 0.5   # entry: the fall speed halves within one frame (dive kick 450 -> 225)
	if water:
		air_jump_used = false   # live log: +0x256 returns to 0 in water, so a jump out of the water still has its double jump (V 2026-10-24)
	var x := int(floor(fx))
	var y := int(floor(fy))
	var raw_jump := not dead and (script_in.y > 0.5 if use_script else GameInput.held("jump"))
	var pressed := want_jump and raw_jump and not jump_held   # input word[1] bit 4 edge (0x830ab6e8): a real press, held A never re-fires after a lock
	var want_dash := not dead and not stone and hurt_t <= 0.0 and not (skill != null and skill.rooted()) and (script_dash if use_script else GameInput.held("backdash"))
	# 0x830aba90 tests the pressed edge, then +0xa8. Still track the held button across revival.
	if want_dash and not dash_held and not SkeletonForm.is_skeleton(self) and on_ground and not hard_landing() and dash_t < 0.0 and slide_t < 0.0 and (attack == null or not attack.attacking or attack.can_dash_cancel()) and (not _casting() or soul.can_dash_cancel()):
		if attack != null and attack.attacking:
			attack.cancel()   # stand swing cancelled by back-dash at any frame (0x830aab60), not a swing that came out of a back-dash
		if _casting():
			soul.cancel()     # same for the stand soul cast (0x830aac88 -> 0x830aba90)
		dash_t = 0.0
		se(3)   # Function_830AC938 pushes sound id 3 SE_PL_B_DASH (CONFIRMED)
		_dust_start(6)   # and effect event 0xc param 0 -> dust kind 2 (state 6)
		dash_vx = -DASH_SPEED * base_speed() * _boost(0x24) * facing   # Moonwalkers (t 0x24) x(1 + 0.01 x P.190)
	dash_held = want_dash
	if dash_t >= 0.0:   # Update 0x830ac970: no steering; brake 810, 2160 once a swing starts; jump keeps vx, crouch stops
		dash_t += dt
		var bv := (DASH_ATTACK_BRAKE * base_speed() * dt) if _swinging() else (DASH_BRAKE * base_speed() * _boost(0x24) * dt)   # the dash brake scales with Moonwalkers too (CHARACTER_PHYSICS "Back-dash"); the swing brake does not
		dash_vx = 0.0 if abs(dash_vx) <= bv else dash_vx - sign(dash_vx) * bv
		if pressed and not down_held and on_ground:   # FUN_830ab6e8: jump keeps the backward vx, ax = 1080 toward facing
			air_mvx = dash_vx
			air_ax = DASH_JUMP_AX * base_speed() * facing
			dash_t = -1.0
		elif dash_t >= DASH_TIME or not on_ground or (down_held and not _swinging()):
			dash_t = -1.0   # down: crouch (FUN_830ab1d8, vx 0)
		else:
			dir = 0
	if (not on_ground or air_ax != 0.0) and air != Air.KICK and not knock:   # air control 0x830ab2e8
		if air_ax != 0.0:   # brake toward facing, no steering / turning until vx reaches 0 (0x830ab250)
			if not on_ground:
				air_mvx += air_ax * dt
			if sign(air_mvx) == sign(air_ax):
				air_mvx = 0.0; air_ax = 0.0
			dir = 0
		elif not (dir != 0 and sign(air_mvx) == dir and abs(air_mvx) >= walk_speed()):   # faster same-way vx is kept
			air_mvx = dir * walk_speed()
	if slide_t >= 0.0:   # state 0xa: no steering; ends after SLIDE_TIME or when the floor is gone
		slide_t += dt
		var dv := SLIDE_DECEL * base_speed() * dt
		slide_vx = 0.0 if abs(slide_vx) <= dv else slide_vx - sign(slide_vx) * dv
		if slide_t >= SLIDE_TIME or not on_ground:
			slide_t = -1.0
		dir = 0
		pressed = false
	if not on_ground or land != 0 or pressed or _swinging() or slide_t >= 0.0 or dash_t >= 0.0:
		turn_t = 0.0
		_turn_request = 0   # leaving the ground turn for another action
	if land != 0:   # landing states 0x11..0x14
		land_t += dt
		if hurt_t > 0.0 or knock or dead:
			land = 0   # hurt states 0x1a / 0x1c replace the landing state
		elif _swinging():
			land = 0   # crouch attack 0x18 (hard) or any swing / soul cast (light) leaves the landing
		elif hard_landing():   # 0x830ae748 / 0x830aea30: no walk, no turn; crouch attack, slide, jump (0x13 only)
			dir = 0
			if pressed and down_held:
				land = 0   # slide (below)
			elif pressed and land == 0x14:
				pressed = false
		elif dir != 0 or pressed or down_held or dash_t >= 0.0:
			land = 0   # light landing: anim only; any action leaves it (cancel window obj+0x22c not traced)
		if not on_ground:
			land = 0
	crouching = on_ground and not hard_landing() and (down_held or slide_t >= 0.0)
	var facing_locked := action_facing_locked()
	_crouch_turn(dir, facing_locked)
	if crouching and pressed and slide_t < 0.0:   # crouch state 7 update 0x830aebc0
		pressed = false
		if _on_oneway(x, y):   # FUN_830abed0: drop through -> fall state 0xf
			drop_y = y
			on_ground = false
			crouching = false
			_air(Air.FALL)
		else:   # state 0xa slide, facing direction
			slide_t = 0.0
			_dust_start(0xa)   # Function_830ACD18: effect event 0xc param 0 -> dust kind 1 (state 0xa)
			se(5 if def != null and def.slide_se2 else 4)   # Function_830ACD18 pushes 4 SE_PL_SLIDE1, 5 SE_PL_SLIDE2 when vt+0x248 is set (CharacterDef.slide_se2; CONFIRMED ids)
			slide_vx = SLIDE_SPEED * base_speed() * _boost(2) * facing   # Slick Boots (t 2) x(1 + 0.01 x P.18c); decel stays on the base speed
	if dir != 0 and not crouching and not on_ground and not facing_locked:
		facing = dir
	_turn_input_dir = dir
	# Horizontal movement: source-derived ground following and leading-edge wall probes per pixel.
	var kick_enter := not on_ground and pressed and down_held and air_jump_used and not water and air != Air.RISE and not _air_swing() and (def == null or def.dive_kick) and not SkeletonForm.is_skeleton(self)   # 0x830ab978 -> state 0x16 (not checked in 0xb); DLL vt+0x258 gate
	if kick_enter:
		kick_vx = KICK_VX * dir
	var vx := slide_vx * dt if slide_t >= 0.0 else (0.0 if crouching else dir * walk_speed() * dt)
	if kick_enter or air == Air.KICK:
		vx = kick_vx * dt
	elif (not on_ground or air_ax != 0.0) and slide_t < 0.0:
		vx = air_mvx * dt
	elif dash_t >= 0.0:
		vx = dash_vx * dt
	if knock:   # hurt hop: constant vx
		vx = knock_vx * dt
	if hard_landing():   # keep vx, brake 480 / 960
		var lb := (LAND_BRAKE if land == 0x13 else LAND_BRAKE_FAST) * dt
		land_vx = 0.0 if abs(land_vx) <= lb else land_vx - sign(land_vx) * lb
		vx = land_vx * dt
	if not on_ground:
		air_vx = vx / dt if dt > 0.0 else 0.0
	if on_ground and pressed and not crouching:
		_request_jump()
		vel.y = JUMP_V
		on_ground = false
		land = 0
		jump_walk = dir != 0 or air_ax != 0.0
		se(0)   # SE_PL_JUMP1: INFERRED (the DLL jump Enter pushes no sound; host consumer not found)
		_air(Air.RISE)
	elif kick_enter:
		vel.y = KICK_VY
		gravity = 0.0
		se(2)   # Function_830ADF90 (dive kick Enter) pushes 2 SE_PL_JUMP_KICK (CONFIRMED)
		if def != null and def.dive_kick_voice > 0:   # the same Enter writes voice variant vt+0x47c (Julius 4 = VX_JUL_ATK4)
			SePlayer.voice(def.dive_kick_voice, position, self)
		_air(Air.KICK)
	elif not on_ground and pressed and (not air_jump_used or water) and air != Air.KICK and not _air_swing():   # FUN_830ab930 -> state 0xc
		vel.y = DJ_VY
		air_jump_used = true
		se(1)   # SE_PL_JUMP2: INFERRED (no DLL push)
		_air(Air.DOUBLE)
	elif not on_ground:
		air_t += dt
		if def != null and def.spin_jump_attack and not SkeletonForm.is_skeleton(self) and spr != null and String(spr.animation) == "a%03d" % maxi(def.opd_of(0x20), 0):
			_kick_touches(true)   # Fuma: the double-jump spin (anim 0x20) hurts (see SPIN_REHIT)
		match air:
			Air.RISE:   # state 0xb update 0x830ad8d8
				if vel.y >= FALL_VY:
					_air(Air.DAMP)
				elif not want_jump and air_t < rise_hold:   # kick bounce: counts as held (0x830ad8d8)
					pass
				elif not want_jump and air_t < CUT_TIME:   # -> state 0xe, Enter 0x830add90
					vel.y = max(vel.y, CUT_VY)
					gravity = CUT_GRAVITY
					_air(Air.CUT)
				elif not want_jump:   # released after 0.45 s -> 0xd
					_air(Air.DAMP)
			Air.DOUBLE:   # state 0xc Update 0x830add38 (dllFuma 0x83649658): vy >= ctrl+0x20, a ceiling or a release -> 0xd, never 0xf
				if vel.y >= FALL_VY:
					_air(Air.DAMP)
				elif not want_jump:   # released -> 0xd (0x830adb90)
					_air(Air.DAMP)
				elif air_t < DJ_HOLD:
					vel.y = DJ_VY
			Air.DAMP:   # state 0xd update 0x830ada30: vy < -32 loses 12/s of itself; -> 0xf at vy >= 0
				if vel.y < DAMP_VY:
					vel.y -= vel.y * DAMP_RATE * dt
				if vel.y >= 0.0:
					vel.y = 0.0
					_air(Air.FALL)
			Air.CUT:   # state 0xe Update 0x830addd8 -> 0x10 at vy >= 0 (or ceiling); 0x10 Enter sets gravity 627.2
				if vel.y >= 0.0:
					gravity = CUT_FALL_GRAVITY
					_air(Air.CUT_FALL)
			Air.KICK:   # state 0x16 update: constant velocity until it lands or hits
				var mail := attack != null and attack.body_contacts(dt)   # Spiked Mail goes first; its flags carry bit 4 too, so its contact bounces as well (0x8244b258)
				if not kick_bounced and (_kick_touches() or mail):
					kick_hit()
				if kick_bounced:
					kick_bounced = false
					kick_vx = 0.0
					air_jump_used = false   # V's capture 2026-10-23: obj+0x256 reads 0 for the whole 0xb bounce rise -> a jump press double-jumps (0xc), the kick needs it used again
					vel.y = KICK_BOUNCE_VY
					_air(Air.RISE)   # 0xb Enter keeps the -300 when coming from 0x16
					rise_hold = KICK_BOUNCE_HOLD
					jump_walk = false
	jump_held = raw_jump
	var pull_x := pull_acc.x
	pull_acc = Vector2.ZERO
	var px := _mover_push_out(x, y)   # a solid mover that moved into the body (furiko bob ...) pushes it out (0x82456EF8)
	if px != x:
		fx += px - x
		x = px
	var target := fx + vx + pull_x
	if on_ground and int(floor(target)) == x:   # no horizontal move: the exe still runs the body once with step 0
		y = _ground_follow(x, x, y)
	while int(floor(target)) != x:
		var nx := x + (1 if target > x else -1)
		if on_ground:   # GF-2 / GF-3 (mover 0x824571b0): follow the ground per pixel moved, then the ground check at the new column
			y = _ground_follow(x, nx, y)
		if on_ground and not _wall_ahead(nx, y, nx - x):   # GF-4: leading edge only; the centre is then pushed out of the floor (rise <= 6 px)
			x = nx
			y += mini(hit.floor_ofs(nx, y - 1), 0)
		elif not on_ground and not _blocked(nx, y):
			x = nx
		else:
			target = x; vx = 0; slide_vx = 0.0; dash_vx = 0.0; land_vx = 0.0; air_mvx = 0.0
			break
	fx = target if (vx != 0.0 or pull_x != 0.0) else float(x) + (fx - floor(fx))
	# vertical
	if on_ground:
		# Ground was followed and checked per pixel in the step loop above (GF-1: no post-loop snap).
		if _floor_below(x, y, true):
			vel.y = 0.0
		else:
			y = _lose_ground(x, y)   # floor result 0 after the move (0x82455120)
	if not on_ground:
		var ty := fy + vel.y * dt          # explicit Euler: old velocity moves, then accelerate
		vel.y = min(vel.y + gravity * (WATER_GRAVITY if water else 1.0) * dt, WATER_MAX_FALL if water else MAX_FALL)
		var ny := y
		while int(floor(ty)) != ny:
			if ty > ny:
				ny += 1
				if _floor_below(x, ny, true):
					on_ground = true; ty = ny
					_land(vel.y)
					vel.y = 0
					break
			else:
				if _ceiling_blocked(x, ny - 1):
					vel.y = 0; ty = ny
					if air == Air.CUT:   # a ceiling ends 0xe too
						gravity = CUT_FALL_GRAVITY
						_air(Air.CUT_FALL)
					break
				ny -= 1
		y = ny
		fy = ty
	else:
		fy = float(y)
	fx = float(x) + (fx - floor(fx))
	moving = on_ground and not crouching and slide_t < 0.0 and dash_t < 0.0 and not knock and dir != 0 and x != int(position.x)   # obj+0x2ed: walk state + x changed
	walk_dir = dir if (on_ground and not crouching and slide_t < 0.0 and dash_t < 0.0 and not knock and hard_landing() == false) else 0
	position = Vector2(x, y)
	_regen_mp(dt)
	_regen_hp(dt)
	if on_ground:
		kick_hits = 0
	if knock and on_ground:   # Update 0x830a8cc8: landed -> velocities 0, hit type 0, state 0x12/0x13
		knock = false
		knock_vx = 0.0
		if damage != null:
			damage.protect_landing()
	# animation
	_ground_posture_anims(crouching and slide_t < 0.0 and on_ground, dir != 0 and (exe_state == 2 or exe_state == 3 or exe_state == 0x15),
		not (stone or dead or knock or hurt_t > 0.0 or slide_t >= 0.0 or dash_t >= 0.0 or land != 0 or _swinging() or (attack != null and attack.attacking)), dir)
	if stone:   # state 0x1e: anim 0x41 (Soma OPD 93 "stone  yure"); the 0x40 follow-up is not played anywhere in the DLL (INFERRED idle)
		_play_dll(stone_anim)
		spr.speed_scale = 1.0 if ailments.shake_t > 0.0 else 0.0   # host anim-rate step 0x82449ea4: anims 0x40..0x45 play only while obj+0x2ec (0.1 s after a press) is set
		_place_sprite()
		return
	if hurt_t > 0.0 or knock:   # states 0x1a / 0x1c override everything; hurt cancels a swing (FACTS)
		if attack != null:
			attack.cancel()
		if soul != null:
			soul.cancel()
		var flinch: int = A_HURT_HOP if knock else hurt_anim
		_play_dll(HURT_IDS[flinch], flinch)
		if skill != null:
			skill.after_hurt_update()
		_place_sprite()
		return
	if skill != null and skill.pose() != "":   # a skill that does not own the frame still picks the pose (Guard)
		_play(skill.pose(), true)
		if skill.has_method("take_seek_end") and skill.take_seek_end():   # held whip landed: the stand hold starts on its last frame, not a replayed lash
			spr.set_frame_and_progress(maxi(spr.sprite_frames.get_frame_count(spr.animation) - 1, 0), 0.0)
		_place_sprite()
		return
	if attack != null and attack.attacking:
		var restart := attack.fresh
		var retained_clock := _body_clock_ticks() if attack.body_change_pending and not restart else -1.0
		if restart:   # new swing (also a re-press mid-swing): restart the body anim
			attack.fresh = false
			cur_anim = ""
		_play(attack.body_anim(), true)
		if retained_clock >= 0.0:
			_seek_ticks(retained_clock) # 830abc10 preserves the body clock after phase1.
		attack.body_clock_owned = true
		attack.body_change_pending = false
		if restart:   # play() of the anim already running keeps its frame: without this a re-press restarted only the weapon (detached axe)
			spr.set_frame_and_progress(0, 0.0)
		_place_sprite()
		return
	if _casting():   # soul cast body anim 0xef / 0xf0 / 0xdf (p_soma 24 / 26 / 78), restarted at each new cast
		if soul.cast_fresh:
			soul.cast_fresh = false
			cur_anim = ""
			_play(soul.body_anim(), true)
			spr.set_frame_and_progress(0, 0.0)
		else:
			_play(soul.body_anim(), true)
		soul.body_clock_owned = true
		spr.sprite_frames.set_animation_loop(spr.animation, soul.body_animation_loops())
		_place_sprite()
		return
	if attack != null:
		attack.fresh = false
		if attack.recovering(crouching, on_ground and slide_t < 0.0 and dash_t < 0.0 and land == 0 and dir == 0 and hurt_t <= 0.0 and not knock):
			_play(attack.recovery, true)   # swing ran out: recovery anim inside idle / crouched (ATTACK_AND_CANDLES.md 3b)
			_place_sprite()
			return
	if slide_t >= 0.0:
		_play_slide_anim()
	elif dash_t >= 0.0 and on_ground:
		_play_dll(0x2a)
	elif land != 0 and on_ground:
		_play_dll(_landing_anim_id(land))
	elif not on_ground and air == Air.KICK:
		_play_dll(0x2d if kick_vx == 0.0 else 0x2e, A_KICK if kick_vx == 0.0 else A_KICK_ANGLED)
	elif not on_ground and air in [Air.FALL, Air.DAMP, Air.CUT_FALL] and not (air == Air.DAMP and cur_anim == "a%03d" % A_DOUBLE_JUMP):   # 0xd keeps 0x20 (see A_FALL)
		_play_dll(0x22, A_FALL)
	elif not on_ground and air == Air.RISE and jump_walk:
		_play_dll(0x1f, A_JUMP_WALK)
	elif not on_ground:
		var second_jump: bool = air == Air.DOUBLE or (air == Air.DAMP and cur_anim == "a%03d" % A_DOUBLE_JUMP)
		_play_dll(0x20 if second_jump else 0x1c, A_DOUBLE_JUMP if second_jump else A_JUMP)
	else:
		if _ground_anim_state != 0:
			_play_dll(_ground_anim_id)
		look_up = _ground_anim_state == 0x21
		if look_up:
			if not was_up:
				look_up_t = 0.0
			var t0 := look_up_t
			look_up_t += dt
			var t_voice: float = def.look_up_voice_time if def != null else 1.5
			if t0 < t_voice and look_up_t >= t_voice:
				SePlayer.voice(0xe, position, self)
	_place_sprite()

func _ceiling_blocked(x: int, y: int) -> bool:
	var b := col_box()
	var xx := x + int(b.position.x) + 1
	var right := x + int(b.end.x) - 1
	var top := y + int(b.position.y) - 1
	while xx <= right:
		var t := hit.tile_px(xx, top)
		if (t & 2) != 0:
			if (t & 0xc0) == 0 or hit.ceil_ofs(xx, top) != 0:
				return true
		elif (t & 1) == 0 and hit.ceil_ofs(xx, top) != 0:
			return true
		# Preserve dynamic solid ceilings; their region-query reconstruction is separate.
		if not hit.movers.is_empty() and hit.mover_solid(xx, top):
			return true
		if xx == right:
			break
		xx = mini(xx + 16, right)
	return false
