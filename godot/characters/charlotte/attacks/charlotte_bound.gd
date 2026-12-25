## Charlotte's RB personal skill, Bound Spells (CHARLOTTE.md 1): hold RB and she stands in the learning pose; an enemy spell that reaches her meanwhile is
## absorbed (no damage) and the spell is learned. States 0x25 stand (anim 0x102 -> OPD 50 "learning stand"), 0x26 crouch (0x103 -> 51 "learning down"),
## 0x27 air (0x104 -> 52 "learning jump"). Start: RB pressed, MP >= obj+0x2fc, which is paid (Function_831CB8E0); then while RB stays down the MP drains by
## cost x dt x 0.5 per frame (Function_831C1FE8) and the state ends when RB is released or the MP runs out. Like the Guard it roots the input and picks the pose.
class_name CharlotteBound extends CharacterSkill

const DRAIN_FACTOR := 0.5            # DAT_831b2350
const ANIM_STAND := 0x102
const ANIM_CROUCH := 0x103
const ANIM_AIR := 0x104
## Enemy shot script file -> the learning spell it carries (the chapter 1 sources of the guide, FACTS.md): Bone Pillar fireball -> Fireball, Spittle Bone spray -> Raging
## Fire, Merman spit -> Splash Needle, Skeleton bone -> Summon Skeleton. Ids from the shot classes' writers (bound-spells.md).
const SHOT_SPELLS := {
	"enemy_fireball.gd": 1869,
	"enemy_spray.gd": 1865,
	"enemy_merman_shot.gd": 1870,
	"enemy_bone.gd": 1864,
	# BS-C2 (bound-spells.md "Learning id writers", read 2026-11-21 pass 2): the other enemy shots; the Witch heal zone (1863), the Nova Skeleton's Nitesco beam (1867)
	# and the Dracula Hellfire fireballs (1879) carry a `learn_spell` meta instead (shared classes), see tag().
	"malachi_shot.gd": 1861,
	"enemy_gunman_bullet.gd": 1862,
	"enemy_bubble.gd": 1866,
	"enemy_ice_needle.gd": 1868,
	"enemy_demonseed.gd": 1871,
	"enemy_flame_shot.gd": 1872,
	"sea_demon_fang.gd": 1873,
	"thunder_demon_bolt.gd": 1874,
	"enemy_featherblade.gd": 1875,
	"enemy_mold_spore.gd": 1876,
	"death_scythe.gd": 1877,
	"asyu_triangle.gd": 1878,
	"dracula_dark_inferno.gd": 1880,
	"enemy_energy_flow.gd": 1881,
	"enemy_ghost_chaser.gd": 1882,
}

var cost := 10.0                      # obj+0x2fc, written once through vt+0x22c: CONFIRMED: host init 0x82445d78 stores 0x823ca298(0xf, 1) = personalskillset row 1 o08 = 10
var active := false
var in_air := false
var crouched := false
var save: SaveData = null
var absorbed: Array = []              # BS-P1: successful absorbs (tests)
var learned: Array = []               # spell ids absorbed this stage (tests, HUD)
var drained := 0.0                    # MP drained since the last start (tests)
var roll_word := -1                   # tests: the random word of the learning roll (-1 = random)
var script_press := false
var script_held := false
var field: CharlotteBoundField = null   # BS-F2: the field look (one per state run, frees itself after its fade)
var letters: Array = []                 # BS-E1: the absorb letters of the last absorb (tests)

func setup_bound(p: Player, d: CharacterDef, s: SaveData) -> void:
	player = p
	cost = d.personal_skill_cost
	save = s
	p.skill = self

func busy() -> bool:
	return active

func rooted() -> bool:
	return active

func pose() -> String:
	if not active:
		return ""
	var aid := ANIM_AIR if in_air else (ANIM_CROUCH if crouched else ANIM_STAND)
	return "a%03d" % player.def.opd_of(aid)

## Spell the shot would teach, 0 = none. A scripted `spell` meta wins (tests, later enemies).
static func spell_of(shot: Node) -> int:
	if shot.has_meta("learn_spell"):
		return int(shot.get_meta("learn_spell"))
	var sc: Script = shot.get_script()
	return int(SHOT_SPELLS.get(sc.resource_path.get_file(), 0)) if sc != null else 0

## Absorb field (host Bound Spells object 0x82466ae8 -> 0x82467420 -> player +0x998, registered every frame by 0x8244b5c8 as a guard-type box,
## flags 0x80000010): centre = host point (0x82448730, Godot target_point) + posture offset (DLL vt+0x28c: 1 -> (10 dir, -4), 2 / 3 -> (10 dir, -16),
## else (16 dir, -12); 0x82103b00, 0x821bde38, 0x821cb36c, 0x821bdd38, 0x821c2634) + (8 dir, 0) (0x821f8980 / 0x821f8e40); half size = half the current
## frame of the field effect p_tpfb (0x823d7260 literal frame 0 = 24 x 56, CONFIRMED 2026-11-19, BS-F1; the older 128 x 128 p_rbc08 reading was wrong).
const FIELD_HALF := Vector2(12.0, 28.0)
const RECENT_MAX := 32               # player +0xa94 list: 32 caster handles, the newest first, the oldest dropped
const SE_LEARN := 0x182              # 0x82453918(p, 0x182) after a spell is learned
const SE_FAIL := 0x17f               # 0x82453918(p, 0x17f) when the item cap check 0x823ca1e8 refuses it
var recent: Array = []               # caster instance ids already absorbed from (+0xa98)
var absorb_cool := {}                # TR-1: side class word -> seconds left (+0xaa4); cleared on revive / respawn (0x8244e5a8)

## P = host point + posture offset (the oval centre; letters fly to it, the look draws there).
func oval_centre() -> Vector2:
	var d := -1.0 if player.facing < 0 else 1.0
	var c: Vector2 = player.target_point() if player.has_method("target_point") else player.position + Vector2(0.0, -20.5)
	var off := Vector2(10.0, -16.0) if in_air else (Vector2(10.0, -4.0) if crouched else Vector2(16.0, -12.0))
	return c + Vector2(off.x * d, off.y)

func field_rect() -> Rect2:   # the box: 8 px ahead of the oval, exists only while the state runs (phases 1 / 2)
	var d := -1.0 if player.facing < 0 else 1.0
	var c := oval_centre() + Vector2(8.0 * d, 0.0)
	return Rect2(c - FIELD_HALF, FIELD_HALF * 2.0)

## BS-C2: the spawning enemy marks its shot: `caster` (the exe's owner handle +0xa4) and, for a shared class, the learning id (`learn_spell`, +0x118).
static func tag(shot: Object, caster: Object, id := 0) -> void:
	shot.set_meta("caster", caster)
	if id > 0:
		shot.set_meta("learn_spell", id)

## The caster the exe keys the once-per-enemy rule on (shot +0xa4 = owner handle): meta / property "caster", else the shot itself.
static func caster_of(shot: Node) -> Object:
	if shot.has_meta("caster"):
		return shot.get_meta("caster")
	var c = shot.get("caster")
	return c if c is Object else shot

## TR-1: Charlotte's own absorb cooldown, per side class of the absorbed region's flags (exe list +0xaa4, only for ability bit 0x10).
static func side_class(fl: int) -> int:
	if fl & 1:
		return 0x80000000
	if fl & 2:
		return 0x40000000
	if fl & 4:
		return 0x20000000
	return 0

func _cooling(fl: int) -> bool:
	for bit in [1, 2, 4]:
		if fl & bit and absorb_cool.has(side_class(bit)):
			return true
	return false

## 0x8244742c: every host update, also while the state does not run and while she is invincible.
func tick_absorb_cool(dt: float) -> void:
	for k in absorb_cool.keys():
		absorb_cool[k] -= dt
		if absorb_cool[k] <= 0.0:
			absorb_cool.erase(k)

func _physics_process(dt: float) -> void:
	tick_absorb_cool(minf(dt, Player.DT_MAX))

## PlayerDamage asks before an enemy shot hurts: a spell shot that touches the field while the state runs is eaten (it met a guard box) and, the first
## time for its caster, perhaps learned. Exe 0x8244b838 (player hit callback 0x8244b258 for a guard-type own box): not in Survival (+0xfb8 = 2); DLL vt+0x424(0x10)
## (the Bound Spells ability); the attacker flags & 0x18; its +0x118 is a learning id (kind 8 by 0x821d487c); 0x82452cd0; its owner handle not in the
## recent list -> learning roll 0x823ca1e8 (LearnRoll): failed -> cue 0x17f only; else +1 copy (0x82459050), name popup, effect, owner pushed on the list, cue 0x182.
## 0x82452cd0 = her own per-side absorb cooldown (TR-1, below). INFERRED: non-spell shots on the field (they still hurt here).
func absorbs(shot: Node) -> bool:
	if not active or StageSession.survival():   # 0x8244b838: no absorb in Survival, the shot hits as usual
		return false
	var id := spell_of(shot)
	if id < 1861 or id > 1883:
		return false
	if not _touches(shot):
		return false
	var rt := float(shot.get("player_rehit")) if "player_rehit" in shot else 0.0
	var fl := int(shot.get("flags")) if "flags" in shot else 1   # a shot with no flags is an enemy attack region that hurts players (bit 1)
	if _cooling(fl):   # TR-1 gate 0x82452cd0 on her own list +0xaa4: not absorbed, the shot hits as usual
		return false
	shot.set("harmful", false)
	shot.set("dead", true)
	if shot.has_method("queue_free"):
		shot.queue_free()
	var key := caster_of(shot).get_instance_id()
	if key in recent:   # eaten without any reaction, no cooldown either
		return true
	absorb_cool[side_class(fl)] = rt   # TR-1 (0x8244b998 -> 0x8224aea0): the re-hit time as is, no clamp
	if is_instance_valid(field):
		field.absorb_pulse()   # +0x30 = 1 -> pulse 0.3 s, whatever the roll gives
	var lck: float = (float(player.lck) if "lck" in player else 0.0) + (float(player.lck_bonus) if "lck_bonus" in player else 0.0)
	if not LearnRoll.succeeds(id, roll_word if roll_word >= 0 else randi(), lck):   # RS-7 0x823ca1e8: 0.5 .. 15 % by the spell's rarity + 0.1 % per LCK
		Player.attack_se(self, SE_FAIL, player.position)   # the caster stays off the recent list: its next shot rolls again
		return true
	learn(id)
	absorbed.append(id)
	SePlayer.voice(0x49 if randi() % 100 < 50 else 0x4a, player.position, player)   # BS-V1: VX_CHA_ETC4 / ETC5, 50 / 50 (DLL vt+0x464 0x831c15f8); none on a failed roll
	PhraseBubble.show_item(player, id)  # BS-P1: the item name in the HUD message line
	letters = CharlotteBoundField.spawn_letters(player, self, _contact(shot))   # BS-E1 absorb effect 0x824671b8 (contact point 0x823c70a8, BS-E2)
	recent.push_front(key)
	if recent.size() > RECENT_MAX:
		recent.pop_back()
	Player.attack_se(self, SE_LEARN, player.position)
	return true

## 0x823c70a8 (BS-E2, read 2026-11-21): contact = c1 + (c2 - c1) x s1 / (s1 + s2), c = box centre, s = half diagonal of each region (symmetric in the pair).
func _contact(shot: Node) -> Vector2:
	var f := field_rect()
	var sc: Vector2 = (shot as Node2D).global_position if shot is Node2D else f.get_center()
	var s2 := 0.0
	if shot.has_method("hit_rects"):
		var rs: Array = shot.hit_rects()
		if not rs.is_empty():
			sc = (rs[0] as Rect2).get_center()
			s2 = (rs[0] as Rect2).size.length() * 0.5
	return contact_point(f.get_center(), f.size.length() * 0.5, sc, s2)

static func contact_point(c1: Vector2, s1: float, c2: Vector2, s2: float) -> Vector2:
	if s1 + s2 <= 0.0:
		return c1
	return c1 + (c2 - c1) * (s1 / (s1 + s2))

func _touches(shot: Node) -> bool:
	var f := field_rect()
	if shot.has_method("hit_rects"):
		return HitCheck.any(shot.hit_rects(), f)
	return shot is Node2D and f.has_point((shot as Node2D).position)

## One more copy of the spell (SaveData.acquire, cap 9 by item kind); the first copy teaches it.
func learn(id: int) -> void:
	learned.append(id)
	if save != null:
		save.acquire(id, 1)
	if Pickup.on_collect.is_valid():   # 0x8244b838 -> 0x82459050: Item Score +100
		Pickup.on_collect.call(id, player)

func _pressed() -> bool:
	if player.use_script:
		var p := script_press
		script_press = false
		return p
	return InputMap.has_action("guardian") and GameInput.just("guardian")

func _held() -> bool:
	if player.use_script:
		return script_held
	return InputMap.has_action("guardian") and GameInput.held("guardian")

## Function_831CB8E0: not hurt, not dead, no swing or cast running, MP for the start.
func can_start() -> bool:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock or p._swinging() or p.slide_t >= 0.0 or p.air == Player.Air.KICK:
		return false
	if p.has_method("_casting") and p._casting():
		return false
	return p.mp_available() >= cost

func _skill_update(dt: float) -> bool:
	var pressed := _pressed()
	if not active:
		if pressed and can_start():
			_enter()
		return false
	var drain := cost * dt * DRAIN_FACTOR
	if not _held() or player.dead or player.hurt_t > 0.0 or player.knock or player.mp_available() < drain:
		active = false   # release (or no MP) -> idle / crouch idle on the floor, fall in the air
		return false
	player.spend_mp(drain)
	drained += drain
	if player.on_ground:
		in_air = false
	elif not in_air:
		in_air = true
		_stop_air()
	_stop()
	return false

func _enter() -> void:
	player.spend_mp(cost)
	drained = 0.0
	active = true
	in_air = not player.on_ground
	crouched = player.on_ground and player.crouching
	player.dash_t = -1.0
	player.slide_t = -1.0
	field = CharlotteBoundField.spawn(self, player)   # BS-F2
	if in_air:
		_stop_air()
	_stop()

func _stop_air() -> void:   # the rise ends (vy kept only when it is >= 0), the air state is the plain fall
	player.vel.y = maxf(player.vel.y, 0.0)
	player.gravity = Player.GRAVITY
	player._air(Player.Air.FALL)

func _stop() -> void:   # no horizontal motion, no landing lock
	player.air_mvx = 0.0
	player.air_ax = 0.0
	player.land = 0
	player.land_vx = 0.0
	if player.on_ground:
		player.vel = Vector2.ZERO
