# RB driver for Soma's guardian soul (host controller 0x824501d0, called from 0x82450130; docs/SOULS.md "Guardian souls (RB)").
# CONFIRMED (2026-10-23, re/xe_decompiled.c): equip word 12 holds the soul; it acts only for a soul with effect class o0c 5, 9 or 14. Each frame, on the
# pressed-this-frame bit 8 (RB; pressed word vt+0x43c()[+4]): inactive -> start when MP >= max(cost * dt, 1.0) and the player can act (vt+0x238, INFERRED alive);
# the effect is created through the soul dispatcher 0x82487ef8 (category 0, as for B) with type = level - 1; active -> release the effect (vt+0x5c).
# So RB is a TOGGLE, not a hold. While active every frame: MP -= cost * dt (cost = soulset o2a per second, vt+0x94); when MP < cost * dt the effect is released and
# the player's vt+0x234(1.5) is called (a user release calls it with 0.5; meaning open, probably an MP regen wait).
# Open: classes 9 and 14 effects (no chapter 1 soul uses them), Medusa Head / Final Guard (classes 10 / 13: the driver does nothing for them), the vt+0x234 call.
class_name SomaGuardian extends Node
const CLASSES := [5, 9, 14]
const IDX_BAT := 0x21          # summon variant 4 (0x82577520: id 0x21)
const IDX_GHOST := 0x12        # summon variant 5 (class 0x8257adf8)
const IDX_DEATH := 2           # Death soul (record index 2, class 14): throws CharlotteDeathscythe variant 1 (death.md DS-1..4)
const IDX_PERSEPHONE := 0x29    # class 9: the vacuum (SomaSoulPersephone, SO-E6)
const IDX_BRAUNER := 5          # class 14: the ink painter (SomaSoulBrauner, SO-B2-3)
const IDX_BUER := 0x25         # the fireball ring (SomaSoulBuer, SO-B2-4)
const IDX_WHITE_DRAGON := 0x2b  # class 5: the dragon (SomaSoulWhiteDragon, SO-B2-5)
const IDX_GAIBON := 0x39       # SO-B2-16 (DLC)
const IDX_R_BAT := 0x3e        # SO-B2-19
const IDX_R_RAVEN := 0x40
const IDX_R_GHOST := 0x42      # SO-B2-21
const IDX_SKELE_DRAGON := 0x48 # SO-B2-26
const IDX_R_REAPER := 0x4e     # SO-B2-31
const BUILT := [IDX_BAT, IDX_GHOST, IDX_DEATH, IDX_PERSEPHONE, IDX_BRAUNER, IDX_BUER, IDX_WHITE_DRAGON, IDX_GAIBON, IDX_R_BAT, IDX_R_RAVEN, IDX_R_GHOST, IDX_SKELE_DRAGON, IDX_R_REAPER]
const KEY := 6                 # re-hit key: the RB request kind (+0x260 = 6)

var player: Node2D
var world: Node2D = null
var stage: StageObjects = null
var enemies: Array = []
var souls: SomaSouls
var soul_attack: SomaSoulAttack = null   # intel()
var active := false
var bats: Array = []
var rehit := {}
var last_open := 0
var started_id := 0
var state_skill: SomaGuardSkill = null   # Final Guard / Medusa Head / R. Medusa player states (SO-B2-6 / 7)

func setup(p: Node2D, w: Node2D, s: SomaSouls, sa: SomaSoulAttack = null) -> void:
	player = p
	world = w
	souls = s
	soul_attack = sa

static func drives(id: int) -> bool:
	return id != 0 and SomaSouls._f(SomaSouls.row(id), SomaSouls.COL_CLASS) in CLASSES

static func is_built(id: int) -> bool:
	return SomaSouls.local_index(id) in BUILT

func _targets() -> Array:
	var out := enemies.duplicate()
	if stage != null:
		out.append_array(stage.all_enemies())
	return out

func _owner_point() -> Vector2:
	return player.target_point() if player.has_method("target_point") else player.position

func cost() -> float:
	return souls.bullet_cost(souls.guardian)

const REUSE_OFF := 0.5     # vt+0x234 from 0x824501d0: switched off with RB (0x82103838)
const REUSE_EMPTY := 1.5   # ... ended because the MP ran out (0x821c67c8)
var reuse_t := 0.0         # dllSoma obj+0x304, counted down every update

func can_act() -> bool:   # vt+0x238 0x830a54b0: the reuse timer is 0
	return reuse_t <= 0.0 and not ("dead" in player and player.dead)

# One frame of 0x824501d0: the RB press (toggle), then the drain of an active effect.
func frame(dt: float, pressed: bool) -> void:
	if not is_instance_valid(player):   # SO-G2: the RB familiar / state ends with its owner (a driver kept in the world outlives a freed player)
		_owner_gone()
		return
	var id := souls.guardian
	reuse_t = maxf(reuse_t - dt, 0.0)
	if drives(id):
		var c := cost() * dt
		if pressed:
			if not active:
				if player.mp_available() >= maxf(c, 1.0) and can_act():
					if is_built(id):
						_start(id)
					else:
						last_open = id
			else:
				_stop()
				reuse_t = REUSE_OFF
		if active:
			if c <= player.mp_available():
				player.spend_mp(c)
			else:
				_stop()
				reuse_t = REUSE_EMPTY
	elif active:
		_stop()
	_state_frame(dt, id)
	_step_bats(dt)

func _start(id: int) -> void:
	for b in bats:   # objects still leaving from the last time are removed at once (0x82487e90)
		if is_instance_valid(b):
			b.queue_free()
	bats.clear()
	active = true
	started_id = id
	var v: int = SomaSoulAttack.CAST_VOICE.get(SomaSouls.local_index(id), 0)   # 0x824501d0: vt+0x45c(3, local soul), always: only Bat and Ghost have one
	if v != 0:
		SePlayer.voice(v, player.position, player)
	var level := souls.fire_level(id)
	var facing: int = player.facing if "facing" in player else 1
	var dmg := souls.soul_damage(id, soul_attack.intel() if soul_attack != null else SomaSoulAttack.INT_BASE)
	if SomaSouls.local_index(id) == IDX_DEATH:
		_start_death(level, facing, dmg)
		return
	if SomaSouls.local_index(id) == IDX_PERSEPHONE:
		_start_persephone(level, facing)
		return
	match SomaSouls.local_index(id):
		IDX_GAIBON:
			_start_gaibon(level, facing, dmg)
			return
		IDX_R_BAT, IDX_R_RAVEN, IDX_R_GHOST:
			_start_fc_familiars(SomaSouls.local_index(id), level, facing, dmg)
			return
		IDX_BRAUNER:
			_start_brauner(dmg)
			return
		IDX_SKELE_DRAGON:
			_start_skele_dragon(level, facing, dmg)
			return
		IDX_R_REAPER:
			_start_reaper(level, facing, dmg)
			return
		IDX_BUER:
			_start_buer(level, facing)
			return
		IDX_WHITE_DRAGON:
			_start_dragon(facing, dmg)
			return
	var count := SomaSoulBat.count_for(level - 1)
	var ghost := SomaSouls.local_index(id) == IDX_GHOST
	for i in count:
		var b: Node2D = SomaSoulGhost.new() if ghost else SomaSoulBat.new()
		b.owner_point = _owner_point
		b.targets = _targets
		b.owner_facing = func() -> int: return player.facing if "facing" in player else 1
		b.stage_hit = stage.hit if stage != null else null
		b.setup_bat(i + 1, count, facing, dmg, _owner_point())
		_world_add(b)
		bats.append(b)

## Adds one of the driver's objects to the world. Survival online: recorded for the other consoles (the driver steps it here, a ReplayStepper there; RP-1 batch B).
func _world_add(o: Node2D) -> void:
	if world == null:
		return
	AttackReplay.record_shot(player, o, KEY, float(o.get_meta("rehit_time", _rehit())), true)
	world.add_child(o)

func _rehit() -> float:
	return SomaSouls.rehit_clamp(SomaSouls.rehit_time(started_id)) if started_id != 0 else 0.0

func _stop() -> void:
	active = false
	for b in bats:
		if is_instance_valid(b):
			AttackReplay.record_release(player, b)
			b.release()

func _step_bats(dt: float) -> void:
	for e in rehit.keys():
		if not is_instance_valid(e):
			rehit.erase(e)
			continue
		for k in rehit[e].keys():
			rehit[e][k] -= dt
			if rehit[e][k] <= 0.0:
				rehit[e].erase(k)
	bats = bats.filter(func(b): return is_instance_valid(b) and not b.dead)
	var rt := _rehit()
	for b in bats:
		if not (b is CharlotteSpellObj):   # the Death scythes step themselves
			var hovering: bool = (b is SomaSoulWhiteDragon or b is SomaSoulSkeleDragon) and b.state == 1
			b.step(dt)
			if hovering and b.state == 2:
				AttackReplay.record_bite(player, b)
		if b.dead:
			continue
		if b is SomaSoulBrauner and stage != null:
			b.strike_shots(stage.bones)   # BR-B3
		if b is CharlotteDeathscythe:
			_scythe_vs_shots(b)
			if b.dead or b.state >= 4:
				continue
		for e in _targets():
			if not is_instance_valid(e) or e.removed or not e.visible or e.hp <= 0.0 or (e.has_method("hittable") and not e.hittable()):
				continue
			if e is PvpTarget and b.has_meta(AttackReplay.OWNED):
				continue   # recorded for the other consoles: judged on the victim's console (RP-2)
			var lst: Dictionary = rehit.get(e, {})
			if lst.get(KEY, 0.0) > 0.0:
				continue
			var rects: Array = b.hit_rects()
			var bi := HitCheck.first_hurt(rects, e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes())
			if bi >= 0:
				if e.has_method("hittable_by") and not e.hittable_by(player):   # room lock: a familiar's hit belongs to its owner player (0x82248c48 resolves owner +0xa4)
					continue
				HitCheck.mark_part(e, bi)
				CharacterSpells.mark_shot_contact(e, b, rects, player)
				var dealt := HitCheck.strike(e, b.power, int(b.get_meta("hit_flags", 0)), [player])
				if dealt > 0.0 and player.has_method("on_dealt_damage"):
					player.on_dealt_damage()   # SO-P3 Succubus (message 0x114)
				lst[KEY] = float(b.get_meta("rehit_time", rt))
				rehit[e] = lst
				if b is SomaSoulPersephone:
					b.heal_acc += 1.0   # SO-G12: contact slot 0x8252cf98, the tier record scale (1.0 at tier 0)
				if CharacterSpells._is_guard(e, bi) and b.has_method("_on_solid"):
					b.set_meta("guard_shape", (e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes())[bi])
					b._on_solid()
				elif b.has_method("on_hit"):
					b.on_hit(e)   # DS-6: the Death scythe bursts on its first enemy contact (the hit has landed)
				if b.dead:
					break

# The driver leaves with its player: the objects it still steps (bats, ghosts, the Persephone vacuum) would be orphaned in the world, so they go too.
func _exit_tree() -> void:
	for b in bats:
		if is_instance_valid(b) and b.has_method("release"):
			b.release()
		if is_instance_valid(b) and not b.is_queued_for_deletion():
			b.queue_free()
	bats = []

func _owner_gone() -> void:
	if state_skill != null and is_instance_valid(state_skill):
		state_skill.queue_free()
	state_skill = null
	if not is_queued_for_deletion():
		queue_free()   # _exit_tree frees the familiars / objects it still steps

func _physics_process(dt: float) -> void:
	frame(minf(dt, Player.DT_MAX), InputMap.has_action("guardian") and GameInput.just("guardian"))

# Death soul (DS-1): the holder throws scythes; the holder is in `bats` (released by the RB toggle), its scythes join `bats` for the hit walk only.
func _start_death(level: int, facing: int, dmg: float) -> void:
	var h := SomaSoulDeath.new()
	h.setup_holder(level, facing, dmg)
	h.owner_point = _owner_point
	h.targets = _targets
	h.owner_node = player
	h.world = world
	h.player_targets = _other_players
	h.on_scythe = _on_scythe
	h.attach()
	bats.append(h)

func _on_scythe(s: Node2D) -> void:
	bats.append(s)
	if s is CharlotteDeathscythe:   # Survival online: the other consoles replay this scythe (RP-1) and break their own copy (RP-3)
		AttackReplay.record_scythe(player, s, SomaSouls.rehit_clamp(SomaSouls.rehit_time(started_id)))

# Persephone (SO-E6): one vacuum at Soma's feet; its power is Brauner's soul row at type = tier (the compiled soulset index 5), flags 0x80000042, re-hit 30 f.
func _start_persephone(level: int, facing: int) -> void:
	var tier := 0 if level - 1 <= 3 else (1 if level - 1 < 8 else 2)
	var intel := soul_attack.intel() if soul_attack != null else SomaSoulAttack.INT_BASE
	var v := SomaSoulPersephone.new()
	v.setup_vacuum(tier, facing, souls.soul_damage_at(SomaSoulPersephone.POWER_LOCAL, tier, intel))
	v.feet_point = func() -> Vector2: return player.beam_feet_point() if player.has_method("beam_feet_point") else player.position
	v.owner_facing = func() -> int: return player.facing if "facing" in player else 1
	v.owner_gone = func() -> bool: return not is_instance_valid(player) or ("dead" in player and player.dead)
	v.enemy_shots = func() -> Array: return stage.bones if stage != null else []   # SO-P7-8
	v.heal_owner = func(amt: int) -> void:
		if is_instance_valid(player) and player.has_method("heal_int"):
			player.heal_int(amt)
	_world_add(v)
	bats.append(v)

# Survival or a possessed owner: the scythes seek the nearest other player (death.md "Throw slot").
func _other_players() -> Array:
	var out: Array = []
	var possessed: bool = player.get("possessed_by") != null
	if stage != null and stage.session != null and (stage.session.survival() or possessed):
		for p in stage.session.players:
			if p != player and is_instance_valid(p):
				out.append(p)
	return out

func _wire(o: Node2D) -> void:
	o.owner_point = _owner_point
	o.owner_gone = func() -> bool: return not is_instance_valid(player) or ("dead" in player and player.dead)
	_world_add(o)
	bats.append(o)

# Brauner (SO-B2-3): the ink painter; power = the soul row.
func _start_brauner(dmg: float) -> void:
	var v := SomaSoulBrauner.new()
	v.setup_painter(dmg)
	v.targets = _targets
	v.enemy_shots = func() -> Array: return stage.bones if stage != null else []   # BR-B1
	_wire(v)

# Buer (SO-B2-4): the fireball ring. Row quirk: power from Une's row (local 0xd) at Buer's type (buer.md "Row quirk").
func _start_buer(level: int, facing: int) -> void:
	var intel := soul_attack.intel() if soul_attack != null else SomaSoulAttack.INT_BASE
	var v := SomaSoulBuer.new()
	v.setup_ring(level, facing, souls.soul_damage_at(SomaSoulBuer.ROW_LOCAL, level - 1, intel))
	v.position = _owner_point()
	v.owner_facing = func() -> int: return player.facing if "facing" in player else 1
	_wire(v)

# White Dragon (SO-B2-5): the bite starts with Soma's weapon attack (meta flag set by SomaAttack.note_attack_started).
func _start_dragon(facing: int, dmg: float) -> void:
	var v := SomaSoulWhiteDragon.new()
	v.setup_dragon(facing, dmg)
	v.owner_facing = func() -> int: return player.facing if "facing" in player else 1
	v.dead_flag = func() -> bool: return "dead" in player and player.dead
	player.set_meta("weapon_attack_started", false)
	v.attack_flag = func() -> bool:
		var f: bool = player.get_meta("weapon_attack_started", false)
		player.set_meta("weapon_attack_started", false)
		return f
	_wire(v)

# SO-B2-16 Gaibon: one familiar launched from the body middle; the driver hands it Soma's point / facing and the enemy list.
func _start_gaibon(level: int, facing: int, dmg: float) -> void:
	var g := SomaSoulGaibon.new()
	g.setup_gaibon(facing, dmg, level, _owner_point())
	_wire_dll(g)

# SO-B2-19 / 21: 1 / 2 / 3 FC familiars (R. Vampire Bat, R. Raven, R. Ghost).
func _start_fc_familiars(li: int, level: int, facing: int, dmg: float) -> void:
	var kind := SomaSoulFcFamiliar.BAT if li == IDX_R_BAT else (SomaSoulFcFamiliar.RAVEN if li == IDX_R_RAVEN else SomaSoulFcFamiliar.GHOST)
	var count := SomaSoulFcFamiliar.count_for(level - 1)
	var lead: SomaSoulFcFamiliar = null
	for i in count:
		var f := SomaSoulFcFamiliar.new()
		f.setup_fam(kind, i + 1, count, facing, dmg, level)
		if lead == null:
			lead = f
		else:
			f.lead = lead
		_wire_dll(f)

# SO-B2-26 R. Skele-Dragon: the DLL neck (re-hit 0.75 - 0.05 (level - 1) s from the DLL); the bite starts with Soma's weapon attack like the White Dragon's.
func _start_skele_dragon(level: int, facing: int, dmg: float) -> void:
	var v := SomaSoulSkeleDragon.new()
	v.setup_dragon(facing, dmg, level)
	v.owner_facing = func() -> int: return player.facing if "facing" in player else 1
	v.dead_flag = func() -> bool: return "dead" in player and player.dead
	player.set_meta("weapon_attack_started", false)
	v.attack_flag = func() -> bool:
		var f: bool = player.get_meta("weapon_attack_started", false)
		player.set_meta("weapon_attack_started", false)
		return f
	_wire(v)

# SO-B2-31 R. Grim Reaper: an invisible emitter on Soma; its scythes join the driver's hit walk and outlive the release.
func _start_reaper(level: int, facing: int, dmg: float) -> void:
	var e := SomaSoulReaper.new()
	e.setup_soul(level, facing, dmg)
	e.on_shot = func(c: Node2D) -> void: _wire_dll(c)
	_wire_dll(e)

func _wire_dll(o: SomaDllShot) -> void:
	o.owner_point = _owner_point
	o.targets = _targets
	o.owner_facing = func() -> int: return player.facing if "facing" in player else 1
	o.stage_hit = stage.hit if stage != null else null
	_world_add(o)
	bats.append(o)

# DS-6: a variant-1 Death scythe also bursts on a breakable enemy shot (the shot takes the hit, as for a player shot region).
func _scythe_vs_shots(b: CharlotteDeathscythe) -> void:
	if stage == null or b.dead or b.state >= 4:
		return
	var rects: Array = b.hit_rects()
	if rects.is_empty():
		return
	for sh in stage.bones:
		if not is_instance_valid(sh) or not sh.has_method("take_player_hit") or ("dead" in sh and sh.dead):
			continue
		if CharacterSpells._overlaps(rects, sh.shapes() if sh.has_method("shapes") else [sh.hurt_rect()]):
			CharacterSpells.mark_shot_contact(sh, b, rects, player)
			sh.take_player_hit(b.power, int(b.get_meta("hit_flags", 0)), b.global_position)
			b.on_hit(sh)
			return

# SO-B2-6 / 7: the RB-hold soul states (Final Guard, Medusa Head, R. Medusa) are player states; this driver only starts them while RB is held.
func _state_frame(dt: float, id: int) -> void:
	if not is_instance_valid(player):
		_owner_gone()
		return
	if state_skill == null and player is Player:
		state_skill = SomaGuardSkill.new()
		add_child(state_skill)
		state_skill.setup_state(player, self)
		state_skill.targets = _targets
	if id == 0 or state_skill == null:
		return
	var li := SomaSouls.local_index(id)
	if li == SomaGuardSkill.LOCAL_FINAL_GUARD or li == SomaGuardSkill.LOCAL_MEDUSA or li == SomaGuardSkill.LOCAL_R_MEDUSA:
		state_skill.try_start(dt)
