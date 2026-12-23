## Drop intermediate updates and replay only a fresh host snapshot on each copy.
extends SceneTree

var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	var host := _boss()
	var copy := _boss()
	copy.puppet = true
	host.started = true
	host.forms[0].activate()
	host.forms[0]._set_alpha(100.0)
	copy.apply_snapshot(host.net_snapshot())
	th.check("form one fades without exposing boxes", copy.forms[0].alpha == 100.0 and copy.hurt_boxes().is_empty())
	host.phase = 1
	var second: DraculaForm2 = host.forms[1]
	second._ensure_init()
	second.activate()
	second.position = Vector2(220, 80)
	host.tui_base = second.position
	copy.apply_snapshot(host.net_snapshot())
	th.check("second form owns the label and boxes", copy.phase == 1 and copy.target_ui_point() == host.target_ui_point() and not host.hurt_boxes().is_empty() and copy.hurt_boxes() == host.hurt_boxes())
	second.hp = 0.0
	second.m_new.visible = true
	second.morph_on = true
	second.morph_k = 0.8
	copy.apply_snapshot(host.net_snapshot())
	var guest: DraculaForm2 = copy.forms[1]
	th.check("mid-morph refresh rebuilds the grid", guest.m_grid != null and guest.m_grid.active and guest.m_new.visible and guest.m_glow.visible)
	second.morph_k = 1.0
	second.glow_base = 20.0
	copy.apply_snapshot(host.net_snapshot())
	th.check("glow follows host without local decay", guest.m_grid != null and not guest.m_grid.active and is_equal_approx(guest.m_glow.alpha, 20.0 / 255.0))
	th.check("morph suppresses contact", copy.contact_boxes().is_empty())
	host.phase = 2
	var last: DraculaForm3 = host.forms[2]
	last.activate()
	last.claws[0].extra = Vector2(175, 40)
	last.position = Vector2(100, 100)
	var packet := var_to_bytes(host.net_snapshot())
	th.check("third form snapshot fits the ENet MTU", packet.size() < 1392, str(packet.size()))
	copy.apply_snapshot(bytes_to_var(packet))
	th.check("last form replaces both siblings", copy.phase == 2 and not copy.forms[0].visible and not copy.forms[1].visible and copy.forms[2].visible and copy.forms[2].puppet)
	th.check("moving claw follows the host", not host.contact_boxes().is_empty() and copy.contact_boxes() == host.contact_boxes() and copy.hurt_boxes() == host.hurt_boxes())
	host._on_form_done()
	copy.apply_snapshot(host.net_snapshot())
	th.check("completion hides all siblings", copy.finished and not copy.forms[2].visible and copy.contact_boxes().is_empty())
	host.queue_free()
	copy.queue_free()
	_pool()
	await process_frame
	th.finish()

func _boss() -> EnemyDracula:
	var boss := EnemyDracula.new()
	root.add_child(boss)
	boss.setup("", {})
	return boss

func _bomb() -> EnemyLastBomb:
	var bomb := EnemyLastBomb.new()
	root.add_child(bomb)
	bomb.setup("res://assets/enemies/last", {})
	bomb._s0_init()
	return bomb

func _pool() -> void:
	var host := _bomb()
	var copy := _bomb()
	copy.puppet = true
	for cycle in 2:
		host.launch(Vector2(50 * cycle, 20), null)
		host.state = EnemyLastBomb.S_CHASE
		copy.apply_snapshot(host.net_snapshot())
		th.check("relaunch restores contact and HP", copy.hp == host.max_hp and copy.boxes() == host.boxes() and not copy.boxes().is_empty() and copy.spr.visible)
		host.kill()
		host.state = EnemyLastBomb.S_FADE
		copy.apply_snapshot(host.net_snapshot())
		th.check("first death packet keeps the host fade", copy.state == host.state and copy.boxes().is_empty())
		host.t = 255.0
		host._s12_fade(0.0)
		host._s0_init()
		host._s1_ready()
		copy.apply_snapshot(host.net_snapshot())
		th.check("ready slot is hidden and harmless", not copy.spr.visible and copy.boxes().is_empty())
	host.queue_free()
	copy.queue_free()
