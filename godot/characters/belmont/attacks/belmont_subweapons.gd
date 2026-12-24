## The Belmont subweapon throw on the four B slots (B, Up+B, Side+B, Down+B): the shared cast host (CharacterSpells) with the subweapon from the
## save's equip words 8..11, MP from the subweapon record, the throw pose (stand / air, or the held pose for item type 1) and the twelve
## subweapon objects. Shared by Jonathan and the later Belmonts; the character's anim ids are fields. Facts and addresses: JONATHAN.md 4,
## CHARACTERS.md "Belmont subweapons". Damage, element, re-hit and the use-counter level gain follow JONATHAN.md 4 "Damage", "Levels".
## DLC objects by global id: 1563 Javelin, 1564 R. Boomerang, 1565 R. Fire Bomb, 1566 R. Axe, 1567 R. Dagger (RETRO_SUBWEAPONS.md).
## Objects by record row: 0 Knife / 8 Kunai (BelmontKnife), 1 Axe (SomaSoulAxe: the same object as the Axe Knight soul), 2 Holy Water
## (+ BelmontFlame), 3 Cross, 4 Ricochet Rock, 5 Bible, 6 Boomerang, 7 Shuriken, 9 Paper Airplane, 10 Wrecking Ball (held), 11 Grenade.
## Every live shot box breaks candles (player shots register on channel mask 3, candles query mask 1).
## A held throw (Wrecking Ball) requested in the air is refused and costs nothing (V, Xenia 2026-10-26; the MP is paid once at the cast on the ground, the spin is free while B is held).
class_name BelmontSubweapons extends CharacterSpells

## Global id of subweapon row 0 (Knife); the twelve subweapons are 1551..1562.
const KNIFE := 1551
const AXE := 1552
const HOLY_WATER := 1553
const CROSS := 1554
const RICOCHET_ROCK := 1555
const BIBLE := 1556
const BOOMERANG := 1557
const SHURIKEN := 1558
const KUNAI := 1559
const PAPER_AIRPLANE := 1560
const WRECKING_BALL := 1561
const GRENADE := 1562
## DLC subweapons the Belmonts (Jonathan, Julius, Richter) and Simon may equip (o20 = 0x21c): Javelin (pack 02) and the four retro ones (pack 04),
## RETRO_SUBWEAPONS.md. Their objects are the DLC shot DLLs, ported as BelmontJavelin / BelmontRetro*.
const JAVELIN := 1563
const RETRO_BOOMERANG := 1564
const RETRO_FIRE_BOMB := 1565
const RETRO_AXE := 1566
const RETRO_DAGGER := 1567
## Item type of a held throw (0x823ca4e0: u32 at the subweapon record +0 = o00:o02).
const HELD_TYPE := 1
## A held pose ends once B is up and this much time passed (0x83122144).
const HOLD_MIN := 0.7

## The character (anim map, key for the start equipment).
var def: CharacterDef
## Subweapon ids in equip words 8..11 (B, Up, Side, Down).
var subweapons: Array = [0, 0, 0, 0]
## Body anims (DLL ids) of the throw: standing, in the air, the held pose.
var stand_anim := 0xef
var air_anim := 0xf0
var hold_anim := 0xde
## Shift (x forward, y) of the first knife's spawn point for this character: the knife spawn (0x8252b158) moves it by (-8, +6) for char id 10
## (Simon, SIMON.md 2), zero for the others.
var knife_shift := Vector2.ZERO
## Voice variant per subweapon id, played with an accepted throw (Jonathan only; TV-1).
var throw_voice := {}
## Stat keys of the equipment fold (EQUIPMENT_EFFECTS.md): Brilliant Mail (x1.05 shot damage), Staurolite (Cross), Master Ring (count).
const STAT_SHOT_DAMAGE := 0x21
const STAT_CROSS_DAMAGE := 0x1a
const STAT_MASTER_RING := 0x0c
## The held throw runs (pose 0xde until B is up and HOLD_MIN passed).
var cast_hold := false
## () -> bool: B still held (GameInput "soul" in the game; tests set it).
var b_held: Callable = func() -> bool: return InputMap.has_action("soul") and GameInput.held("soul")

## Attaches the throw: `p` the player, `w` where the objects go, `g` the swing that shares the state gate, `s` the save with the equip words.
func setup_belmont(p: Node2D, w: Node2D, d: CharacterDef, g: CharacterAttack, s: SaveData) -> void:
	setup(p, w, [], g)
	def = d
	save = s
	reload_slots()

func reload_slots() -> void:
	for i in 4:
		subweapons[i] = save.equip(def.char_id, 8 + i) if save != null else 0
	if save == null or not save.char_initialized(def.char_id):
		subweapons[SLOT_B] = ItemCatalog.START_EQUIPMENT.get(def.key, {}).get(8, 0)

## The slot a press picks (0x82450c88): the direction's own slot, else the B slot when it is the only one filled.
func slot_for(dir: int) -> int:
	if subweapons[dir] != 0:
		return dir
	var n := 0
	for s in subweapons:
		if s != 0:
			n += 1
	return SLOT_B if n == 1 and subweapons[SLOT_B] != 0 else -1

## The base twelve and the five DLC ones this port has objects for.
static func is_known(id: int) -> bool:
	return (id >= KNIFE and id <= GRENADE) or (id >= JAVELIN and id <= RETRO_DAGGER)

static func row_of(id: int) -> Dictionary:
	return ItemCatalog.row(id)

## MP cost of a throw (subweapon record `o10`).
static func cost_of(id: int) -> float:
	return float(row_of(id).get("o10", 0))

## Item type (0x823ca4e0): the u32 at the record start; 1 = held throw (only the Wrecking Ball).
static func subweapon_type(id: int) -> int:
	var r := row_of(id)
	return (int(r.get("o00", 0)) << 16) | int(r.get("o02", 0))

## Level 1..9 of a subweapon from the character's use counter (SaveData.subweapon_level; 0 there = not owned). A start item that was never acquired
## in the save counts as level 1.
func level_of(id: int) -> int:
	if save == null:
		return 1
	return clampi(save.subweapon_level(def.char_id, id), 1, 9)

## Shot damage of subweapon `id` at `level` (`0x82533878`, category 1): o0a + (o0c - o0a) x 0.125 x (level - 1), x Brilliant Mail (x Staurolite
## for the Cross), then + (d/64 + 0.25) x INT.
func damage_of(id: int, level: int) -> float:
	var r := row_of(id)
	var lo := float(r.get("o0a", 0))
	var hi := float(r.get("o0c", 0))
	var d := lo + (hi - lo) * 0.125 * float(clampi(level, 1, 9) - 1)
	d *= 1.0 + 0.01 * _stat(STAT_SHOT_DAMAGE)
	if id == CROSS:
		d *= 1.0 + 0.01 * _stat(STAT_CROSS_DAMAGE)
	return d + (d / 64.0 + 0.25) * intel()

## Hit flags of a shot (`0x82533088`): element bits of `o06` -> 0x20 << i, 0x20000 only when `o08` < 0 (Axe, Boomerang, Wrecking Ball, Grenade; shared G-F1).
static func flags_of(id: int) -> int:
	var r := row_of(id)
	var f := 0
	var bits := int(r.get("o06", 0))
	for i in 8:   # FU-H3: bits 0..7 -> 0x20 << i; 9 / 10 / 11 / 12 -> 0x2000 / 0x4000 / 0x8000 / 0x800000, bit 8 none (builder 0x82533088)
		if bits & (1 << i):
			f |= 0x20 << i
	if bits & (1 << 9):
		f |= 0x2000
	if bits & (1 << 10):
		f |= 0x4000
	if bits & (1 << 11):
		f |= 0x8000
	if bits & (1 << 12):
		f |= 0x800000
	if int(r.get("o08", 0)) < 0:
		f |= 0x20000
	return f

func _stat(t: int) -> float:
	return float(player.equip_stat.get(t, 0)) if "equip_stat" in player else 0.0

## F0, the stage's set.dat float 0 (STAGES.md; chapter 1 normal = 1). `stage.data` is the `_set_hard.dat` file in Hard, so F0 is 4..4.5 there (docs/HARD_MODE.md).
func stage_float() -> float:
	if stage != null and stage.data.has("statScale"):
		return float(stage.data["statScale"].get("normal", [1.0])[0])
	return 1.0

## Use-counter points of one enemy hit (`0x8245d008`): max(1, int(F0 x int(1 + Master Rings))).
func hit_points() -> int:
	return maxi(1, int(stage_float() * float(int(1.0 + _stat(STAT_MASTER_RING)))))

## A shot of subweapon `id` hit an enemy: its counter gains the points. A hit counts once, kills do not matter.
func add_points(id: int) -> void:
	if save != null:
		save.add_subweapon_points(def.char_id, id, hit_points())

func _base_int() -> float:
	return def.int_stat if def != null else super()

func _request(dir: int) -> bool:
	var slot := slot_for(dir)
	if slot < 0:
		return false
	var id: int = subweapons[slot]
	if not is_known(id):
		last_open = id
		return false
	var cost := cost_of(id)
	if player.mp_available() < cost:
		return false
	var held := subweapon_type(id) == HELD_TYPE
	if not _on_ground():   # air overlay: the short air throw; a held throw is refused with no MP spent (V, Xenia 2026-10-26)
		if held:
			return false
		player.spend_mp(cost)
		_begin(id, slot, true, false)
		return true
	var crouched: bool = "crouching" in player and player.crouching
	if crouched and player.has_method("can_stand") and not player.can_stand():
		player.spend_mp(cost)
		cast_dropped += 1
		return true
	player.spend_mp(cost)
	_begin(id, slot, false, held)
	return true

func _begin(id: int, slot: int, in_air: bool, held: bool) -> void:
	_start_cast()
	cast_hold = held
	_resolve_anim(hold_anim if held else (air_anim if in_air else stand_anim))
	cast_pending = {"id": id, "slot": slot}
	_push()   # pushed at Enter
	if throw_voice.has(id):   # written right after the push, always (0x8313cf90)
		SePlayer.voice(throw_voice[id], player.position, player)

func _resolve_anim(aid: int) -> void:
	cast_opd = maxi(def.opd_of(aid), 0) if def != null else 17
	cast_ticks = 24.0 if aid == hold_anim else (18.0 if aid == air_anim else 33.0)   # G-S1: the air throw (0xf0, OPD 18) is 18 t
	_measure_cast()

func animation_completes_cast() -> bool:
	return not cast_hold

func body_animation_loops() -> bool:
	return cast_hold

## The held pose (0xde loops) ends once B is up and HOLD_MIN passed; the cuts are the base cast's.
func _cast_step(dt: float) -> void:
	if not cast_hold:
		super(dt)
		return
	if ("hurt_t" in player and player.hurt_t > 0.0) or ("knock" in player and player.knock) or ("dead" in player and player.dead) or not _on_ground():
		_end()
		return
	cast_t += dt
	cast_tick = fposmod(cast_tick + dt * OpdLoader.TICK_RATE, maxf(cast_ticks - 1.0, 0.00001))
	if cast_t >= HOLD_MIN and not b_held.call():
		_end()

func _end() -> void:
	cast_hold = false
	super()

## Spawns the objects of the pending throw (factory 0x82488250 by record row) and returns them.
func _push() -> Array:
	var c := cast_pending
	cast_pending = {}
	if c.is_empty():
		return []
	var id: int = c.id
	var slot: int = c.slot
	var facing: int = player.facing if "facing" in player else 1
	var level := level_of(id)
	var dmg := damage_of(id, level)
	var cast := cast_origin()
	var made: Array = []
	match id:
		KNIFE:
			var kc := cast + Vector2(knife_shift.x * (-1 if facing < 0 else 1), knife_shift.y)
			for at in BelmontKnife.spawn_points(kc, facing, level):
				var k := BelmontKnife.new()
				k.setup_knife(facing, dmg, at, level)
				made.append(k)
		KUNAI:
			for a in BelmontKnife.kunai_angles(level):
				var k := BelmontKnife.new()
				k.setup_kunai(facing, dmg, cast, level, a)
				made.append(k)
		AXE:
			var ax := SomaSoulAxe.new()
			ax.setup_soul(level, facing, dmg)
			ax.position = cast + SomaSoulAxe.SPAWN_OFFSET
			made.append(ax)
		RETRO_DAGGER:
			for at in BelmontRetroDagger.spawn_points(cast, facing, level):
				var d := BelmontRetroDagger.new()
				d.setup(id - KNIFE, level, facing, dmg, at)
				made.append(d)
		RETRO_AXE:
			for i in BelmontRetroAxe.count_for(level):
				var a := BelmontRetroAxe.new()
				a.index = i
				a.setup(id - KNIFE, level, facing, dmg, cast)
				made.append(a)
		_:
			var s := _object_for(id)
			var off := _spawn_offset(id)
			s.setup(id - KNIFE, level, facing, dmg, cast + Vector2(off.x * (-1 if facing < 0 else 1), off.y))
			if s is BelmontWreckingBall:
				s.place(cast)
				s.follow = cast_origin
				cast_held.append(s)
			made.append(s)
	for s in made:
		_configure(s, id, slot)
	return made

## Spawn offset (x forward, y) from the cast point (each ctor).
static func _spawn_offset(id: int) -> Vector2:
	match id:
		HOLY_WATER: return BelmontHolyWater.SPAWN
		CROSS: return BelmontCross.SPAWN
		RICOCHET_ROCK: return BelmontRicochet.SPAWN
		BIBLE: return BelmontBible.SPAWN
		BOOMERANG: return BelmontBoomerang.SPAWN
		PAPER_AIRPLANE: return BelmontPaperAirplane.SPAWN
		GRENADE: return BelmontGrenade.SPAWN
		JAVELIN: return BelmontJavelin.SPAWN
		RETRO_BOOMERANG: return BelmontRetroBoomerang.SPAWN
		RETRO_FIRE_BOMB: return BelmontRetroFireBomb.SPAWN
	return Vector2.ZERO

func _object_for(id: int) -> BelmontShot:
	match id:
		HOLY_WATER: return BelmontHolyWater.new()
		CROSS: return BelmontCross.new()
		RICOCHET_ROCK: return BelmontRicochet.new()
		BIBLE: return BelmontBible.new()
		BOOMERANG: return BelmontBoomerang.new()
		SHURIKEN: return BelmontShuriken.new()
		PAPER_AIRPLANE: return BelmontPaperAirplane.new()
		WRECKING_BALL: return BelmontWreckingBall.new()
		JAVELIN: return BelmontJavelin.new()
		RETRO_BOOMERANG: return BelmontRetroBoomerang.new()
		RETRO_FIRE_BOMB: return BelmontRetroFireBomb.new()
	return BelmontGrenade.new()

## Hooks a shot of subweapon `id` thrown from `slot` into the host: hit flags, re-hit, stage access, the thrower, child shots.
func _configure(s: Node2D, id: int, slot: int) -> void:
	var record: Dictionary = row_of(id)
	# The original Axe keeps its target bit. The DLC axe uses a separate shell.
	set_shot_contact(s, int(record.o06), int(record.o08), 8 if id == AXE else 0)
	s.set_meta("subweapon", id)
	if s is BelmontShot:
		s.thrower = player
		s.host_ref = weakref(self)
		s.add_shot = func(c: BelmontShot) -> void: _configure(c, id, slot)
	_add_shot(s, slot + 2, float(record.o14) * TargetRehit.FRAME_S)

## Every enemy hit by one of the subweapon shots adds use-counter points.
func _on_shot_hit(s: Node2D, _e: Node2D) -> void:
	if s.has_meta("subweapon"):
		add_points(int(s.get_meta("subweapon")))
