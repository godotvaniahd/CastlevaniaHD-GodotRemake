# Headless test: godot --headless --path godot --script res://tests/enemies/enemy_layer_stage_test.gd
# Which enemies the original draws in front of the players: every part on render layer 5 (Init vt+0xb0(5), joint models +0x38 = 5) against layer 3 below the
# player depth 15000 (docs/STAGES.md "Draw order"; list read from every Init in the exe 2026-12-27). suite-timeout: 200
extends SceneTree
var th := TestHarness.new(self)
const FRONT := ["enemy_death.gd", "enemy_fire_demon.gd", "enemy_sea_demon.gd", "enemy_thunder_demon.gd", "enemy_specter.gd", "enemy_white_dragon.gd", "enemy_bat.gd", "enemy_sniper.gd", "enemy_puppet.gd",
	"enemy_man_eating_plant.gd", "enemy_aliorumnas.gd", "enemy_frozen_shade.gd", "enemy_ectoplasm.gd", "enemy_imp.gd", "enemy_last_bomb.gd", "enemy_witch.gd", "enemy_harpy.gd"]
const BACK := ["enemy_skeleton.gd", "enemy_axe_knight.gd", "enemy_fleaman.gd", "enemy_bone_pillar.gd", "enemy_minotaur.gd", "enemy_merman.gd", "enemy_une.gd", "enemy_treant.gd",
	"enemy_persephone.gd", "enemy_yorick.gd", "enemy_menace.gd", "enemy_gurkha_master.gd", "enemy_final_guard.gd", "enemy_dullahan.gd", "enemy_gergoth.gd", "enemy_mum.gd"]

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var seen := {}
	for id in ["00_00", "00_01", "00_02", "00_03", "00_04", "00_05", "00_07", "00_08"]:
		var host := Node2D.new()
		root.add_child(host)
		var l := StageLoader.new()
		l.build(host, id, [{"char": 1, "color": 0}], 0, false)
		for i in 5: await physics_frame
		for e in l.objs.static_enemies:
			var nm: String = (e.get_script() as Script).resource_path.get_file()
			if nm == "enemy_eye.gd" and not seen.has(nm) and e.state == EnemyEye.S_DORMANT:
				seen[nm] = true
				_eye(e)
			if seen.has(nm) or not (nm in FRONT or nm in BACK): continue
			seen[nm] = true
			var zs := []
			_walk(e, zs)
			var lo: int = zs.min()
			var hi: int = zs.max()
			if nm in FRONT: th.check("%s: every part in front of the players" % nm, lo > DrawOrder.PLAYER + 5, "%d..%d" % [lo, hi])
			else: th.check("%s: every part behind the players" % nm, hi < DrawOrder.PLAYER, "%d..%d" % [lo, hi])
		host.free()
		await process_frame
	th.check("all enemies seen", seen.size() == FRONT.size() + BACK.size() + 1, str((FRONT + BACK).filter(func(n): return not seen.has(n))))
	th.finish()

func _eye(e: EnemyEye) -> void:   # 0x822cc4a8 state 1: layer 3 while it waits, layer 5 from the update it wakes
	e.set_physics_process(false)
	e.sub = 1
	e.aggro = false
	e.target = null
	e.param_wake = false
	e._think(1.0 / 60.0)
	th.check("Peeping Eye asleep: behind the players", e.z_index == DrawOrder.ENEMY, str(e.z_index))
	e.aggro = true
	e._think(1.0 / 60.0)
	th.check("Peeping Eye awake: in front of the players", e.z_index == DrawOrder.FRONT, str(e.z_index))

func _walk(n: Node, zs: Array) -> void:
	if n is Sprite2D or n is AnimatedSprite2D: zs.append(DrawOrder.effective_z(n))
	for c in n.get_children(): _walk(c, zs)
