# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/soma_souls_test.gd
# Soul slots (equip 8..11), absorb level, bullet ATK / MP, enchant stat, drop roll and soul id, bullet shot hits an enemy (roadmap M1/13, 38, 61).
extends SceneTree
var th := TestHarness.new(self)

# Stand-in for Player: mp, facing, mp_available / spend_mp as in player.gd.

# Stand-in for an enemy: hurt box 16x40 above its position, records hits.
class Dummy extends Node2D:
	var hp := 100.0
	var removed := false
	var hit_attacker: Node2D
	var hit_knock: float = -1.0
	var hit_from: Vector2
	var got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -40), Vector2(16, 40))]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		hp -= power
		return power

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"   # worktree without generated assets (main checkout)
	# Level = save nibble, capped at 9 (0x823ca6d8)
	th.check("level nibble 0 -> 0", SomaSouls.level_for(0) == 0)
	th.check("level nibble 5 -> 5", SomaSouls.level_for(5) == 5)
	th.check("level nibble 15 -> 9 (cap)", SomaSouls.level_for(15) == 9)

	# Skeleton (38): ATK 6 at level 1, 48 at level 9 (o22 / o24, cap o34 = 9)
	var sk := SomaSouls.row(38)
	th.check("skeleton row", int(sk.get("o2a", -1)) == 12, "MP %s" % sk.get("o2a"))
	th.check("skeleton ATK L1 = 6", SomaSouls.scaled(sk, 1) == 6)
	th.check("skeleton ATK L9 = 48", SomaSouls.scaled(sk, 9) == 48)
	th.check("skeleton ATK L5 = 27", SomaSouls.scaled(sk, 5) == 27)   # 6 + 42*4/8
	var souls := SomaSouls.new()
	th.check("starting bullet = Skeleton in B only", souls.bullet == [38, 0, 0, 0] and souls.enchant == 0)
	th.check("bullet cost 12", souls.bullet_cost(38) == 12.0)
	souls.absorb(38)
	souls.absorb(38)
	th.check("2 absorbs -> level 2, ATK 11", souls.level_of(38) == 2 and souls.bullet_atk(38) == 11, "atk %d" % souls.bullet_atk(38))
	for i in 12:
		souls.absorb(38)
	th.check("14 absorbs -> level 9 (cap)", souls.level_of(38) == 9 and souls.bullet_atk(38) == 48)

	# Slots: direction slot first; empty direction slot fires B only when B is the one bullet soul
	th.check("fallback: only B equipped, Down fires B", souls.bullet_slot_for(SomaSouls.SLOT_DOWN) == SomaSouls.SLOT_B)
	souls.bullet[SomaSouls.SLOT_DOWN] = 39
	th.check("Down slot filled: Down fires Down", souls.bullet_slot_for(SomaSouls.SLOT_DOWN) == SomaSouls.SLOT_DOWN)
	th.check("two bullets: empty Up fires nothing", souls.bullet_slot_for(SomaSouls.SLOT_UP) == -1)
	souls.bullet[SomaSouls.SLOT_B] = 0
	th.check("empty B with Down filled: B fires nothing", souls.bullet_slot_for(SomaSouls.SLOT_B) == -1)
	th.check("enchant equip word = 13", SomaSouls.ENCHANT_EQUIP_INDEX == 13)
	th.check("equip index table 8..11: Up = 9, Down = 11", SomaSouls.SLOT_COUNT == 4 and SomaSouls.SLOT_UP == 1 and SomaSouls.SLOT_DOWN == 3)

	# Enchant: Minotaur row 60 (stat 36 = STR -> +0x1c), 1 at level 1, 9 at level 9
	var es := SomaSouls.new()
	es.enchant = 60
	th.check("enchant L1 = +1 STR", es.enchant_stats() == {0x1c: 1}, str(es.enchant_stats()))
	es.absorbed[60] = 9
	th.check("enchant L9 = +9 STR", es.enchant_stats() == {0x1c: 9}, str(es.enchant_stats()))
	es.enchant = 38   # a bullet soul in the enchant slot is not a stat-up: nothing applies
	th.check("enchant slot ignores non-enchant rows", es.enchant_stats().is_empty())
	# Effective level by cap (0x823cace0): cap 3 -> 1..4, 5..8, 9; cap 5 -> (L-1)/2 + 1
	th.check("effective level cap 3: L4 -> 1, L5 -> 2, L9 -> 3", SomaSouls.effective_level(4, 3) == 1 and SomaSouls.effective_level(5, 3) == 2 and SomaSouls.effective_level(9, 3) == 3)
	th.check("effective level cap 5: L2 -> 1, L9 -> 5", SomaSouls.effective_level(2, 5) == 1 and SomaSouls.effective_level(9, 5) == 5)
	# Class 4 (row 45, stat 0x2c -> +0x64, min 1 max 3 cap 3): 1 at L1-4, 2 at L5-8, 3 at L9
	var e4 := SomaSouls.new()
	e4.enchant = 45
	th.check("class 4 L1 = +1 at 0x64", e4.enchant_stats() == {0x64: 1.0}, str(e4.enchant_stats()))
	e4.absorbed[45] = 5   # level 5
	th.check("class 4 L5 = +2", e4.enchant_stats() == {0x64: 2.0}, str(e4.enchant_stats()))
	e4.absorbed[45] = 9  # level 9
	th.check("class 4 L9 = +3", e4.enchant_stats() == {0x64: 3.0}, str(e4.enchant_stats()))
	# Class 6 (switch in 0x8245ede8, CONFIRMED 2026-10-24): row 28 stat 0x38 (k 9) -> +0x50; Zombie row 42 stat 0x37 (k 8) -> +0x54 (resist[9])
	var e6 := SomaSouls.new()
	e6.enchant = 28
	th.check("class 6 row 28 L1 = 5 at 0x50", e6.enchant_stats() == {0x50: 5}, str(e6.enchant_stats()))
	e6.absorbed[28] = 9
	th.check("class 6 row 28 L9 = 45 at 0x50", e6.enchant_stats() == {0x50: 45}, str(e6.enchant_stats()))
	var ez := SomaSouls.new()
	ez.enchant = 42
	th.check("Zombie (row 42, stat 0x37) L1 = 5 at 0x54", ez.enchant_stats() == {0x54: 5}, str(ez.enchant_stats()))
	# Class 7 (row 34, Succubus): S+0x70 = heal per damaging hit (SO-P3, soma_souls_1121_test.gd)
	var e7 := SomaSouls.new()
	e7.enchant = 34
	th.check("class 7 Succubus: +0x70 = 1.0 at L1", e7.enchant_stats() == {0x70: 1.0}, str(e7.enchant_stats()))

	# Drop roll: word 0x010203 -> b0 3, b1 2, b2 1 -> roll ((1+2)*3) % 1000 = 9
	th.check("roll 9 < 10 drops at rate 10", SomaSouls.drop_roll(0x010203, 10, 0, 0))
	th.check("roll 9 not < 5 at rate 5", not SomaSouls.drop_roll(0x010203, 5, 0, 0))
	th.check("one Soul Eater Ring: 5 -> 15", SomaSouls.drop_roll(0x010203, 5, 0, 1))
	th.check("LCK adds to the rate", SomaSouls.drop_roll(0x010203, 5, 5, 0))
	# Zombie EnemyParam record: soul index o26 = 27 -> record 27 = soulset 42 (CONFIRMED: item 1678)
	var zrec := {"o24": 0, "o26": 27, "o2c": 20}
	th.check("zombie soul = 42 at roll 9 (rate 20)", SomaSouls.kill_drop(zrec, 0x010203, 0, 0) == 42)
	th.check("no drop at rate 5", SomaSouls.kill_drop({"o24": 0, "o26": 27, "o2c": 5}, 0x010203, 0, 0) == 0)
	th.check("no drop without soul field", SomaSouls.kill_drop({"o24": 0, "o26": 0, "o2c": 20}, 0x010203, 0, 0) == 0)
	th.check("record 23 = Skeleton 38 (item 1674)", SomaSouls.kill_drop({"o24": 0, "o26": 23, "o2c": 20}, 0, 0, 0) == 38)

	# Shot: B fires, MP 12 taken at once, bone hits a dummy in front of Soma: damage 6 + (6/64 + 0.25) * INT 5 (0x82533878 category 0)
	var world := Node2D.new()
	root.add_child(world)
	var pl := TestPlayerStub.new()
	pl.position = Vector2(100, 200)
	world.add_child(pl)
	var d := Dummy.new()
	d.position = Vector2(160, 180)
	world.add_child(d)
	var atk := SomaSoulAttack.new()
	world.add_child(atk)
	atk.setup(pl, world, [d], null)
	var ok_req := atk.request(SomaSouls.SLOT_B)
	th.check("B request accepted and MP 12 spent", ok_req and pl.mp == 88.0, "mp %s" % pl.mp)
	var dt := 1.0 / 60.0
	for f in 12:   # cast state: the bone is pushed on the 12th update (state time >= 0.1835 s)
		atk._physics_process(dt)
	# Launch (exe 0x8248bbe0 / 0x8249dd88): vx +-60, vy -179.6 at tier 0; gravity vy += (9.8 + 10 + 5*tier) * T, T += dt first
	var sh: SomaSoulShot = atk.shots[0]
	th.check_eq("local bone contact", [sh.flags, sh.get_meta("hit_flags", 0), sh.get_meta("knock_speed", 0.0)], [0x80000042, 0x80000042, 150.0])
	th.check("bone launch = (+60, -179.6)", sh.vel == Vector2(60.0, -179.6), str(sh.vel))
	th.check("facing left launch = (-60, -179.6)", SomaSoulShot.launch_vel(-1) == Vector2(-60.0, -179.6))
	var fall := SomaSoulShot.new()
	fall.vel = SomaSoulShot.launch_vel(1)
	fall._physics_process(dt)
	th.check("first tick vy = -179.6 + 19.8 * dt", absf(fall.vel.y - (-179.6 + 19.8 * dt)) < 1e-4, str(fall.vel.y))
	var apex := 1   # the first tick above is already done
	for f in 60:
		if fall.vel.y >= 0.0:
			break
		fall._physics_process(dt)
		apex += 1
	# vy after n ticks = -179.6 + 0.33 * n(n+1)/2: first n with vy >= 0 is 33
	th.check("bone turns downward at tick 33", apex == 33, "tick %d vy %.2f" % [apex, fall.vel.y])
	fall.remove()
	for f in 120:
		for s in atk.shots.duplicate():
			if is_instance_valid(s):
				s._physics_process(dt)
		atk._physics_process(dt)
		if d.got.size() > 0:
			break
	th.check_eq("bone owner and knock", [d.hit_attacker == pl, d.hit_knock], [true, 150.0])
	th.check("bone hits dummy for 7.71875", d.got == [7.71875], str(d.got))
	await process_frame
	atk.shots = atk.shots.filter(func(s): return is_instance_valid(s) and not s.dead)
	th.check("bone flies on after the hit (vt+0x80 stub, 2026-10-23)", atk.shots.size() == 1)
	# No MP: refused, nothing spent
	pl.mp = 5.0
	th.check("refused without MP", not atk.request(SomaSouls.SLOT_B) and pl.mp == 5.0)

	th.finish()
