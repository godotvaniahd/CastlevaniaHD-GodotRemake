# Headless test: godot --headless --path godot/godot --script res://tests/gimmicks/gimmick_sounds_play_test.gd
# The landing sounds of gimmicks through the real stage: a real player falls onto every chandelier, the bell and the piano keys, and the cue starts (2026-12-28: never heard in 54 random runs, nobody had stood there).
extends SceneTree
var th := TestHarness.new(self)
const STAGES := ["00_01", "00_00"]
const JOBS := {"GimmickChandelier": "SE_GM_CHANDELIER", "GimmickBell": "SE_GM_CHURCH_CHIME", "GimmickPiano": "SE_GM_PIANO"}

func _init() -> void:
	create_timer(100.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var met := {}
	for id in STAGES:
		var host := Node2D.new()
		root.add_child(host)
		var l := StageLoader.new()
		l.build(host, id, [{"char": 1, "color": 0}], 0, false)
		var so: StageObjects = l.objs
		var p: Player = so.players[0]
		p.use_script = true
		for i in 10: await physics_frame
		for g: Variant in so.find_children("*", "", true, false):
			if not is_instance_valid(g): continue   # enemies and shots that ended meanwhile
			var sc: Script = g.get_script()
			var kind: String = sc.get_global_name() if sc != null else ""
			if not JOBS.has(kind): continue
			var spots := [g.position]
			if kind == "GimmickPiano": spots = range(0, 16, 3).map(func(i: int) -> Vector2: return Vector2(float(GimmickPiano.XOFF[i]) + GimmickPiano.BASE_X, GimmickPiano.NOTE_Y))
			var got := {}
			for at: Vector2 in spots:
				for dx in [0, 24, -24]:
					SePlayer.played.clear()
					p.hp = p.max_hp
					p.fx = at.x + dx; p.fy = at.y - 70.0; p.position = Vector2(p.fx, p.fy).floor(); p.vel = Vector2.ZERO; p.on_ground = false
					for i in 70:
						await physics_frame
						for q: String in SePlayer.played:
							if q.begins_with(JOBS[kind]): got[q] = true
			met[kind] = met.get(kind, 0) + 1
			th.check("%s %s at %s sounds when landed on: %s" % [id, kind, g.position, got.keys()], not got.is_empty())
		host.queue_free()
		await process_frame
		await process_frame
	th.check_eq("all three kinds met", met.size(), 3)
	th.finish()
