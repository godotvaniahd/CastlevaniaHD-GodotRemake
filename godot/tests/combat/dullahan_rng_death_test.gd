extends SceneTree
var th := TestHarness.new(self)

class BlockedPaths extends DullahanBody:
	func path_ok(_d: float, _dist: float) -> bool: return false

func _init() -> void:
	SePlayer.enabled = false
	var m := EnemyDullahan.new()
	m._bd = BlockedPaths.new(m)
	m.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(m)
	m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")))
	m._ensure_init()
	m._random_seeded = true; m.native_seed = 0
	for expected in [1, 1812433254, 1900727103]:
		th.check("native LCG word %s" % expected, m._random_word() == expected, str(m.native_seed))
	# Start seed = G + id + 1 (0x8223fbb0 -> 0x825c07c8): two consoles with the same world seed and object id draw the same words.
	var g := 0xfffffff0
	m.seed_stream(g, 0x20)
	th.check("stream start seed is G + id + 1 (32-bit wrap)", m.native_seed == ((g + 0x20 + 1) & 0xffffffff), str(m.native_seed))
	var first := [m._random_word(), m._random_word(), m._random_word()]
	m.seed_stream(g, 0x20)
	th.check("same G and id replay the same stream", [m._random_word(), m._random_word(), m._random_word()] == first)
	m.seed_stream(g, 0x21)
	th.check("another object id starts another stream", m._random_word() != first[0])
	var p := Node2D.new(); p.position = m.position + Vector2(140, 0); root.add_child(p)
	m.target = p; m.awake = true; m.facing = 1
	# Blocked jump uses RNG bit 3 without another path test; the blocked lunge
	# additionally requires a viable retreat path (which this fixture denies).
	for seed in [0, 2]:
		m.native_seed = seed; m.state = m.S_WAIT; m.atk_set = true; m.last_pick = 1
		m._decide()
		th.check("blocked jump random retreat seed %s" % seed, m.next_state == (m.S_BACK if seed == 2 else m.S_HEAD_ATK), str(m.next_state))
		m.native_seed = seed; m.state = m.S_WAIT; m.atk_set = true; m.last_pick = 0
		m._decide()
		th.check("blocked lunge cannot retreat through a blocked path", m.next_state == m.S_HEAD_ATK)
	var piece := Sprite2D.new(); piece.centered = false; m.add_child(piece)
	m.jp.frames = [{"boxes": [{"x": -2, "y": -3, "w": 4, "h": 8}]}]
	var state := {"n": piece, "frame": 0, "t": 0.0, "delay": 0.0, "falling": true, "landed": false, "done": false, "v": Vector2(0, 20), "g": m.PIECE_G, "w": 0.0}
	th.check("death probe uses rotated frame bottom at zero angle", m._dth._bottom(state) == 5)
	piece.rotation = PI / 2.0
	th.check("death probe follows rotated frame bottom", m._dth._bottom(state) == 2)
	piece.rotation = 0.0
	m.is_solid = func(_point: Vector2): return true
	m._pieces = [state]
	m._pieces_think(0.0)
	th.check("small corpse bounce stops velocity, gravity and spin", state.v == Vector2.ZERO and state.g == 0.0 and state.w == 0.0 and state.landed)
	var location := piece.position
	m._pieces_think(0.1)
	th.check("settled corpse stays still during fade", piece.position == location)
	m.free(); p.free()
	# Built through StageObjects (00_05 holds a Dullahan): each stream starts at the stage's world seed + id + 1, id = 1 + its set.dat list slot.
	StageObjects.EMPTY_STAGES = []
	var pl := Player.new()
	pl.hit = StageHit.load_bin("res://assets/stage00_05/stage00_05_hit.bin")
	root.add_child(pl)
	pl.set_physics_process(false); pl.set_process(false); pl.set_process_input(false)
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(pl.hit, "00_05", [pl])
	var found := 0
	for i in so.static_enemies.size():
		var e = so.static_enemies[i]
		if e is EnemyDullahan:
			found += 1
			th.check("stage Dullahan %d stream = world seed + %d + 1" % [found, i + 1], e._random_seeded and e.native_seed == ((so.world_seed + i + 2) & 0xffffffff), "%d vs %d" % [e.native_seed, so.world_seed])
	th.check("00_05 built a Dullahan", found > 0)
	so.free(); pl.free()
	th.finish()
