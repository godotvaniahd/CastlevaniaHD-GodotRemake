## Alucard's dark magic on the four B slots (B, Up+B, Forward+B, Down+B; any equipped spell in any slot): the shared cast host (CharacterSpells)
## with the spells from the save's equip words 8..11, the raised-hand pose, the air rule (only Summon / Tetra Spirit, 1 s slot cooldown), Hellfire's
## tap / hold and the dark magic level / mastery damage (roadmap M2/06). Facts and addresses: CHARACTERS.md "Alucard spells" and "Code notes: AlucardSpells".
class_name AlucardSpells extends CharacterSpells
const ALUCARD := 2
const SPELL_ANIM := 8                 # DLL anim id of a spell cast (0x83011ab8)
const DARK_MAGIC_BASE := 1851         # global id of dark magic local 0 (kind 7 threshold, DATA_TABLES.md)
const DARK_METAMORPHOSIS := 1851
const SUMMON_SPIRIT := 1852
const HELLFIRE := 1853
const TETRA_SPIRIT := 1854
const SOUL_STEAL := 1855
const SOUL_DRACULA := 1651 + 3         # soulset local 3 Dracula (kind 6 souls start at global id 1651)
const HELLFIRE_PUSH_T := 0.3333333   # 0x830021f8: the Hellfire cast is pushed from the 0x17 Update at this state time (0x83011ec0)
const TETRA_OFFSETS := [Vector2(-60, -50), Vector2(-30, 10), Vector2(30, 10), Vector2(60, -50)]   # 0x82547228: constants 0x821ec8d8 ..
const ANIM_HELLFIRE := 0xef           # Hellfire plays this anim instead of 8 (0x83011ab8)
const BUILT_SPELLS := [DARK_METAMORPHOSIS, SUMMON_SPIRIT, HELLFIRE, TETRA_SPIRIT, SOUL_STEAL]
const AIR_SPELLS := [SUMMON_SPIRIT, TETRA_SPIRIT]   # vt+0x46c 0x83011a28: spell ids 1 and 3
const AIR_COOLDOWN := 1.0                          # 0x830021ec, set by the air Enter 0x83012740
const CAST_VOICE := {0: 0x1e, 1: 0x1f, 2: 0x21, 3: 0x1f, 4: 0x20}   # local spell id -> voice variant (vt+0x45c, dllAlucard 0x83011ab8 / 0x83012740, cue table 0x83002ac8); Hellfire plays 0x21 (tap) / 0x22 (hold) at its push
const DM_SLOT_TIME := 30.0                          # 0x830021fc: the stand Enter pushes spell id 0 into host slot 2 with this time
const SKILL_IDS := [1851, 1852, 1853, 1854, 1855]   # player_default.def Alucard skill list (mastery)

var def: CharacterDef
var dark_meta: AlucardDarkMeta = null   # the live aura (a recast replaces it; the old one fades out)
var hell_pending := {}                  # Hellfire waiting for the push time
var hell_tap := false                   # B was seen released before the push (tap variant)
var script_b := -1                      # tests: 1 = B held, 0 = released; -1 reads the input
var healed := 0.0                       # HP gained from blood (tests)
var cooldowns := [0.0, 0.0, 0.0, 0.0]   # obj+0x1f8[kind 2..5] (B, Up, Side, Down)

func setup_alucard(p: Node2D, w: Node2D, d: CharacterDef, g: CharacterAttack, s: SaveData) -> void:
	setup(p, w, [], g)
	def = d
	save = s
	reload_slots()
	BloodEffect.healer = self

func reload_slots() -> void:
	for i in 4:
		spells[i] = save.equip(ALUCARD, 8 + i) if save != null else 0
	if save == null or not save.char_initialized(ALUCARD):
		spells[0] = ItemCatalog.START_EQUIPMENT["Alucard"].get(8, 0)

func _base_int() -> float:
	return def.int_stat if def != null else BASE_INT

static func spell_row(id: int) -> Dictionary:
	return ItemCatalog.row(id)

static func cost_of(id: int) -> float:
	return float(spell_row(id).get("o24", 0))

func level_of(id: int) -> int:   # 0x823ca6d8 kind 7: copies held (nibble), cap 9; no save = the start level 1
	if save == null:
		return 1
	return clampi(save.count(id), 0, 9)

func type_of(id: int) -> int:   # 0x8246fb18: max(level - 1, 0)
	return maxi(level_of(id) - 1, 0)

func mastery() -> float:   # 0x82451ba8: sum of min(level, 9) over the skill list / (count x 9)
	if save == null:
		return 0.0
	var n := 0
	for i in SKILL_IDS:
		n += clampi(save.count(i), 0, 9)
	return minf(float(n), 45.0) / 45.0

# 0x82533878 category 2 (player owner): d = o1c + (o1e - o1c) * 0.125 * type * mastery, then d + (d/64 + 0.25) * INT.
func spell_damage(id: int, type := -1) -> float:
	var r := spell_row(id)
	var lo := float(r.get("o1c", 0))
	var d := lo + (float(r.get("o1e", 0)) - lo) * 0.125 * float(type_of(id) if type < 0 else type) * mastery()
	return d + (d / 64.0 + 0.25) * intel()

static func rehit_of(id: int) -> float:   # 0x82533c60 category 2: rec+0x28 / 59.94
	return float(spell_row(id).get("o28", 0)) * TargetRehit.FRAME_S

func _request(dir: int) -> bool:
	var slot := slot_for(dir)
	if slot < 0:
		return false
	var id: int = spells[slot]
	if not id in BUILT_SPELLS:
		last_open = id
		return false
	if cooldowns[slot] > 0.0:
		return false
	var in_air := not _on_ground()
	if in_air and not id in AIR_SPELLS:
		return false
	var cost := cost_of(id)
	if player.mp_available() < cost:
		return false
	player.spend_mp(cost)
	_count_request()
	if in_air:   # 0x83012740: push now, no pose, slot cooldown 1 s
		cooldowns[slot] = maxf(cooldowns[slot], AIR_COOLDOWN)
		cast_pending = {"id": id, "slot": slot}
		_push()
		return true
	var crouched: bool = _on_ground() and "crouching" in player and player.crouching
	if crouched and player.has_method("can_stand") and not player.can_stand():
		cast_dropped += 1
		return true
	_begin(id, slot)
	return true

# VB-V2: dllAlucard RequestAttack 0x83017278 adds 1 to obj+0x280 on every accepted B request (host 0x82450c88 -> vt+0x1c0),
# also the crouched drop (the DLL counted before the state Enter dropped it). Weapon arts (RequestAction vt+0x164) do not.
func _count_request() -> void:
	if gate != null and "accepted" in gate:
		gate.accepted += 1

func _begin(id: int, slot: int) -> void:
	_start_cast()
	_resolve_anim(ANIM_HELLFIRE if id == HELLFIRE else SPELL_ANIM)
	if id == HELLFIRE:   # no push at Enter (0x83011ab8 returns after anim 0xef): the Update pushes at 1/3 s
		hell_pending = {"id": id, "slot": slot}
		hell_tap = false
		return
	cast_pending = {"id": id, "slot": slot}
	_push()   # pushed at Enter

func _b_held() -> bool:
	if script_b >= 0:
		return script_b == 1
	return GameInput.held("soul")

# 0x83011ec0: Hellfire (category 4, id 2): B seen released before 1/3 s -> tap (cast with flag 1 = three flames, host 0x824886c0 -> 0x82534c58(8, 0x12));
# B still held at 1/3 s -> category 3 id 3 (the Dracula soul object 0x8248c500 -> 0x824beaf0, "Dark Inferno").
func _cast_step(dt: float) -> void:
	if not hell_pending.is_empty() and not _b_held():
		hell_tap = true
	super._cast_step(dt)
	if not casting:
		hell_pending = {}
		return
	if not hell_pending.is_empty() and cast_t >= HELLFIRE_PUSH_T:
		var c := hell_pending
		hell_pending = {}
		_push_hellfire(c, hell_tap)

## The damaging child selects the record. Tetra creates four Summon Spirits.
static func _set_magic_contact(shot: Node2D, id: int) -> void:
	var record: Dictionary = spell_row(id)
	set_shot_contact(shot, int(record.o0c), int(record.o08))

func _push_hellfire(c: Dictionary, tap: bool) -> void:
	_voice(0x21 if tap else 0x22)   # no voice at the Hellfire Enter; the 1/3 s push plays the tap / hold variant
	var facing: int = player.facing if "facing" in player else 1
	var id: int = c.id
	if tap:
		for v in 3:   # 0x82535150: three flames, variant +0x1a0 = 0, 1, 2
			var h := AlucardHellfire.new()
			h.variant = v
			h.setup_spell(facing, spell_damage(id), cast_origin())
			_set_magic_contact(h, HELLFIRE)
			_add_shot(h, int(c.slot) + 2, rehit_of(id))
	else:   # held: the Dracula soul object (category 0 soul formula o22 / o24), type = Hellfire level - 1 (0x823ca6d8 remap), re-hit o2e of soulset row 3
		var di := AlucardDarkInferno.new()
		var r := ItemCatalog.row(SOUL_DRACULA)
		var lo := float(r.get("o22", 0))
		var d := lo + (float(r.get("o24", 0)) - lo) * 0.125 * float(type_of(HELLFIRE)) * mastery()
		di.setup_spell(facing, d + (d / 64.0 + 0.25) * intel(), cast_origin())
		set_shot_contact(di, int(r.o12), int(r.o10))
		_add_shot(di, int(c.slot) + 2, float(ItemCatalog.row(SOUL_DRACULA).get("o2e", 0)) * TargetRehit.FRAME_S)

func _resolve_anim(aid: int) -> void:
	cast_opd = maxi(def.opd_of(aid), 0) if def != null else 23
	cast_ticks = 24.0
	_measure_cast()

func _voice(variant: int) -> void:   # not for a skeleton player (co-op stand-in)
	if not SkeletonForm.is_skeleton(player):
		SePlayer.voice(variant, player.position, player)

func _push() -> Array:
	var c := cast_pending
	cast_pending = {}
	if c.is_empty():
		return []
	var id: int = c.id
	_voice(CAST_VOICE.get(id - DARK_MAGIC_BASE, 0))
	var facing: int = player.facing if "facing" in player else 1
	if id == DARK_METAMORPHOSIS:
		var arts := player.skill as WeaponArts   # host slot 2, time 30 s (AL-P4-5): a busy slot first removes the old aura (host_remove() = state 3, MEASURED same tick as the new object)
		var old := dark_meta
		var aura := AlucardDarkMeta.new()
		player.add_child(aura)
		aura.setup_aura(player)
		if arts != null:
			arts.attach_slot(2, aura, DM_SLOT_TIME)
		if is_instance_valid(old) and old != aura and old.state < 3:
			old.host_remove()   # no WeaponArts host (or an aura from the row 17 art, slot 1): the recast still ends it
		dark_meta = aura
		return []
	if id == TETRA_SPIRIT:   # 0x82547150 / 0x82547228: four Summon Spirit objects (damage of the Summon Spirit record), only the first plays the sound
		var out := []
		for i in TETRA_OFFSETS.size():   # the spirit ctor gets Tetra Spirit's type (the cast's level) and the Summon Spirit record
			var t := AlucardSpirit.new()
			t.setup_spell(type_of(id), facing, spell_damage(SUMMON_SPIRIT, type_of(id)), cast_origin() + TETRA_OFFSETS[i])
			t.silent = i > 0
			t.targets = _targets
			_set_magic_contact(t, SUMMON_SPIRIT)
			_add_shot(t, int(c.slot) + 2, rehit_of(SUMMON_SPIRIT))
			out.append(t)
		return out
	if id == SOUL_STEAL:   # 0x8253cc98: the hit field at the cast point - 60
		var ss := AlucardSoulSteal.new()
		ss.setup_spell(spell_damage(id), cast_origin(), player)
		_set_magic_contact(ss, SOUL_STEAL)
		_add_shot(ss, int(c.slot) + 2, rehit_of(id))
		return [ss]
	var s := AlucardSpirit.new()
	s.setup_spell(type_of(id), facing, spell_damage(id), cast_origin())
	s.targets = _targets
	_set_magic_contact(s, SUMMON_SPIRIT)
	_add_shot(s, int(c.slot) + 2, rehit_of(id))
	return [s]

func _physics_process(_dt: float) -> void:
	super._physics_process(_dt)
	var dt := minf(_dt, Player.DT_MAX)
	for i in 4:
		cooldowns[i] = maxf(0.0, cooldowns[i] - dt)

func dark_meta_active() -> bool:   # the aura lives (0x82448600: an effect slot holds dark magic id 0)
	return is_instance_valid(dark_meta) and not dark_meta.dead

# BloodEffect hook (local player). 0x82448600: DLL vt+0x250 (Alucard 0x830111c0: always 1) and the Dark Metamorphosis object alive.
func blood_heal_active() -> bool:
	return dark_meta_active() and not player.dead

func blood_box() -> Rect2:   # 0x82448dc8: the body box
	return player.body_rect()

func heal_blood(amount: float) -> void:   # message 0x112 (0x82460b38): x (1 + Bloodstone stat 0x2a x 0.01), rounded up, when the stat is set; sound 0x17e
	var st := float(player.equip_stat.get(0x2a, 0)) if "equip_stat" in player else 0.0
	var a := amount
	if st > 0.0:
		a = ceilf((st * 0.01 + 1.0) * amount)
	player.hp = minf(player.hp + a, player.max_hp)
	healed += a
	Player.attack_se(self, 0x17e, player.position)

func _exit_tree() -> void:
	if BloodEffect.healer == self:
		BloodEffect.healer = null
