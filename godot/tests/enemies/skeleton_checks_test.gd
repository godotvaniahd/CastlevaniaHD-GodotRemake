# Co-op: what the original asks DLL vt+0xa8 (skeleton) for. Pickups 0x82374ed0 (neither a skeleton nor a dead player takes one), Astarte's heart 0x824fbd10 (hurts a
# skeleton, whatever the character), Dracula's woman check 0x8228cef8 and heart 0x824c5540 (a skeleton is no woman).
# godot --headless --fixed-fps 60 --path godot --script res://tests/enemies/skeleton_checks_test.gd
extends SceneTree
var th := TestHarness.new(self)

func _player(ch: int) -> Player:
	var q := Player.new()
	q.def = CharacterRegistry.kit(ch).player_def()
	q.hit = TestHarness.flat_floor(480)
	q.use_script = true
	q.position = Vector2(400, 480)
	root.add_child(q)
	q.fx = 400.0; q.fy = 480.0; q.on_ground = true
	q.set_physics_process(false)
	return q

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var man := _player(1)
	var woman := _player(6)
	for skel in [false, true]:
		for q in [man, woman]: q.set_meta("skeleton", skel)
		var pk := Pickup.new()
		pk.id = 1
		pk.position = man.position + Vector2(0, -4)
		pk.players = [man]
		root.add_child(pk)
		var got := [false]
		pk.collected.connect(func(_a, _b) -> void: got[0] = true)
		for i in 90: await physics_frame
		th.check_eq("pickup: %s takes it" % ("a skeleton" if skel else "a player"), got[0], not skel)
		if is_instance_valid(pk): pk.queue_free()
		var boss := EnemyAsyu.new()
		boss.hp = 100.0
		boss.players = [man]
		var heart := AsyuHeart.new()
		heart.owner_boss = boss
		heart.state = AsyuHeart.FLY
		heart.harmful = true
		heart.position = man.body_rect().get_center()
		th.check_eq("Astarte's heart hurts a male %s" % ("skeleton" if skel else "player"), heart.hits_rect(man.body_rect()), skel)
		var d3 := DraculaForm3.new()
		d3.players = [woman] if "players" in d3 else []
		th.check_eq("Dracula sees a woman%s" % (" (skeleton)" if skel else ""), d3._woman() != null, not skel)
		heart.free()
		boss.free()
		d3.free()
	th.finish()
