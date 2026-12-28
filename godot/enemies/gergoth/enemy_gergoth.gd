# Gergoth ("fafni", chapter-1 boss) per docs/enemies/gergoth.md (tasks 28, 28a, 28b): states 0..17 except 7 and 9 (no writer found),
# AI phases and chooser (0x82298e38 / 0x82299608), wake, the floor break (state 12) and the fall (state 13).
# Drawn with the JNT2 skeleton (skeleton.json through JntPlayer); the anim ids are the skeleton's anim indices.
# Boxes: the 7 jnt2 attachment records (pts8) of j_fafni.jnt2, each one a body + contact attack box with ATK x 1.0 (boxes()).
# Every state, the AI and the death are read from the exe (checklist 12/12, "Closing pass 4" 2026-11-13); the values still MEASURED or INFERRED are
# tagged at their constants. Open (docs "Still unread"): the walk-start push (anchor re-pin), states 7 / 9.
# Hooks for stage wiring: spawn_shot (beams, tongues), fafni_floors, room_at, beam_row; signals boss_fight_started,
# boss_music_stop, player_voice, legs_broken.
class_name EnemyGergoth extends EnemyBase
signal boss_fight_started
signal legs_broken
signal boss_music_stop   # death sub 0: sound manager [0x8291d9d0]+0x24 = 1 (BgmPlayer.stop_music: the boss music fades out)
signal player_voice(cue)   # death sub 0: the local player (+0x101cc) says FINISH1 / 2 (0x82453960 with 0x10 | rand bit), as Menace
var finished := false      # +0x1d3: set at the end of the death anim; the stage timer 0x825950b0 brings the boss chest; the body stays

# States (table 0x82298e38 neighbourhood; ids = docs/enemies/gergoth.md "States").
const S_WALK := 0
const S_TURN := 1
const S_JUMP := 2
const S_ASLEEP := 3
const S_WAKE := 4
const S_ROAR := 5
const S_CHARGE := 6
const S_LASER := 8
const S_VACUUM := 10
const S_DEATH := 11
const S_SHATTER := 12
const S_FALL := 13
const S_IDLE := 14
const S_BACK := 15
const S_LASH := 16
const S_SLIDE := 17

# Skeleton anim indices (CONFIRMED from the docs; anim 0x20 is both turn and idle).
const A_WALK := 0
const A_IDLE := 0x20
const A_TURN := 0x20
const A_JUMP := 5          # jump up; rise 0x21, landing 0x22
const A_RISE := 0x21
const A_LAND := 0x22
const A_SLEEP := 4
const A_WAKE := 0xb
const A_ROAR := 3
const A_CHARGE := [0x31, 0x32, 0x33]        # wind-up, hold, run
const A_LASER := [0x23, 0x24, 0x25]         # start, charge, fire
const A_LASER_UP := [0x2e, 0x2f, 0x30]      # angled set
const A_VACUUM := [0xf, 0x10, 0x11]         # inhale start, inhale, bite
const A_LASH := [0x26, 0x27, 0x28, 0x29, 0x2a]   # squat start (once), squat hold (loop 3 s), lash start (once), lash hold (loop 3 s), lash end (once) - MEASURED V Xenia log
const A_BACK := 0x1a
const A_SHATTER := [0x1b, 0x1c, 0x1d, 0x1e, 0x1f]  # wind-up, run (speed 1.2), jump, stomp, fall through
const A_FALL := 0x15
const A_FALL_LAND := 0x16
const A_FALL_STAND := 0x17
const A_HEAD := 0x18
const A_DEATH := 0x19        # state 11 (0x82294a98): once, flags 0x60; rears up, holds, collapses (213 ticks)

# Sound ids (tools/soundids.mjs, docs/gimmicks/fafniFloor.md "Sound ids").
const SE_BITE := 0x144
const SE_CHAKUTI := 0x145
const SE_FOOT := 0x147
const SE_FUMITSUKE := 0x148
const SE_HEAD := 0x149
const SE_JUMP := 0x14a
const SE_OUT_BLOOD := 0x14d
const SE_OUT_TAORERU := 0x14f
const SE_VACUUM := 0x152
const SE_CRYOUT := 0x213

const TICK := 60.0                 # animation ticks per second (JntPlayer)
const ROAR_CRY_STEP := 3            # CONFIRMED 2026-11-03: the cry fires at frame (pose) 0x17 = step 3 of anim 3 (tick 75), not tick 23 (+0x2c is the pose index)
const JUMP_CUE_STEP := 3            # frame 0x1f = anim 5 step 3 (MEASURED: tick 74..76 at speed 1.2): jump velocity set, sound 0x14a
const BITE_STEP := 2               # CONFIRMED 2026-11-03: SE 0x144 at frame (pose) 0x31 = step 2 of anim 0x11 (tick 38, where the anim ends)
const DECIDE_MOVE := 0.5           # every state sets +0xf3c8 = 1.0 at its end; the AI phase 0 and state 14 (0x82291278) both count it down (CONFIRMED 2026-11-13; MEASURED 31 ticks)
const ARM_T := 30.0                # 0x821bfa84: 30 s after the wake event
const PHASE_HP := 0.75             # 0x82103380: floor break below this share of max HP
const FLOOR_HP := 0.5              # phase rule: HP stays at or above this share until the break
const ARENA_X0 := 3280.0           # arena band 0x821dcfe0 / 0x821dcfe4
const ARENA_X1 := 3360.0
const ARENA_MID := 3320.0          # 0x821dcfe8 (CONFIRMED 2026-11-03: the chooser's at-wall limit for facing 1)
const FALL_Y := 1968.0             # 0x821e0198: state 13 fall stops here
const CHARGE_KICK := 120.0          # 0x821cb370: state 6 sub 3 sets vx = -120 x s (backwards, the laser recoil's formula)
const CHARGE_DECEL := 128.0 * 60.0 # 0x821dacb4: vx -= 128 t^2 per update (t = +0xf44c, 0..1 s); per second at 60 Hz
const CHARGE_HOLD := 1.0           # anim 0x32 hold (sub 2, 0x82292760)
const CHARGE_ABORT := 1.5          # no companion beam made: +0xf3c8 = 1.5 and state 14
const LASH_JOINT_A := 17           # +0x44 / 4: organ lash tongue start segment ends (vt+0x6c 0x8228f3b8)
const LASH_JOINT_B := 19           # +0x4c / 4
const LASH_AIM := Vector2(80.0, 16.0)   # aim point = object + joint 5 + (80 s, 16) (0x821d64d0, 0x821bdd38)
const LASH_TONGUE_MAX := 12.0      # 192 x 0.0625 x frand(0.5, 1): tongue max length 6..12 units of 16 px
const RUN_T := 3.0                 # shatter run: stops after 3 s or outside the band
const LASER_CHARGE := 2.5          # 0x821d4ac4: beam fires after 2.5 s
const LASH_FLAG_T := 1.5           # +0xf434 window of the lash
const LASH_T := 3.0                # lash ends at 3 s
const SQUAT_T := 3.0               # organ lash squat, normal
const SQUAT_T_HARD := 1.0          # hard mode (0x82223348()+0xfc4)
const VAC_TIME := 3.0              # inhale 3 s, then the bite
const VAC_PULL_K := 1.0 / 256.0   # 0x821df720: the pull is |dx| x (1 / 256) x t^2 px per frame
const PULL_SPEED_OLD := 98.0           # MEASURED V Xenia log gergoth2 (2026-10-28, vacuum at dx 183): the player moves toward the mouth at a constant ~98 px/s from the first inhale frames (t = 0.15 s) until ~58 px from Gergoth, then is held (drift 4 px/s)
const VAC_N := 16                 # particles (0x8229bc08)
const VAC_EMIT_T := 2.0            # +0xf464 off after 2 s of the inhale
const VAC_CTRL := 128.0            # 0x821f91e0: the curve's control point sits 128 px in front of the mouth
const VAC_ARRIVE := 16.0           # 0x821bdd38: a particle within 16 px of the mouth is gone
const VAC_DX := 256.0              # pull box: 0 < |dx| < 256, |dy| < 160, strength |dx|/256 x t^2
const VAC_DY := 160.0
const SNAP_ANIMS := [4, 0x16]         # +0x78 = 1 only for the sleep (0x82291090) and the landing after the fall (0x822951a8)
const CUT_DELAY := 0.1             # +0xf3c8 = 0.1 when a walk is cut (CONFIRMED code, MEASURED: 6-7 ticks)
const TURN_IDLE := 1.0               # state 1 sub 1: 1.0 s of anim 0x20 before the OPD part
const TURN_CUE_1 := 0.4            # DAT_821c06c4: second footstep, seconds into the OPD anim
const TURN_CUE_2 := 1.1            # DAT_821c4a90: third footstep
const TURN_T := 144.5 / 60.0       # MEASURED V Xenia log: state 1 lasts 144..146 ticks (the turn anim runs on part +0x108, its length is not in skeleton.json)
const FALL_STAND_T := 4.0          # CONFIRMED 0x822951a8 sub 3: anim 0x17 holds until the timer +0xf3ec passes 4.0 s (0x821c070c); MEASURED 240.7 ticks
const LEG_RAGE := 1.2              # MEASURED V Xenia log: every anim runs at speed 1.2 once the leggings are broken (+0x60 1.0 -> 1.2 at tick 3789, 3 ticks after the 18th leg hit)
const LASER_RECOIL_V := 120.0      # MEASURED: at the shot vx = 120 backwards (away from the target), +0xf44c ramps 0..1 s
const LASER_RECOIL_K := 30720.0    # MEASURED: vx falls by 512 t^2 per 60 Hz tick (= 30720 t^2 per s, t = s since the shot), the recoil ends when vx would change sign (about 14 ticks, 13..17 px)
const FALL_V := 480.0              # MEASURED: state 13 falls at a constant 480 px/s (positions; the velocity field reads 495.6)
const STOMP_X := 3336.0            # MEASURED gergoth1: the stomp leap lands at x 3335.7..3336.8 (arena middle, ARENA_MID 3320 is the band centre); used for the run direction
const STOMP_VY := STOMP_VY_EXE     # CONFIRMED 0x821f9920 = -350 (the logs' -339.4 was the first sample after gravity)
const SHATTER_JUMP_VY := -320.0    # MEASURED both logs: vy0 of the first shatter leap (gravity 603 measured, JUMP_G 600); its vx is the jump-back aim (_jump_back_vx): 172.9 in gergoth1, -202.5 in gergoth2
const FRONT_SCAN := 128.0          # 0x821c0708: phase 1 steps back instead of turning when the wall ahead is nearer than 128 px
const JUMP_G := 600.0              # MEASURED 603 (vy -320 -> -18 in 0.5 s); base fall gravity, g = 1
const JUMP_VX_MAX := 96.0           # MEASURED V Xenia log gergoth2 (2026-10-28, 3 jumps at the player, targets 179..214 px away, dy 60): vx -96 every time (a cap: the ballistic dx / 1.1 would be 163..195), vy0 -288, gravity 604
const JUMP_VY := -288.0            # MEASURED gergoth2: launch speed of the jump at the player (vy0 -288) and of the jump back (rise 69 px = vy0 ~ -289 at g 604); was INFERRED -420
const BODY_ANCHOR := 39.0          # MEASURED both logs: the logged / Godot root sits 39 px behind the body centre (half the 78 px turn jump); root x spans wall + 39 .. wall - 39 (3127..3496)
const SLIDE_V := 240.0             # CONFIRMED code 0x82297470 sub 5: +0xf468 = s x 240 (0x82103b5c), 288 on hard (0x821dfdb0); the log's 236 is the mean over the first frames
const SLIDE_V_HARD := 288.0
const SLIDE_X_MIN := 3100.0        # CONFIRMED code (0x821e0138 / 0x821e013c): the slide stops when pos.x + joint 15 x + 16 s leaves 3100..3530
const SLIDE_X_MAX := 3530.0
const SLIDE_PROBE_JOINT := 15
const SLIDE_PROBE_DX := 16.0       # 0x821bdd38
const AIM_ANCHOR_AHEAD := 2.478    # anchor joint x ahead of the root at the launch pose (fitted on 4 launches of both logs: a = x +- 2.478, all four fits give integer aim x)
const AIM_RAY_LEN := 4096.0        # 0x821f91c0 (0x8224e890: ray length)
const AIM_MIN_ROOM := 64.0         # 0x821d6c94
const AIM_OFF_WALL := 80.0         # 0x821d64d0
const AIM_RAY_UP := 16.0           # 0x821bdd38: the ray starts 16 px above the anchor contact
const OBJ_LIFT := 86.379           # the object point +0x58/+0x5c at the launch pose sits this far above the floor (MEASURED: y 281.621 on floor 368 in all 9 launches)
const STOMP_VY_EXE := -350.0       # 0x821f9920 (CONFIRMED)
const STOMP_MID := 3320.0          # 0x821f9930: the stomp leap's vx = -|x - 3320| x s (CONFIRMED 0x82295d68 case 8)
const SLIDE_DECEL := 90.0          # MEASURED ~85..92 px/s^2; documented +0xf468 toward 0 by 1.5 per frame = 90
const A_SLIDE := [0x2b, 0x2c, 0x2d]   # MEASURED gergoth2: crouch after the landing (once, 105 ticks = to its last step), slide (once, held), stand up (once, 120 ticks)
const ROOM_BACK := 64.0            # the jump back needs 64 px of room (0x823cf748)
const MOUTH := Vector2(40, -90)    # fallback only (no skeleton loaded): the real mouth is joint 16 (_mouth())
const DEATH_THUD_STEP := 2         # state 11: the 0x145 thud, dust and rumble at anim step 2 (CONFIRMED, 0x82294a98 sub 1); the collapse starts there
const DEATH_SHAKE := Vector2(0.75, 0.2)    # 0x8229c2b0(0x82103380, 0x82103d38) at the thud
const DEATH_END_SHAKE := Vector2(1.0, 1.0) # at the end: 0x8229c2b0(1.0, 1.0) (listing 0x8229507c..0x8229508c: f1 = f2 = 0x82102fdc, CONFIRMED 2026-11-13)
const DEATH_DUST_JOINT := 4         # both death dust calls at object + joint 4 ([+0xcc]+0x10)
const DEATH_BEAM_K := 40.0          # state 11 head: the laser beam start = mouth + 40 x unit(joint 15 - joint 10) (0x821f8910)
const DEATH_BLOOD_EVERY := 10       # sub 0 until the thud: a blood emitter at the mouth every 10th update (+0xf474 counter, +0xf478 flag)
# Effects (task M7/04). Foot contact steps (CONFIRMED 0x822913f0 / 0x822917a8): walk (anim 0) steps 1 and 5 of 8, step back (anim 0x1a) steps 1 and 4 of 6.
const FOOT_STEPS := {A_WALK: [1, 5], A_BACK: [1, 4]}
# Controller rumble (0x8229c2b0(amplitude, duration, this, motor), shape fade out; controller-settings.md "Gameplay callers"). Vectors = (amplitude, duration).
const Rumble := preload("res://input/rumble.gd")
const FOOT_SHAKE := Vector2(0.4, 0.2)       # walk, step back, turn: left motor
const RUN_SHAKE := Vector2(0.6, 0.2)        # floor-break run, steps 2 and 5: left motor
const LAND_SHAKE := Vector2(0.75, 0.5)      # jump and floor-break leap landings: right motor
const STOMP_SHAKE := Vector2(1.0, 0.5)      # stomp, floor crack, fall landing: right motor
const SLIDE_SHAKE := Vector2(0.75, 0.2)     # slide start: right motor
const SLIDE_END_SHAKE := Vector2(1.0, 1.0)  # end of the slide anim (0x82297dfc): right motor
const RUN_STEPS := [2, 5]
const DUST_PERIOD := 10.0 / 60.0   # charge and slide: a dust effect every 10 frames (docs)
const DUST_X := 16.0               # 0x8229a038 makes three puffs per call: at the point, +16 and -16 px (CONFIRMED 2026-11-03; each call also has its own random life / scale, state-dependent)
const BUBBLE_T := 0.5              # +0x10124: one sleep bubble every 0.5 s
const BUBBLE_N := 4                # sprite ids 0x197..0x19a; after the 4th the set is cleared and restarts
const BUBBLE_HEAD := Vector2(24, 0)      # 0x8229ad58: bubble k at joint 10 + (24 s, 0) (0x821cba90) + (8 s, -8) x (k + 1) (0x821c0328, 0x821f8e40), frame 0x197 + k
const BUBBLE_STEP := Vector2(8, -8)
const BUBBLE_SCALE := 2.0                # Draw slot: holder +0xf430 vt+0x50(2.0); layer 5 (vt+0xb0(5))
# Leg armour (0x82290dd8 -> 0x8229ceb8, docs/ENEMY_AI.md "Legs"). The legs are the registered boxes 1 and 5 of vt+0x9c (list
# [+0xf3fc] +4 / +0x14 = element 1 / 5 of the 7 pts8 boxes, all registered because their flags have bit 8): LEG_A = pts8 #1
# (joint 5), LEG_B = pts8 #5 (joint 13). Element order is CONFIRMED code; that those are the legs is INFERRED (low, paired).
const LEG_A := 1
const LEG_B := 5
const LEG_HALF := 0.5              # DAT_82103838: the attack value is halved before the formula
const LEG_BROKEN_MULT := 4.0       # DAT_821c070c: damage after the leggings are off (= 2x a body hit)
const ARMOUR_FRAC := 0.1           # pool = max HP x 0.1 (0x8228efa0); hard mode 0.3
const ARMOUR_FRAC_HARD := 0.3
const SPIT_POWER := 0.5            # tongue power ATK x 0.5 (+0x110 = ATK x DAT_82103838)
const MOUTH_JOINT := 16            # +0x40 / 4: the mouth joint (vacuum point, laser, state 6 beam origin)
const CHOICE := [S_CHARGE, S_LASER, S_JUMP, S_VACUUM, S_LASH, S_SLIDE]   # chooser picks 0..5

var jp: JntPlayer
var fafni_floors: Array = []       # GimmickFafniFloor nodes (stage_objects)
var room_at: Callable = Callable()  # stage hook: room id of a point
var on_pull: Callable = Callable()  # stage hook: vacuum pull on a player (target, vector) (GAP: not wired)
var spawn_shot: Callable = Callable()  # stage hook: laser beam joins the bones list
var beam_row: Callable = Callable()    # stage hook: StageHit.beam_row (the state 6 beam's tracer)
var players: Array = []                # stage hook (stage_objects.gd): every player; their guard regions stop the state 6 beam
var hbeam: EnemyGergothHBeam = null    # +0xf428: the state 6 companion beam (boss mode of 0x824b0cf8)
var death_pending := false             # +0xf3c0: killed in a turn / the fall; the next state change goes to state 11
var leg_debris := 0                    # debris groups spawned (tests)
var turn_vis := false                  # the OPD turn part is drawn instead of the skeleton (+0x14 = 0)
var _opd_len := 1.4                    # length of the OPD turn anim (s)
var _opd_t := 0.0                      # seconds into the OPD turn anim
var _turn_cue := 0                     # footstep cues given in the OPD turn (0 = none, 1 = start, 2 = 0.4 s, 3 = 1.1 s)
var rocks: GergothRocks = null         # the 32-entry rock list after the fall (0x8229b018 / 0x8229b418 / 0x8229b640)
var _head_ev := -1
var drips: GergothDrips = null         # the four organ drips (0x8229a268)
var tongue_art := {}                   # cave troll tongue frame 0x22 + material (class 0x824ac220 draws from p_cyupa), built once
var ai_last := 0                   # +0xf3b4: 1 = last decision was a move, 2 = attack
var decide_t := 0.0                # +0xf3c8 time until the next decision
var broken := false                # +0xf3c1: floor broken, HP may fall below 50 %
var broken_under := false          # +0xf448: the stomp found a floor under him
var angled := false                # +0xf479: angled laser
var lash_on := false               # +0xf434
var hit_part := -1                 # pts8 index of the box the current hit landed on (the attacker sets it; -1 = body)
var leg_a_broken := false          # +0xf6c4
var leg_b_broken := false          # +0xf6c5
var armour_a := 0.0                # +0xf6c8 armour pool of leg A
var armour_b := 0.0                # +0xf6cc armour pool of leg B
var spits_n := 0                   # lash projectiles spawned (tests)
var armed := false                 # +0xf3c3: wake clock running (arm())
var arm_t := 0.0                   # +0xf3c4
var sub := 0                       # +0xf3ac sub-step
var timer := 0.0                   # seconds in the state
var walk_t := 0.0                  # +0xf3d0
var anim_t := 0.0                  # animation ticks (60 Hz) since the last play()
var air_t := 0.0
var cmag := 0.0                    # charge / slide speed magnitude
var fx_done := false               # one-shot event flag of the state
var forced_pick := -1              # tests: force the chooser roll (-1 = random)
var sounds: Array = []             # cue ids in order (tests / audio hook)
var last_pull := Vector2.ZERO      # last vacuum vector (tests)
var beams_n := 0                   # lasers fired (tests)
var _was_air := false
var dust_n := 0                    # dust puffs requested (tests)
var foot_n := 0                    # foot events handled (tests)
var bubbles: Array = []            # live sleep bubbles
var bubble_t := 0.0                # time since the last bubble
var _foot_step := -1
var _dust_t := 0.0
var _cut_step := -1                # walk anim step seen last frame (cut rule)
var cut_walks := true              # tests: false = never cut a walk by the band rule
var recoil_v := 0.0                # laser recoil speed (backwards), MEASURED
var recoil_t := 0.0
var _risen := false                # shatter leap: rise anim played

func _init() -> void:
	boss = true   # +0xec: boss HP scaling (CvDamage.enemy_stats)

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(dir, enemy_json, p_target, is_hard)
	_init_legs()   # pools need max HP (set by the base setup)
	spr.visible = false   # the OPD sprite has no boxes and no anims used here: the skeleton draws the body
	jp = JntPlayer.new()
	add_child(jp)
	drips = GergothDrips.new()
	add_child(drips)
	rocks = GergothRocks.new()
	add_child(rocks)
	rocks.setup(rng, Callable(self, "_dust3"))
	jp.ground_anchor = true   # play flags 0x62 / 0x60 on every Gergoth anim: root motion pins the leg joint (0x823d0e48)
	jp.load_dir(dir)
	drips.setup(jp, Callable(self, "_solid"), rng)
	_place_sprite()

func _init_state() -> void:
	_init_legs()
	_snap_floor()
	_enter(S_ASLEEP)

func _on_floor() -> bool:
	return BodyProbe.on_floor(_solid, position)

# Facing mirrors the skeleton (the joint solve flips x and angles).
func _place_sprite() -> void:
	if jp != null:
		jp.flip = facing != art_dir
	if turn_vis:
		_place_turn()

# The turn (state 1, 0x82291b70; re-read 2026-11-03): 1.0 s of the skeleton's idle anim 0x20, then the skeleton is hidden (+0x14 = 0) and the OPD part
# plays its anim 0 (frames 17..25, 84 ticks) or anim 2 (frames 50..58) once both leggings are off (0x8225cec0 variant 0 / 2); footstep cue 0x147 + rumble
# (0.4, 0.2) at the OPD start, at 0.4 s and at 1.1 s of that anim (DAT_821c06c4, DAT_821c4a90); at its end the facing flips and the skeleton returns.
# 60 + 84 = 144 ticks = the measured 144..146. The part is drawn about the object origin, mirrored about it (vt+0x70 = 2 for facing 1).
func _turn_step(dt: float) -> void:
	if sub == 0:
		if timer >= TURN_IDLE:
			sub = 1
			_opd_t = 0.0
			_turn_cue = 0
			turn_vis = true
			jp.visible = false
			var an := "a002" if leg_a_broken and leg_b_broken else "a000"
			sf.set_animation_loop(an, false)
			spr.speed_scale = 1.0
			spr.play(an)
			_opd_len = OpdLoader.clock_end_ticks(sf, an) / maxf(sf.get_animation_speed(an), 0.001)
			spr.visible = true
			_place_turn()
			_turn_foot()
		return
	_opd_t += dt
	_place_turn()
	if _turn_cue == 1 and _opd_t > TURN_CUE_1:
		_turn_cue = 2
		_turn_foot()
	elif _turn_cue == 2 and _opd_t > TURN_CUE_2:
		_turn_cue = 3
		_turn_foot()
	if _opd_t >= _opd_len:   # the OPD anim's own length (84 ticks), counted here so the turn ends without a rendered sprite too
		position.x += 2.0 * BODY_ANCHOR * facing   # the anchor swap (0x823cf748, +0x58 = fStack_50): MEASURED, the logged x jumps 78 px along the old facing
		facing = -facing
		_show_skeleton()
		_place_sprite()
		_end(DECIDE_MOVE)

func _turn_foot() -> void:
	_turn_cue = maxi(_turn_cue, 1)
	_sound(SE_FOOT)
	_rumble(FOOT_SHAKE, Rumble.LEFT)

func _place_turn() -> void:
	if spr.sprite_frames == null or not sf.get_meta("offsets").has(spr.animation):
		return
	var offs: Array = sf.get_meta("offsets")[spr.animation]
	if spr.frame >= offs.size():
		return
	SpriteFlip.place(spr, offs[spr.frame] + Vector2(TURN_PART_X * facing, 0.0), facing != art_dir, TURN_PART_X * facing)

func _show_skeleton() -> void:
	turn_vis = false
	spr.visible = false
	if jp != null:
		jp.visible = true

func play(anim: int, loop := true, speed := 1.0) -> void:
	if jp == null:   # an un-set-up instance (gergoth_hit_part_test's stub) has no skeleton
		return
	jp.play(anim, loop, 0, SNAP_ANIMS.has(anim))   # request byte +0x78 = 0: the joints ease over from the pose they are in
	jp.speed = maxf(speed, LEG_RAGE) if leg_a_broken else speed   # MEASURED: 1.2 on every anim once the leggings are off
	anim_t = 0.0

func anim_finished() -> bool:
	return jp.finished

func _sound(id: int) -> void:
	sounds.append(id)
	SePlayer.play(id, position)

func _rumble(v: Vector2, motor: int) -> void:   # 0x8229c2b0 from the object point
	Rumble.push_near(self, position - Vector2(0.0, OBJ_LIFT), v.x, v.y, motor)

var _fx := GergothFx.new(self)   # M10 P4: gergoth_fx.gd
func _dust3(at: Vector2) -> void:
	_fx._dust3(at)
func _sleep_bubbles(dt: float) -> void:
	_fx._sleep_bubbles(dt)
func _clear_bubbles() -> void:
	_fx._clear_bubbles()


# Foot event (walk / step back): SE_BS_GEGOS_FOOT + shake (docs state 0 / 15), on the INFERRED contact steps.
func _foot_events() -> void:
	if state != S_WALK and state != S_BACK:
		return
	if jp.step == _foot_step:
		return
	_foot_step = jp.step
	if jp.step in FOOT_STEPS.get(jp.anim, []):
		foot_n += 1
		var fj := 13 if jp.step == 1 else 5   # step 1 = joint 13 (+0x34), step 5 / 4 = joint 5 (+0x14)
		_dust3(position + jp.joint_pos(fj) + Vector2(0.0, 32.0))
		_sound(SE_FOOT)
		_rumble(FOOT_SHAKE, Rumble.LEFT)


func _centre() -> bool:
	return position.x >= ARENA_X0 and position.x <= ARENA_X1

var retarget_t := 0.0              # +0x101c4
func accepts_target() -> bool:   # vt+0x48 0x822ae6c0: with 2+ players he never takes the nearest-player pick
	return not in_coop()

func retarget(dt: float) -> void:   # 0x82298e38 phase 0: every frand(5, 10) s a player of his room (0x8229cb18)
	retarget_t -= dt
	if retarget_t > 0.0:
		return
	retarget_t = rng.randf_range(5.0, 10.0)
	if not in_coop() or not room_at.is_valid():
		return
	var room: int = room_at.call(Vector2(int(position.x), int(position.y)))
	var p := pick_player(session_players().filter(func(q): return room_at.call(player_room_point(q)) == room), rng)
	if p != null:
		target = p

func _same_room() -> bool:
	if target == null or not room_at.is_valid():
		return true
	return room_at.call(position) == room_at.call(target.position)

func _enter(s: int) -> void:
	if s != S_ASLEEP and not bubbles.is_empty():   # the Draw slot shows the bubbles only while asleep
		_clear_bubbles()
	if s != S_VACUUM and not vac_p.is_empty():
		_vac_clear()
	if turn_vis and s != S_TURN:   # the turn was cut (death): the skeleton comes back
		_show_skeleton()
	if death_pending and s != S_DEATH:   # 0x82290b58: with +0xf3c0 set every state change goes to state 11
		death_pending = false
		s = S_DEATH
		_on_death_now()
		return
	state = s
	sub = 0
	timer = 0.0
	walk_t = 0.0
	cut_wait = false
	fx_done = false
	vel.x = 0.0
	_foot_step = -1
	_cut_step = -1
	_dust_t = 0.0
	match s:
		S_WALK: play(A_WALK, true)
		S_BACK: play(A_BACK, true)
		S_TURN:
			play(A_IDLE, true)   # 0x82291b70 sub 0: anim 0x20 (loop) for 1.0 s, then the skeleton is hidden and OPD anim 0 / 2 turns him (sub 2)
		S_JUMP: play(A_JUMP, false)
		S_ASLEEP: play(A_SLEEP, true)
		S_WAKE: play(A_WAKE, false)
		S_ROAR: play(A_ROAR, false)
		S_CHARGE:
			play(A_CHARGE[0], false)
			_make_hbeam()
		S_LASER:
			play((A_LASER_UP if angled else A_LASER)[0], false)
			_sound(SE_VACUUM)   # charge sound at the start (docs/enemies/gergoth.md, state 8)
		S_VACUUM:
			play(A_VACUUM[0], false)
			_sound(SE_VACUUM)
			_vac_init()
			vac_emit = true
		S_LASH: play(A_LASH[0], false)
		S_SLIDE:
			play(A_JUMP, false)
			_aim_back()
			if not _aim_ok:   # 0x82297470 sub 0: under 64 px behind him: sub 3, the crouch
				_states_h._slide_crouch()
		S_SHATTER:
			play(A_JUMP, false)
			_aim_back()
			if not _aim_ok:   # 0x82295d68 sub 1: straight to sub 5, anim 0x1b
				play(A_SHATTER[0], false)
				sub = 2
		S_FALL:
			play(A_FALL, true)
			fall_v = maxf(vel.y, 0.0)   # the fall began during the shatter anim 0x1f (MEASURED): keep its speed
		S_IDLE: play(A_IDLE, true)
		S_DEATH:
			play(A_DEATH, false)
			jp.speed = 1.0   # CONFIRMED OnDeath 0x82290f48: anim speed +0x60 = 1.0 (MEASURED 213 ticks with the leggings broken)

# Root motion (0x823d0e48, play flags 0x62): the planted foot stays put in the world, so the object travels by the anchor joint's own travel.
# Used where no code velocity drives him: walk, step back and the shatter run; blocked by walls and ledges like the old walk velocity.
# Elsewhere it is dropped (jumps, charge and slide keep their velocity). Applying it to the object rather than pinning the joint's x in the
# draw keeps the body continuous when the anchor switches legs (M7/11: that x pin hopped the whole body 40..60 px at every step).
const NO_ROOT_X := [7, 8, 0x15, 0x21, 0x2c]
func _root_motion() -> void:
	if jp == null:
		return
	var rm := jp.take_root_dx()
	if rm == 0.0 or state == S_DEATH or NO_ROOT_X.has(jp.anim):   # CONFIRMED table 0x821dce30: x root motion on for every anim except 7, 8, 0x15, 0x21, 0x2c
		return
	position.x += rm   # walls: the base terrain step pushes him out afterwards (0x82243ea8), as in the exe

func _end(delay: float) -> void:
	_enter(S_IDLE)
	decide_t = delay

# Base terrain step of the exe (V 2026-10-26: "he shouldn't under any circumstances go through a solid object" is what this does in the original):
# vt+0x74 0x82241f10 caps the velocity step at 8 px per 1/60 s (480 px/s, the logged fall speed), 0x82299a80 registers the probes every Think and
# 0x82243ea8 pushes the object point out of the tiles and applies the airborne gravity (EnemyTerrain, docs/enemies/gergoth.md "Base collision").
# Probes (0x82299a80, CONFIRMED listing): when the pose has an anchor joint the lists are cleared and three feet are set at the anchor contact
# (ax - int(x), ay - 1 - int(y)) and +-16 px; while |vx| > 1e-5 and not turning, seven wall probes (20, 64) (16, 48) (8, 32) (42, 16) (42, 0)
# (42, -16) (36, -32) are added (up to 10; without an anchor nothing is cleared, so the last lists stay). The exe object point is the draw origin:
# Godot position (the ground contact) + JntPlayer.anchor_off.
const WALL_PROBES := [Vector2(20, 64), Vector2(16, 48), Vector2(8, 32), Vector2(42, 16), Vector2(42, 0), Vector2(42, -16), Vector2(36, -32)]
const LAND_PROBE_DY := 32.0   # 0x821bf808: the states' landing probe at object + joint 5 + (0, 32), a 2 px line (0x821d8f38), mode 3
var terrain := EnemyTerrain.new()
var _prev_pos := Vector2.INF
var _prev_off := 0.0
var _land_at := Vector2.ZERO

func reset_terrain() -> void:   # tests / debug teleports: forget the last-update point (+0x70) so a revert cannot jump back across the stage
	_prev_pos = Vector2.INF
	terrain.clear()
	terrain.in_air = false

func _obj_off() -> float:
	return jp.anchor_off.y if jp != null else 0.0

func _pose_anchor() -> int:
	if jp == null or jp.sk.is_empty() or jp.wx.is_empty():
		return -1
	var a := int(jp.sk.poses[jp.from_pose].anchor)
	return a if a >= 0 and a < jp.wx.size() else -1

var walk_vx := 0.0   # the walk / step-back code velocity +0x80 (probe side only, see _think)

func _probe_vx() -> float:
	return walk_vx if (state == S_WALK or state == S_BACK) else vel.x

func _register_probes() -> void:   # 0x82299a80
	var a := _pose_anchor()
	var obj := position + Vector2(0.0, _obj_off())
	if a >= 0:
		terrain.clear()
		var ax := int(position.x + jp.joint_pos(a).x)
		var ay := int(position.y)   # int(anchorY + joint y + origin y) = the ground contact
		var fx := float(ax - int(obj.x))
		var fy := float(ay) - 1.0 - float(int(obj.y))
		terrain.add_foot(Vector2(fx, fy))
		terrain.add_foot(Vector2(fx + 16.0, fy))
		terrain.add_foot(Vector2(fx - 16.0, fy))
	if state != S_TURN and (absf(vel.x) > EnemyTerrain.EPS or absf(_probe_vx()) > EnemyTerrain.EPS):
		for w in WALL_PROBES:
			terrain.add_wall(w)

# The states clear the lists where the exe does (+0x125 = 0, counts 0): state 2 from anim 0x21, state 12 in the leap-away air (case 3) and the stomp
# leap once it falls (case 9 -> 10), state 13 sub 0, state 17 in the air; the turn and death need nothing.
func _terrain_clear_due() -> bool:
	match state:
		S_JUMP: return sub == 2
		S_SLIDE: return sub == 1
		S_SHATTER: return sub == 1 or (sub == 4 and vel.y > 0.0)
		S_FALL: return sub == 0
	return false

func _terrain_step(dt: float) -> void:
	if _prev_pos == Vector2.INF:
		_prev_pos = position
		_prev_off = _obj_off()
	# anim 0x1e: the stomped fafniFloor's two quad colliders carry him (gimmick_fafni_floor.gd, 0x823b3540 state 3). Godot's terrain probes read tiles
	# only, so while a quad collider is under his feet the base collision is skipped (it would drop him through the cleared row); once the crack ray
	# (state 12 sub 6, anim 0x1f) has turned the floor into a cracked one the quads are gone and gravity takes him.
	var carried := _on_quads()
	if hit != null and jp != null and not jp.wx.is_empty() and not carried:
		if _terrain_clear_due():
			terrain.clear()
		_register_probes()
		if terrain.registered:
			var off := _obj_off()
			var obj := position + Vector2(0.0, off)
			terrain.pos = obj
			terrain.prev = _prev_pos + Vector2(0.0, _prev_off)
			terrain.vel = Vector2(_probe_vx(), vel.y) if (state == S_WALK or state == S_BACK) else vel
			terrain.resolve(hit, dt)
			position += terrain.pos - obj
			vel = Vector2(vel.x, terrain.vel.y) if (state == S_WALK or state == S_BACK) else terrain.vel   # walk: the mover's vel.x (walk push) is kept
	_prev_pos = position
	_prev_off = _obj_off()
	_was_air = terrain.in_air

# A stomped fafniFloor's quad collider under his feet (object x inside the quad, feet at its top .. 20 px below).
func _on_quads() -> bool:
	if state != S_SHATTER:
		return false
	for f in fafni_floors:
		if not is_instance_valid(f) or f.state != GimmickFafniFloor.STOMPED:
			continue
		for q in f.quads:
			var r: Rect2 = q.rect()   # the foot probe = the quad's top line (he sinks 16 px into the notch during anim 0x1e; G-Q1)
			if position.x >= r.position.x and position.x <= r.end.x:
				var ty: float = q.top_y(position.x)
				if position.y >= ty - 20.0 and position.y <= ty + 20.0:   # his feet start up to 16 px above the notch line: the sink is the anim 0x1e root motion (INFERRED)
					return true
	return false

# vt+0x74 0x82241f10, run by the base Update (0x82241300) before the Think: pos += v dt, a step longer than 8 px per 1/60 s cut to that length.
func _exe_move(dt: float) -> void:
	var l := vel.length()
	var cap := dt * 60.0 * EnemyTerrain.STEP_CAP
	if l * dt <= cap:
		position += vel * dt
	elif l > 0.0:
		position += vel / l * cap

# The states' landing probe (0x82292080 sub 2, 0x82295d68 cases 3 / 10, 0x82297470 sub 2): object + joint 5 + (0, 32) to 2 px below, mode 3;
# on a hit (and vy >= 0) the anim object's ground point is set to the hit point (Godot: position.y = hit y).
func _land_probe() -> bool:
	if hit == null or jp == null or jp.wx.is_empty():
		return _on_floor()
	var p := position + jp.joint_pos(5) + Vector2(0.0, LAND_PROBE_DY)
	var h: Vector2 = hit.ray_cast(p, p + Vector2(0.0, 2.0), 3, true)
	if h == Vector2.INF:
		return false
	_land_at = h
	return true

func _land() -> void:
	if _land_at != Vector2.ZERO:
		position.y = _land_at.y
	vel = Vector2.ZERO
	terrain.in_air = false
	terrain.air_t = 0.0

# Update order of the exe: Update (0x82241300: the mover vt+0x74) then Tick (0x822417e0: Think, probes 0x82299a80, base collision 0x82243ea8).
func _physics_process(dt: float) -> void:
	own_move = true
	var d := minf(dt, Player.DT_MAX)
	if not removed and not puppet and state != S_ASLEEP:
		_exe_move(d)
	super(dt)
	if removed and is_instance_valid(hbeam):
		hbeam.soul.boss_removed = true
		hbeam.follow = Callable()
		hbeam = null
	if not removed and state != S_ASLEEP:
		_terrain_step(d)

## Teardown destroys a still-held beam. A released beam finishes on its own.
func _exit_tree() -> void:
	if is_instance_valid(hbeam) and not hbeam.is_queued_for_deletion():
		hbeam.cancel()

func _think(dt: float) -> void:
	_root_motion()
	if rocks != null and jp != null and not jp.wx.is_empty():
		var m := position + jp.joint_pos(16)
		var ha := m + (jp.joint_pos(15) - jp.joint_pos(10)).normalized() * 16.0
		var hb := m + (jp.joint_pos(15) - jp.joint_pos(16)).normalized() * 16.0
		rocks.step(dt, m, ha, hb)
	if drips != null and jp != null and not jp.wx.is_empty():
		drips.step(dt, position, not removed and state != S_TURN and state != S_FALL and state != S_JUMP and state != S_DEATH)
	anim_t += dt * TICK
	timer += dt
	# Gravity and ground contact come from the base terrain step after the move (_terrain_step, 0x82243ea8); the jump states land by their own probe.
	var landed := vel.y >= 0.0 and _land_probe()
	match state:
		S_ASLEEP:
			_sleep_bubbles(dt)
			# V 2026-10-24: he must not wake (and the boss music must not start) mid level; he wakes when hit or when a player reaches his room
			if room_at.is_valid() and target != null and room_at.call(position) == room_at.call(target.position):
				_wake()
			elif armed:
				arm_t += dt
				if arm_t >= ARM_T:
					_wake()
		S_WAKE:
			if anim_finished():
				_enter(S_ROAR)
		S_ROAR:
			if not fx_done and jp.step >= ROAR_CRY_STEP:
				fx_done = true
				sounds.append(SE_CRYOUT)
				SePlayer.play(SE_CRYOUT)   # 0x82292660 through 0x82599468: no point, full level everywhere (the cry of his death has one)
			if anim_finished():
				_end(DECIDE_MOVE)
		S_WALK, S_BACK:
			var dir := facing if state == S_WALK else -facing
			vel.x = 0.0   # the walk speed is the anim's root motion (_root_motion)
			# 0x822913f0 / 0x822917a8: the code velocity is dir x 16 (0x821bdd38), 0 on the foot-plant poses (walk 2 / 6, step back 0x4c / 0x4f). It moves
			# nothing visible (MEASURED: the root motion alone), but |vx| > 0 registers the wall probes of 0x82299a80: kept for the probes only.
			var fp := jp.from_pose if jp != null else -1
			walk_vx = 0.0 if fp in [2, 6, 0x4c, 0x4f] else dir * 16.0
		S_TURN: _turn_step(dt)
		S_JUMP: _jump_step(landed)
		S_CHARGE: _charge_step(dt)
		S_LASER: _laser_step(dt)
		S_VACUUM: _vacuum_step(dt)
		S_LASH: _lash_step(dt)
		S_SLIDE: _slide_step(dt, landed)
		S_SHATTER: _shatter_step(landed)
		S_FALL: _fall_step(dt)
		S_DEATH:
			_death_step()
	_foot_events()
	_ai(dt)

# AI (0x82298e38, CONFIRMED from the listing 2026-11-13, docs/enemies/gergoth.md "AI"). Phase 0 counts +0xf3c8 (decide_t) down; in state 14 the
# state counts it too (DECIDE_MOVE = 1.0 / 2). Phase 3 watches only the walk and the step back: at the foot event (walk step 5, step-back wrap to
# step 0) a cut is due when the walk time +0xf3d0 > 2 s or x is outside the band on the faced side; the cut sets +0xf3d0 = 0 and +0xf3c8 = 0.1
# and changes no state: he walks on for the 0.1 s, then decides; the setter 0x82290b58 ignores a request for the current state (_set_state).
const WALK_TIME_CUT := 2.0         # 0x821d8f38: +0xf3d0 > 2 s
var cut_wait := false              # phase 0 after a walk cut (+0xf3c8 > 0 while walking): he walks on

func _set_state(s: int) -> void:   # 0x82290b58 offline: the same state again is ignored (no restart)
	if s == state:
		return
	_enter(s)

var _ai_h := GergothAI.new(self)   # GergothAI (gergoth_ai.gd): moved code, forwarders below
func _ai(dt: float) -> void:
	_ai_h._ai(dt)
func _decide() -> void:
	_ai_h._decide()
func _move() -> void:
	_ai_h._move()

# Chooser 0x82299608 (docs/enemies/gergoth.md "Chooser"): pure function of the inputs, so tests can call it.
# facing: +1 or -1 (the docs' facing 0 = -1). dy = target y minus own y. roll = rand(0,6) in 0..5.
static func choose_attack(same_room: bool, behind: bool, dy: float, after_break: bool, facing_: int, x: float, roll: int) -> Dictionary:
	if same_room:
		if behind:
			return {"state": S_JUMP, "angled": false}
		return {"state": CHOICE[roll], "angled": false}
	# Other room (CONFIRMED listing 0x822997c4..0x822998a0, 2026-11-13): the state 6 beam after the break when -80 < dy < 80 and
	# (facing 0 and x > 3280, or facing 1 and x < 3320), x = object + joint 5 x; Godot had this test inverted before.
	var beam_side := (facing_ == -1 and x > ARENA_X0) or (facing_ == 1 and x < ARENA_MID)
	if after_break and absf(dy) < 80.0 and beam_side:
		return {"state": S_CHARGE, "angled": false}
	var up := -80.0 if after_break else -32.0
	return {"state": S_LASER, "angled": dy < up}

var _states_h := GergothStates.new(self)   # GergothStates (gergoth_states.gd): moved code, forwarders below
func _jump(vx: float, vy: float) -> void:
	_states_h._jump(vx, vy)
func _aim_vx(ax: float, ay: float, cap: float) -> float:
	return _states_h._aim_vx(ax, ay, cap)
func _jump_step(landed: bool) -> void:
	_states_h._jump_step(landed)

var _laser_h := GergothLaser.new(self)   # GergothLaser (gergoth_laser.gd): moved code, forwarders below
func _charge_step(dt: float) -> void:
	_laser_h._charge_step(dt)
func _laser_step(dt: float) -> void:
	_laser_h._laser_step(dt)
func _mouth() -> Vector2:
	return _laser_h._mouth()
func _target_pt() -> Vector2:
	return _laser_h._target_pt()
func _make_hbeam() -> void:
	_laser_h._make_hbeam()

# Laser aim (0x82293218, CONFIRMED structure from the listing; no target involved): at the charge start the head axis d0 = unit(joint 15 - joint 10) is read
# and a far point F = mouth + d0 x 4096 is stored at +0xf408; at the shot +0x19c = unit(F - P) with P = object + joint 10 + 24 (joint 15 - joint 10) (the
# constants 0x821f8950 = 24, 0x821f91c0 = 4096). F lies on the axis of the charge pose and P near the head, so the beam follows the head pose of the anim
# (0x24 / 0x2f variants), not the player. Lanes decoded 2026-11-12 (fix list G-F1): F = object + joint 16 + 1 x d0 + 4096 x d0 = mouth + 4097 d0, the beam start
# = mouth + 48 d0, every term collinear with d0.
const LASER_FAR := 4097.0
const LASER_START_K := 48.0
var _laser_start := Vector2.ZERO
const LASER_P_K := 24.0
var _laser_far := Vector2.ZERO
func _head_axis() -> Vector2:
	return _laser_h._head_axis()

# Charge start (0x82293218 sub 1): the beam object gets +0x164 (2 when the facing flag is set, s = +1), +0x19c = the head axis d0, start +0x2c = charge point
# +0x1a8 = mouth + 48 d0, start 0x824e1558, +0x188 = 1, +0x189 = 1 (the thin harmless charge strip). docs/enemies/gergoth.md "Beam charge effect".
var _laser_beam: EnemyGergothBeam = null
func _charge_beam() -> void:
	_laser_h._charge_beam()
func _fire_beam() -> void:
	_laser_h._fire_beam()

func _vacuum_step(dt: float) -> void:
	_states_h._vacuum_step(dt)

var _vac := GergothVacuum.new(self)   # M10 P4: gergoth_vacuum.gd
func _vac_init() -> void:
	_vac._vac_init()
func _vac_step(dt: float) -> void:
	_vac._vac_step(dt)
func _vac_clear() -> void:
	_vac._vac_clear()
func _inhale(t: float) -> void:
	_vac._inhale(t)

var vac_p: Array = []
var vac_emit := false              # +0xf464

var _lash := GergothLash.new(self)   # M10 P4: gergoth_lash.gd
func _lash_step(_dt: float) -> void:
	_lash._lash_step(_dt)
func _spit() -> void:
	_lash._spit()
func _tongue_assets() -> Dictionary:
	return _lash._tongue_assets()



func _slide_step(dt: float, landed: bool) -> void:
	_states_h._slide_step(dt, landed)

# Aim of the jump back (state 17 sub 0 / 1, 0x82297470) and of the first shatter leap (state 12 sub 1 / 2, 0x82295d68), CONFIRMED from the listing:
# sub 0 takes the anchor contact (a, b) = (int(anchor joint x), int(ground y)) (0x823cf748), casts a ray from (a, b - 16) along the facing (dir (1, 0)) and
# against it (0x8224e890: 4096 px, mode 3, the integer point of the first solid cell on the 16 px sampling of the line walk; distance = |hit - origin|);
# the distance behind him (right for facing 0) must be >= 64, else he does not jump; aim A = (a + dist - 80, b - 16) for facing 0, (a - dist + 80, b - 16)
# for facing 1, stored at +0xf46c. At the launch frame (anim 5 frame 0x1f): d = A - object point; vx = sign(d.x) x |d| (the whole vector length, not |d.x|),
# vy = -288 (state 17) / -320 (state 12). Fits of both Xenia logs: aim x 3161 / 3154 / 3466 / 3468 are integers, = hit x +- 80.
var _aim := Vector2.ZERO
var _aim_ok := false
func _aim_back() -> void:
	_states_h._aim_back()
func _run_dust(dt: float) -> void:
	_states_h._run_dust(dt)
func _shatter_step(landed: bool) -> void:
	_states_h._shatter_step(landed)
func _stomp_floor() -> bool:
	return _states_h._stomp_floor()
func _crack_below() -> bool:
	return _states_h._crack_below()
func _fall_step(dt: float) -> void:
	_states_h._fall_step(dt)

func _wake() -> void:
	armed = false
	_clear_bubbles()
	_enter(S_WAKE)
	boss_fight_started.emit()   # BgmPlayer switches to the boss cue (main.gd watch)

# vt+0x54 (0x82290db0): the wake event arms a 30 s clock. Who calls it is not identified (GAP).
func arm() -> void:
	armed = true
	arm_t = 0.0

# Online copy (COOP.md "What a full enemy port must replicate" 4): the skeleton's play state comes from the base (net_skeleton); the part state
# that is not in it is the OPD turn part, the leggings and their armour pools.
func net_extra() -> Array:
	return [turn_vis, leg_a_broken, leg_b_broken, armour_a, armour_b]

func net_apply_extra(a: Array) -> void:
	if a.size() < 5 or jp == null:
		return
	turn_vis = bool(a[0])
	var was := leg_a_broken
	leg_a_broken = bool(a[1])
	leg_b_broken = bool(a[2])
	if leg_a_broken and not was:   # the leggings come off here too (override frames, debris, cue)
		_leggings_off()
	elif not leg_a_broken and was:
		_init_legs()
	armour_a = float(a[3])
	armour_b = float(a[4])
	_place_sprite()

func _on_hit_alive() -> void:   # vt+0x84: a hit wakes him at once
	if state == S_ASLEEP:
		_wake()

# Beam / spit objects he spawned (the exe keeps the beam in +0xf420 and frees it with the enemy; the spit is a free object, INFERRED to vanish too).
var _shots: Array = []
var death_n := 0   # +0xf474: updates of state 11

var _death_h := GergothDeath.new(self)   # GergothDeath (gergoth_death.gd): moved code, forwarders below
func _on_death() -> void:
	_death_h._on_death()
func _on_death_now() -> void:
	_death_h._on_death_now()
func _death_step() -> void:
	_death_h._death_step()

var _legs_h := GergothLegs.new(self)   # GergothLegs (gergoth_legs.gd): moved code, forwarders below
func _leggings_off() -> void:
	_legs_h._leggings_off()
func _init_legs() -> void:
	_legs_h._init_legs()
func _break_legs() -> void:
	_legs_h._break_legs()
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if not removed and hp > 0.0:
		mark_hit()
	return _legs_h.receive_hit(power, flags, dragon_helm, berserker)

# Boxes (vt+0x9c 0x82298250 -> attachment points 0x823cf090, docs/enemies/gergoth.md "Attack boxes"). One box per
# j_fafni.jnt2 pts8 record; every record has flags 3 = 0x40000009 (body + attack), so each box is hurt and contact
# with the same power, ATK x 1.0. Gone when dead.
func boxes() -> Array:
	if state == S_DEATH or jp == null or jp.wx.is_empty():
		return []
	if turn_vis:
		return _turn_boxes()
	var out: Array = []
	for r in jp.sk.points8:
		out.append(_pts_box(r))
	return out

func hurt_boxes() -> Array:   # every box takes hits (flags bit 3 set on all)
	return boxes()

func contact_boxes() -> Array:   # every box touches (flags bit 0 set on all)
	return boxes()

# Boxes of the OPD turn part (0x82298250, decoded from the VMX listing 2026-11-03 with tools/ghidra/vmx128.mjs; the pts8 loop runs only while the skeleton
# is visible): with the part at (X, Y) = its position: part frames 0x11..0x16 give one box (X - 48, Y - 104) .. (X + 48, Y) (`0x821f89e0` = 48, `0x821f9440` = 104);
# every other frame gives two boxes (X - 64, Y - 112) .. (X, Y) and (X, Y - 112) .. (X + 64, Y) (`0x821f8af0` = 64, `0x821f9320` = 112). All flags 0x40000009.
# The part position (0x82299a80, every update): object + (32 s, anchor contact y - object y) (`0x821f8d20` = -32 for facing 0, `0x821f8ec0` = 32 for facing 1;
# the anchor contact from 0x823cf748); the facing-1 branch's first box is (X, Y - 112) .. (X + 64, Y) = the mirror of facing 0 (listing 0x82298a90..).
const TURN_FRAMES := {"a000": [17, 18, 19, 20, 21, 22, 23, 24, 25], "a002": [50, 51, 52, 53, 54, 55, 56, 57, 58]}
const TURN_PART_X := 32.0   # 0x821f8d20 / 0x821f8ec0
func _turn_origin() -> Vector2:
	return position + Vector2(TURN_PART_X * facing, 0.0)

func _turn_boxes() -> Array:
	var o := _turn_origin()
	var k := clampi(spr.frame, 0, 8)
	var fr: int = TURN_FRAMES.get(String(spr.animation), TURN_FRAMES["a000"])[k]
	if fr >= 0x11 and fr <= 0x16:
		return [Rect2(o + Vector2(-48.0, -104.0), Vector2(96.0, 104.0))]
	return [Rect2(o + Vector2(-64.0, -112.0), Vector2(64.0, 112.0)), Rect2(o + Vector2(0.0, -112.0), Vector2(64.0, 112.0))]

# One pts8 record (8 bytes, big-endian as read by 0x823cf090): u16 angle offset, byte 2 distance from the joint,
# byte 3 width, byte 4 height (a plain height), byte 5 joint, byte 6 flags.
# CONFIRMED (0x823cf090, 2026-11-13): centre = joint + (sx cos th, sy sin th) x dist, th = joint world angle (facing negates it) + pts angle,
# half extents (width >> 1, height >> 1) x object scale (1); sx = -1 when the facing mirror XOR the joint's flags bit 3, sy = -1 for its
# flags bit 4 (jnt2 joint table byte 2 = skeleton.json flipX / flipY; none set on fafni's box joints). Not pts8 byte 4 (the old reading).
func _pts_box(r: Array) -> Rect2:
	return jp.attachment_box(r, position)

func _reset() -> void:
	_init_legs()
	spits_n = 0
	broken = false
	broken_under = false
	armed = false
	arm_t = 0.0
	ai_last = 0
	decide_t = 0.0
	fall_v = 0.0
	air_t = 0.0
	_was_air = false
	sounds.clear()
	vel = Vector2.ZERO
	_snap_floor()
	_enter(S_ASLEEP)

# EnemyAimPoint (AIM-4): the exe position P (part +0x108[0] frame 0 has no box): the object point = position + anchor offset.
func aim_point() -> Vector2:
	return position + Vector2(0.0, _obj_off())

# Boss Target label (update 0x8228fe90, listing 0x82290270..0x822902cc): every update once the skeleton is loaded, TargetUIOffset +0x8c =
# joint 10's record (x, y) - (0, 32) (0x821bf808); before that the base (0, 0). The point = the exe object P (aim_point) + that offset.
func target_ui_point() -> Vector2:
	if jp != null and jp.wx.size() > 10:
		target_ui_offset = Vector2(-jp.wx[10] if jp.flip else jp.wx[10], jp.wy[10] - 32.0)
	return aim_point() + target_ui_offset
