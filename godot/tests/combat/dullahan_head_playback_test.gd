# TU2 0x8225cec0 -> 0x823d31c8 -> 0x823d3330:
# part +48 is looping; +4c independently selects hold/forward/reverse.
extends SceneTree
var th := TestHarness.new(self)
func _frame(m: EnemyDullahan, dt: float) -> void:
	m._pshow(m.head)
	m._head(dt)
	m._ptick(m.head, dt, false)
func _init() -> void:
	SePlayer.enabled = false
	var m := EnemyDullahan.new()
	m.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(m)
	m.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")))
	m._ensure_init()
	m._pplay(m.head, m.P_FLY, false, 1)
	m._ptick(m.head, 9.25 / OpdLoader.TICK_RATE, false)
	th.check("native draw keeps current frame while clock advances", m.head.cur == 37 and m.head.t > 9.0)
	m._pshow(m.head)
	th.check("next update selects the frame from the advanced clock", m.head.cur == 38)
	m.state = m.S_WAIT; m.hstate = m.H_ROAM
	m.head_pos = Vector2.ZERO; m.hgoal = Vector2(1000, 0); m.hdir = Vector2.RIGHT; m.hspeed = 30
	m._pplay(m.head, m.P_FLY, false, 0)
	for frame in 120: _frame(m, 1.0 / 60.0)
	th.check("native hold keeps the first head frame and zero clock", m.head.cur == 37 and m.head.t == 0.0 and not m.head.done)
	th.check("held animation does not pause head movement", m.head_pos.x > 0.0)
	m.ht = 0.0
	m._pplay(m.head, m.P_FLY, false, 1)
	var frames := {}
	for frame in 100:
		_frame(m, 1.0 / 60.0); frames[m.head.cur] = true
		if m.head.mode == 0: break
	th.check("native forward mode actually animates the roaming head", frames.size() >= 7)
	th.check("finished roam animation returns to first-frame hold, not frozen last frame", m.head.mode == 0 and m.head.cur == 37 and m.head.t == 0.0)
	m.hstate = m.H_TOSS; _frame(m, 1.0 / 60.0)
	th.check("native toss holds its head artwork while rotation is separate", m.head.mode == 0 and m.head.loop)
	m.spinning = false; m.state = m.S_HEAD_ATK; m.hstate = m.H_OPEN
	m._pplay(m.head, m.P_MOUTH, true, 1)
	_frame(m, 1.0 / 60.0)
	th.check("mouth transition waits for native loop completion", m.hstate == m.H_OPEN)
	for frame in 100:
		_frame(m, 1.0 / 60.0)
		if m.hstate == m.H_AIM: break
	th.check("aim starts with a held mouth frame after the loop boundary", m.hstate == m.H_AIM and m.head.mode == 0 and m.head.cur == 23)
	m.free()
	th.finish()
