# Puppet Master's crawl (state 5, 0x822b1540 + 0x822b2198): the next limb starts to reach at 0.7 of the 2 s pull (0x822b1ad0 = 0.7 x T), in parallel with it, so a
# hop follows the last one after 1.4 s + 1.2 s reach + half of the hand's anim 4 (+ 0.6 s when the elbow must flip first).
# godot --headless --fixed-fps 60 --path godot --script res://tests/enemies/puppet_crawl_test.gd
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/boss_puppet"

func _init() -> void:
	SePlayer.enabled = false
	var p := Node2D.new()
	p.position = Vector2(500, 300)   # near: the fight starts
	root.add_child(p)
	var m := EnemyPuppet.new()
	m.position = Vector2(300, 300)
	root.add_child(m)
	m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), p)
	m._ensure_init()
	m.view_rect = func() -> Rect2: return Rect2(200, 180, 400, 240)
	m.cam_zoom = func() -> float: return 1.0
	for i in 3000:
		await physics_frame
		if m.state == EnemyPuppet.S_WAIT: break
	m.maiden_points = [{"pos": Vector2(2600, 420), "flag": false}]
	m.hp = m.max_hp * 0.7
	m._pick_maiden()
	var home := m.position
	var pulls := []
	var together := 0
	var last_sub := -1
	var y0 := 0.0
	var jump := 0.0
	var px := m.position
	for i in 2400:
		m.armed = false   # no summon or switch in between
		m.pick = -1
		await physics_frame
		if m.state != EnemyPuppet.S_CRAWL: continue
		if m.sub == 2 and last_sub != 2: pulls.append(i)
		if m.sub == 2 and m.reach_i >= 0 and m.anchor >= 0 and m.reach_i != m.anchor: together += 1
		if last_sub >= 0: jump = maxf(jump, m.position.distance_to(px))
		last_sub = m.sub
		px = m.position
		if pulls.size() >= 7: break
	var half := m._hand4_len() * 0.5
	var per := []
	for k in range(1, pulls.size()): per.append(snappedf((pulls[k] - pulls[k - 1]) / 60.0, 0.01))
	th.check("seven hops", pulls.size() == 7, str(pulls))
	th.check("a hop every 2.6 s + half the hand anim (+ 0.6 s elbow flip)", not per.is_empty() and per.all(func(t: float) -> bool: return absf(t - 2.6 - half) < 0.07 or absf(t - 3.2 - half) < 0.07), "%s half %.2f" % [per, half])
	th.check("the next limb reaches while the body is still pulled", together > 100, str(together))
	th.check("the body moves 60 px per hop, smoothly", jump < 1.6 and absf(m.position.distance_to(home) - 360.0) < 90.0 or pulls.size() < 7, "%.2f %s" % [jump, m.position])
	th.finish()
