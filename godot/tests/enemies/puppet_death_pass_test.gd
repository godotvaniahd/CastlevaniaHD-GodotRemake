# Headless test: godot --headless --path godot --script res://tests/enemies/puppet_death_pass_test.gd
# Puppet Master's death (docs/enemies/puppet.md, 0x822b48a0): the head bursts only when 3 s are over (or every piece has landed) AND the running pass of
# anim 14 has just ended; the shiver of anim 12 ends the same way after 1 s.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const DIR := "res://assets/enemies/boss_puppet"

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(900, 300)
	root.add_child(p)
	for offset: float in [0.0, 0.05, 0.1]:   # different phases of the loop at the moment the wait is over
		var m := EnemyPuppet.new()
		m.position = Vector2(300, 300)
		root.add_child(m)
		m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), p)
		m._ensure_init()
		m.set_physics_process(false)
		m.spr.set_physics_process(false)
		m.play(14, true)
		m.sub = 4
		m.t = offset
		m._shards = [{"landed": false, "delay": 1000.0}]   # one piece still in the air: only the 3 s count
		var early := false
		var waited := 0
		var ended := false
		for i in 400:
			m.spr._physics_process(DT)
			var pass_end: bool = m.spr._walk.completed
			var due: bool = m.t + DT >= 3.0
			m._dth._death_step(DT)
			if m.sub == 5:
				ended = pass_end and due
				break
			early = early or (pass_end and m.t >= 3.0)
			waited += int(m.t >= 3.0)
		th.check("head bursts at the end of a pass of anim 14, 3 s at the earliest (phase %.2f)" % offset, ended and not early and waited < 10, "waited %d updates" % waited)
		th.check("the burst hides the body and is on", m.burst_on and not m.spr.visible)
		m.free()
	th.finish()
