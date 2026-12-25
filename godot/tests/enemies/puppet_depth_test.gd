extends SceneTree
var th := TestHarness.new(self)
func _parts_in_front(m: EnemyPuppet) -> bool:
	for n in m.get_children():
		if n is Sprite2D or n is AnimatedSprite2D:
			if DrawOrder.effective_z(n) <= DrawOrder.EFFECT_ORTHO or DrawOrder.effective_z(n) >= DrawOrder.EFFECT:
				return false
	return true
func _init() -> void:
	var m := EnemyPuppet.new()
	m.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(m)
	m.setup("res://assets/enemies/boss_puppet", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/boss_puppet/enemy.json")))
	th.check("all Puppet Master body parts in front of players and shots, below the hit effects (Init 0x822ace58: layer 5)", _parts_in_front(m))
	th.check_eq("front body at the top of his band", DrawOrder.effective_z(m.spr), DrawOrder.FRONT + 8)
	m.z_index = m.LAYER_Z + 1
	th.check("entrance depth lift keeps every part in that band", _parts_in_front(m))
	th.check("entrance body is in front of normal enemy depth", DrawOrder.effective_z(m.spr) > DrawOrder.ENEMY)
	m.queue_free(); await process_frame
	th.finish()
