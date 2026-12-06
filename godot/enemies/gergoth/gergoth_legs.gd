class_name GergothLegs extends RefCounted
## Gergoth leggings (0x8229a6a8 / 0x8229a9f8 / 0x8229ceb8) and the player-hit entry (0x82290dd8 path), moved out of enemy_gergoth.gd (M10 P4).
## The armour pools and leg flags stay on EnemyGergoth.

var own: EnemyGergoth

func _init(o: EnemyGergoth) -> void:
	own = o

# 0x8229a6a8 / 0x8229a9f8: joint 6 (leg A) and 14 (leg B) show OPD frame 0x3d / 0x3e instead of their foot sprite, 8 pieces of that frame fly off, cue
# SE_EN_YOROI_SMALL_OUT. Debris launch values INFERRED (GergothLegDebris).
func _leggings_off() -> void:
	if own.jp == null:
		return
	own.jp.frame_override = {6: 0x3d, 14: 0x3e}
	for j in [6, 14]:   # the Draw slot draws the parts [1] / [2] after the skeleton (on top of every joint sprite)
		own.jp.sprites[j].z_index = 1
	own.jp._draw_sprites()
	SePlayer.play_cue("SE_EN_YOROI_SMALL_OUT", own.position)
	var parent := own.get_parent()
	if parent == null:
		return
	var mat := OpdLoader.make_material(own.asset_dir)
	for k in 2:
		var fr := 0x3d + k
		var path := "%s/frames/%03d.png" % [own.asset_dir, fr]
		if not ResourceLoader.exists(path):
			continue
		var f = own.jp.frames[fr]
		var d := GergothLegDebris.new()
		d.position = own.position + own.jp.joint_pos(6 if k == 0 else 14)
		var jj := 6 if k == 0 else 14
		var ja := float(own.jp.wa[jj]) * TAU / 65536.0
		d.setup(load(path), Vector2(f.ox, f.oy), mat, own.jp.flip, own.rng, -ja if own.jp.flip else ja, k, Callable(own, "_solid"))
		parent.add_child(d)
		own.leg_debris += 1

func _init_legs() -> void:
	if own.jp != null:
		own.jp.frame_override = {}
		for j in [6, 14]:
			if own.jp.sprites.size() > j:
				own.jp.sprites[j].z_index = own.jp.joint_draw_z(j)
	own.leg_a_broken = false
	own.leg_b_broken = false
	own.armour_a = own.max_hp * (EnemyGergoth.ARMOUR_FRAC_HARD if own.hard else EnemyGergoth.ARMOUR_FRAC)
	own.armour_b = own.armour_a
	own.hit_part = -1

func _break_legs() -> void:   # 0x8229a6a8 + 0x8229a9f8: both leggings come off together 
	if own.leg_a_broken and own.leg_b_broken:
		return
	own.leg_a_broken = true
	own.leg_b_broken = true
	own._leggings_off()
	own.legs_broken.emit()

# Hit on a leg (0x8229ceb8): the attack value is halved for the formula (fixed-% hits are not), x4 once that leg's armour is
# broken, at least 1; the damage also comes off that leg's armour pool and either pool at 0 breaks both.
func _leg_damage(d_full: float, flags: int, power: float, part: int, dragon_helm: Array, berserker: Array) -> float:
	var d := d_full
	if not (flags & CvDamage.FLAG_PERCENT):
		d = CvDamage.player_hits_enemy(power * EnemyGergoth.LEG_HALF, flags, own.def, own.max_hp, own.resist, dragon_helm, berserker, own.petrified)
	var is_a := part == EnemyGergoth.LEG_A
	if (is_a and own.leg_a_broken) or (not is_a and own.leg_b_broken):
		d *= EnemyGergoth.LEG_BROKEN_MULT
	if d > 0.0 and d < 1.0:
		d = 1.0
	if is_a and not own.leg_a_broken:
		own.armour_a -= d
	elif not is_a and not own.leg_b_broken:
		own.armour_b -= d
	if (is_a and not own.leg_a_broken and own.armour_a <= 0.0) or (not is_a and not own.leg_b_broken and own.armour_b <= 0.0):
		own._break_legs()
	return d

# Player hit (0x82290dd8 path): the phase rule keeps HP at 50 % or more until the floor break. Otherwise the same as EnemyBase.receive_hit.
func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if own.puppet: return own.forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if own.removed or own.hp <= 0.0:
		return 0.0
	var d := CvDamage.player_hits_enemy(power, flags, own.def, own.max_hp, own.resist, dragon_helm, berserker, own.petrified)
	if own.hit_part == EnemyGergoth.LEG_A or own.hit_part == EnemyGergoth.LEG_B:
		d = _leg_damage(d, flags, power, own.hit_part, dragon_helm, berserker)
	own.hit_part = -1
	if not own.broken:   # phase rule (docs/enemies/gergoth.md): clamp after damage, 0x82290dd8 / 0x8229d354
		d = minf(d, maxf(own.hp - own.max_hp * EnemyGergoth.FLOOR_HP, 0.0))
	own.hp = clampf(own.hp - d, 0.0, own.max_hp)
	if int(d) > 0:
		var hb := own.hurt_boxes()
		var at := own.position + Vector2(0, -40)
		if not hb.is_empty():
			at = Vector2(hb[0].get_center().x, hb[0].position.y)
		DamageNumber.spawn(own.get_parent(), at, int(d))
		SaveData.record_damage(int(d))   # Grimoire "Damage Dealt" (0x82248e90)
		SePlayer.play_cue(SePlayer.hit_cue(flags), at)
		var hp_at: Vector2 = hb[0].get_center() if not hb.is_empty() else at
		var hdir := Vector2(1.0 if own.target == null or own.position.x >= own.target.position.x else -1.0, 0.0)
		if BloodEffect.spawn(own.get_parent(), hp_at, hdir, flags, int(own.stats.get("record", {}).get("o4a", -1))) == null:   # 0x82228938 (EnemyBase.receive_hit)
			HitSpark.spawn(own.get_parent(), hp_at, flags)
	if own.hp > 0.0:
		own._apply_ailments(flags)
	if own.hp <= 0.0:
		own.kill()
	else:
		own._on_hit_alive()
	return d
