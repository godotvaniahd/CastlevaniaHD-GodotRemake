## Two local ENet peers in chapter 1. Test the host AI calls and client collision
## and progression consumers even while both players are far outside the arena.
extends SceneTree

var th: TestHarness = TestHarness.new(self)


func _init() -> void:
	Engine.max_physics_steps_per_frame = 1
	await th.setup()
	var host: NetSession = th.net_node("BossHost")
	var client: NetSession = th.net_node("BossGuest")
	host.char_id = 1
	client.char_id = 2
	host.host_lobby({"max": 2, "hard": false, "chapter": 1}, 25178)
	client.join_lobby("127.0.0.1", 25178)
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
		var stage: StageLoader = th.build_stage("00_00", [{"char": 1, "color": 0}, {"char": 2, "color": 0}], peer.local_slot, false, peer.get_parent())
		peer.attach(stage.players, stage.objs, stage.session, stage.chests())
	await physics_frame
	var boss: EnemyGergoth = host.objs.focus_enemy as EnemyGergoth
	var guest: StageObjects = client.objs
	var floor_host: GimmickFafniFloor = host.objs.fafni_floors[0]
	var floor_copy: GimmickFafniFloor = guest.fafni_floors[0]
	var start: Vector2 = boss.position
	client._on_packet(2, [NetSession.BOSS_COMPLETE])
	client._on_packet(2, [NetSession.BOSS_FLOOR, 0, 0, Vector2.ZERO])
	client._on_packet(1, [NetSession.BOSS_FLOOR, -1, 0, Vector2.ZERO])
	client._on_packet(1, [NetSession.BOSS_FLOOR, 0, 0, Vector2.INF])
	th.check("ignore invalid or non-host events", not guest.boss_flag and floor_copy.state == GimmickFafniFloor.INTACT)
	th.check("digest cannot overwrite collision state", not guest.gimmick_vars(floor_copy).has("state"))
	boss.set_physics_process(false)
	boss.position = floor_host.rect().get_center() + Vector2(18, -8)
	th.check("host stomp", boss._stomp_floor())
	th.check("client builds both collision quads", await th.wait_for(func() -> bool:
		return floor_copy.quads.size() == 2 and not floor_copy.enabled, 90))
	if floor_copy.quads.size() == 2:
		th.check("same impact geometry", floor_copy.quads[0].pts == floor_host.quads[0].pts and floor_copy.quads[1].pts == floor_host.quads[1].pts)
	th.check("host cracks the stomped floor", boss._crack_below())
	th.check("client removes notch and clears tiles", await th.wait_for(func() -> bool:
		return floor_copy.state == GimmickFafniFloor.CRACKED and floor_copy.quads.is_empty() and guest.hit.type_at(floor_copy.tx0, floor_copy.ty) == 0, 90))
	boss.position = start
	boss.set_physics_process(true)
	boss.kill()
	await physics_frame
	th.check("HP zero alone leaves chest dormant", boss.hp == 0.0 and not boss.finished and guest.boss_chest.dormant and not guest.boss_flag)
	th.check("host finishes death and wakes chest", await th.wait_for(func() -> bool:
		return boss.finished and host.objs.boss_flag and not host.objs.boss_chest.dormant, 600))
	th.check("client wakes chest and opens doors", await th.wait_for(func() -> bool:
		return guest.boss_flag and not guest.boss_chest.dormant and guest.boss_doors.all(func(d: Node) -> bool: return d.forced_open), 180))
	for peer: NetSession in [host, client]:
		peer.shutdown()
		peer.get_parent().queue_free()
	await process_frame
	th.finish()
