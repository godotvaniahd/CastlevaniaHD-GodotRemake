# Headless test: godot --headless --path godot --script res://tests/net/shot_sync_test.gd
# Enemy shots online (roadmap M5/29): 2 peers on 00_01. A shot an enemy spawns on the host (spawn_shot wiring) is built on the client (same class, same
# variables, on its damage list), follows the host's position, is removed with the host's; the client's own PlayerDamage takes the hit it sees.
extends SceneTree
var th := TestHarness.new(self)
var port := 24990
func _init() -> void:
	await th.setup()
	_check_packets()
	port += 1
	var t := [th.net_node("H"), th.net_node("C")]
	t[0].char_id = 1
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 2}, port)
	t[1].char_id = 2
	t[1].join_lobby("127.0.0.1", port)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var ld := []
	for n in t:
		var specs := []
		for r in n.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": 0})
		seed(n.start_seed)
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_01", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	for peer: NetSession in t:
		peer.net.measure_packets = true
	var o0: StageObjects = ld[0].objs
	var o1: StageObjects = ld[1].objs
	# a host enemy with the shot wiring
	var owner_e: EnemyBase = null
	for e in o0.all_enemies():
		if "spawn_shot" in e and e.spawn_shot.is_valid():
			owner_e = e
			break
	th.check("the stage has an enemy with spawn_shot", owner_e != null)
	var spot: Vector2 = ld[1].players[1].position + Vector2(300, -20)
	var b := EnemyGunmanBullet.make(spot, 1, 12.0)
	b.vel = Vector2.ZERO   # hold it still so positions can be compared
	owner_e.spawn_shot.call(b)
	var sid: int = o0.shots.back().id
	th.check("the host tracks the shot", o0.shots.size() >= 1)
	th.check("the client builds the same class on its damage list", await th.wait_for(func(): return o1.net_shots.has(sid) and o1.bones.has(o1.net_shots[sid]), 120))
	var cs: Node = o1.net_shots.get(sid)
	var copy_id: int = cs.get_instance_id()
	th.check("same variables (atk, flags, harmful)", cs != null and cs.atk == 12.0 and cs.harmful and cs.flags == b.flags)
	# the host moves it; the client's copy follows
	b.position += Vector2(80, 0)
	th.check("the client's shot follows the host's position", await th.wait_for(func(): return cs != null and absf(cs.position.x - b.position.x) < 1.0, 120))
	await _check_interest_exit(t[0], o1, owner_e, b, cs, spot)
	# M5/34: what the shot's script does to its body sprite (the client's runs no script) reaches the client
	var bone := EnemyBone.new()
	bone.position = spot + Vector2(0, -40)
	bone.atk = 5.0
	owner_e.spawn_shot.call(bone)
	bone.set_physics_process(false)   # hold it: the test sets what its script would
	var bid: int = o0.shots.back().id
	await th.wait_until(func(): return o1.net_shots.has(bid), 120)
	var cb = o1.net_shots.get(bid)
	bone.spr.rotation = 1.25
	bone.spr.modulate = Color(1, 1, 1, 0.5)
	bone.spr.flip_h = true
	bone.modulate = Color(1, 0.5, 0.5, 1)
	th.check("the bone's sprite spin / fade / flip and node modulate reach the client", await th.wait_for(func():
		var c = cb.get("spr") if is_instance_valid(cb) else null
		return c != null and absf(c.rotation - 1.25) < 0.001 and absf(c.modulate.a - 0.5) < 0.01 and c.flip_h and absf(cb.modulate.g - 0.5) < 0.01, 120))
	bone.queue_free()
	# the client's own player takes the hit it sees
	var p: Player = ld[1].players[1]
	var hp0: float = p.hp
	p.damage.set_physics_process(true)
	b.position = p.position + Vector2(0, -20)
	await th.wait_seconds(0.5)
	th.check("the client's player takes the shot's hit on its own console", p.hp < hp0, str(p.hp))
	# the host removes it; the client's goes too
	b.queue_free()
	th.check("the host's shot gone: the client's is removed and off the damage list", await th.wait_for(func() -> bool:
		return not o1.net_shots.has(sid) and not o1.bones.any(func(n: Variant) -> bool:
			return is_instance_valid(n) and n.get_instance_id() == copy_id), 120))
	for n in t:
		var peaks: Dictionary = n.net.unreliable_peak
		th.check("all unreliable stage messages fit the payload budget", not peaks.is_empty() and peaks.values().max() <= NetTransport.UNRELIABLE_BUDGET, str(peaks))
		if n.is_host():
			th.check("enemy refresh stays unreliable", peaks.has(NetSession.ENEMIES) and not n.net.reliable_fallbacks.has(NetSession.ENEMIES))
		n.shutdown()
	th.finish()


## Exact boundary, both lists, and a single record too large to split.
func _check_packets() -> void:
	var budget := NetTransport.UNRELIABLE_BUDGET
	var blob := PackedByteArray()
	var entry := [42, blob, 1]
	var header := var_to_bytes([NetSession.ENEMIES, [entry], []]).size()
	blob.resize(budget - header)
	entry[1] = blob
	var enemies := [entry, [43, [1, 2]], [44, [3, 4], 0]]
	var shots := []
	for i in 80:
		shots.append([i, 1.0, 2.0, 0.0, true, false, [], {}])
	var packets := NetSession._enemy_packets(enemies, shots)
	var got_enemies := []
	var got_shots := []
	var peak := 0
	for packet: Array in packets:
		var encoded := var_to_bytes(packet)
		peak = maxi(peak, encoded.size())
		var decoded: Array = bytes_to_var(encoded)
		got_enemies.append_array(decoded[1])
		got_shots.append_array(decoded[2])
	th.check("exact budget and independent shot batches", peak == budget and packets.size() > 2 and got_enemies == enemies and got_shots == shots)
	blob.resize(budget + 4)
	entry[1] = blob
	packets = NetSession._enemy_packets([[1], entry, [2]], [])
	th.check("oversize entry isolated from ordinary updates", packets.size() == 3 and packets[1][1] == [entry])
	th.check("empty update sends nothing", NetSession._enemy_packets([], []).is_empty())

## A teleport can leave a harmful puppet at its last nearby location until refresh.
func _check_interest_exit(host: NetSession, client: StageObjects, enemy: EnemyBase,
		shot: Node2D, copy: Node2D, near: Vector2) -> void:
	var index: int = host.objs.all_enemies().find(enemy)
	var puppet: EnemyBase = client.all_enemies()[index]
	var original: Vector2 = enemy.position
	var running: bool = enemy.is_physics_processing()
	enemy.set_physics_process(false)
	enemy.position = near
	th.check("near enemy arrives", await th.wait_for(func() -> bool: return puppet.position.is_equal_approx(near), 60))
	host._enemy_refresh_t = 0.0
	var far: Vector2 = near + Vector2(NetSession.INTEREST * 2.0, 0)
	enemy.position = far
	shot.position = far
	for tick: int in 15:
		await physics_frame
	th.check("enemy leaves without waiting for refresh", puppet.position.is_equal_approx(far))
	th.check("shot leaves without waiting for refresh", copy.position.is_equal_approx(far))
	enemy.position = far + Vector2.RIGHT
	shot.position = far + Vector2.RIGHT
	for tick: int in 10:
		await physics_frame
	th.check("far changes still culled", puppet.position.is_equal_approx(far) and copy.position.is_equal_approx(far))
	host._enemy_refresh_t = NetSession.ENEMY_REFRESH
	th.check("refresh heals both distant positions", await th.wait_for(func() -> bool:
		return puppet.position.is_equal_approx(enemy.position) and copy.position.is_equal_approx(shot.position), 60))
	enemy.position = original
	enemy.set_physics_process(running)
	shot.position = near
