## Live type 6 chests require a host wake event, with no loot or score.
extends SceneTree

var th: TestHarness = TestHarness.new(self)


func _init() -> void:
	Engine.max_physics_steps_per_frame = 1
	await th.setup()
	var host: NetSession = th.net_node("ChestHost")
	var client: NetSession = th.net_node("ChestGuest")
	host.char_id = 1
	client.char_id = 2
	host.host_lobby({"max": 2, "hard": false, "chapter": 4}, 25179)
	client.join_lobby("127.0.0.1", 25179)
	await th.wait_until(func() -> bool: return host.roster.size() == 2 and client.in_team)
	host.finalize()
	await th.wait_until(func() -> bool: return client.state == NetSession.State.FINALIZED)
	host.set_ready(true)
	client.set_ready(true)
	await th.wait_until(func() -> bool: return host.all_ready())
	host.try_start()
	await th.wait_until(func() -> bool: return host.started and client.started)
	for peer: NetSession in [host, client]:
		seed(peer.start_seed)
		var stage: StageLoader = th.build_stage("00_03", [{"char": 1, "color": 0}, {"char": 2, "color": 0}], peer.local_slot, false, peer.get_parent())
		peer.attach(stage.players, stage.objs, stage.session, stage.chests())
	await physics_frame

	var indices: Array[int] = []
	for i: int in host.chests.size():
		if host.chests[i].type == GimmickChest.MIMIC:
			indices.append(i)
	if th.check("two live Mimic chests available", indices.size() >= 2):
		await _open(host, client, indices[0], 1)
		await _open(host, client, indices[1], 0)
	for peer: NetSession in [host, client]:
		peer.shutdown()
		peer.get_parent().queue_free()
	await process_frame
	th.finish()


## Exercise the same chest path from both sides of the connection.
func _open(host: NetSession, client: NetSession, index: int, slot: int) -> void:
	var local: NetSession = client if slot == 1 else host
	var player: Player = local.players[slot]
	var chest: GimmickChest = local.chests[index]
	var real: GimmickChest = host.chests[index]
	var copy: GimmickChest = client.chests[index]
	player.set_physics_process(false)
	player.position += chest.area().get_center() - player.body_rect().get_center()
	player.fx = player.position.x
	player.fy = player.position.y
	th.check("opener can reach chest", chest.reaches(player))
	var accepted: bool = chest.try_open(player)
	th.check("only host opens immediately", accepted == (slot == 0))
	th.check("host and guest agree on opener and reveal", await th.wait_for(func() -> bool:
		return real.opened and copy.opened and real.opener == host.players[slot] and copy.opener == client.players[slot] and real.mimic.woke and not real.visible and not copy.visible, 180))
	th.check("neither peer rolls or queues loot", real.item < 0 and copy.item < 0 and real._pending.is_empty() and copy._pending.is_empty() and not host.own_loot.has(real) and not client.own_loot.has(copy))
