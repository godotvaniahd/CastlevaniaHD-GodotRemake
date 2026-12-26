## The objects a Charlotte spell cast pushes (CHARLOTTE.md 3a). The host maps queue entry type 5 to the category-8 factory (`0x82489490`, jump table 0x821df2a0, one ctor per
## learningset row); `make` builds the Godot object for a row, or an empty list when that row's object is not traced / built yet (CharlotteSpells then refuses the cast).
## Built: Fireball = the Bone Pillar fireball class (CharlotteFireball), Raging Fire = the Spittle Bone spray emitter (CharlotteRagingFire), Splash Needle = the Merman spit holder
## (SomaSoulMerman with Charlotte's offset / interval), Hellfire = Alucard's three Hellfire flames (spawner 0x82534c58(8, 0x12)), Dark Inferno = Alucard's Dracula-soul object
## (0x8248c500 -> 0x824beaf0), Heal = CharlotteHeal; 2026-10-29 (CHARLOTTE.md 3c, one class per behaviour on CharlotteSpellObj): Nightmare, Summon Gunman / Skeleton
## (CharlotteSummon + CharlotteSummonShot), Acidic Bubbles, Ice Needle, Demonseed, Flame Shot, Featherblades, Poison Spores, Deathscythe, Delta Spark, Energy Flow;
## 2026-10-29 from V's Xenia log `charl_rest`: Piercing Beam, Ice Fang, Thunderbolt, Ghost Chaser; 2026-10-31 from the exe: Sickle Moon (CharlotteSickleMoon). All 23 rows are built.
class_name CharlotteShot extends RefCounted

const FIREBALL := 1869        # learningset local 8
const RAGING_FIRE := 1865     # local 4
const SPLASH_NEEDLE := 1870   # local 9
const HELLFIRE := 1879        # local 18
const DARK_INFERNO := 1880    # local 19
const HEAL := 1863            # local 2
const DELTA_SPARK := 1878     # local 17
const DEATHSCYTHE := 1877     # local 16
const ACID_BUBBLES := 1866    # local 5
const POISON_SPORES := 1876   # local 15
const DEMONSEED := 1871       # local 10
const NIGHTMARE := 1861       # local 0
const FLAME_SHOT := 1872      # local 11
const FEATHERBLADES := 1875   # local 14
const ICE_NEEDLE := 1868      # local 7
const SUMMON_GUNMAN := 1862   # local 1
const SUMMON_SKELETON := 1864 # local 3
const ENERGY_FLOW := 1881     # local 20
const PIERCING_BEAM := 1867   # local 6
const ICE_FANG := 1873        # local 12
const THUNDERBOLT := 1874     # local 13
const GHOST_CHASER := 1882    # local 21
const SICKLE_MOON := 1883     # local 22
const R_FIREBALL := 1884      # local 23 (learningset_dlc row 0)
const R_SUMMON_SKELETON := 1885  # local 24
const R_DEATHSCYTHE := 1886   # local 25 (DLC-3b: visual spray, never hurts enemies)
const BUILT := [R_FIREBALL, R_SUMMON_SKELETON, R_DEATHSCYTHE, SICKLE_MOON, PIERCING_BEAM, ICE_FANG, THUNDERBOLT, GHOST_CHASER, ENERGY_FLOW, SUMMON_GUNMAN, SUMMON_SKELETON, ICE_NEEDLE, FEATHERBLADES, NIGHTMARE, FLAME_SHOT, FIREBALL, RAGING_FIRE, SPLASH_NEEDLE, HELLFIRE, DARK_INFERNO, HEAL, DELTA_SPARK, DEATHSCYTHE, ACID_BUBBLES, POISON_SPORES, DEMONSEED]

## Splash Needle holder (0x824f6388 with category 8): offset (30 x dir, -5) (0x821bfa84 = 30, 0x821f8a10 = 5), interval 0.12 s x 1.0 (Soma's Merman soul: 2.0).
const NEEDLE_OFFSET := Vector2(30.0, -5.0)
const NEEDLE_INTERVAL := 0.12
const NEEDLE_CUE := 0x9b      # Function_82599310(0x9b) per shot
## Hellfire wrapper 0x8248d180: the spawner gets the cast point + (20 x dir, 0) (0x820f8cdc = 20).
const HELLFIRE_OFFSET := 20.0

static func is_built(id: int) -> bool:
	return id in BUILT

## Builds the nodes of one cast. `follow` = the caster's cast point (Callable), `on_shot` = hands a holder's later shots to the host.
## Returns the nodes to add; the Splash Needle holder is also returned in `held` (released when the cast state ends).
## CH-F1: hit flags (builder 0x82533088, category 8 = learningset row: o0c element bits, 0x20000 when o08 < 0) and knock |o08| per local row.
const FLAGS := [0x80021002, 0x80020082, 0, 0x80000042, 0x80020102, 0x80004042, 0x80000902, 0x80000282, 0x80000102, 0x80000202, 0x80000042, 0x80020102,
	0x80020222, 0x80000402, 0x80000082, 0x80004002, 0x80000022, 0x80000402, 0x80000102, 0x80021102, 0x80000802, 0x80023002, 0x80020022, 0x80000102, 0x80000042, 0x80000022]   # DLC-5: locals 24 / 25 carry the row flags (not the registry 0x4000004a / 0x2a)
const KNOCK := [200, 300, 0, 150, 200, 150, 150, 200, 200, 100, 50, 300, 200, 200, 100, 100, 100, 300, 100, 200, 200, 300, 200, 200, 150, 100]

static func tag(n: Node, id: int) -> void:
	var l := id - LEARNING_BASE
	if l < 0 or l >= FLAGS.size() or l == 2:
		return
	n.set_meta("hit_flags", FLAGS[l])
	n.set_meta("knock_speed", float(KNOCK[l]))

const LEARNING_BASE := 1861

static func make(id: int, facing: int, dmg: float, at: Vector2, level: int, follow: Callable, on_shot: Callable, held: Array, healer := Callable(), targets := Callable(), who: Node = null) -> Array:
	var out := _make(id, facing, dmg, at, level, follow, on_shot, held, healer, targets, who)
	for n in out:
		tag(n, id)
	return out

static func _make(id: int, facing: int, dmg: float, at: Vector2, level: int, follow: Callable, on_shot: Callable, held: Array, healer: Callable, targets: Callable, who: Node = null) -> Array:
	match id:
		FIREBALL:
			var f := CharlotteFireball.new()
			f.setup_spell(facing, dmg, at)
			return [f]
		RAGING_FIRE:
			var r := CharlotteRagingFire.new()
			r.setup_spell(facing, dmg, at)
			r.follow = follow
			return [r]
		SPLASH_NEEDLE:
			var h := SomaSoulMerman.new()
			h.offset = NEEDLE_OFFSET
			h.interval = NEEDLE_INTERVAL
			h.shot_cue = NEEDLE_CUE
			h.hold = -1.0   # released by the cast end
			h.setup_soul(level, facing, dmg)
			h.position = at + Vector2(NEEDLE_OFFSET.x * (-1 if facing < 0 else 1), NEEDLE_OFFSET.y)
			h.follow = follow
			h.on_shot = on_shot
			held.append(h)
			return [h]
		HELLFIRE:
			var out := []
			for v in 3:   # 0x82535150: three flames, variant +0x1a0 = 0, 1, 2
				var fl := AlucardHellfire.new()
				fl.variant = v
				fl.setup_spell(facing, dmg, at + Vector2(HELLFIRE_OFFSET * (-1 if facing < 0 else 1), 0.0))
				out.append(fl)
			return out
		HEAL:
			var hz := CharlotteHeal.new()
			hz.setup_spell(dmg, at)
			hz.healer = healer
			return [hz]
		ENERGY_FLOW:
			return [CharlotteEnergyFlow.make(facing, dmg, at, targets)]
		R_FIREBALL:
			return [CharlotteDlcShot.make_fireball(facing, dmg, at, level - 1, on_shot)]   # DLC-5 host sync: rank = level - 1 (1 .. 5 fireballs)
		R_SUMMON_SKELETON:
			return [CharlotteDlcShot.make_skeleton(facing, dmg, at, level - 1, on_shot)]   # 1 .. 5 bones, row power
		R_DEATHSCYTHE:
			return [CharlotteDlcShot.make_deathscythe(facing, dmg, at, level - 1, on_shot)]   # 5 .. 13 scythes, hurt enemies (row flags 0x80000022)
		SICKLE_MOON:
			return [CharlotteSickleMoon.make(facing, dmg, at, level - 1, follow)]
		PIERCING_BEAM:
			return [CharlottePiercingBeam.make(facing, dmg, at, level - 1, follow)]
		ICE_FANG:
			return [CharlotteIceFang.make(facing, dmg, at, level - 1)]
		THUNDERBOLT:
			return [CharlotteThunderbolt.make(facing, dmg, at, level - 1)]
		GHOST_CHASER:
			return [CharlotteGhostChaser.make(facing, dmg, at, targets)]
		SUMMON_GUNMAN, SUMMON_SKELETON:
			return CharlotteSummon.make_cast(id == SUMMON_SKELETON, facing, dmg, at, level - 1, on_shot)
		ICE_NEEDLE:
			return [CharlotteIceNeedle.make_spawner(facing, dmg, at, follow, on_shot)]
		FEATHERBLADES:
			return CharlotteFeatherblades.make_cast(facing, dmg, at, level - 1, who)
		FLAME_SHOT:
			return [CharlotteFlameShot.make(facing, dmg, at)]
		NIGHTMARE:
			return [CharlotteNightmare.make(facing, dmg, at)]
		DEMONSEED:
			return CharlotteDemonseed.make_cast(facing, dmg, at, level - 1, null, who)
		POISON_SPORES:
			return CharlottePoisonSpores.make_burst(facing, dmg, at, level - 1, null, who)
		ACID_BUBBLES:
			return [CharlotteAcidBubbles.make_emitter(facing, dmg, at, level - 1, follow, on_shot, who)]
		DEATHSCYTHE:
			return [CharlotteDeathscythe.make_spawner(facing, dmg, at, level - 1, on_shot)]
		DELTA_SPARK:
			return CharlotteDeltaSpark.make_cast(facing, dmg, at, level - 1)
		DARK_INFERNO:
			var di := AlucardDarkInferno.new()
			di.setup_spell(facing, dmg, at)   # spawn = cast point + (25 x dir, 0), the same wrapper offset
			return [di]
	return []
