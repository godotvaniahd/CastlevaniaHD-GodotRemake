## Simon's weapon skill (SIMON.md 3): the command down, down-forward, forward + X (or Y) with the DLC Vampire Killer in hand starts state 0x25
## (weaponskillset_dlc15 row 25, 5 MP). It plays the lash pose 0xbb (21 ticks) on the spot and, 0.1835 s after the Enter, pushes the Vampire
## Killer shot (SimonFireball, kind 9, with the whip level). Hurt ends it; no floor -> fall. Runs on the shared Belmont matcher and buffer
## (BelmontArts / BelmontCommands): matcher kind 9 = no owned-item check in the DLL, the host checks the hand weapon's skill column (o2a) instead.
class_name SimonSkill extends BelmontArts

const X := BelmontCommands.X
const Y := BelmontCommands.Y
const F := BelmontCommands.FWD
const D := BelmontCommands.DOWN
## Weapon skill row (weaponskillset_dlc15, local index 25) and its numbers (o22 MP, o1c ATK %, o26 re-hit frames).
const SKILL := 25
const SKILL_COST := 5.0
const SKILL_ATK := 100.0
const SKILL_REHIT := 1
const SKILL_ELEMENT := 72   ## o0c: element bits (weapon flag table)
const SKILL_KNOCK := -200   ## o08: knock-back class
## The shot is pushed this long after the Enter (UNK_835d0ccc = 11 frames at 59.94).
const FIRE_TIME := 0.183517
## Re-hit key of the shot in CharacterSpells.
const SHOT_KEY := 9

## The whip (whip level, weapon ATK) and the subweapon thrower whose shot list the fireball joins.
var whip: SimonAttack = null
var throws: CharacterSpells = null
var fired := false
var fireball: SimonFireball = null

static func rows() -> Array:
	return [
		# Weapon skill (command newest first: X or Y, forward, down-forward, down): state 0x25, anim 0xbb, rooted on the ground.
		{"art": SKILL, "state": 0x25, "command": [X | Y, F, D | F, D], "cost": SKILL_COST, "kind": "weapon_skill", "anim": 0xbb, "se": -1,
			"invuln": [0.0, 0.0], "item": false},
	]

func setup_skill(p: Player, s: SaveData, w: SimonAttack, t: CharacterSpells) -> void:
	whip = w
	throws = t
	setup_arts(p, rows(), s, null)

## The host resolver (0x82451cb0): the X hand's weapon row has a weapon skill (o2a = 26 -> skill 25) and the DLL accepts that id (vt+0x17c).
func owned(_row: Dictionary) -> bool:
	if whip == null:
		return false
	var d: ItemDef = whip.hand_defs[0] if whip.hand_defs[0] != null else ItemDef.of(whip.start_whip)
	return d != null and d.weapon_art_row() == SKILL

func cost_of(_row: Dictionary) -> float:
	return SKILL_COST

func rooted() -> bool:
	return running >= 0

func _enter(k: int) -> void:
	fired = false
	super._enter(k)

func _run(dt: float) -> bool:
	var p := player
	t += dt
	if not fired and t >= FIRE_TIME:
		fired = true
		_fire()
	if not p.on_ground or t >= anim_s:
		_finish()   # anim end -> idle; no floor -> fall (0x835bc8b0)
		return true
	p.vel = Vector2.ZERO
	p._place_sprite()
	return true

## Weapon skill damage: int(o1c x max(ATK X hand, ATK Y hand) x 0.01) (the art power rule of JONATHAN.md 5, INFERRED for kind 9).
func skill_power() -> float:
	var atk := player.attack if player != null else null
	if atk == null:
		return 0.0
	return float(int(SKILL_ATK * maxf(atk.hand_power(0), atk.hand_power(1)) * 0.01))

## Hit flags of the shot: element bits of o0c, knock-back class from o08 (as art_flags, without the body-attack bit; INFERRED for kind 9).
static func skill_flags() -> int:
	var f := 0
	for i in ItemDef.WEAPON_FLAG_TABLE.size():
		if SKILL_ELEMENT & (1 << i):
			f |= int(ItemDef.WEAPON_FLAG_TABLE[i])
	if SKILL_KNOCK != 0:
		f |= FLAG_KNOCK
	return f

func _fire() -> void:
	var f := SimonFireball.new()
	var at: Vector2 = throws.cast_origin() if throws != null else player.position
	f.setup_fireball(player.facing, skill_power(), at, whip.whip_level if whip != null else 0)
	f.thrower = player
	f.set_meta("hit_flags", skill_flags())
	f.set_meta("knock_speed", absf(float(SKILL_KNOCK)))   # 0x82533418: |o08| -> the shot's +0x18
	fireball = f
	if throws != null and throws.world != null:
		throws._add_shot(f, SHOT_KEY, SKILL_REHIT * TargetRehit.FRAME_S)
