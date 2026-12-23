# Transport of an online session (docs/COOP.md "Prototype"): the only file that knows the peer type. ENet over UDP (Join by IP on desktop,
# V's choice) or WebRTC (internet play on every build, docs/NET_SERVER.md "WebRTC"); another MultiplayerPeer replaces host() / join() and nothing else. Messages are byte packets on the
# MultiplayerAPI (send_bytes / peer_packet): Array messages packed with var_to_bytes (no objects), no RPC node paths, so the sim stays our own.
class_name NetTransport extends RefCounted
const PORT := 24680               # default UDP port (`--port` overrides)
const MAX_CLIENTS := 5            # host + 5 = the 6 player slots (FACTS "Co-op")
signal packet(from: int, msg: Array)
signal peer_joined(id: int)
signal peer_left(id: int)
signal connected                  # client: the host accepted the connection
signal lost                       # client: connection failed or the host closed it
signal signal_out(to: int, kind: String, data: Variant)   # WebRTC: a signalling message (offer / answer / ice) for peer `to`; NetRendezvous carries it through hdnet
const PING := -1                  # transport-level ping / pong ([tag, ms], never emitted as `packet`); NetSession tags are >= 1 (enum in net_session.gd)
const PONG := -2
const PING_S := 1.0               # WebRTC has no ENet round-trip statistic: every peer pings its peers each second

## Leave room for ENet, SceneMultiplayer and network headers. Use the same
## budget for ordered state updates on both transports.
const UNRELIABLE_BUDGET := 1200

const THROTTLE_INTERVAL_MS := 5000   # ENet's defaults; only the deceleration changes (_keep_streams)
const THROTTLE_ACCELERATION := 2

## Largest serialized unreliable payload per tag for opt-in network tests.
var measure_packets := false
var unreliable_peak: Dictionary = {}
var reliable_fallbacks: Dictionary = {}

var mp: SceneMultiplayer
var rtc := false                  # the peer is a WebRTCMultiplayerPeer (internet play)
var _ice: Array = []              # ICE servers from hdnet ([{urls, username, credential}])
var _conns := {}                  # WebRTC: peer id -> WebRTCPeerConnection (the host has one per client, a client one to the host)
var _early_ice := {}              # peer id -> [ice messages] that came before the remote description
var _remote_set := {}             # peer id -> true once set_remote_description ran
var _rtt := {}                    # peer id -> ms (own ping)
var _ping_t := 0.0
var quiet := false                # true while try_join() runs: a failed attempt is not `lost` (the caller tries the next address)

func _init(p_mp: SceneMultiplayer) -> void:
	mp = p_mp
	mp.peer_packet.connect(_on_packet)
	mp.peer_connected.connect(func(id: int) -> void:
		_keep_streams(id)
		peer_joined.emit(id))
	mp.peer_disconnected.connect(func(id: int) -> void:
		_conns.erase(id)
		_rtt.erase(id)
		peer_left.emit(id))
	mp.connected_to_server.connect(func() -> void: connected.emit())
	mp.connection_failed.connect(func() -> void:
		if not quiet:
			lost.emit())
	mp.server_disconnected.connect(func() -> void: lost.emit())

func host(port := PORT) -> Error:
	var p := ENetMultiplayerPeer.new()
	var e := p.create_server(port, MAX_CLIENTS)
	if e == OK:
		mp.multiplayer_peer = p
	return e

## ENet drops unreliable packets at the sender when the round trip time rises (down to 1 in 32 sent), so a load hitch froze players and enemies on
## the other consoles for seconds. The state streams have a fixed rate and a bounded size: deceleration 0 keeps every packet going out.
func _keep_streams(id: int) -> void:
	if not (mp.multiplayer_peer is ENetMultiplayerPeer) or not (mp.is_server() or id == 1):
		return   # WebRTC has no such throttle; a client has a connection to the host only
	var peer := (mp.multiplayer_peer as ENetMultiplayerPeer).get_peer(id) if mp.get_peers().has(id) else null
	if peer != null:
		peer.throttle_configure(THROTTLE_INTERVAL_MS, THROTTLE_ACCELERATION, 0)

func join(ip: String, port := PORT, local_port := 0) -> Error:   # local_port > 0: internet play binds the port the probe used (same NAT mapping)
	var p := ENetMultiplayerPeer.new()
	var e := p.create_client(ip, port, 0, 0, 0, local_port)
	if e == OK:
		mp.multiplayer_peer = p
	return e

# ---- WebRTC (docs/NET_SERVER.md "WebRTC"): the host is peer 1 (star); NetRendezvous moves the signalling messages through hdnet
# Desktop needs the webrtc-native extension (tools/fetch_webrtc.mjs); the browser has WebRTC built in.
static func webrtc_available() -> bool:
	return OS.has_feature("web") or ClassDB.class_exists("WebRTCLibPeerConnection")

func host_webrtc() -> Error:
	var p := WebRTCMultiplayerPeer.new()
	var e := p.create_server()
	if e == OK:
		mp.multiplayer_peer = p
		rtc = true
	return e

# Client: peer id from hdnet (2 .. 2^31-1). Creates the connection to the host and its offer; the answer / ICE come through feed_signal().
func join_webrtc(my_id: int, ice: Array) -> Error:
	var p := WebRTCMultiplayerPeer.new()
	var e := p.create_client(my_id)
	if e != OK:
		return e
	mp.multiplayer_peer = p
	rtc = true
	_ice = ice
	var c := _new_conn(1)
	return c.create_offer()

func set_ice(ice: Array) -> void:   # host: after the lobby is registered (the list comes with the reply)
	_ice = ice

func _new_conn(id: int) -> WebRTCPeerConnection:
	var c := WebRTCPeerConnection.new()
	c.initialize({"iceServers": _ice})
	c.session_description_created.connect(_on_sdp.bind(id))   # bound to the id, not to the connection (no reference cycle)
	c.ice_candidate_created.connect(_on_ice.bind(id))
	_conns[id] = c
	(mp.multiplayer_peer as WebRTCMultiplayerPeer).add_peer(c, id)
	return c

func _on_sdp(type: String, sdp: String, id: int) -> void:
	if _conns.has(id):
		(_conns[id] as WebRTCPeerConnection).set_local_description(type, sdp)
		signal_out.emit(id, type, sdp)

func _on_ice(media: String, index: int, ice_name: String, id: int) -> void:
	signal_out.emit(id, "ice", {"media": media, "index": index, "name": ice_name})

# A signalling message from peer `from` (hdnet signal queue). The host creates the connection when a client's offer arrives.
func feed_signal(from: int, kind: String, data) -> void:
	if not rtc or not (mp.multiplayer_peer is WebRTCMultiplayerPeer):
		return
	match kind:
		"offer":
			if not is_host() or from < 2 or not (data is String):
				return
			if _conns.has(from):
				return   # a repeated offer
			(_new_conn(from) as WebRTCPeerConnection).set_remote_description("offer", data)
			_remote_ready(from)
		"answer":
			if _conns.has(from) and data is String and not _remote_set.has(from):
				(_conns[from] as WebRTCPeerConnection).set_remote_description("answer", data)
				_remote_ready(from)
		"ice":
			if not (data is Dictionary):
				return
			if _remote_set.has(from) and _conns.has(from):
				_add_ice(from, data)
			else:
				if not _early_ice.has(from):
					_early_ice[from] = []
				_early_ice[from].append(data)

func _remote_ready(id: int) -> void:
	_remote_set[id] = true
	for d in _early_ice.get(id, []):
		_add_ice(id, d)
	_early_ice.erase(id)

func _add_ice(id: int, d: Dictionary) -> void:
	(_conns[id] as WebRTCPeerConnection).add_ice_candidate(str(d.get("media", "")), int(d.get("index", 0)), str(d.get("name", "")))

func rtc_connected() -> bool:   # client: the host connection is up (the channels are open)
	return rtc and mp.multiplayer_peer != null and mp.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func rtc_failed() -> bool:      # client: the ICE / DTLS connection to the host failed or closed
	var c = _conns.get(1)
	return c != null and (c as WebRTCPeerConnection).get_connection_state() >= WebRTCPeerConnection.STATE_DISCONNECTED

func abort_join() -> void:      # a join attempt that did not come up: back to the offline peer, like try_join()
	close()

# Called every physics frame by the session: the own ping (WebRTC only).
func tick(dt: float) -> void:
	if not rtc or mp.multiplayer_peer == null or mp.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_ping_t += dt
	if _ping_t < PING_S:
		return
	_ping_t = 0.0
	for id in mp.get_peers():
		mp.send_bytes(var_to_bytes([PING, Time.get_ticks_msec()]), id, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED)

# ---- internet play (docs/NET_SERVER.md): raw packets from the game's own UDP socket (ENet ignores what it does not know)
func enet_host() -> ENetConnection:
	if mp.multiplayer_peer is ENetMultiplayerPeer:
		return (mp.multiplayer_peer as ENetMultiplayerPeer).host
	return null

func socket_send(ip: String, port: int, data: PackedByteArray) -> bool:
	var h := enet_host()
	if h == null or ip == "" or port <= 0:
		return false
	h.socket_send(ip, port, data)
	return true

# Client side of a join attempt: connect, then report the outcome. Returns "ok" (connected_to_server) or "fail" (timeout / refused by ENet).
# The peer is installed on `mp` for the attempt and removed again on failure, so a later try (next address) starts clean.
func try_join(ip: String, port: int, local_port: int, timeout_s: float, tree: SceneTree) -> String:
	if join(ip, port, local_port) != OK:
		return "fail"
	var state := [""]
	var on_ok := func() -> void: state[0] = "ok"
	var on_bad := func() -> void: state[0] = "fail"
	mp.connected_to_server.connect(on_ok, CONNECT_ONE_SHOT)
	mp.connection_failed.connect(on_bad, CONNECT_ONE_SHOT)
	quiet = true
	var t0 := Time.get_ticks_msec()
	while state[0] == "" and (Time.get_ticks_msec() - t0) < int(timeout_s * 1000.0):
		await tree.process_frame
	quiet = false
	if mp.connected_to_server.is_connected(on_ok):
		mp.connected_to_server.disconnect(on_ok)
	if mp.connection_failed.is_connected(on_bad):
		mp.connection_failed.disconnect(on_bad)
	if state[0] != "ok":
		if mp.multiplayer_peer != null and not (mp.multiplayer_peer is OfflineMultiplayerPeer):
			mp.multiplayer_peer.close()
		mp.multiplayer_peer = OfflineMultiplayerPeer.new()
		return "fail"
	return "ok"

func online() -> bool:   # a real peer with a live connection (the offline peer reports "connected" too)
	var p := mp.multiplayer_peer
	return p != null and not (p is OfflineMultiplayerPeer) and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func close() -> void:
	if mp.multiplayer_peer != null and not (mp.multiplayer_peer is OfflineMultiplayerPeer):
		mp.multiplayer_peer.close()
	mp.multiplayer_peer = OfflineMultiplayerPeer.new()
	rtc = false
	_conns.clear()
	_early_ice.clear()
	_remote_set.clear()
	_rtt.clear()

func is_host() -> bool:
	return mp.is_server()

func my_id() -> int:
	return mp.get_unique_id()

func kick(id: int) -> void:
	if not mp.get_peers().has(id):
		return   # a peer that already left is not an error
	if mp.multiplayer_peer is WebRTCMultiplayerPeer:
		(mp.multiplayer_peer as WebRTCMultiplayerPeer).disconnect_peer(id)
	elif mp.multiplayer_peer is ENetMultiplayerPeer:
		(mp.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)

# `to` = peer id (1 = host), 0 = everyone. Unreliable = the 30 Hz state streams (a lost one is replaced by the next); reliable = events.
## Return the actual serialized payload size for stream accounting.
func send(to: int, msg: Array, reliable := true) -> int:
	if mp.multiplayer_peer == null or mp.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return 0
	if to > 0 and not mp.get_peers().has(to):
		return 0   # that peer is gone (left a stage, kicked): not an error
	var payload := var_to_bytes(msg)
	# An indivisible record (e.g. a visual keyframe) must arrive whole.
	# Normal enemy refreshes are already batched by NetSession.
	if not reliable and payload.size() > UNRELIABLE_BUDGET:
		reliable = true
		if measure_packets:
			reliable_fallbacks[msg[0]] = int(reliable_fallbacks.get(msg[0], 0)) + 1
	if measure_packets and not reliable:
		unreliable_peak[msg[0]] = maxi(int(unreliable_peak.get(msg[0], 0)), payload.size())
	mp.send_bytes(payload, to, MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED)
	return payload.size()

func _on_packet(from: int, bytes: PackedByteArray) -> void:
	var v = bytes_to_var(bytes)   # objects are not decoded (allow_objects = false)
	if v is Array and not v.is_empty():
		if v[0] is int and int(v[0]) < 0:   # reserved transport tags (ping / pong): handled here, never emitted
			_transport_msg(from, v)
			return
		packet.emit(from, v)

func _transport_msg(from: int, v: Array) -> void:
	if v.size() < 2 or not (v[1] is int):
		return
	match int(v[0]):
		PING:
			mp.send_bytes(var_to_bytes([PONG, v[1]]), from, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED)
		PONG:
			_rtt[from] = maxi(Time.get_ticks_msec() - int(v[1]), 0)

# Round trip time to a peer in ms (ENet statistic, or the own ping on WebRTC), 0 when unknown. Feeds the signal bars of a lobby card (5 - min(ping / 60 ms, 5)).
func ping_ms(id: int) -> int:
	if rtc:
		return int(_rtt.get(id, 0))
	if mp.multiplayer_peer is ENetMultiplayerPeer:
		var pp := (mp.multiplayer_peer as ENetMultiplayerPeer).get_peer(id) if mp.get_peers().has(id) else null
		if pp != null:
			return int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
	return 0
