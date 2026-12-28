## Shanoa's weapon swing (X = hand 1, Y = hand 2): the shared host swing (CharacterAttack) with dllShanoa's data (SHANOA.md 2): the body anims by weapon group,
## hand and stance (states 0x17 / 0x18 / 0x19 Enters 0x83251680 / 0x832518d8 / 0x83251ba0), the weapon sprite offset the Enters write, and the weapon ATK that
## grows with the four glyph levels (weapon skill kind 2, COMBAT.md). Confodere (weaponset row 15) is the rapier `rap0b`.
class_name ShanoaAttack extends CharacterAttack

const CONFODERE_ID := 66              # global item id of weaponset row 15 (START_EQUIPMENT hands 0 and 1)
const RAPIER_ROWS := [0xf, 0x79]      # rows the Enters give the rapier anims: Confodere and row 0x79 (Bare Knuckles)
const LAPISTE := 0x85
const PNEUMA := 0x86
const WEAPON_VOICE := {0x85: 0x1e, 0x86: 0x1f, 0x89: 0x1e, 0x8a: 0x1e}   # vt+0x45c(1, row) 0x832513a8: Lapiste and Custos WAZA11, Pneuma WAZA12 (CU-V1)
const MAX_LEVEL := 9
## Skill ids of the character record (player_default.def: kind 2, 4 ids = Ignis, Grando, Fulgur, Nitesco).
const SKILL_IDS := [2061, 2062, 2063, 2064]
## Body anims (DLL ids) per [request kind][group] = [stand, crouch, air, stand recovery, crouch recovery] (0 = none).
const ANIMS := {
	0: {"rapier": [0x6d, 0x6e, 0x6f, 0x71, 0x72], "pneuma": [0x55, 0x56, 0x57, 0, 0], "other": [0x49, 0x4a, 0x4b, 0, 0]},
	1: {"rapier": [0x73, 0x74, 0x75, 0x77, 0x78], "pneuma": [0x5b, 0x5c, 0x5d, 0, 0], "other": [0x4f, 0x50, 0x51, 0, 0]},
}
const CROUCH_Y := 16.0                # overlay +0x28 written by every crouch Enter (0x83242d34)
const CROUCH_Y_Y_HAND := 18.0         # Y-hand rapier crouch (0x83242d38)
const Y_HAND_OFFSET := Vector2(-11.0, 2.0)   # Y-hand rapier stand / air: overlay +0x24 = -11 (0x832421f8), +0x28 = 2 (0x832421fc)

var def: CharacterDef
var save: SaveData = null
var group_name := "rapier"
var weapon_shots: Array = []          # live ShanoaWeaponShot (Lapiste / Pneuma) and ShanoaCustos objects
var _local_attacks := HitCheck.PlayerAttacks.new()   # casts outside a stage
var hit_count := 0                    # enemy hits landed (the after-hit slot of the objects)

func setup_shanoa(p: Node2D, st: StageObjects, d: CharacterDef, s: SaveData) -> void:
	def = d
	save = s
	setup(p, "", {}, d.str_stat, [])
	hit_enemy.connect(func(_e, _d) -> void: hit_count += 1)
	stage = st
	set_default_weapon()

func _load_default() -> void:   # hand 1 empty -> Confodere
	var d := ItemDef.of(CONFODERE_ID)
	if d == null:
		return
	hand_defs[0] = d
	_load_hand(0)

func set_default_weapon() -> void:
	cancel()
	hand_defs[0] = ItemDef.of(CONFODERE_ID)
	_load_hand(0)

# Weapon OPD: the first byte of the weaponset list at rec+0x4c + 4 x 6 (char id 6) that is not 0xff -> `wp/rap<byte>` (Confodere 0x0b). Lapiste and Pneuma list none.
func _weapon_dir(d: ItemDef) -> String:
	var at := 0x4c + 4 * (def.weapon_char_id if def != null else 6)
	var v: int = (int(d.row.get("o%02x" % at, -1)) & 0xffff) << 16 | (int(d.row.get("o%02x" % (at + 2), -1)) & 0xffff)
	for i in 4:
		var b := (v >> (8 * i)) & 0xff
		if b != 0xff:
			var dir := "res://assets/fx/weapon/wp/rap%02x" % b
			return dir if FileAccess.file_exists(dir + "/object.json") else ""
	return ""

func group() -> String:
	if weapon_row in RAPIER_ROWS:
		return "rapier"
	return "pneuma" if weapon_row == PNEUMA else "other"

func _opd(aid: int) -> int:
	return maxi(def.opd_of(aid), 0) if def != null else 0

func _resolve_body() -> void:
	group_name = group()
	var t: Array = ANIMS[mini(kind, 1)][group_name]
	for i in 3:
		body_ids[i] = _opd(t[i])
	recovery_ids = [_opd(t[3]) if t[3] != 0 else 0, _opd(t[4]) if t[4] != 0 else 0]

func _on_swing_start() -> void:
	_resolve_body()
	body_ticks = _measure_body()
	if sf != null:
		_show()
	if weapon_row == LAPISTE or weapon_row == PNEUMA:
		_push_weapon_shot()
	elif ShanoaCustos.ROWS.has(weapon_row):
		_push_custos()

## The four glyph weapons shout their own voice with the usual 30 %, never ATK1..4.
func _attack_voice() -> void:
	if WEAPON_VOICE.has(weapon_row):
		SePlayer.voice(WEAPON_VOICE[weapon_row] if randf() < voice_chance else 0, player.position, player)
	else:
		super()

func body_names() -> Array:   # every swing and recovery anim: they play once
	var out := []
	for k in ANIMS:
		for g in ANIMS[k]:
			for i in 5:
				var aid: int = ANIMS[k][g][i]
				if aid != 0 and def != null and def.opd_of(aid) >= 0:
					out.append("a%03d" % _opd(aid))
	return out

## Weapon sprite and box offset the Enters write (obj+0x268 = +-overlay+0x24 by facing, obj+0x26c = overlay+0x28): crouch 16 (Y-hand rapier 18), the Y-hand
## rapier is drawn 11 px behind and 2 px down in the stand and air swings. INFERRED that (+0x24, +0x28) is the (x, y) of the sprite offset (ATTACK_AND_CANDLES.md 1d).
func weapon_offset() -> Vector2:
	var y_rapier := kind == 1 and group_name == "rapier"
	if crouch and not air:
		return Vector2(Y_HAND_OFFSET.x if y_rapier else 0.0, CROUCH_Y_Y_HAND if y_rapier else CROUCH_Y)
	return Y_HAND_OFFSET if y_rapier else Vector2.ZERO

func weapon_offset_y() -> float:
	return weapon_offset().y

## Lapiste / Pneuma cast object, pushed at the swing Enter (SHANOA.md 3b; hand flag = the request kind: X 0, Y 1).
func _push_weapon_shot() -> void:
	var s := ShanoaWeaponShot.new()
	s.setup_shot(weapon_row, _facing(), kind, power(), _cast_point())
	var snap := {"kind": kind, "power": power(), "flags": 0x80000042 if weapon_row == LAPISTE else 0x80000022, "rehit_time": rehit_time}   # SH-F1: Lapiste 0x80000042, Pneuma 0x80000022
	s.set_meta("snap", snap)
	s.set_meta("hit_flags", snap.flags)
	s.follow = _lapiste_point
	s.caster = player
	if weapon_row == PNEUMA:
		if stage != null:
			if stage.player_attacks == null:
				stage.player_attacks = HitCheck.PlayerAttacks.new()
			s.player_attacks = stage.player_attacks
			s.room_hit = stage.hit
		else:
			s.player_attacks = _local_attacks
	var h = stage.hit if stage != null and stage.hit != null else (player.hit if "hit" in player else null)
	if h != null:
		s.is_solid = h.point
		s.tile_at = func(q: Vector2) -> int: return h.type_at(floori(q.x / 16.0), floori(q.y / 16.0))   # PN-S2
	if weapon_row == PNEUMA and player.has_method("beam_feet_point"):
		s.set_feet(player.beam_feet_point())   # PN-P1: the owner's feet point
	_add_weapon_shot(s, snap)   # Survival online: the other consoles replay it (batch B); the replay's follow point is the body middle (INFERRED: the cast point of the owner's weapon offset is not carried)
## Dextro / Sinestro Custos wolf's head (CU-B1), pushed at the Enter like Lapiste.
func _push_custos() -> void:
	var s := ShanoaCustos.new()
	s.setup_custos(weapon_row, _facing(), kind, power(), player)
	_add_weapon_shot(s, {"kind": kind, "power": power(), "flags": ShanoaCustos.ROWS[weapon_row][1], "rehit_time": rehit_time})

## Lapiste's anchor (0x8253abc0): the feet point 0x82448998 in the low postures 7 / 8 / 10 / 0x13 / 0x18 / 0x1b, else the body centre.
func _lapiste_point() -> Vector2:
	if player.has_method("beam_feet_state") and player.beam_feet_state():
		return player.beam_feet_point()
	return _cast_point()

func _add_weapon_shot(s: Node2D, snap: Dictionary) -> void:
	s.set_meta("snap", snap)
	s.set_meta("hit_flags", snap.flags)
	AttackReplay.record_shot(player, s, 0, rehit_time)
	snap["replayed"] = s.has_meta(AttackReplay.OWNED)   # CharacterAttack._apply_boxes: no attacker-side PvpTarget hit for a recorded object
	weapon_shots.append(s)
	var w: Node = player.get_parent() if player.get_parent() != null else self
	w.add_child(s)

## The cast objects hit like the slashes; each landed hit goes to the object's after-hit slot (Pneuma stops).
func _slash_hits() -> void:
	super()
	weapon_shots = weapon_shots.filter(func(s): return is_instance_valid(s) and not s.dead)
	foe_pass.begin()
	for s: Node2D in weapon_shots:
		var before := hit_count
		var regions: Array = s.hit_rects()
		if stage == null:
			_local_attacks.register(s, regions)
		_apply_boxes(regions, s.done, s.get_meta("snap", {}), s)
		for i in hit_count - before:
			s.on_hit(null)
	foe_pass.end()

func _show() -> void:
	var st := _step()
	if st < 0:
		spr.visible = false
		return
	spr.animation = anim
	spr.frame = st
	var o: Vector2 = sf.get_meta("offsets")[anim][st] + weapon_offset()
	SpriteFlip.place(spr, o, _facing() < 0)

func replay_offset() -> Vector2:   # boxes() / _show() below: the weapon frame at weapon_offset() (x and y), the plain frame swing ReplaySwing rebuilds
	return weapon_offset()

func boxes() -> Array:
	var out := []
	if not attacking:
		return out
	var st := _step()
	if st < 0:
		return out
	var off := weapon_offset()
	for b in HitCheck.frame_boxes(sf, anim, st):
		out.append(SpriteFlip.box(b, player.position, _facing() < 0, 0.0, off))
	return out

## Mean of the four glyph levels over 9 (0 for a glyph not owned): the weapon ATK mastery (COMBAT.md, kind 2).
func mastery() -> float:
	if save == null:
		return 0.0
	var sum := 0
	for id in SKILL_IDS:
		sum += mini(save.glyph_level(def.char_id, id), MAX_LEVEL)
	return float(sum) / (SKILL_IDS.size() * MAX_LEVEL)

func power() -> float:
	return _atk(atk_min, atk_max)

func hand_power(k: int) -> float:
	var d: ItemDef = hand_defs[k]
	if d == null:
		return 0.0 if k == 1 else power()
	return _atk(float(d.weapon_attack()), float(d.weapon_attack_max()))

func _atk(lo: float, hi: float) -> float:
	return weapon_power(lo + (hi - lo) * mastery())
