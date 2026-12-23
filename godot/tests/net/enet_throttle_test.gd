# Headless test: godot --headless --path godot --script res://tests/net/enet_throttle_test.gd
# ENet lowers a peer's packet throttle when the round trip time rises and then drops unreliable packets on the sender's side: at 0 only 1 in 32
# leaves. The state streams have a fixed rate and size (NETCODE.md "Unreliable packet budget"), so a load hitch must not stop them.
# Two transports talk over local UDP: a steady link, a series of late acknowledgements, then 30 state packets in each direction while the link is still slow.
extends SceneTree
var th := TestHarness.new(self)
const PORT := 25290
const TAG := 77

func _transport(nm: String) -> NetTransport:
	var n := Node.new()
	n.name = nm
	root.add_child(n)
	var mp := SceneMultiplayer.new()
	set_multiplayer(mp, n.get_path())
	return NetTransport.new(mp)

func _throttle(t: NetTransport, id: int) -> int:
	return int((t.mp.multiplayer_peer as ENetMultiplayerPeer).get_peer(id).get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE))

func _init() -> void:
	await th.setup()
	var h := _transport("H")
	var c := _transport("C")
	th.check_eq("host opens", h.host(PORT), OK)
	th.check_eq("client opens", c.join("127.0.0.1", PORT), OK)
	if not await th.wait_until(func(): return c.online() and c.mp.get_peers().has(1) and h.mp.get_peers().size() == 1, 300, "connected"):
		th.finish()
		return
	var id: int = h.mp.get_peers()[0]
	# ENet takes its reference round trip time every 5 s. The slow phase (about 3 s) starts at 11 s and stays inside one interval.
	var end := Time.get_ticks_msec() + 11000
	while Time.get_ticks_msec() < end:
		h.send(id, [TAG, 0])
		c.send(1, [TAG, 0])
		await physics_frame
	for i in 20:   # both ends stall as in a stage load: every acknowledgement comes late
		h.send(id, [TAG, 0])
		c.send(1, [TAG, 0])
		await physics_frame
		OS.delay_msec(60)
	print("throttle after the stalls: host ", _throttle(h, id), " client ", _throttle(c, 1), " of 32")
	var got := {"h": 0, "c": 0}
	h.packet.connect(func(_f: int, m: Array): got.h += 1 if m[1] == 1 else 0)
	c.packet.connect(func(_f: int, m: Array): got.c += 1 if m[1] == 1 else 0)
	for i in 30:   # the link stays slow
		h.send(id, [TAG, 0])
		c.send(1, [TAG, 0])
		h.send(id, [TAG, 1], false)
		c.send(1, [TAG, 1], false)
		await physics_frame
		OS.delay_msec(60)
	await th.step(15)
	th.check("host -> client: the state stream still arrives", got.c >= 28, "%d of 30" % got.c)
	th.check("client -> host: the state stream still arrives", got.h >= 28, "%d of 30" % got.h)
	h.close()
	c.close()
	th.finish()
