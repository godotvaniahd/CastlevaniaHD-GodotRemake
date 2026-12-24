## The Belmont whip lash (X): the shared host swing (CharacterAttack) with a Belmont DLL's data: the lash body anims per stance, the horizontal /
## diagonal stroke pick, the whip sprite and its ATK growth with the subweapon levels (JONATHAN.md 2, RICHTER.md 2). Shared by Jonathan and the later
## Belmonts; the per-character anim ids, offsets and the stroke rule are fields that the character's subclass sets (JonathanAttack, RichterAttack).
class_name BelmontWhip extends CharacterAttack

## Item type of a whip.
## Level cap per skill id.
const MAX_LEVEL := 9

## Global item id of the start weapon (Vampire Killer, weaponset row 123).
var start_whip := 174
## Body anims (DLL ids) of the lash: stand, crouch, air rising, air falling.
var stand_anim := 0xbb
var crouch_anim := 0xbc
var air_rise_anim := 0xbd
var air_fall_anim := 0xc1
## Recovery anims after a lash that ran out (DLL ids, -1 = the character has none): stand, crouch.
var stand_recovery := 0xbf
var crouch_recovery := 0xc0
## Weapon sprite y offset of the crouch lash, px from the feet.
var crouch_offset_y := 16.0
## The DLL's stroke pick (vt+0x414) can return the diagonal anim 1 (jump + down); false = always anim 0.
var diagonal := true
## The whip OPD is a canvas-origin set (frame pivot, OpdLoader use_pivot) drawn with its pivot at the feet.
var weapon_pivot := false
## Air lash anim pick (W1): true = air_fall_anim only with down held (Jonathan 0x83131cd0); false = also when falling (Richter / Julius keep their rule).
var jonathan_air_pick := false

## The character (anim map, weapon list, stats).
var def: CharacterDef
## Save whose use counters give the subweapon levels (SaveData.subweapon_level).
var save: SaveData = null
## Weapon anim of the running lash: 0 horizontal, 1 diagonal down.
var stroke := 0
var _skill_ids: Array = []
var _skill_ids_read := false

## The held whip (BelmontHeldWhip) that takes over when X is still down at the end of a lash; null in tests without it.
var held_whip: BelmontHeldWhip = null
## X stayed down since the lash started (obj+0x348, cleared by the lash updates when X is released).
var x_kept := false

## Attaches the swing: the start whip in hand 1.
func setup_whip_attack(p: Node2D, st: StageObjects, d: CharacterDef, s: SaveData) -> void:
	def = d
	save = s
	setup(p, "", {}, d.str_stat, [])
	stage = st
	set_default_weapon()

func _load_default() -> void:   # hand 1 empty -> the start whip
	var d := ItemDef.of(start_whip)
	if d == null:
		return
	hand_defs[0] = d
	_load_hand(0)

func set_default_weapon() -> void:
	cancel()
	hand_defs[0] = ItemDef.of(start_whip)
	_load_hand(0)

# Weapon OPD of the character: the first byte of the weaponset list at rec+0x4c + 4 x char id that is not 0xff. The set is baked under players/ (Jonathan's
# wp75) or fx/weapon/wp/ (the other base weapon sets, e.g. Richter's wp74).
func _weapon_dir(d: ItemDef) -> String:
	var at := 0x4c + 4 * (def.weapon_char_id if def != null else 3)
	var v: int = (int(d.row.get("o%02x" % at, -1)) & 0xffff) << 16 | (int(d.row.get("o%02x" % (at + 2), -1)) & 0xffff)
	for i in 4:
		var b := (v >> (8 * i)) & 0xff
		if b != 0xff:
			for dir in ["res://assets/players/wp%02x" % b, "res://assets/fx/weapon/wp/wp%02x" % b]:
				if FileAccess.file_exists(dir + "/object.json"):
					return dir
			return "res://assets/players/wp%02x" % b
	return ""

func _load_sprite(dir: String) -> void:
	if not weapon_pivot or dir == "":
		super._load_sprite(dir)
		return
	weapon_dir = dir   # canvas-origin weapon set: frame offsets relative to the pivot, which sits at the feet
	sf = OpdLoader.load_object(dir, true, Vector2.ZERO)
	anim = sf.get_animation_names()[0]
	spr.sprite_frames = sf
	spr.material = OpdLoader.make_material(dir)

func replay_pivot() -> Variant:   # _load_sprite above: a canvas-origin whip set with its pivot at the feet
	return Vector2.ZERO if weapon_pivot and weapon_dir != "" else null

func _resolve_body() -> void:   # stance defaults; _on_swing_start picks the real air anim
	for i in 3:
		body_ids[i] = _opd([stand_anim, crouch_anim, air_rise_anim][i])
	recovery_ids = [_opd(stand_recovery), _opd(crouch_recovery)]

func _opd(aid: int) -> int:
	return maxi(def.opd_of(aid), 0) if def != null and aid >= 0 else 0

## Stroke of the weapon anim (vt+0x414): Jonathan's condition is posture 2 or 3 (in the air) with down held, which plays the diagonal anim 1; every ground
## lash is horizontal anim 0. A character whose DLL returns 0 (`diagonal` false) always lashes horizontally.
func stroke_for(a: Vector2) -> int:
	return 1 if diagonal and is_whip() and air and a.y > 0.0 else 0

## Weapon sprite and box y offset: crouch_offset_y in the crouch lash.
func weapon_offset_y() -> float:
	return crouch_offset_y if crouch and not air else 0.0

func _on_swing_start() -> void:
	x_kept = true
	var diag := stroke_for(aim()) == 1
	var fall_pose := diag if jonathan_air_pick else (falling() or diag)   # W1: dllJonathan 0x83131cd0 picks 0xc1 only with down held (obj+0x274 > 0), whatever vy
	body_ids[2] = _opd(air_fall_anim if fall_pose else air_rise_anim)   # the diagonal stroke goes with the falling pose: its hand is where the whip starts (rising pose: chain 12 px off the hand, V 2026-10-30; INFERRED pairing)
	body_ticks = _measure_body()
	if sf != null:
		stroke = stroke_for(aim())
		var names := sf.get_animation_names()
		anim = names[stroke] if stroke < names.size() else names[0]
		_show()

func body_names() -> Array:   # every lash and recovery anim: they play once
	var out := []
	for i in [stand_anim, crouch_anim, air_rise_anim, air_fall_anim, stand_recovery, crouch_recovery]:
		if i >= 0 and def != null and def.opd_of(i) >= 0:
			out.append("a%03d" % _opd(i))
	return out

## Global item ids of the character's skill list (the base record's id list): player_default.def for the base characters, the DLC
## player_<name>.def (dlc_characters.json) for the DLC ones.
func skill_ids() -> Array:
	if not _skill_ids_read and def != null:
		_skill_ids_read = true
		var dir := ItemCatalog.json_dir if ItemCatalog.json_dir != "" else ItemCatalog.default_json_dir()
		var data = _json(dir, "player_default.json")
		if data != null:
			for c in data.chars:
				if str(c.name) == def.key:
					_skill_ids = c.ids.duplicate()
		if _skill_ids.is_empty():
			var dlc = _json(dir, "dlc_characters.json")
			if dlc != null:
				for c in dlc.characters:
					var dd = c.get("defData", null)
					if dd != null and str(dd.get("name", "")) == def.key:
						for e in dd.get("skillIds", []):
							_skill_ids.append(int(e.id))
	return _skill_ids

# A decoded table from the json folder, else from the repo's assets/json (the packaged copy holds only the tables the game reads at run time).
static func _json(dir: String, file: String):
	for d in [dir, ProjectSettings.globalize_path("res://").path_join("../assets/json")]:
		var path: String = d.path_join(file)
		if FileAccess.file_exists(path):
			return JSON.parse_string(FileAccess.get_file_as_string(path))
	return null

## Sum of the skill levels (use-counter levels, 0 while not owned) over 9 x count (0..1): the weapon ATK mastery.
func mastery() -> float:
	var ids := skill_ids()
	if ids.is_empty() or save == null:
		return 0.0
	var sum := 0
	for id in ids:
		sum += mini(save.subweapon_level(def.char_id, int(id)), MAX_LEVEL)
	return float(sum) / (ids.size() * MAX_LEVEL)

## Weapon ATK = min + (max - min) x mastery, then the player ATK formula (COMBAT.md).
func power() -> float:
	return _atk(atk_min, atk_max)

func hand_power(k: int) -> float:
	var d: ItemDef = hand_defs[k]
	if d == null:
		return 0.0 if k == 1 else power()
	return _atk(float(d.row.get("o1c", 0)), float(d.row.get("o1e", 0)))

func _atk(lo: float, hi: float) -> float:
	return weapon_power(lo + (hi - lo) * mastery())

func _physics_process(dt: float) -> void:
	if attacking and held_whip != null and not held_whip.x_held():
		x_kept = false
	super._physics_process(dt)

## A lash that ran out with X held becomes the held whip; cuts (hurt, landing) do not.
func _end(ran_out := false) -> void:
	super._end(ran_out)
	if ran_out and x_kept and held_whip != null and held_whip.x_held():
		held_whip.begin()
	x_kept = false
