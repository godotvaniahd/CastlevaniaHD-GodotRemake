# Tool: godot --headless --path godot --script res://tests/tools/enemy_stats_measure.gd
# Builds every stage in Normal and Hard and prints one line per kind of enemy: class directory, boss flag, live HP / ATK / DEF, resistances, and the stage's stat
# floats. Compare with EnemyParam (docs/COMBAT.md "Enemy stat setup").
extends SceneTree

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	for st: String in ["00_00", "00_01", "00_02", "00_03", "00_04", "00_05", "00_07", "00_08", "00_09", "00_10", "00_11"]:
		for hard: bool in [false, true]:
			var host := Node2D.new()
			root.add_child(host)
			var l := StageLoader.new()
			l.build(host, st, [{"char": 1, "color": 0}], 0, hard)
			for i in 3: await physics_frame
			var seen := {}
			for e in l.objs.all_enemies():
				if not is_instance_valid(e): continue
				var k := "%s\t%s\t%s\t%.3f\t%.3f\t%.3f\t%s\t%s" % [String(e.asset_dir).get_file(), e.get_script().resource_path.get_file(), e.boss, e.max_hp, e.base_atk, e.base_def, str(e.resist), str(e.param_record().get("name", ""))]
				seen[k] = int(seen.get(k, 0)) + 1
			for k: String in seen: print("E\t%s\t%s\t%d\t%s\t%s" % [st, "H" if hard else "N", seen[k], k, JSON.stringify(l.objs.data.get("statScale", {}))])
			host.queue_free()
			await process_frame
	quit()
