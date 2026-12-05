extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	SePlayer.enabled = false
	var checked := 0
	for chapter in 12:
		var id := "00_%02d" % chapter
		var dir := "res://assets/stage00" if chapter == 0 else "res://assets/stage" + id
		var hit: StageHit
		for difficulty in ["", "_hard"]:
			var path: String = dir + "/stage" + id + "_set" + difficulty + ".json"
			if not FileAccess.file_exists(path): continue
			var data = JSON.parse_string(FileAccess.get_file_as_string(path))
			for record in data.enemies:
				if record.name != "dula00": continue
				if hit == null: hit = StageHit.load_bin(dir + "/stage" + id + "_hit.bin")
				var m := EnemyDullahan.new()
				m.process_mode = Node.PROCESS_MODE_DISABLED
				m.position = Vector2(record.x, record.y); m.facing = 1 if int(record.flip) != 0 else -1
				m.hit = hit; m.is_solid = hit.point
				root.add_child(m)
				m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")))
				for frame in 8: m._physics_process(1.0 / 60.0)
				var point := m.anchor_point()
				th.check("real-map Dullahan contact %s%s at %s" % [id, difficulty, Vector2(record.x, record.y)], point != Vector2.INF and hit.ray_hit(point - Vector2(0, 2), point + Vector2(0, 4), 0x103), str(point))
				th.check("native skeleton world origin survives terrain correction", (m.position + m.jp.position).distance_to(m.jnt_point()) < 0.001)
				th.check("native head world position survives terrain correction", (m.position + m.head.spr.position).distance_to(m.head_pos) < 0.001)
				checked += 1
				m.free()
	th.check("examined actual Dullahan stage placements", checked > 0, str(checked))
	th.finish()
