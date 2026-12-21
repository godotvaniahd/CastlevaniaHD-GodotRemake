## Soma's bullet souls on B, Down+B, Left/Right+B, Up+B (roadmap M1/13, 38): the shared cast host (CharacterSpells) with Soma's soul
## slots (SomaSouls), the cast poses of dllSoma and one shot object per built soul (souls/). Every other soul is refused without taking MP
## (`last_open` names it). Rules and addresses: SOULS.md "Soul effects in Godot", "B cast in the DLL" and "Code notes: SomaSoulAttack".
class_name SomaSoulAttack extends CharacterSpells

const INT_BASE := 5.0             # Soma INT, player_default (COMBAT.md table)
const ENCHANT_INT := 0x20         # enchant stat id 37 (INT, INFERRED name) -> block +0x20
const IDX_GERGOTH := 1
const IDX_SKELETON := 0x17
const IDX_AXE := 8
const IDX_MERMAN := 0x22
const IDX_CAVE_TROLL := 0x1c
const IDX_SNIPER := 9
const IDX_FLEAMAN := 0x1f
const IDX_SPITTLE := 0xb
const IDX_UNE := 0xd
const IDX_PUPPET := 4
const IDX_GURKHA := 0x11          # SO-B2-1
const IDX_GUNMAN := 0x18          # SO-B2-2
const IDX_LEGION := 6             # SO-B2-10 (the boss laser in player mode)
const IDX_BEELZEBUB := 0x3b       # SO-B2-11 (DLC local)
const IDX_FISH_HEAD := 0x35        # SO-B2-12 .. 25: the DLC shot DLL souls (soma_dll_shot.gd)
const IDX_KILLER_FISH := 0x36
const IDX_UKOBACK := 0x37
const IDX_SLOGRA := 0x38
const IDX_WARG := 0x3a
const IDX_BLACK_KNIGHT := 0x3c
const IDX_FISH_MAN := 0x41
const IDX_HUNCHBACK := 0x44
const IDX_EAGLE := 0x45
const IDX_LEOPARD := 0x46
const IDX_R_SKELETON := 0x47
const IDX_DISC := 0x1d             # SO-B1 (base soul)
const IDX_ZOMBIE := 0x49           # SO-B2-27 .. 41 (DLC locals)
const IDX_PHANTOM_BAT := 0x4a
const IDX_QUEEN_MEDUSA := 0x4b
const IDX_MUMMY_MAN := 0x4c
const IDX_COUNT := 0x4f
const IDX_HELLMONT := 0x51
const IDX_FLOWER := 0x52
const IDX_MASK := 0x53
const IDX_PEEPILLARY := 0x54
const IDX_GYROPYRE := 0x55
const IDX_DECAPICLOPS := 0x56
const IDX_RYUKOTSUKI := 0x57
const IDX_OXOCUTIONER := 0x58
const IDX_CHIMYRIAD := 0x59
const LEGION_OFFSET := Vector2(16.0, -6.0)   # from Soma's body middle
const LEGION_FLAGS := 0x80020902
const BUILT := [IDX_SKELETON, IDX_AXE, IDX_MERMAN, IDX_SNIPER, IDX_FLEAMAN, IDX_SPITTLE, IDX_UNE, IDX_GERGOTH, IDX_PUPPET, IDX_GURKHA, IDX_GUNMAN, IDX_LEGION, IDX_BEELZEBUB,
	IDX_FISH_HEAD, IDX_KILLER_FISH, IDX_UKOBACK, IDX_SLOGRA, IDX_WARG, IDX_BLACK_KNIGHT, IDX_FISH_MAN, IDX_HUNCHBACK, IDX_EAGLE, IDX_LEOPARD, IDX_R_SKELETON,
	IDX_DISC, IDX_ZOMBIE, IDX_PHANTOM_BAT, IDX_QUEEN_MEDUSA, IDX_MUMMY_MAN, IDX_COUNT, IDX_HELLMONT, IDX_FLOWER, IDX_MASK, IDX_PEEPILLARY, IDX_GYROPYRE, IDX_DECAPICLOPS,
	IDX_RYUKOTSUKI, IDX_OXOCUTIONER, IDX_CHIMYRIAD]
const SHARED := SomaSoulCharlotte.LOCALS   # SO-S0: souls that reuse Charlotte / Alucard spell objects (soma_soul_charlotte.gd)
const ANIM_STAND := 0xef          # DLL anim ids -> p_soma via animmap.json: 24 / 26 / 78
const ANIM_AIR := 0xf0
const ANIM_HOLD := 0xdf
# Bullet soul cast voice: dllSoma vt+0x45c(3, local soul) `0x830a14d0` (CONFIRMED); variant -> VX_SOM_WAZA11..22 by the cue table 0x83092b48.
const CAST_VOICE := {0x12: 0x1e, 0x21: 0x1e, 0xf: 0x23, 3: 0x29, 1: 0x21, 0x15: 0x26, 7: 0x25, 0x28: 0x25, 8: 0x20, 0x11: 0x20, 0x1d: 0x20,
	0x1f: 0x22, 0x27: 0x24, 0x33: 0x28}
const OPD_FALLBACK := {0xef: [24, 40.0], 0xf0: [26, 37.0], 0xdf: [78, 59.0]}   # [p_soma anim, ticks] when the sprite is not loaded (tests)

var souls := SomaSouls.new()
static var _animmap = null

static func is_built(id: int) -> bool:
	var li := SomaSouls.local_index(id)
	return li in BUILT or li in SHARED

func _base_int() -> float:
	return INT_BASE + float(souls.enchant_stats().get(ENCHANT_INT, 0))

func reveals_walls() -> bool:
	return souls.reveals_walls()

func soul_slots() -> SomaSouls:
	return souls

# The slot's soul: refused with no soul for the direction or a soul whose effect is not built. MP is taken at once on an accepted request
# (CONFIRMED: soulset o2a, 0x82450c88), then the cast state starts.
func _request(dir: int) -> bool:
	var slot := souls.bullet_slot_for(dir)
	if slot < 0:
		return false
	var id: int = souls.bullet[slot]
	if not is_built(id):
		last_open = id
		return false
	var cost := souls.bullet_cost(id)
	if player.mp_available() < cost:
		return false
	player.spend_mp(cost)
	var crouched: bool = _on_ground() and "crouching" in player and player.crouching
	if crouched and player.has_method("can_stand") and not player.can_stand():
		cast_dropped += 1   # 0x830abe68: soul kind from crouch needs obj+0x254; the host has paid already
		return true
	if gate != null and gate.attacking:
		gate.cancel()       # 0x830aac88 / 0x830aaea8: the pending soul kind restarts the attack state
	_begin(id, slot)
	return true

func _begin(id: int, slot: int) -> void:
	# Cast Enter (stand 0x830a15d8 / air 0x830a1ff0): no SE push; voice variant = DLL vt+0x45c(3, local soul) (0x830a14d0) written by 0x830ac380
	# (0 = silent). (The SE 0x186 played here before is pushed only by the co-op combo Enter 0x830a9eb8, state 0x24; characters/soma.md 9.)
	var v: int = CAST_VOICE.get(SomaSouls.local_index(id), 0)
	if v != 0:
		SePlayer.voice(v, player.position, player)
	_start_cast()
	var li := SomaSouls.local_index(id)
	var hold := li == IDX_MERMAN or li == IDX_CAVE_TROLL
	var aid := ANIM_HOLD if hold else (ANIM_AIR if cast_air else ANIM_STAND)
	_resolve_anim(aid)
	cast_pending = {"id": id, "slot": slot}
	if hold:   # Enter pushes it at once (0x830ab720(id, 3, 0, 1 | 4, ...)), released at the cast end
		cast_held = _push()

## Hurt / knock / dead during the cast = the blocked state: held objects (Merman holder) are removed the next frame through the base vt+0x58, WITHOUT release() (no swell / fade,
## no more shots; art/README.md "Soma's pushes by slot", SO-P5-4). Floor lost / landing / anim end keep the release (base class).
func _cast_step(dt: float) -> void:
	if ("hurt_t" in player and player.hurt_t > 0.0) or ("knock" in player and player.knock) or ("dead" in player and player.dead):
		for h in cast_held:
			if is_instance_valid(h) and h.has_method("host_blocked"):
				h.host_blocked()
		cast_held = []
	super._cast_step(dt)

func _resolve_anim(aid: int) -> void:
	var fb: Array = OPD_FALLBACK[aid]
	cast_opd = fb[0]
	cast_ticks = fb[1]
	if _animmap == null:
		var f := FileAccess.open("res://assets/players/animmap.json", FileAccess.READ)
		_animmap = JSON.parse_string(f.get_as_text()) if f != null else {}
	var m = _animmap.get("Soma", {}).get("map", [])
	if m.size() > aid and m[aid] != null:
		cast_opd = int(m[aid][0])
	_measure_cast()

# Pushes the pending shot (dispatcher spawn): returns the made shots.
func _push() -> Array:
	var c := cast_pending
	cast_pending = {}
	var id: int = c.id
	var slot: int = c.slot
	var facing: int = player.facing if "facing" in player else 1
	var level := souls.fire_level(id)
	var dmg := souls.soul_damage(id, intel())
	var pos := cast_origin()
	var key := slot + 2               # +0x9f = slot kind (DLL push 0x830ab720 param_8 = +0x260, host 0x8244ca98 -> +0x68)
	var made: Array = []
	var li := SomaSouls.local_index(id)
	if li in SHARED:
		return _push_shared(li, id, key, level, facing, dmg, pos)
	var n := SomaSoulSniper.count_for(level - 1) if li == IDX_SNIPER else (1 + SomaSoulSkeleton.extra_bones(level) if li == IDX_R_SKELETON else 1)
	for i in n:
		var shot: Node2D
		match li:
			IDX_SKELETON: shot = SomaSoulShot.new()
			IDX_AXE: shot = SomaSoulAxe.new()
			IDX_MERMAN: shot = SomaSoulMerman.new()
			IDX_SNIPER: shot = SomaSoulSniper.new()
			IDX_FLEAMAN: shot = SomaSoulFleaman.new()
			IDX_SPITTLE: shot = SomaSoulSpittle.new()
			IDX_UNE: shot = SomaSoulUne.new()
			IDX_GERGOTH: shot = SomaSoulGergoth.new()
			IDX_PUPPET: shot = SomaSoulPuppet.new()
			IDX_GURKHA: shot = SomaSoulGurkha.new()
			IDX_GUNMAN: shot = SomaSoulGunman.new()
			IDX_BEELZEBUB: shot = SomaSoulBeelzebub.new()
			IDX_FISH_HEAD: shot = SomaSoulFishHead.new()
			IDX_KILLER_FISH: shot = SomaSoulKillerFish.new()
			IDX_UKOBACK: shot = SomaSoulUkoback.new()
			IDX_SLOGRA: shot = SomaSoulSlogra.new()
			IDX_WARG: shot = SomaSoulWarg.new()
			IDX_BLACK_KNIGHT: shot = SomaSoulBlackKnight.new()
			IDX_FISH_MAN: shot = SomaSoulFishMan.new()
			IDX_HUNCHBACK: shot = SomaSoulHunchback.new()
			IDX_EAGLE: shot = SomaSoulEagle.new()
			IDX_LEOPARD: shot = SomaSoulLeopard.new()
			IDX_R_SKELETON:
				shot = SomaSoulSkeleton.new()
				shot.setup_child(i)
			IDX_LEGION: shot = _make_legion(facing, dmg)
			IDX_DISC: shot = SomaSoulDisc.new()
			IDX_ZOMBIE: shot = SomaSoulZombie.new()
			IDX_PHANTOM_BAT: shot = SomaSoulPhantomBat.new()
			IDX_QUEEN_MEDUSA: shot = SomaSoulQueenMedusa.new()
			IDX_MUMMY_MAN: shot = SomaSoulMummyMan.new()
			IDX_COUNT: shot = SomaSoulCount.new()
			IDX_HELLMONT: shot = SomaSoulHellmont.new()
			IDX_FLOWER: shot = SomaSoulFlower.new()
			IDX_MASK: shot = SomaSoulMask.new()
			IDX_PEEPILLARY: shot = SomaSoulPeepillary.new()
			IDX_GYROPYRE: shot = SomaSoulGyropyre.new()
			IDX_DECAPICLOPS: shot = SomaSoulDecapiclops.new()
			IDX_RYUKOTSUKI: shot = SomaSoulRyukotsuki.new()
			IDX_OXOCUTIONER: shot = SomaSoulKatana.new()
			IDX_CHIMYRIAD: shot = SomaSoulChimyriad.new()
		if li != IDX_LEGION:
			shot.setup_soul(level, facing, dmg)
		if shot is SomaSoulGurkha:
			shot.owner_point = func(): return player.target_point() if is_instance_valid(player) and not ("dead" in player and player.dead) else null
		if shot is SomaDllShot or shot is SomaSoulBeelzebub:
			shot.targets = _targets
			if shot is SomaDllShot:
				shot.shot_owners = _shot_owners
		if shot is SomaSoulKillerFish and "in_water_at" in player and player.in_water_at.is_valid():
			shot.water_at = player.in_water_at   # SO-G10: the full stage water test of 0x823c2340 (sluice colliders + tile bit 0x08)
		if shot is SomaSoulDisc or shot is SomaSoulRyukotsuki:   # the owner's body middle each frame (null once the caster is freed)
			shot.owner_point = func() -> Variant: return player.target_point() if is_instance_valid(player) else null
		if shot is SomaSoulKatana:   # the owner's feet point (0x82448998)
			shot.feet_point = func() -> Variant:
				if not is_instance_valid(player):
					return null
				return player.beam_feet_point() if player.has_method("beam_feet_point") else player.position
		if "owner_player" in shot:
			shot.owner_player = player
		if "follow" in shot:
			shot.follow = cast_origin
		if (shot is SomaSoulUne or shot is SomaSoulFleaman) and stage != null:
			shot.stage_hit = stage.hit
		if shot is SomaSoulGunman and stage != null:
			shot.pre_hit = stage.hit
		if shot is SomaSoulShot and stage != null:
			shot.pre_hit = stage.hit   # SO-P6-2: the bone ctor sets shell +0x15e = 1
		if shot is SomaSoulGergoth and StageSession.survival():
			shot.guard_regions = _other_guards   # the player-owned beam stops at another player's guard box only in Survival (0x824b6270)
		if "owner_gone" in shot:
			if shot is SomaSoulGergoth:   # owner block 0x82451df8 (SO-P6-4): dead, untouchable or in a victim re-hit list (a hit on Soma)
				shot.owner_gone = func():
					if "dead" in player and player.dead:
						return true
					if "ailments" in player and player.ailments != null and player.ailments.untouchable():
						return true
					return "damage" in player and player.damage != null and not player.damage.rehit_list.is_empty()
			else:
				shot.owner_gone = func(): return "dead" in player and player.dead
		if shot is SomaSoulSniper:
			shot.place(i + 1, pos)
		elif shot.has_method("place"):
			shot.place(pos)
		elif shot is SomaSoulAxe:
			shot.position = pos + SomaSoulAxe.SPAWN_OFFSET
		elif shot is SomaSoulMerman:
			shot.position = pos + Vector2(SomaSoulMerman.OFFSET.x * facing, SomaSoulMerman.OFFSET.y)
			shot.stage_hit = stage.hit if stage != null else null
			shot.hold = -1.0   # released by the cast end (_end), not by its own timer
		else:
			shot.position = pos
		made.append(shot)
	var rt := SomaSouls.rehit_time(id)
	for i in made.size():
		var m = made[i]
		var dll: bool = m is SomaDllShot or m is SomaSoulFcFamiliar   # SO-G14: DLL shot children are spawned with slot kind 0 (key 2, one entry per target for every child of every cast); the index-0 cast object keeps slot + 2
		if "on_shot" in m:
			m.on_shot = func(child: Node2D) -> void:
				if li == IDX_MERMAN:
					# The water child always uses Splash Needle, including Soma's casts.
					CharlotteShot.tag(child, CharlotteShot.SPLASH_NEEDLE)
				elif li == IDX_SNIPER or li == IDX_SPITTLE:
					_set_soul_contact(child, id)
				_add_shot(child, 2 if dll else key, rt)
		if li in [IDX_GERGOTH, IDX_AXE, IDX_UNE, IDX_FLEAMAN]:
			_set_soul_contact(m, id, 8 if li == IDX_AXE else 0)
		_add_shot(m, key if (i == 0 or not dll) else 2, rt)
		if m is SomaSoulShot:
			AttackReplay.record_bone(player, m, rt, key)   # Survival online: the other consoles replay this bone and judge it on the victim's console (RP-1 / RP-2)
	return made

## Only objects whose damage initializer selects the cast soul use this row.
static func _set_soul_contact(shot: Node2D, id: int, extra: int = 0) -> void:
	var record: Dictionary = SomaSouls.row(id)
	set_shot_contact(shot, int(record.o12), int(record.o10), extra)

# SO-S0: the Charlotte / Alucard spell objects of a soul cast. Later shots of a spawner (needles, bubbles) are tagged and handed to the host here.
func _push_shared(li: int, id: int, key: int, level: int, facing: int, dmg: float, pos: Vector2) -> Array:
	var rt := SomaSouls.rehit_time(id)
	if li == SomaSoulCharlotte.NOVA:
		dmg = SomaSoulCharlotte.nova_damage(level - 1, intel())   # glyph row 3, no mastery
	var late := func(c2: Node2D) -> void:
		if not c2.has_meta("hit_flags"):
			SomaSoulCharlotte.tag(c2, li)
		_add_shot(c2, key, rt)
	var made := SomaSoulCharlotte.make(li, facing, dmg, pos, level, Callable(self, "cast_origin"), late, Callable(self, "_targets"), player, key)
	for m in made:
		if "owner_player" in m:
			m.owner_player = player
		if m is CharlotteNightmare and stage != null:
			m.pre_hit = stage.hit   # SO-P6-2: Malachi's ctor sets shell +0x15e = 1
		if m is EnemyYorickSkull and stage != null:
			m.hit = stage.hit
			stage.bones.append(m)   # the owner's slide / dive kick re-kicks it through the shared hit walk (CharacterAttack.hit_targets)
		_add_shot(m, key, rt)
	return made

# SO-B2-10 Legion: the boss laser class in player mode (docs/attacks/soul/legion.md): origin = Soma's body middle + (16 dir, -6) every frame, axis (dir, 0) fixed for its life.
func _make_legion(facing: int, dmg: float) -> Node2D:
	var d := -1 if facing < 0 else 1
	var origin := func() -> Variant:
		if not is_instance_valid(player) or ("dead" in player and player.dead):
			return null
		var c: Vector2 = player.target_point() if player.has_method("target_point") else player.position
		return c + Vector2(LEGION_OFFSET.x * d, LEGION_OFFSET.y)
	var l := DllShotRegionLaser.make_player(dmg, LEGION_FLAGS, d, origin, stage.hit if stage != null else null)
	l.set_meta("hit_flags", LEGION_FLAGS)
	l.set_meta("knock_speed", 300.0)
	return l

## RP-4: the shield guard regions of every other living player (copies carry the sender's region).
func _other_guards() -> Array:
	var out: Array = []
	if stage == null or stage.session == null:
		return out
	for p in stage.session.players:
		if p != player and is_instance_valid(p) and not p.dead and p.guard_region().size != Vector2.ZERO:
			out.append(p.guard_region())
	return out

## SO-G4: the stage's tracked enemy shots with the enemy that made them (the shell search counts breakable ones and hands back their owner).
func _shot_owners() -> Array:
	var out: Array = []
	if stage != null and "shots" in stage:
		for rec in stage.shots:
			var n = rec.get("node")
			if is_instance_valid(n) and n.has_method("take_player_hit") and n.has_method("hurt_rect"):
				out.append({"node": n, "owner": rec.get("owner")})
	return out
