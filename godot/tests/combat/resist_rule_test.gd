# Headless test: godot --headless --path godot --script res://tests/combat/resist_rule_test.gd
# Damage core 0x82227b70 / helper 0x822283e8 (docs/COMBAT.md): how several element resistances combine (enemy side: a weakness overrides and weaknesses add up; player side:
# plain sum), whole-number attack power, the neutral look of a resisted hit (0x82246df0 -> 0x82228d38), the first poison bite (0x822417e0), the 255 cap (0x82240538).
extends SceneTree
var th := TestHarness.new(self)

func _res(a: int, b: int, c := 0) -> Array:
	return [a, b, c, 0, 0, 0, 0, 0, 0, 0, 0]

func _foe(res: Array, hp := 1000.0) -> EnemyBase:
	var e := EnemyBase.new()
	root.add_child(e)
	e.set_physics_process(false)
	e.max_hp = hp
	e.hp = hp
	e.resist = res
	e.def = 0.0
	return e

func _init() -> void:
	SePlayer.enabled = false
	await process_frame
	var got := []
	var want := []
	for r in [[-50, -50, 200], [-50, 0, 150], [0, -50, 150], [50, -50, 150], [-50, 50, 150], [100, -10, 110], [-10, 100, 110], [50, 0, 75], [100, 100, 1], [25, 50, 63], [-150, 0, 200]]:
		got.append(int(CvDamage.player_hits_enemy(100.0, 0x60, 0.0, 1000.0, _res(r[0], r[1]))))
		want.append(r[2])
	th.check_eq("RS-1 enemy side, two elements", got, want)
	th.check_eq("RS-1 three elements (50, -20, 40): the weakness stays", int(CvDamage.player_hits_enemy(100.0, 0xe0, 0.0, 1000.0, _res(50, -20, 40))), 120)
	th.check_eq("RS-1 player side: a plain sum", [[20, 30], [20, -30], [60, 60], [-20, -30]].map(func(r: Array) -> int: return int(CvDamage.enemy_hits_player(100.0, 0x60, 0.0, 0.0, 300.0, _res(r[0], r[1])))), [50, 110, 1, 150])
	# RS-3
	th.check_eq("RS-3 power 12.5, weakness 60: int(12 x 1.6) = 19; the same on a player", [int(CvDamage.player_hits_enemy(12.5, 0x20, 0.0, 1000.0, _res(-60, 0))), int(CvDamage.enemy_hits_player(12.5, 0x20, 0.0, 0.0, 300.0, _res(-60, 0)))], [19, 19])
	th.check_eq("RS-3 percent attack 12.5 on 300 HP: 36", int(CvDamage.enemy_hits_player(12.5, 0x10000, 0.0, 0.0, 300.0, [])), 36)
	# RS-2: [attack flags, resistances] -> cue
	var cues := []
	for c in [[0x20, _res(50, 0)], [0x20, _res(0, 0)], [0x120, [50, 0, 0, -50, 0, 0, 0, 0, 0, 0, 0]], [0x2020, _res(50, 0)], [0x20, _res(-50, 0)]]:
		var e := _foe(c[1])
		e.stats["record"] = {"o4a": 0}   # it bleeds (EnemyParam); without blood a slash is neutral (0x82228938)
		SePlayer.played.clear()
		e.receive_hit(100.0, c[0])
		cues.append(SePlayer.played.filter(func(s: String) -> bool: return s.begins_with("SE_HIT"))[0])
		e.queue_free()
	th.check_eq("RS-2 cues: resisted slash neutral, plain slash, slash masked -> fire, slash masked + curse bit neutral, weak slash", cues, [SePlayer.HIT_DEFAULT, SePlayer.hit_cue(0x20), SePlayer.hit_cue(0x100), SePlayer.HIT_DEFAULT, SePlayer.hit_cue(0x20)])
	# RS-4
	var pe := _foe([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -100], 100.0)
	pe.receive_hit(1.0, 0x4000)
	var h0: float = pe.hp
	var lost := []
	for i in 60 * 31:
		pe._tick_ailments(1.0 / 60.0)
		if i in [0, 50, 61, 60 * 31 - 1]: lost.append(int(h0 - pe.hp))
	th.check_eq("RS-4 poison: first point on the first tick, the second after 1 s, 30 in all", lost, [1, 1, 2, 30])
	pe.queue_free()
	# HARD-CAP
	var s := CvDamage.enemy_stats(100, 100, 20, false, 1, [1.0, 4.0, 1.0])
	var s2 := CvDamage.enemy_stats(100, 10, 255, true, 1, [1.0, 1.0, 2.0])
	var s3 := CvDamage.enemy_stats(100, 254, 255, false)
	th.check_eq("HARD-CAP: ATK and DEF stop at 255", [s.atk, s2.def, s3.atk, s3.def], [255.0, 255.0, 254.0, 255.0])
	th.finish()
