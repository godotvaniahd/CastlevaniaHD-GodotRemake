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
	th.finish()
