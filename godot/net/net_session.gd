# Online co-op session, PROTOTYPE (docs/COOP.md "Prototype", roadmap M5/05): host-authoritative state replication, not lockstep.
# The host owns enemies (AI, HP, spawns), chests and the stage flow; each console owns its own player (input, physics, HP, animation,
# camera, HUD) and the other players are copies fed by PLAYER messages (original: host +0x930 = 1 only for the local player, COOP.md);
# their attacks are drawn from the owner's VIS stream (net_visuals.gd, visual only).
# Enemies on a client are puppets (EnemyBase.puppet): the host's net_snapshot() at 30 Hz, interpolated here. A client's attack is detected
# on the client against the puppet's frame boxes and sent to the host (HIT), which applies it; HP and death come back in the snapshot.
# Chests: the host rolls the opener's loot (CHEST_REQ -> try_open on the host), broadcasts it (CHEST), and every other console rolls its own
# player's loot (V-OBSERVED, _own_roll). Solo never creates this node.
# Lifecycle: add under the multiplayer root, call host() / join(); `start` fires when the roster is full; build the level, then attach().
class_name NetSession extends Node
const NetLobbyRules := preload("res://net/net_lobby_rules.gd")   # static lobby rules, moved out in M10 P4
const MAX_PLAYERS := 2            # legacy debug entry (host() / join() without a lobby): starts when 2 are in. The lobby uses settings.max (2..6)
const LOBBY_MAX := 6              # player slots (FACTS "Co-op")
const PVP_MODE_NORMAL := 0         # hit report effect mode (0x8244c950): 0 = spark + damage number
const PVP_MODE_SPARK_ONLY := 2    # mode 2: the branch that shows only the spark (no damage, no number); the cases that send it are not read yet
const PROTOCOL := 4               # lobby protocol version (HELLO, refused on mismatch). 4: DUAL (Dual Crush fields, M5/14). 2: STAGE_END (a version-1 peer never sends it and would be dropped after 30 s). 3: the end-of-stage score message is gone, so the later message numbers moved
const StageEndWait := preload("res://net/stage_end_wait.gd")   # the wait of page 0x25
const SEND_HZ := 30.0             # player and enemy state streams
const SNAP_DIST := 96.0           # a jump this far is a respawn / teleport: no interpolation
enum { HELLO = 1, START, PLAYER, ENEMIES, HIT, HIT_DONE, CHEST_REQ, CHEST, VIS,
	WELCOME, REFUSE, ROSTER, SETTINGS, CHAR, READY, REQUEST, LEAVE, DISBAND, KICKED, NOTICE,   # the second row = lobby messages (events, reliable)
	CLOCK, END, WORLD_REQ, WORLD, GIM, GIM_REQ, GIM_VARS, SHOT_NEW, SHOTS, SHOT_DEL, PVP_HIT, PVP_REPORT, GONE, WATER, SOUND, SOUND_LOOP, GLYPH, ATK, STAGE_END, PHRASE, STAGE_READY, GO, DUAL, BOSS_COMPLETE, BOSS_FLOOR, MIMIC_OPEN, UNION, HOLD, DRAIN, HOLD_STOP, ENEMY_SE, ENEMY_LOOP }   # PHRASE = [slot, index] reliable (the exe's ch 0x11), relayed by the host; STAGE_END = [slot, score, bits] (stage_end_wait.gd); ATK =[slot, [attack record, ...]] reliable, Survival attack replay (attack_replay.gd); GIM = host digest of the gimmick states (every 2 s), GIM_REQ / GIM_VARS = a client asks for / gets the vars of the nodes that differ; host -> clients: stage clock (2 Hz unreliable, reliable on events), the result (M5/25)
const CLOCK_HZ := 2.0
enum State { WAITING, FINALIZED, STARTED }     # WAITING: joins allowed; FINALIZED: closed (host may reopen); STARTED: in the stage
# roster entry = [peer id, character id, name, colour, ready, requested chapter, requested hard, ping ms, unlocked-chapter mask]
# (the stage code reads only [0] and [1]; the mask has Normal in the low 32 bits, Hard in the high 32, like the exe's member record)
enum { R_PEER, R_CHAR, R_NAME, R_COLOR, R_READY, R_REQ_CH, R_REQ_HARD, R_PING, R_MASK }
signal start(roster: Array, local_slot: int)   # roster = [[peer id, character id], ...] in slot order
signal lost                                    # client: the host is gone
signal roster_changed                          # lobby: slots, names, characters, ready flags, pings
signal settings_changed                        # lobby: max players, difficulty, chapter
signal state_changed(state: int)               # lobby: State
signal refused(reason: String)                 # client: the join failed (full | started | closed | version | unreachable)
signal disbanded(reason: String)               # client: the team is gone (disbanded | kicked | disconnected)
signal member_left(member_name: String)        # a member left (the "%s has left the team." notice)
signal code_changed(code: String)              # host, internet play: the invite code of the registered lobby (NET_SERVER.md)
signal quick_done(hosting: bool)               # Quick Match: no team to join, so this console created one (hosting = true), or it is joining one (false)

var net: NetTransport
var char_id := 0                  # this console's character (CharacterRegistry id)
var roster: Array = []
var local_slot := -1
var started := false
var players: Array = []
var objs: StageObjects = null
var session: StageSession = null
var chests: Array = []
var _send_t := 0.0
var _clock_t := 0.0
var _sent_started := false
var _sent_penalty := 0.0
var _interp := {}                 # node -> [from, to, t]
var _host := false                # role fixed at host() / join() (the peer itself is gone after a drop)
var lobby := false                # a lobby session (host_lobby / join_lobby); false = the legacy debug start
var state := State.WAITING
var settings := {"max": 6, "hard": false, "chapter": 1, "survival": false}   # survival = session record +4 == 0 (SURVIVAL.md "Mode flag"; chapter is 1 and unused there)
var my_name := "Player"
var my_color := 0
var my_mask := 0x7FF              # unlocked chapters of this console's save (unlocked_mask)
var start_seed := 0               # sent with START so every console draws the same random numbers
var in_team := false              # client: WELCOME received
var _loops := {}                  # remote copies' looping cues (SOUND_LOOP): slot * LOOP_KEY + owner's handle id -> the AudioStreamPlayer2D here
var _gone := {}                   # peers that left during a stage (slots stay until the team is back in the lobby)
var _announced := {}              # peers whose leave this console has shown (_member_gone)
var _ping_t := 0.0
var _closed := false
var own_loot := {}                # chest -> item id this console's player rolled when someone else opened it (tests, debug)
var vis := NetVisuals.new()       # the players' attack visuals (VIS stream, visual only)
var replay := AttackReplay.new()  # Survival: the attack records (ATK message), see attack_replay.gd
var end_wait := StageEndWait.new(self)   # page 0x25: reports of the members (STAGE_END)
var rv: NetRendezvous = null      # internet play (settings.online): registration with the rendezvous server
var invite_code := ""             # host: 6-character code of the registered lobby, "" until the server answered
var rv_error := ""                # host: the server could not be reached (the lobby still works by direct IP)
var join_via := ""                # client, internet play: how the connection came up ("direct" = LAN or hole punch, "relay", "webrtc")
var _join_cancelled := false

# Debug entry (main.gd): `--host` / `--join <ip>`, optional `--port <n>`. null = solo.
static func from_args(args: PackedStringArray, p_char: int) -> NetSession:
	var port := NetTransport.PORT
	var pi := args.find("--port")
	if pi >= 0 and pi + 1 < args.size():
		port = int(args[pi + 1])
	var n: NetSession = null
	if "--host" in args:
		n = NetSession.new()
		n.set_meta("cfg", ["host", "", port])
	else:
		var ji := args.find("--join")
		if ji >= 0 and ji + 1 < args.size():
			n = NetSession.new()
			n.set_meta("cfg", ["join", args[ji + 1], port])
	if n != null:
		n.char_id = p_char
		n.name = "NetSession"
	return n

func begin_from_cfg() -> Error:
	var c: Array = get_meta("cfg")
	return host(c[2]) if c[0] == "host" else join(c[1], c[2])

func _transport() -> NetTransport:
	if net == null:
		net = NetTransport.new(multiplayer as SceneMultiplayer)   # this subtree's API (the test gives host and client their own)
		net.packet.connect(_on_packet)
		net.peer_left.connect(_on_peer_left)
		net.connected.connect(_send_hello)
		net.lost.connect(_on_lost)
	return net

func host(port := NetTransport.PORT) -> Error:
	var e := _transport().host(port)
	if e == OK:
		_host = true
		local_slot = 0
		roster = [[1, char_id]]
		print("net: hosting on UDP port %d, waiting for %d more player(s)" % [port, MAX_PLAYERS - 1])
	return e

func host_rtc() -> Error:   # internet play: WebRTC peer, no port (docs/NET_SERVER.md "WebRTC")
	var e := _transport().host_webrtc()
	if e == OK:
		_host = true
		local_slot = 0
		roster = [[1, char_id]]
		print("net: hosting over WebRTC, waiting for %d more player(s)" % (MAX_PLAYERS - 1))
	return e

func join(ip: String, port := NetTransport.PORT) -> Error:
	var e := _transport().join(ip, port)
	if e == OK:
		print("net: joining %s:%d" % [ip, port])
	return e

func is_host() -> bool:
	return _host

# After the level is built (same level on every console, players in roster slot order).
func attach(p_players: Array, p_objs: StageObjects, p_session: StageSession, p_chests: Array) -> void:
	own_loot.clear()
	_enemy_sounds_end()
	if is_host():
		SePlayer.relay = _enemy_sound
	_enemy_last.clear()
	_enemy_again.clear()
	_clock_seen = [0.0, 0.0, false]
	_holds.clear()
	_shot_last.clear()
	_enemy_refresh_t = 0.0
	players = p_players
	objs = p_objs
	session = p_session
	chests = p_chests
	session.local_slot = maxi(local_slot, 0)
	end_wait.reset()
	session.end_wait = end_wait
	session.player_names = roster.map(func(r): return str(r[R_NAME]) if r.size() > R_NAME else "Player")
	session.other_scores.clear()
	_interp.clear()
	vis.setup(objs.get_parent() as Node2D, players, local_slot)   # the level: attack objects are added under it
	vis.world_source = is_host()   # the host streams what its enemies make (NetVisuals.collect_world)
	if local_slot >= 0 and local_slot < players.size():
		var own: Player = players[local_slot]
		if not own.sound_made.is_connected(_sound_send):
			own.phrase_said.connect(_phrase_send)
			own.sound_made.connect(_sound_send)
			own.loop_made.connect(_loop_send)
	for i in players.size():
		if i == local_slot:
			continue
		var p: Player = players[i]   # remote copy: no input, physics or damage here; its console sends the state
		p.set_physics_process(false)
		if is_host():
			p.net_drain = _drain_send.bind(i)
		if p.damage != null:
			p.damage.set_physics_process(false)
	if not is_host():
		for e in objs.all_enemies():
			e.puppet = true
			e._first = false   # the host ran Init; a local Init would hide the puppet until the next snapshot
			e.net_hit = _forward_hit
	for c in chests:
		c.net_open = _chest_gate
		if is_host():
			c.chest_opened.connect(_on_chest_opened)
			c.mimic_opened.connect(_on_mimic_opened)
	objs.net_act = _world_act
	objs.net_learn = _glyph_send
	objs.use_host_completion = not is_host()
	if is_host():
		objs.boss_completed.connect(_send_members.bind([BOSS_COMPLETE]))
		for index: int in objs.fafni_floors.size():
			var floor_node: GimmickFafniFloor = objs.fafni_floors[index]
			floor_node.floor_changed.connect(_send_floor.bind(index))
	replay.setup(self)
	if StageSession.survival():   # PvP: every other player's copy is a target of this console's attacks (stage/pvp_target.gd)
		if local_slot >= 0 and local_slot < players.size():
			players[local_slot].replay = replay   # the own player's attacks are recorded for the other consoles (RP-1)
		objs.set_pvp_targets(_pvp_targets())
	session.members_fn = func() -> int: return roster.size() - _gone.size()   # the session's members: enemy scaling of new spawns; Survival: fewer than 2 while the timer runs = Failed
	session.in_session_fn = func(id: int) -> bool:   # table id = slot + 1: still in the session
		var s := id - 1
		return s >= 0 and s < roster.size() and not _gone.has(int(roster[s][R_PEER]))
	_clock_t = 0.0
	_sent_started = false
	_sent_penalty = 0.0
	if session != null:
		if session.hud != null:
			session.hud.net_clock = not is_host()   # the host runs the one clock, clients show its value
		session.ended.connect(_on_session_ended)   # host: END
		if session.coop_death != null and not session.coop_death.water_used.is_connected(_water_send):
			session.coop_death.water_used.connect(_water_send)
		if session.dual_crush != null and not session.dual_crush.changed.is_connected(_dual_send):
			session.dual_crush.changed.connect(_dual_send)
			session.dual_crush.union_spawned.connect(_union_send)

# ---- Water of Life use (COOP.md "Revive"; message layout ours, M5/34): the user's console sends WATER [user slot, target slot] (reliable, a client's
# through the host, which relays it); the target's own console revives it (0x82462834: only the console that controls the target), every other console plays
# SE 0x187 at the user (the handler gives the user effect 0x61 + sound 0x187; INFERRED that every console that gets the message does).
func _water_send(user: int, target: int) -> void:
	if user == local_slot:
		net.send(0 if is_host() else 1, [WATER, user, target])

func _water_msg(from: int, m: Array) -> void:
	if is_host():
		for r in roster:
			if int(r[R_PEER]) != 1 and int(r[R_PEER]) != from:
				net.send(int(r[R_PEER]), m)
	var user := int(m[1])
	var target := int(m[2])
	if user == local_slot or session == null or session.coop_death == null:
		return
	var u = session.coop_death.player(user)
	if u != null:
		u.set_meta("water_of_life", false)
		SePlayer.play(CoopDeath.WATER_SE, u.position)
	if target == local_slot:
		session.coop_death.apply_water(target)

# ---- Dual Crush (COOP.md "Dual Crush", M5/14; MA-12): the exe carries +0xa68 (message +0x1c bit 0x10) and +0xa70 (+0x40) in the player message and the
# PAMA handler 0x824626f0 calls 0x8244fd40 for the copy when +0xa70 is set (0x824634fc), so every console fills the same DLL fields. Ours: the owner's console
# sends DUAL [slot, DLL state 0 / 0x22 / 0x23 / 0x24, partner slot, initiator flag, side, index] (reliable, on every change of its local player's fields; a
# client's goes through the host, which relays it); the copy's record takes them (DualCrush.apply_remote, which runs 0x8244fd40 on 0x23).
func _dual_send(slot: int) -> void:
	if net != null and slot == local_slot and session != null and session.dual_crush != null:
		net.send(0 if is_host() else 1, [DUAL] + session.dual_crush.pack(slot))

## UNION [slot, index, param, partner slot, position] (reliable, a client's through the host): the local player pushed its union object.
func _union_send(slot: int, obj: UnionObject) -> void:
	if net != null and slot == local_slot:
		net.send(0 if is_host() else 1, [UNION, slot, obj.index, obj.param, players.find(obj.partner), obj.push_point])

func _union_msg(from: int, m: Array) -> void:
	if not packet_ok(m, 6, [1, 2, 3, 4]) or not m[5] is Vector2 or int(m[2]) < 0 or int(m[2]) >= UnionTable.COUNT:
		return
	if is_host():
		for r in roster:
			if int(r[R_PEER]) != 1 and int(r[R_PEER]) != from:
				net.send(int(r[R_PEER]), m)
	if is_instance_valid(session) and session.dual_crush != null:
		session.dual_crush.spawn_copy(int(m[1]), int(m[2]), int(m[3]), int(m[4]), m[5])

func _dual_msg(from: int, m: Array) -> void:
	if not packet_ok(m, 7, [1, 2, 3, 4, 5, 6]):
		return
	if is_host():
		for r in roster:
			if int(r[R_PEER]) != 1 and int(r[R_PEER]) != from:
				net.send(int(r[R_PEER]), m)
	var slot := int(m[1])
	if slot == local_slot or slot < 0 or slot >= players.size() or session == null or session.dual_crush == null:
		return
	var st := int(m[2])
	if not st in [0, DualCrush.STANDBY, DualCrush.READY, DualCrush.MOVE]:
		return
	session.dual_crush.apply_remote(slot, st, clampi(int(m[3]), -1, players.size() - 1), bool(m[4]), int(m[5]) & 1, clampi(int(m[6]), 0, UnionTable.COUNT - 1))

# ---- Phrase wheel (NETCODE.md 2 ch 0x11: {index, id} to all, 0x8247d630 -> message 0x113 to that member's player): every other console shows the line in a bubble
# over that member's copy and plays its voice there; the sender did both itself (StageMenu.say).
func _phrase_send(i: int) -> void:
	if net != null and local_slot >= 0:
		net.send(0 if is_host() else 1, [PHRASE, local_slot, i])

func _phrase_msg(from: int, m: Array) -> void:
	if not packet_ok(m, 3, [1, 2]) or int(m[2]) < 0 or int(m[2]) >= PhraseWheel.TEXTS.size():
		return
	if is_host():
		for r in roster:
			if int(r[R_PEER]) != 1 and int(r[R_PEER]) != from:
				net.send(int(r[R_PEER]), m)
	var slot := int(m[1])
	if slot == local_slot or slot < 0 or slot >= players.size() or not is_instance_valid(players[slot]):
		return
	var copy: Player = players[slot]
	if copy.is_inside_tree():
		PhraseBubble.show_for(copy, PhraseWheel.TEXTS[int(m[2])])
		SePlayer.play_cue(PhraseWheel.voice_cue(int(m[2])), copy.position)

# ---- Player sounds (M5/34, INFERRED: the exe's online sound rule is unread): the owner's console plays its cues itself (Player.se / SePlayer.voice) and sends
# SOUND [slot, cue name] (reliable, event rate only; a client's goes through the host, which relays it); every other console plays the cue at that player's
# copy through SePlayer (same distance / camera curve). The owner never plays a received cue, so nothing is heard twice. Attack objects use Player.attack_se (offset from the player in the message); looping cues stay owner-only.
func _sound_send(cue: String, off: Vector2) -> void:
	if net != null and local_slot >= 0:
		net.send(0 if is_host() else 1, [SOUND, local_slot, cue, off.x, off.y])

# SOUND_LOOP [slot, handle id, start, cue, off x, off y]: a loop the owner started (Player.attack_loop) / stopped (id kept); id -1 + stop = all of a slot's loops (its player left).
# The copy's loop sits where the loop began (it does not follow a moving Bible). Reliable like SOUND; the host relays.
const LOOP_KEY := 1000000
func _loop_send(id: int, cue: String, off: Vector2, start: bool) -> void:
	if net != null and local_slot >= 0:
		net.send(0 if is_host() else 1, [SOUND_LOOP, local_slot, id, start, cue, off.x, off.y])

func _loop_msg(from: int, m: Array) -> void:
	if is_host():
		for r in roster:
			if int(r[R_PEER]) != 1 and int(r[R_PEER]) != from:
				net.send(int(r[R_PEER]), m)
	var slot := int(m[1])
	if slot == local_slot or slot < 0 or slot >= players.size():
		return
	var id := int(m[2])
	if id < 0:
		_loops_stop(slot)
		return
	var key := slot * LOOP_KEY + id
	if bool(m[3]):
		var cp: Player = players[slot]
		var h := SePlayer.play_loop_cue(str(m[4]), cp.position + Vector2(float(m[5]), float(m[6])))
		_loops[key] = h   # null without audio: kept so the stop pairs up
	elif _loops.has(key):
		SePlayer.stop(_loops[key])
		_loops.erase(key)

func _loops_stop(slot := -1) -> void:   # slot -1 = every copy loop (stage over / connection gone)
	for key in _loops.keys():
		if slot < 0 or int(key) / LOOP_KEY == slot:
			SePlayer.stop(_loops[key])
			_loops.erase(key)

func _sound_msg(from: int, m: Array) -> void:
	if is_host():
		for r in roster:
			if int(r[R_PEER]) != 1 and int(r[R_PEER]) != from:
				net.send(int(r[R_PEER]), m)
	var slot := int(m[1])
	if slot == local_slot or slot < 0 or slot >= players.size():
		return
	var cp: Player = players[slot]
	SePlayer.play_cue(str(m[2]), cp.position + (Vector2(float(m[3]), float(m[4])) if m.size() > 4 else Vector2.ZERO))

# GLYPH [slot, kind, seed] (reliable, host -> the console of `slot`; INFERRED layout, ours): the Aliorumnas / Nova Skeleton glyph reached that player's copy on the host. V-OBSERVED
# 2026-12-03: the guest learns it on her own console, so that console runs the offline learn (EnemyMazeSpell.learn_for: item 2061 + kind, LCK roll, her save).
func _glyph_send(slot: int, kind: int, seed_: int) -> void:
	_pvp_route([GLYPH, slot, kind, seed_], slot)

func _glyph_msg(m: Array) -> void:
	var slot := int(m[1])
	if slot == local_slot and slot < players.size():
		glyph_learned = EnemyMazeSpell.learn_for(players[slot], int(m[2]), int(m[3]))

var glyph_learned := -1   # the item this console's player learned from the last GLYPH (tests)

# ---- Survival PvP (stage/pvp_target.gd, stage/pvp.gd; SURVIVAL.md "Player vs player damage"). The attacker's console finds its attack on a remote copy and sends
# PVP_HIT [attacker slot, victim slot, power, flags, attacker x] (a client's goes through the host); the victim's console judges it (Pvp.victim_hit) and answers with
# PVP_REPORT [attacker slot, victim slot, damage, victim dead] = player event 2: the attacker scores +10 x damage (+500 for the kill) and sees the damage number.
func _pvp_targets() -> Array:
	var out := []
	for i in players.size():
		if i != local_slot:   # never your own attacks
			out.append(PvpTarget.create(players[i], i, _pvp_send))
	return out

func _pvp_send(victim: int, power: float, flags: int, src_x: float) -> void:
	var pt: Vector2 = PvpTarget.last_hit_point
	_pvp_route([PVP_HIT, local_slot, victim, power, flags, src_x, pt.x if pt != Vector2.INF else 0.0, pt.y if pt != Vector2.INF else 0.0, pt != Vector2.INF], victim)

func _pvp_route(m: Array, to_slot: int) -> void:   # to a console by roster slot; clients only talk to the host
	if net == null or to_slot < 0 or to_slot >= roster.size():
		return
	if to_slot == local_slot:
		_on_packet(0, m)
	elif is_host():
		net.send(int(roster[to_slot][R_PEER]), m)
	else:
		net.send(1, m)

func _pvp_hit_msg(m: Array) -> void:
	var victim := int(m[2])
	if victim != local_slot:
		if is_host():
			_pvp_route(m, victim)   # relay to the victim's console
		return
	if players.is_empty() or victim >= players.size():
		return
	var pt: Vector2 = Vector2(float(m[6]), float(m[7])) if m.size() > 8 and bool(m[8]) else Vector2.INF   # the reported hit point: the contact point of the attacker's region, else the body
	replay_judge(int(m[1]), float(m[3]), int(m[4]), float(m[5]), pt)

## Packet guard of the newer handlers (ATK, STAGE_END, Dullahan part sync; M10/01 audit c): `m` has at least `size` entries and each entry at `idx` is a number
## (int / float / bool). A malformed packet from a modified client is dropped (and not relayed) instead of script-erroring the handler. The older handlers trust the peer.
static func packet_ok(m: Array, size: int, idx: Array) -> bool:
	if m.size() < size:
		return false
	for i: int in idx:
		var t := typeof(m[i])
		if t != TYPE_INT and t != TYPE_FLOAT and t != TYPE_BOOL:
			return false
	return true

func _atk_msg(from: int, m: Array) -> void:   # ATK [slot, records]: the host relays above 2 consoles, every console replays the records of the others
	if players.is_empty() or not packet_ok(m, 3, [1]) or not m[2] is Array:
		return
	if is_host() and roster.size() > 2:
		_relay(from, m)
	replay.apply(int(m[1]), m[2])

## The victim's console judges a hit from `attacker` (Pvp.victim_hit) and answers with the PVP_REPORT. Used by PVP_HIT (attacker-side path) and by the replayed attacks'
## ReplayVictim (RP-2). `pt` = the reported contact point, Vector2.INF = the victim's body centre. true = the hit landed.
func replay_judge(attacker: int, power: float, flags: int, src_x: float, pt: Vector2) -> bool:
	if local_slot < 0 or local_slot >= players.size():
		return false
	var victim: Player = players[local_slot]
	var r := Pvp.victim_hit(victim, true, power, flags, src_x)
	if int(r.result) != 0:
		return false
	if pt == Vector2.INF:
		pt = victim.body_rect().get_center()
	_pvp_route([PVP_REPORT, attacker, local_slot, int(r.damage), bool(r.dead), pt.x, pt.y, flags, PVP_MODE_NORMAL], attacker)
	return true

func _pvp_report_msg(m: Array) -> void:
	var attacker := int(m[1])
	if attacker != local_slot:
		if is_host():
			_pvp_route(m, attacker)
		return
	var v := int(m[2])
	var victim: Node2D = players[v] if v >= 0 and v < players.size() and is_instance_valid(players[v]) else null
	var mode: int = int(m[8]) if m.size() > 8 else PVP_MODE_NORMAL
	var pt: Variant = Vector2(float(m[5]), float(m[6])) if m.size() > 6 else null
	var flags: int = int(m[7]) if m.size() > 7 else 0
	Pvp.show_report(victim, pt, flags, mode, int(m[3]))   # player event 2 on the attacker's console (0x824626f0): the hit spark, then the damage number
	if mode != PVP_MODE_SPARK_ONLY and session != null:
		session.pvp_scored(int(m[3]), bool(m[4]))

# ---- clock (M5/25): the host owns it, scores are per player (V 2026-11-08). CLOCK = [elapsed, penalty, started] every 0.5 s (unreliable) and at once
# when the clock starts or a penalty is added (reliable); END = [code] when the host sets the result.
func _clock_msg() -> Array:
	var h := session.hud
	return [CLOCK, h.elapsed if h != null else 0.0, h.penalty_true if h != null else 0.0, h.timer_started if h != null else false]

func _clock_tick(dt: float) -> void:
	if session == null or not is_host() or session.result != 0:
		return
	var h := session.hud
	_clock_t += dt
	var event: bool = h != null and (h.timer_started != _sent_started or h.penalty_true != _sent_penalty)
	if event:
		_sent_started = h.timer_started
		_sent_penalty = h.penalty_true
		_send_members(_clock_msg())
		_clock_t = 0.0
	elif _clock_t >= 1.0 / CLOCK_HZ:
		_clock_t = 0.0
		net.send(0, _clock_msg(), false)

func abort_stage() -> void:   # result -3 (abort): the host decides and every console ends the level (who may request it online: roadmap M5/25 gap)
	if is_host() and session != null:
		session.end(-3)

# ---- gimmick state digest (M5/29): GIM = [hashes] every GIM_PERIOD s from the host (unreliable); a client compares with its own list and sends
# GIM_REQ = [indexes into StageObjects.gimmick_addresses()] for the differing ones; the host answers GIM_VARS = [[index, vars], ...].
const GIM_PERIOD := 2.0
var _gim_t := 0.0
var gim_resynced := 0              # nodes whose state was replaced by the host's (tests)

func _gim_tick(dt: float) -> void:
	if objs == null or not is_host() or session == null or session.result != 0:
		return
	_gim_t += dt
	if _gim_t >= GIM_PERIOD:
		_gim_t = 0.0
		net.send(0, [GIM, objs.gimmick_digest()], false)

func _gim_compare(m: Array) -> void:
	if objs == null:
		return
	var mine := objs.gimmick_digest()
	var theirs: PackedInt64Array = m[1]
	var diff := []
	for i in mini(mine.size(), theirs.size()):
		if mine[i] != theirs[i]:
			diff.append(i)
	if not diff.is_empty():
		net.send(1, [GIM_REQ, diff])

func _gim_answer(from: int, m: Array) -> void:
	if objs == null:
		return
	var ids := objs.gimmick_addresses()
	var out := []
	for i: Variant in m[1]:
		if (i is int or i is float) and int(i) >= 0 and int(i) < ids.size():
			var n := objs.world_node(ids[int(i)])
			if n != null:
				out.append([int(i), objs.gimmick_vars(n)])
	net.send(from, [GIM_VARS, out])

func _gim_apply(m: Array) -> void:
	if objs == null:
		return
	var ids := objs.gimmick_addresses()
	for e in m[1]:
		var i := int(e[0])
		if i >= 0 and i < ids.size():
			objs.gimmick_vars_apply(objs.world_node(ids[i]), e[1])
			gim_resynced += 1

# Pause menu Exit Game online (INFERRED, V unsure): the host's Exit aborts the stage for everyone (result -3, END reaches every console), a client's
# Exit just leaves the team: the connection closes (no LEAVE message: the roster must not compact during a stage; the host's _on_peer_left hides
# its copy) and the screen goes back to Co-op Mode. Returns true when this console stays in the stage flow (host: the result follows).
func exit_stage() -> bool:
	if is_host():
		abort_stage()
		return true
	shutdown()
	players = []
	return false

# ---- enemy shots (M5/29, StageObjects "Enemy shots online"): the host announces each tracked shot once (SHOT_NEW = [id, script path, owner enemy index,
# state], reliable), streams [[id, x, y, rotation, visible, dead], ...] at 30 Hz as the 3rd field of ENEMIES (unreliable) and SHOT_DEL = [ids] (reliable) when one is gone.
const SHOT_LOOK_HEAL := 0.5        # s: an unchanged shot look is re-sent this often (a lost unreliable packet heals)
var shots_sent := 0                # SHOT_NEW messages sent (tests)
var shot_bytes_total := 0          # payload bytes of SHOT_NEW / SHOTS sent (tests)

func _send_shots() -> Array:   # announces / retires shots (reliable); returns the live list for the ENEMIES packet
	if objs == null:
		return []
	var live := []
	var gone := []
	var es := objs.all_enemies()
	for sh in objs.shots:
		var n = sh.node
		var alive: bool = is_instance_valid(n) and not n.is_queued_for_deletion() and not (("dead" in n) and n.dead)
		if not alive:
			if sh.sent:
				gone.append(sh.id)
			sh["sent"] = false
			sh["done"] = true
			vis.forget_shot(sh.id)
			continue
		if not sh.sent:
			sh["sent"] = true
			shots_sent += 1
			var nm := [SHOT_NEW, sh.id, vis.script_ref(n), es.find(sh.owner), objs.shot_state(n)]
			shot_bytes_total += var_to_bytes(nm).size()
			_send_members(nm)
		if n is Node2D:
			var lk := shot_look(n)   # only when it changed, and every SHOT_LOOK_HEAL s (the stream is unreliable): bytes (M5/34 bandwidth)
			sh["look_t"] = float(sh.get("look_t", 0.0)) + 1.0 / SEND_HZ
			var heal: bool = sh.look_t >= SHOT_LOOK_HEAL
			if lk != sh.get("look") or heal:
				sh["look"] = lk
				sh["look_t"] = 0.0
			else:
				lk = []
			live.append([sh.id, n.position.x, n.position.y, n.rotation, n.visible, ("dead" in n) and n.dead, lk, vis.shot_vars(n, sh.id, heal)])   # [7] changed drawing or contact variables
	if not gone.is_empty():
		for positions: Dictionary in _shot_last.values():
			for id: int in gone:
				positions.erase(id)
		_send_members([SHOT_DEL, gone])
	objs.shots = objs.shots.filter(func(sh): return not sh.get("done", false))
	return live

func _shots_apply(list: Array) -> void:
	if objs == null:
		return
	for e in list:
		var s = objs.shot_by_id(int(e[0]))
		if is_instance_valid(s) and s is Node2D:
			_set_interp(s, s.position, Vector2(float(e[1]), float(e[2])))
			s.rotation = float(e[3])
			s.visible = bool(e[4])
			if "dead" in s and bool(e[5]):
				s.dead = true
			if e.size() > 6:
				_shot_look_apply(s, e[6])
			if e.size() > 7 and not (e[7] as Dictionary).is_empty():
				vis.apply_shot_vars(s, e[7])

## A client's shot runs no script (StageObjects.spawn_net_shot), so whatever its script does to its body sprite (`spr`: frame stepping, spin, fades,
## flips) froze there (M5/34). Generic: the node's modulate plus its `spr` anim / frame / rotation / scale / flip / modulate / visible. [] = no `spr`.
## Not covered: shots that draw with _draw() from script state, child parts other than `spr` (roadmap M5/34 "shots").
static func shot_look(n: Node2D) -> Array:
	var sp = n.get("spr")
	if not (sp is Sprite2D or sp is AnimatedSprite2D) or not is_instance_valid(sp):
		return [n.modulate.to_rgba32()]
	var anim := String(sp.animation) if sp is AnimatedSprite2D else ""
	return [n.modulate.to_rgba32(), anim, sp.frame, sp.rotation, sp.scale.x, sp.scale.y, sp.flip_h, sp.modulate.to_rgba32(), sp.visible]

static func _shot_look_apply(s: Node2D, l: Array) -> void:
	if l.is_empty():
		return
	s.modulate = Color.hex(int(l[0]))
	var sp = s.get("spr")
	if l.size() < 9 or not (sp is Sprite2D or sp is AnimatedSprite2D) or not is_instance_valid(sp):
		return
	if sp is AnimatedSprite2D:
		var a := StringName(l[1])
		if sp.sprite_frames != null and sp.sprite_frames.has_animation(a):
			if sp.animation != a:
				sp.animation = a
			sp.pause()
			sp.frame = int(l[2])
	elif sp.hframes * sp.vframes > int(l[2]):
		sp.frame = int(l[2])
	sp.rotation = float(l[3])
	sp.scale = Vector2(float(l[4]), float(l[5]))
	sp.flip_h = bool(l[6])
	sp.modulate = Color.hex(int(l[7]))
	sp.visible = bool(l[8])

# ---- world events (StageObjects.act): [WORLD_REQ / WORLD, address, kind, arg, slot]. The host orders them: its own input is applied and broadcast,
# a client's goes to the host first (WORLD_REQ), is applied there and broadcast to every client, the sender included (it did not apply it).
func _world_act(node: Node, kind: String, arg: float) -> void:
	var id := objs.world_id(node)
	if id.is_empty():
		objs.apply_world(node, kind, arg, local_slot)   # not addressable: local only
		return
	if is_host():
		objs.apply_world(node, kind, arg, local_slot)
		_send_members([WORLD, id, kind, arg, local_slot])
	else:
		net.send(1, [WORLD_REQ, id, kind, arg, local_slot])

func _world_host(m: Array) -> void:
	if objs == null:
		return
	var node := objs.world_node(m[1])
	if node == null:
		return
	objs.apply_world(node, str(m[2]), float(m[3]), int(m[4]))
	_send_members([WORLD, m[1], m[2], m[3], m[4]])

func _world_apply(m: Array) -> void:
	if objs == null:
		return
	var node := objs.world_node(m[1])
	if node != null:
		objs.apply_world(node, str(m[2]), float(m[3]), int(m[4]))

func _on_session_ended(code: int) -> void:
	if net == null or session == null:
		return
	if is_host():
		_send_members([END, code])

# ---- stage-end wait (page 0x25, stage_end_wait.gd)
func connection_up() -> bool:
	return not _closed and net != null and net.online()

func other_member_slots() -> Array:   # roster slots of the other members still in the session
	var out := []
	for i in roster.size():
		if i != local_slot and not _gone.has(int(roster[i][R_PEER])):
			out.append(i)
	return out

func send_stage_end(total: int, bits: int) -> void:
	net.send(0 if is_host() else 1, [STAGE_END, local_slot, total, bits])

func drop_member(slot: int) -> void:   # host: the peer kick; the disconnect signal does the rest (_on_peer_left)
	if not is_host() or net == null or slot <= 0 or slot >= roster.size():
		return
	var peer := int(roster[slot][R_PEER])
	_gone[peer] = true
	print("net: peer %d (slot %d) silent at the stage end: dropped" % [peer, slot])
	net.kick(peer)

func _stage_end_msg(from: int, m: Array) -> void:
	if not packet_ok(m, 4, [1, 2, 3]):
		return
	if is_host():
		_relay(from, m)
	var slot := int(m[1])
	if slot != local_slot and slot >= 0 and slot < roster.size():
		end_wait.receive(slot, int(m[2]), int(m[3]))

var _clock_seen := [0.0, 0.0, false]   # client: the newest CLOCK of this stage

func _apply_clock(m: Array) -> void:
	if is_host() or session == null or session.result != 0:
		return
	# The host's values only grow. A smaller one is a 2 Hz value that a reliable event overtook.
	if float(m[1]) < _clock_seen[0] or float(m[2]) < _clock_seen[1] or (_clock_seen[2] and not bool(m[3])):
		return
	_clock_seen = [float(m[1]), float(m[2]), bool(m[3])]
	if session.hud != null:
		session.hud.apply_clock(float(m[1]), float(m[2]), bool(m[3]))

# ---- stage-start barrier (M5/35 MA-7, docs/NETCODE.md 5: 0x8247be48 / 0x8247d240). Every console freezes its built stage; a client repeats STAGE_READY every 1 s;
# the host, once every member's arrived or the member is gone, sends GO and starts; a client starts 1000 - min(RTT, 2000) / 2 ms after GO reaches it. Nothing in a
# held stage runs (intro camera, clock, enemies, players), so no one-shot message (shot, world event, chest) is made while a console still has no stage.
const READY_RESEND := 1.0
const GO_DELAY_MS := 1000
var _held: Node = null             # the stage root frozen until the barrier opens (null = running)
var _ready_peers := {}             # host: members whose STAGE_READY came in (also before the host's own stage exists); cleared at START
var _ready_t := 0.0
var _go_t := -1.0                  # client: seconds left after GO (< 0: no GO yet)

func start_barrier(stage: Node) -> void:   # right after attach(), by the one that built the stage
	_held = stage
	_ready_t = 0.0
	_go_t = -1.0
	process_mode = Node.PROCESS_MODE_ALWAYS   # the session keeps running inside a frozen stage
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	_barrier_tick(0.0)

func stage_held() -> bool:
	return _held != null

func _barrier_release() -> void:
	if _held == null:
		return
	if is_instance_valid(_held):
		_held.process_mode = Node.PROCESS_MODE_INHERIT
	_held = null
	process_mode = Node.PROCESS_MODE_INHERIT

func _barrier_tick(dt: float) -> void:
	if _held == null:
		return
	if is_host():
		for r in roster:
			var peer := int(r[R_PEER])
			if peer != 1 and not _gone.has(peer) and not _ready_peers.has(peer):
				return
		_send_members([GO])
		_barrier_release()
		return
	if _go_t >= 0.0:
		_go_t -= dt
		if _go_t <= 0.0:
			_barrier_release()
		return
	_ready_t -= dt
	if _ready_t <= 0.0:
		_ready_t = READY_RESEND
		net.send(1, [STAGE_READY])

static func go_delay(rtt_ms: int) -> float:   # s
	return (GO_DELAY_MS - mini(rtt_ms, 2000) / 2.0) / 1000.0

func _physics_process(dt: float) -> void:
	if net != null:
		net.tick(dt)   # WebRTC: the own ping
	_barrier_tick(dt)
	end_wait.tick(dt)
	if lobby and not started:
		_lobby_tick(dt)
	if players.is_empty():
		return
	_clock_tick(dt)
	_gim_tick(dt)
	_hold_tick()
	for n in _interp.keys():
		if not is_instance_valid(n):
			_interp.erase(n)
			continue
		var it: Array = _interp[n]
		it[2] += dt
		n.position = (it[0] as Vector2).lerp(it[1], minf(it[2] * SEND_HZ, 1.0))
		if n is Player:
			n.fx = n.position.x
			n.fy = n.position.y
	vis.follow()
	_copy_looks(minf(dt, Player.DT_MAX))
	_send_t += dt
	if _send_t < 1.0 / SEND_HZ:
		return
	var dt_since_send := _send_t
	_send_t = 0.0
	var me: Player = players[local_slot]
	var ps := [PLAYER, local_slot, me.position.x, me.position.y, String(me.spr.animation), me.spr.frame, me.facing, me.hp, me.max_hp, me.dead, me.mp, me.max_mp, copy_status(me), motion_of(me), look_of(me)]   # [12] = status word (0x82461f50: bit 2 = holds a Water of Life, host +0xa7c; the rest ours), [13] motion word, [14] body look (ours, M5/34)
	if StageSession.survival() and session != null:   # Survival: every player-state packet carries the sender's Results Total (packet bytes 0x1a..0x1d, 0x8243f738)
		session.publish_total()
		ps.append(session.total())
		ps.append(me.guard_region())   # [16] the shield guard region (SH-G1): the other consoles' Gergoth beam stops at it (RP-4)
	var recs := replay.take()
	if not recs.is_empty():   # RP-1: at most 32 attack records per PLAYER tick, reliable and ordered
		net.send(0 if is_host() else 1, [ATK, local_slot, recs])
	var vm := _next_vis(local_slot, vis.collect())
	net.send(0 if is_host() else 1, ps, false)
	_send_vis(0 if is_host() else 1, vm)
	if is_host():
		var wd := vis.collect_world()   # what the host's enemies made this tick (scythe, glyph, mold threads): every client draws it
		if not wd.is_empty():
			_send_vis(0, _next_vis(NetVisuals.WORLD, wd))
	if measure:
		player_bytes_total += var_to_bytes(ps).size()
		vis_bytes_total += var_to_bytes(vm).size()
	if is_host():
		_send_enemies(dt_since_send, _send_shots())
		_send_enemy_sounds()

# ENEMIES carries two lists (indexed enemy snapshots and shots) in one or more batches per peer. A client gets at 30 Hz only the enemies near its own player (INTEREST px, the
# camera's full-map view included generously) whose snapshot changed since the last send to that client; every enemy, near or far, goes out
# once per ENEMY_REFRESH seconds (a lost unreliable packet heals, far enemies still creep along, a puppet that missed a change catches up).
# A sleeping enemy costs nothing, a far one costs 1/60 of a near one.
const ENEMY_REFRESH := 2.0
const REPEAT_TICKS := 4            # state ticks without a change before the repeat; at once, every step of an animation would go out twice (+6 %)
const INTEREST := 1500.0
var _enemy_last := {}              # peer -> last snapshot sent per enemy index
var _enemy_again := {}             # peer -> {enemy index: ticks left}: a change that nothing followed is sent once more, in case it was lost
var _shot_last: Dictionary = {}    # peer -> shot id -> last position sent
var _enemy_refresh_t := 0.0
var enemy_bytes_total := 0         # all ENEMIES payload bytes sent so far (tests: bytes per second per client)
var enemy_bytes_sent := 0          # payload bytes of the biggest ENEMIES message of the last tick (tests, bandwidth numbers)
var measure := false                # tests / tools: tally ENEMIES entry bytes per enemy script in enemy_bytes_by_class (bandwidth audit, M5/34)
var enemy_bytes_by_class := {}
var player_bytes_total := 0        # measure: this console's own PLAYER / VIS payload bytes sent
var vis_bytes_total := 0

## Include the last position this peer knows. A teleport or a player entering
## the old area must clear the stale puppet before the next periodic refresh.
static func _in_interest(at: Vector2, point: Vector2) -> bool:
	return absf(point.x - at.x) <= INTEREST and absf(point.y - at.y) <= INTEREST


func _send_enemies(dt: float, live_shots: Array = []) -> void:
	var es := objs.all_enemies()
	_enemy_refresh_t += dt
	var refresh := _enemy_refresh_t >= ENEMY_REFRESH
	if refresh:
		_enemy_refresh_t = 0.0
	var snaps := []
	for e in es:
		snaps.append(e.net_snapshot())
	enemy_bytes_sent = 0
	for r in roster:
		var peer := int(r[R_PEER])
		var slot := slot_of(peer)
		if peer == 1 or _gone.has(peer) or slot < 0 or slot >= players.size():
			continue
		var last: Array = _enemy_last.get(peer, [])
		var full := refresh or last.size() != es.size()
		if last.size() != es.size():
			last.resize(es.size())
			_enemy_last[peer] = last
		var at: Vector2 = players[slot].position
		var again: Dictionary = _enemy_again.get_or_add(peer, {})
		var out := []
		for i in es.size():
			var changed: bool = snaps[i] != last[i]
			var repeat := false
			if changed:
				again[i] = REPEAT_TICKS
			elif again.has(i):
				again[i] -= 1
				if again[i] <= 0:
					again.erase(i)
					repeat = true
			if not full and not changed and not repeat:
				continue
			if full or _in_interest(at, es[i].position) or _in_interest(at, Vector2(last[i][0], last[i][1])):
				last[i] = snaps[i]
				var entry := [i, snaps[i]]
				if float(snaps[i][5]) <= 0.0 or bool(snaps[i][9]):   # dead: [2] = the slot that struck the last blow (kill credit, MA-2)
					entry.append(local_slot if es[i].own_hit else es[i].remote_hitter)
				out.append(entry)
				if measure:
					var k: String = es[i].get_script().resource_path.get_file()
					enemy_bytes_by_class[k] = int(enemy_bytes_by_class.get(k, 0)) + var_to_bytes([i, snaps[i]]).size()
		var positions: Dictionary = _shot_last.get_or_add(peer, {})
		var near_shots: Array = []
		for shot: Array in live_shots:
			var id: int = shot[0]
			var point: Vector2 = Vector2(shot[1], shot[2])
			# SHOT_NEW already gave every peer the spawn position, even far away.
			var previous: Vector2 = positions.get_or_add(id, point)
			if full or _in_interest(at, point) or _in_interest(at, previous):
				positions[id] = point
				near_shots.append(shot)
		if out.is_empty() and near_shots.is_empty():
			continue
		if measure:
			enemy_bytes_by_class["(shots)"] = int(enemy_bytes_by_class.get("(shots)", 0)) + var_to_bytes(near_shots).size()
		for packet: Array in _enemy_packets(out, near_shots):
			var nb := net.send(peer, packet, false)
			enemy_bytes_sent = maxi(enemy_bytes_sent, nb)
			enemy_bytes_total += nb

## Each packet is an ordinary independently applicable ENEMIES message.
## Array entries serialize inline, so account for both list headers once
## and each complete entry once. Only an oversized singleton needs reliable
## delivery. A dropped batch heals on the existing periodic refresh.
static func _enemy_packets(enemies: Array, shots: Array) -> Array:
	var packets: Array = []
	var msg := [ENEMIES, [], []]
	var header := var_to_bytes(msg).size()
	var used := header
	for group in [1, 2]:
		var entries: Array = enemies if group == 1 else shots
		for entry: Array in entries:
			var size := var_to_bytes(entry).size()
			if used > header and used + size > NetTransport.UNRELIABLE_BUDGET:
				packets.append(msg)
				msg = [ENEMIES, [], []]
				used = header
			msg[group].append(entry)
			used += size
	if used > header:
		packets.append(msg)
	return packets

func _set_interp(n: Node2D, from: Vector2, to: Vector2) -> void:
	if from.distance_to(to) > SNAP_DIST:
		from = to
	n.position = from
	_interp[n] = [from, to, 0.0]

## Floor messages are ordered with boss completion. Every guest needs collision
## changes, even when the boss is outside the enemy snapshot interest area.
func _send_floor(kind: int, impact: Vector2, index: int) -> void:
	_send_members([BOSS_FLOOR, index, kind, impact])


func _apply_floor(m: Array) -> void:
	if m.size() != 4 or not (m[1] is int and m[2] is int and m[3] is Vector2):
		return
	var index: int = m[1]
	var impact: Vector2 = m[3]
	if index >= 0 and index < objs.fafni_floors.size() and impact.is_finite():
		objs.fafni_floors[index].message(m[2], impact)


# ---- the gate (docs/NETCODE.md "What a guest may send"). Everything a guest can send, by shape: n = finite number or bool, s = text, a = list, v = finite Vector2,
# r = Rect2; after "|" optional. Any other message type from a guest is dropped. OWN lists where a message names a slot: it must be the sender's.
const SHAPES := {HELLO: "n|snnn", CHAR: "nn", READY: "n", REQUEST: "nn", LEAVE: "", PLAYER: "nnnsnnnnnnn|nnanr", VIS: "na|n", ATK: "na", HIT: "nnn|a",
	CHEST_REQ: "nnnnnnnn", WORLD_REQ: "asnn", GIM_REQ: "a", WATER: "nn", DUAL: "nnnnnn", UNION: "nnnnv", PHRASE: "nn", SOUND: "ns|nn", SOUND_LOOP: "nnnsnn",
	STAGE_END: "nnn", STAGE_READY: "", PVP_HIT: "nnnnn|nnn", PVP_REPORT: "nnnn|nnnn", HOLD_STOP: "n"}
const OWN := {PLAYER: 1, VIS: 1, ATK: 1, WATER: 1, DUAL: 1, UNION: 1, PHRASE: 1, SOUND: 1, SOUND_LOOP: 1, STAGE_END: 1, PVP_HIT: 1, PVP_REPORT: 2, CHEST_REQ: 2, WORLD_REQ: 4}

static func shape_ok(m: Array, shape: String) -> bool:
	var need := shape.find("|")
	var kinds := shape.replace("|", "")
	if m.size() - 1 < (need if need >= 0 else kinds.length()):
		return false
	for i in mini(m.size() - 1, kinds.length()):
		var v: Variant = m[i + 1]
		var ok := false
		match kinds[i]:
			"n":
				ok = v is bool or v is int or (v is float and is_finite(v))
			"s":
				ok = v is String
			"a":
				ok = v is Array
			"v":
				ok = v is Vector2 and (v as Vector2).is_finite()
			"r":
				ok = v is Rect2 and (v as Rect2).is_finite()
		if not ok:
			return false
	return true

func _may_pass(from: int, m: Array) -> bool:
	if m.is_empty() or not m[0] is int:
		return false
	if from == 0:
		return true   # this console to itself (_pvp_route)
	if not is_host():
		return from == 1
	if not SHAPES.has(m[0]) or not shape_ok(m, SHAPES[m[0]]):
		return false
	return not OWN.has(m[0]) or int(m[OWN[m[0]]]) == slot_of(from)

func _on_packet(from: int, m: Array) -> void:
	if not _may_pass(from, m):
		return
	match int(m[0]):
		BOSS_COMPLETE, BOSS_FLOOR:
			if from != 1 or is_host() or _closed or players.is_empty() or objs == null or not objs.use_host_completion:
				return
			if int(m[0]) == BOSS_FLOOR:
				_apply_floor(m)
			elif m.size() == 1:
				objs.boss_flag = true
		HELLO:
			if not is_host() or slot_of(from) >= 0:
				return   # a member that greets again is not a new one to refuse
			if lobby:
				_lobby_hello(from, m)
				return
			if started or roster.size() >= MAX_PLAYERS:
				net.kick(from)   # full: no late join in the prototype
				return
			roster.append([from, int(m[1])])
			print("net: peer %d joined as slot %d" % [from, roster.size() - 1])
			if roster.size() == MAX_PLAYERS:
				started = true
				_ready_peers.clear()
				net.send(0, [START, roster])
				start.emit(roster, local_slot)
		START:
			roster = m[1]
			if m.size() > 2:
				start_seed = int(m[2])
			state = State.STARTED
			for i in roster.size():
				if int(roster[i][0]) == net.my_id():
					local_slot = i
			started = true
			print("net: session started, local slot %d of %d" % [local_slot, roster.size()])
			start.emit(roster, local_slot)
		PLAYER, VIS:
			if players.is_empty():
				return   # back in the lobby while the others are still in the stage
			if is_host() and roster.size() > 2:
				_relay(from, m)
			if int(m[0]) == PLAYER:
				_apply_player(m)
			else:
				vis.receive(int(m[1]), m[2], int(m[3]) if m.size() > 3 and m[3] is int else -1)
		ATK:
			_atk_msg(from, m)
		STAGE_END:
			_stage_end_msg(from, m)
		ENEMIES:
			if is_host() or objs == null:
				return
			var es := objs.all_enemies()
			for entry in m[1]:
				var i := int(entry[0])
				if i < 0 or i >= es.size():
					continue
				var e: EnemyBase = es[i]
				var from_pos := e.position
				if entry.size() > 2:
					e.own_hit = int(entry[2]) == local_slot   # before apply_snapshot: it replays the death
				e.apply_snapshot(entry[1])
				_set_interp(e, from_pos, e.position)
			if m.size() > 2:
				_shots_apply(m[2])
		HIT:
			if not is_host() or objs == null:
				return
			if not packet_ok(m, 4, [1, 2, 3]):
				return
			var es := objs.all_enemies()
			var i := int(m[1])
			if i >= 0 and i < es.size():
				var slot := slot_of(from)
				EnemyBase.remote_slot = slot   # this member's hit: if it kills, it is not the host's kill (MA-2)
				var info: Array = m[4] if m.size() > 4 and m[4] is Array and _hit_info_ok(m[4]) else []   # the part / attacker record its walk marked (forward_hit)
				var who: Node2D = players[slot] if slot >= 0 and slot < players.size() else null
				var d: float = EnemyBase.apply_net_hit(es[i], float(m[2]), int(m[3]), info, who)
				EnemyBase.remote_slot = -1
				net.send(from, [HIT_DONE, i, d, int(m[3])])
		HIT_DONE:
			_hit_feedback(int(m[1]), float(m[2]), int(m[3]))
		CHEST_REQ:
			if is_host() and not _gone.has(from) and packet_ok(m, 9, [1, 2, 3, 4, 5, 6, 7, 8]) and slot_of(from) == m[2]:
				_host_open(m)
		CHEST:
			if not is_host() and from == 1 and packet_ok(m, 4, [1, 2, 3]):
				_apply_chest(m)
		MIMIC_OPEN:
			if from == 1 and not is_host() and m.size() == 3 and m[1] is int and m[2] is int:
				if m[1] >= 0 and m[1] < chests.size() and m[2] >= 0 and m[2] < players.size():
					chests[m[1]].open_mimic(players[m[2]])
		WORLD_REQ:
			if is_host():
				_world_host(m)
		WORLD:
			if not is_host():
				_world_apply(m)
		CLOCK:
			_apply_clock(m)
		GIM:
			if not is_host():
				_gim_compare(m)
		GIM_REQ:
			if is_host():
				_gim_answer(from, m)
		SHOT_NEW:
			if not is_host() and objs != null:
				objs.spawn_net_shot(int(m[1]), str(m[2]), m[4])
		WATER:
			_water_msg(from, m)
		DUAL:
			_dual_msg(from, m)
		UNION:
			_union_msg(from, m)
		HOLD:
			_hold_msg(from, m)
		ENEMY_SE:
			_enemy_se_msg(from, m)
		ENEMY_LOOP:
			_enemy_loop_msg(from, m)
		DRAIN:
			_drain_msg(from, m)
		HOLD_STOP:
			_hold_stop_msg(from, m)
		PHRASE:
			_phrase_msg(from, m)
		SOUND:
			_sound_msg(from, m)
		SOUND_LOOP:
			_loop_msg(from, m)
		GLYPH:
			_glyph_msg(m)
		PVP_HIT:
			_pvp_hit_msg(m)
		PVP_REPORT:
			_pvp_report_msg(m)
		SHOT_DEL:
			if not is_host() and objs != null:
				for id in m[1]:
					objs.remove_net_shot(int(id))
		GIM_VARS:
			if not is_host():
				_gim_apply(m)
		STAGE_READY:
			if is_host():
				_ready_peers[from] = true
		GO:
			if not is_host() and _held != null and _go_t < 0.0:
				_go_t = go_delay(net.ping_ms(1))
		END:
			if not is_host() and session != null:
				_barrier_release()   # a result while still held: the splash must run
				if StageSession.survival():
					session.survival_host_ended()   # message 7 only releases the client; it keeps its OWN result (0x8247d3a0, SURVIVAL.md "Round end")
				else:
					session.end_remote(int(m[1]))
		GONE:   # [slot]: a member left (the host knows first)
			if not is_host() and packet_ok(m, 2, [1]) and int(m[1]) >= 0 and int(m[1]) < roster.size() and int(m[1]) != local_slot:
				_member_gone(int(roster[int(m[1])][R_PEER]))
		WELCOME, REFUSE, ROSTER, SETTINGS, DISBAND, KICKED, NOTICE:
			_lobby_client_msg(m)
		CHAR, READY, REQUEST, LEAVE:
			_lobby_host_msg(from, m)

const STATUS_WATER := 4   # status bit 2 of +0x1c
const STATUS_GROUND := 0x100   # not an exe bit: the sender stands on ground. A copy runs no physics, so without it its on_ground stays false and
							   # footBreakFloor / footSwitch / moveFloor riders never count it (_riding, stage_mover.gd)
const STATUS_SKELETON := 0x200 # not an exe bit: the sender is in skeleton form; the copy swaps to / from the skl_pl sprite (CoopDeath runs local slots only)

const STATUS_DOWN := 0x400     # not an exe bit: Player.down (the death hop landed). The copy's console spawns the same grave (CoopDeath.remote_step)
const STATUS_LOW := 0x800      # not an exe bit: Player.low_posture() (crouch / slide / hard landing / low hurt): the copy's body rect and target point (enemy aim, PushBox)
const STATUS_CAPE := 0x1000    # not an exe bit: the Cape of Invisibility is worn (GetStat 0x23): hides the copy's ailment look (gate 0x82453440)
const STATUS_AIL := 0x10000    # not exe bits: PlayerAilments.has[i] at bit 16 + i (poison, curse, stone): the copy's status look (PlayerStatusLook) and Player.stone

## The sender's status word (index 12). Copies run no physics, CoopDeath or ailment tick: every flag another console's code reads from a player is here.
static func copy_status(p: Player) -> int:
	var s := status_of(p) | (STATUS_GROUND if p.on_ground else 0) | (STATUS_SKELETON if SkeletonForm.is_skeleton(p) else 0)
	s |= (STATUS_DOWN if p.down else 0) | (STATUS_LOW if p.low_posture() else 0) | (STATUS_CAPE if int(p.equip_stat.get(0x23, 0)) > 0 else 0)
	if p.ailments != null:
		for i in 3:
			if p.ailments.has[i]:
				s |= STATUS_AIL << i
	return s

static func status_of(p: Object) -> int:
	return STATUS_WATER if SkeletonForm.holds_water(p) else 0

## Motion word (index 13, ours): exe state (+0x23c) and previous state (+0x240) for diffusionFloor, walk_dir for the PushBox push sender.
static func motion_of(p: Player) -> int:
	return (p.exe_state & 0xff) | ((p.exe_prev_state & 0xff) << 8) | ((p.walk_dir + 1) & 3) << 16 | ((p.bones_side + 1) & 3) << 18

## Body look (index 14, ours): what the owner's code does to the body sprite that the copy cannot derive from the anim name: modulate (death fade,
## flashes), rotation, draw offset (weapon art hop), hidden body (Mist, art dash), Cape fade, colour row shown. [] when all default (bytes).
static func look_of(p: Player) -> Array:
	var l := [p.spr.modulate.to_rgba32(), p.spr.rotation, p.draw_offset.x, p.draw_offset.y, p.invis_fade, p._colour_shown, p.spr.visible]
	return [] if l == LOOK_DEFAULT else l
const LOOK_DEFAULT := [0xffffffff, 0.0, 0.0, 0.0, 0.0, true, true]

func _apply_look(p: Player, look: Array) -> void:
	var l: Array = look if look.size() == LOOK_DEFAULT.size() and packet_ok(look, 7, [0, 1, 2, 3, 4, 5, 6]) else LOOK_DEFAULT
	p.spr.modulate = Color.hex(int(l[0]))
	p.spr.rotation = float(l[1])
	p.draw_offset = Vector2(float(l[2]), float(l[3]))
	p.spr.visible = bool(l[6])
	p.invis_fade = float(l[4])
	p._look._invis_look()
	p._colour_shown = bool(l[5])
	if p._invis_mat == null:
		p._apply_colour()

## Copies: the per-frame looks a Player runs in its own (here disabled) physics step: body afterimage trail and the ailment status look.
func _copy_looks(dt: float) -> void:
	for i in players.size():
		if i == local_slot:
			continue
		var p: Player = players[i]
		if not is_instance_valid(p):
			continue
		p._body_trail_step()
		if p.ailments != null:
			p.ailments._status_look(dt)

func _apply_player(m: Array) -> void:
	var slot := int(m[1])
	if slot == local_slot or slot < 0 or slot >= players.size():
		return
	if slot_gone(slot):
		return   # a late packet of a member that left
	var p: Player = players[slot]
	_set_interp(p, p.position, Vector2(float(m[2]), float(m[3])))
	p.on_ground = m.size() > 12 and (int(m[12]) & STATUS_GROUND) != 0
	var skel := m.size() > 12 and (int(m[12]) & STATUS_SKELETON) != 0
	if skel and not SkeletonForm.is_skeleton(p):
		SkeletonForm.become(p)   # before the anim: the sent name is a skl_pl anim
	elif not skel and SkeletonForm.is_skeleton(p):
		SkeletonForm.revive(p)   # before HP: revive fills HP, the packet then sets the sent value
	var a := StringName(m[4])
	if p.spr.sprite_frames != null and p.spr.sprite_frames.has_animation(a):
		if p.spr.animation != a:
			p.spr.frame = 0   # animation_changed fires before the frame resets: Player._place_sprite would read the old frame in the new anim
			p.spr.animation = a
		p.spr.pause()
		p.spr.frame = int(m[5])
	p.facing = int(m[6])
	var st := int(m[12]) if m.size() > 12 else 0
	if m.size() > 14:
		_apply_look(p, m[14])   # before _place_sprite: it adds draw_offset
		var mo := int(m[13])
		p.exe_state = mo & 0xff
		p.exe_prev_state = (mo >> 8) & 0xff
		p.walk_dir = ((mo >> 16) & 3) - 1
		p.bones_side = ((mo >> 18) & 3) - 1
		p.copy_dust(p.exe_state)
		p.crouching = (st & STATUS_LOW) != 0
		if int(p.equip_stat.get(0x23, 0)) > 0 != ((st & STATUS_CAPE) != 0):
			p.equip_stat = p.equip_stat.duplicate()
			if st & STATUS_CAPE:
				p.equip_stat[0x23] = 1
			else:
				p.equip_stat.erase(0x23)
		if p.ailments != null:
			for i in 3:
				p.ailments.has[i] = (st & (STATUS_AIL << i)) != 0
	p._place_sprite()
	p.hp = float(m[7])
	p.max_hp = float(m[8])
	p.mp = float(m[10])
	p.max_mp = float(m[11])
	if m.size() > 12:   # status bit 2 -> the copy's held-item flag, unless the copy is a skeleton (0x824626f0)
		p.set_meta("water_of_life", (int(m[12]) & STATUS_WATER) != 0 and not SkeletonForm.is_skeleton(p))
	if m.size() > 15 and session != null:   # Survival: the sender's Total into the local table (0x82440108)
		session.scores.set_score(StageSession.net_id(slot), int(m[15]))
	if m.size() > 16:   # Survival: the sender's shield guard region (a copy has no shield object)
		p.remote_guard = m[16]
	var was_dead := p.dead
	p.dead = bool(m[9])
	var was_down := p.down
	p.down = (st & STATUS_DOWN) != 0
	if p.down and not was_down:   # the grave takes the death spot: the sent position, not the interpolated one
		p.position = Vector2(float(m[2]), float(m[3]))
		p.fx = p.position.x
		p.fy = p.position.y
		_interp.erase(p)
	if session != null and session.coop_death != null:
		session.coop_death.remote_step(slot, p)   # the grave of a copy's first death (CoopDeath runs the flow for local slots only)
	if p.dead and not was_dead and skel:
		p.fall_apart()
	if p.dead and not was_dead and session != null and is_host() and not StageSession.survival() and session.all_dead():
		session.end(-2)   # run end when every player is dead (COOP.md "Run end"); the host owns the result

# ---- hits: a client's attack touched a puppet (EnemyBase.receive_hit -> here). The host applies it; damage 0 here, the HP comes back.
# HIT = [index, power, flags, [part, attacker centre, knock speed, attacker region vector]] (EnemyBase.net_hit_info): the host's copy gets the same
# part (Gergoth legs, Menace weak points, shields) and attacker record as the client's copy would have.
func _forward_hit(e: EnemyBase, power: float, flags: int, info: Array = []) -> float:
	net.send(1, [HIT, objs.all_enemies().find(e), power, flags, info])
	return 0.0

static func _hit_info_ok(a: Array) -> bool:   # packet guard of the HIT record (a malformed one is dropped, the hit still applies without a part)
	return a.size() >= 4 and typeof(a[0]) == TYPE_INT and a[1] is Vector2 and (typeof(a[2]) == TYPE_FLOAT or typeof(a[2]) == TYPE_INT) and a[3] is Vector2

func _hit_feedback(i: int, d: float, flags: int) -> void:   # the attacker's own screen: number, spark, sound, Grimoire count (EnemyBase.receive_hit)
	var es := objs.all_enemies() if objs != null else []
	if int(d) <= 0 or i < 0 or i >= es.size():
		return
	var e: EnemyBase = es[i]
	var hb := e.hurt_boxes()
	var at: Vector2 = Vector2(hb[0].get_center().x, hb[0].position.y) if not hb.is_empty() else e.position + Vector2(0, -40)
	DamageNumber.spawn(e.get_parent(), at, int(d))
	SaveData.record_damage(int(d))
	SePlayer.play_cue(SePlayer.hit_cue(flags), at)
	HitSpark.spawn(e.get_parent(), hb[0].get_center() if not hb.is_empty() else at, flags)

# ---- chests (GimmickChest.net_open): true = open on this console now.
func _chest_gate(c: GimmickChest, p: Node2D) -> bool:
	if p != players[local_slot]:
		return false   # a press next to a remote copy: that player's console asks for it
	if is_host():
		return true    # the host's own open: rolled here, broadcast by _on_chest_opened
	var me: Player = p
	net.send(1, [CHEST_REQ, chests.find(c), local_slot, me.position.x, me.position.y, me.lck + me.lck_bonus, int(me.equip_stat.get(0x0e, 0)), int(me.equip_stat.get(0x0a, 0)), _kind(me)])
	return false

static func _kind(p: Player) -> int:   # character kind of the item permission check 0x823c98b0 = 1-based character id (EQUIP_RULES.md 4)
	return p.def.char_id if p.def != null else 1

func _host_open(m: Array) -> void:
	var i := int(m[1]); var slot := int(m[2])
	if i < 0 or i >= chests.size() or slot < 0 or slot >= players.size():
		return
	var p: Player = players[slot]
	var c: GimmickChest = chests[i]
	var at_press: Vector2 = Vector2(float(m[3]), float(m[4]))
	if c.opened or c.state != GimmickChest.S_CLOSED or not c.reaches(p, at_press - p.position):
		return   # GimmickChest.try_open's checks; first opener wins (0x823a9c20)
	if c.open_mimic(p):
		return
	# The opener's roll with its character, LCK / Thief / Soul Eater (0x823a8cd0). Not given here: the item, its popup and sound belong to
	# the opener's console (CHEST); the host's copy of that player gets nothing.
	var id: int = GimmickChest.WATER_OF_LIFE if c.type == GimmickChest.BLUE and c.coop else c.roll(int(m[8]), float(m[5]), int(m[6]), int(m[7]))
	_open_here(c, p, id)

## A Mimic reveal carries the opener but no item. Ordinary CHEST triggers a roll on every peer.
func _on_mimic_opened(c: GimmickChest, p: Node2D) -> void:
	_send_members([MIMIC_OPEN, chests.find(c), players.find(p)])


func _on_chest_opened(c: GimmickChest, p: Node2D, id: int) -> void:
	net.send(0, [CHEST, chests.find(c), players.find(p), id])
	if p != players[local_slot]:
		_own_roll(c)   # a client opened: the host's player gets its own roll too

# The open on a console that did not roll the opener's item itself: state, anim, boss flag, then this console's own loot.
func _open_here(c: GimmickChest, opener: Player, id: int) -> void:
	c.item = id
	c.open_state(opener)    # SE 0x24, the open anim, the boss flag (every console)
	if opener == players[local_slot]:
		c.queue_give(opener, id)   # the host's roll for this console's opener, delivered when the open anim has ended
	c.chest_opened.emit(c, opener, id)   # host: broadcast + its own roll (_on_chest_opened)
	if opener != players[local_slot] and not is_host():
		_own_roll(c)          # client: someone else opened it, this player's own roll

# Every player gets loot from an opened chest (V-OBSERVED 2026-10-31; fan remake ChestN01.cs [fan]): each console rolls the chest's pool
# with ITS player's character, LCK, Thief / Soul Eater counts and gives it to its own player (real save). Gold chests: gold for everyone.
# The blue chest in co-op is the opener's Water of Life only (FACTS: "only the opener gets it").
func _own_roll(c: GimmickChest) -> void:
	if c.type == GimmickChest.BLUE and c.coop:
		return
	var me: Player = players[local_slot]
	var id := c.roll(_kind(me), me.lck + me.lck_bonus, int(me.equip_stat.get(0x0e, 0)), int(me.equip_stat.get(0x0a, 0)))
	if id > 0:
		c.queue_give(me, id)
	own_loot[c] = id

func _apply_chest(m: Array) -> void:   # same steps as GimmickChest.try_open after the opener's roll; this console's player rolls its own
	var i := int(m[1]); var slot := int(m[2]); var id := int(m[3])
	if i < 0 or i >= chests.size() or slot < 0 or slot >= players.size():
		return
	var c: GimmickChest = chests[i]
	if not c.opened:
		_open_here(c, players[slot], id)

# ---- enemy sounds (docs/NETCODE.md "Enemy sounds"). The host's SePlayer hands over what its enemies and their shots play. ENEMY_SE [[cue, position or null], ...]
# goes out with the state tick, after the shots it may belong to, to each guest within reach; ENEMY_LOOP [id, start, cue, position] starts and stops a loop.
var _se_queue: Array = []          # host: [cue, position or null] since the last tick
var _se_loops := {}                # host: id -> [owner node, its player (null without audio)]
var _se_next := 0
var enemy_heard: Array = []        # guest: the newest [cue, position] played from the host (tests)
var enemy_loops := {}              # guest: id -> loop player (null without audio)

func _enemy_sound(cue: String, pos: Variant, loop_owner: Variant, handle: Variant) -> void:
	if loop_owner == null:
		_se_queue.append([cue, pos])
		return
	_se_loops[_se_next] = [weakref(loop_owner), weakref(handle) if handle != null else null]
	_send_members([ENEMY_LOOP, _se_next, true, cue, pos if pos is Vector2 else Vector2.ZERO])
	_se_next += 1

func _send_enemy_sounds() -> void:
	for id: int in _se_loops.keys():
		var l: Array = _se_loops[id]
		if l[0].get_ref() == null or (l[1] != null and (l[1].get_ref() == null or l[1].get_ref().is_queued_for_deletion())):
			_se_loops.erase(id)
			_send_members([ENEMY_LOOP, id, false, "", Vector2.ZERO])
	if _se_queue.is_empty():
		return
	for i in range(1, mini(roster.size(), players.size())):
		if slot_gone(i) or not is_instance_valid(players[i]):
			continue
		var at: Vector2 = players[i].position
		var near := _se_queue.filter(func(e: Array) -> bool: return not e[1] is Vector2 or _in_interest(at, e[1]))
		if not near.is_empty():
			net.send(int(roster[i][R_PEER]), [ENEMY_SE, near])
	_se_queue.clear()

func _enemy_se_msg(from: int, m: Array) -> void:
	if from != 1 or is_host() or players.is_empty() or m.size() < 2 or not m[1] is Array:
		return
	for e: Variant in m[1]:
		if e is Array and e.size() == 2 and e[0] is String and (e[1] == null or e[1] is Vector2) and SePlayer.play_relayed(e[0], e[1]):
			enemy_heard.append(e)
			if enemy_heard.size() > 64:
				enemy_heard.pop_front()

func _enemy_loop_msg(from: int, m: Array) -> void:
	if from != 1 or is_host() or players.is_empty() or not packet_ok(m, 5, [1, 2]) or not m[3] is String or not m[4] is Vector2:
		return
	var id := int(m[1])
	if bool(m[2]):
		enemy_loops[id] = SePlayer.play_loop_cue(m[3], m[4])
	elif enemy_loops.has(id):
		SePlayer.stop(enemy_loops[id])
		enemy_loops.erase(id)

func _enemy_sounds_end() -> void:
	if SePlayer.relay.get_object() == self:
		SePlayer.relay = Callable()
	_se_queue.clear()
	_se_loops.clear()
	for id: int in enemy_loops:
		SePlayer.stop(enemy_loops[id])
	enemy_loops.clear()

# ---- an enemy holds a guest (docs/NETCODE.md "Holds"). The host runs the enemy and sets held_by / possessed_by on its copy of the guest; the guest's console has to
# lock or drive the real player. HOLD [slot, enemy index or -1, possessed, forced side] (host -> that guest, on every change), DRAIN [slot, enemy index] (one kiss:
# the guest's console works out the damage with its own equipment), HOLD_STOP [enemy index] (guest -> host: the tenth press against the Imp). The exe sends the
# Imp's latch and stop the same way (0x8232a738, 0x8232aee8). Gimmicks hold on every console by themselves and are left out.
const NO_HOLD := [-1, false, 0]
var _holds := {}                   # host: slot -> the [enemy index, possessed, forced side] last sent

func _hold_of(p: Player) -> Array:
	for possessed: bool in [true, false]:
		var by: Variant = p.possessed_by if possessed else p.held_by
		if is_instance_valid(by) and by is EnemyBase:
			return [objs.all_enemies().find(by), possessed, p.forced_dir if possessed else 0]
	return NO_HOLD

func _hold_tick() -> void:
	if objs == null or local_slot < 0 or local_slot >= players.size():
		return
	if not is_host():
		var me: Player = players[local_slot]
		if me.possessed_by is EnemyImp and me.possessed_by.puppet and me.possessed_by.net_escape_step():
			net.send(1, [HOLD_STOP, objs.all_enemies().find(me.possessed_by)])
			me.possessed_by.net_hold_start()
		return
	for i in players.size():
		if i == local_slot or slot_gone(i) or not is_instance_valid(players[i]):
			continue
		var h := _hold_of(players[i])
		if h != _holds.get(i, NO_HOLD):
			_holds[i] = h
			_pvp_route([HOLD, i] + h, i)

func _hold_msg(from: int, m: Array) -> void:
	if from != 1 or is_host() or objs == null or not packet_ok(m, 5, [1, 2, 3, 4]) or int(m[1]) != local_slot or local_slot >= players.size():
		return
	var me: Player = players[local_slot]
	var es := objs.all_enemies()
	var e: EnemyBase = es[int(m[2])] if int(m[2]) >= 0 and int(m[2]) < es.size() else null
	if e != null and (me.dead or SkeletonForm.is_skeleton(me)):
		return   # it died here before the hold arrived
	var possessed := e != null and bool(m[3])
	if possessed and me.possessed_by != e and e.has_method("net_hold_start"):
		e.net_hold_start()
	if possessed or me.possessed_by is EnemyBase:
		me.possessed_by = e if possessed else null
		me.forced_dir = clampi(int(m[4]), -1, 1) if possessed else 0
	var locked := e != null and not possessed
	if locked or me.held_by is EnemyBase:
		me.held_by = e if locked else null

func _drain_send(e: EnemyBase, slot: int) -> void:
	_pvp_route([DRAIN, slot, objs.all_enemies().find(e)], slot)

func _drain_msg(from: int, m: Array) -> void:
	if from != 1 or is_host() or objs == null or not packet_ok(m, 3, [1, 2]) or int(m[1]) != local_slot or local_slot >= players.size():
		return
	var es := objs.all_enemies()
	if int(m[2]) >= 0 and int(m[2]) < es.size() and es[int(m[2])].has_method("drain_player"):
		es[int(m[2])].drain_player(players[local_slot])

func _hold_stop_msg(from: int, m: Array) -> void:
	if not is_host() or objs == null or not packet_ok(m, 2, [1]):
		return
	var es := objs.all_enemies()
	var slot := slot_of(from)
	if int(m[1]) >= 0 and int(m[1]) < es.size() and slot > 0 and slot < players.size():
		es[int(m[1])].let_go(players[slot])

func _on_peer_left(id: int) -> void:
	if lobby and not started:
		if is_host():
			_lobby_remove(id, "")
		return
	var slot := slot_of(id)
	if is_host() and net != null and slot >= 0:   # a client's only link is the host: tell the others (0x8247d450 on every console)
		for r in roster:
			var peer := int(r[R_PEER])
			if peer != 1 and peer != id and not _gone.has(peer):
				net.send(peer, [GONE, slot])
	_member_gone(id)
	if is_host() and is_instance_valid(session) and session.coop and session.result == 0 and not StageSession.survival() and session.all_dead():
		session.end(-2)   # the exe asks every frame (0x825950b0 -> 0x8245cf08): the team left behind may already be down

# A member left the stage, on this console: out of the team, its sounds and visuals end, the bubble "%s has left the team." (message 0x116, text 16/372)
# over its copy; the copy is hidden when the bubble's line is over (ours: the exe keeps the object, INFERRED).
const PARKED := Vector2(-100000, -100000)   # where the hidden copy of a member that left stands: out of reach of every gimmick, enemy and player

func slot_gone(slot: int) -> bool:
	return slot >= 0 and slot < roster.size() and _gone.has(int(roster[slot][R_PEER]))

func _hide_leaver(copy: Player) -> void:
	_interp.erase(copy)
	copy.visible = false
	copy.position = PARKED
	copy.fx = PARKED.x
	copy.fy = PARKED.y

func _member_gone(id: int) -> void:
	_gone[id] = true
	var slot := slot_of(id)
	if slot < 0 or _announced.has(id):
		return
	_announced[id] = true
	vis.drop(slot)
	replay.drop(slot)
	if is_instance_valid(session) and session.dual_crush != null:
		session.dual_crush.member_left(slot)
	_loops_stop(slot)
	print("net: peer %d (slot %d) left" % [id, slot])
	if slot >= players.size() or not is_instance_valid(players[slot]):
		return
	var copy: Player = players[slot]
	for by: Variant in [copy.held_by, copy.possessed_by]:
		if is_instance_valid(by) and by is EnemyBase:
			by.let_go(copy)
	copy.on_ground = false   # it stands on no floor, switch or box any more
	if not copy.is_inside_tree():
		_hide_leaver(copy)
		return
	var nm := str(roster[slot][R_NAME]) if roster[slot].size() > R_NAME else "Player"
	PhraseBubble.show_for(copy, "%s has left the team." % nm)
	var id_of_copy := copy.get_instance_id()
	copy.get_tree().create_timer(PhraseBubble.LIFE).timeout.connect(func() -> void:
		var p: Variant = instance_from_id(id_of_copy)
		if p != null:
			_hide_leaver(p))

func _on_lost() -> void:
	_enemy_sounds_end()
	_loops_stop()
	_barrier_release()   # the loss screen runs in the stage
	if _closed:
		return
	if lobby and not started:   # the lobby: refused while joining, otherwise the team is gone
		_closed = true
		net.close()
		if in_team:
			disbanded.emit("disconnected")
		else:
			refused.emit("unreachable")
		return
	print("net: connection to the host lost")
	ErrorLog.event("net", "connection to the host lost")
	net.close()
	players = []   # nothing more to send; puppets stay as they were
	if session != null:
		if StageSession.survival():
			session.survival_connection_lost()   # Survival: the same state-12 rule as message 7: own result, else You Win after 10.0 s (SURVIVAL.md "Round end")
		else:
			session.connection_lost()   # no result code: the notice takes the place of Results (-4 is the replay desync code, NETCODE.md 6)
	lost.emit()

# ======================= LOBBY (roadmap M5/21; the exe's flow is MENU_REFERENCE.md "Multiplayer lobby from the exe") =======================
# Host = slot 0, others in join order. WAITING (joins allowed) -> FINALIZED (closed; the host may reopen with "Search for more members")
# -> STARTED. The host owns roster and settings; a client sends HELLO / CHAR / READY / REQUEST / LEAVE, the host answers WELCOME / REFUSE and
# broadcasts ROSTER (roster + state) and SETTINGS. Ready: every member incl. the host; Start only then; settings and characters are frozen
# while the sender is ready. Own names come from the user config (no gamertags). Protocol and message names are ours.

static func reason_text(reason: String) -> String:   # NetLobbyRules distinguishes original text IDs from custom transport messages.
	return NetLobbyRules.reason_text(reason)

static func code_text(code: int) -> String:   # the exe's error code -> text function 0x82442670 (network-error.md)
	return NetLobbyRules.code_text(code)

# Unlocked-chapter mask of a save: Normal chapters in the low 32 bits, Hard in the high 32 (the exe's member record +0x10).
static func unlocked_mask(save: SaveData) -> int:
	return NetLobbyRules.unlocked_mask(save)

static func mask_open(mask: int, chapter: int, hard: bool) -> bool:
	return NetLobbyRules.mask_open(mask, chapter, hard)

# Online stage Hard (exe 0x8247cb18): the host uses the team setting, a client also needs its own Hard unlock.
func stage_hard(save: SaveData = null) -> bool:
	if not bool(settings.hard):
		return false
	if is_host():
		return true
	return (save if save != null else SaveData.current()).hard_unlocked()

# The exe's Finalize loop (0x8240b700, HARD_MODE.md RE 6): [chapter, hard] for the team mask and the host's choice.
# Hard descends through the Hard chapters; when "Hard is open" (Hard ch 1) is closed it falls to Normal from chapter 6 down.
static func finalize_choice(team: int, chapter: int, hard: bool, survival := false) -> Array:
	return NetLobbyRules.team_choice(team, chapter, hard, survival)

static func ping_bars(ping_ms: int) -> int:   # 5 - min(ping / 60 ms, 5) (card draw 0x824008a8)
	return NetLobbyRules.ping_bars(ping_ms)

func _member(peer: int) -> Array:
	return [peer, char_id, my_name, my_color, false, 0, false, 0, my_mask]

func host_lobby(p_settings: Dictionary, port := NetTransport.PORT) -> Error:
	lobby = true
	var surv := bool(p_settings.get("survival", false))
	settings = {"max": clampi(int(p_settings.get("max", 6)), 2, LOBBY_MAX), "hard": bool(p_settings.get("hard", false)),
		"chapter": 1 if surv else maxi(int(p_settings.get("chapter", 1)), 1), "survival": surv}
	var online := bool(p_settings.get("online", false))
	var use_rtc := online and OnlineConfig.use_webrtc()
	var e := host_rtc() if use_rtc else host(port)
	if e == OK:
		roster = [_member(1)]
		state = State.WAITING
		apply_play_mode()
		if online:   # internet play: register with the rendezvous server (public or invite only)
			_start_rendezvous(bool(p_settings.get("public", true)), port, use_rtc)
	return e

# ---- internet play (docs/NET_SERVER.md). The lobby protocol is untouched: the server only says where the host is.
func _rendezvous() -> NetRendezvous:
	if rv == null:
		rv = NetRendezvous.new(PROTOCOL)
		rv.name = "NetRendezvous"
		add_child(rv)
	return rv

func _rv_info() -> Dictionary:
	var st := "waiting"
	match state:
		State.FINALIZED: st = "finalized"
		State.STARTED: st = "started"
	return {"name": my_name, "chapter": int(settings.chapter), "hard": bool(settings.hard), "players": roster.size(), "max": int(settings.max), "state": st,
		"mode": "survival" if bool(settings.get("survival", false)) else "coop"}

func _start_rendezvous(listed: bool, port: int, p_rtc := false) -> void:
	_rendezvous()
	rv.code_changed.connect(func(c: String) -> void:
		invite_code = c
		rv_error = ""
		code_changed.emit(c))
	rv.start_host(_transport(), _rv_info, listed, port, p_rtc)

func _rv_dirty() -> void:   # roster / settings / state changed: tell the server soon (heartbeat), so the list and counts stay right
	if rv != null and is_host():
		rv.mark_dirty()

func _rv_stop() -> void:
	if rv != null:
		rv.stop()

# Join a team found by the server (Custom Match list, Quick Match). WebRTC lobbies (`p_rtc`, the server's `rtc` flag) connect through ICE;
# the others (an ENet host) resolve through hole punch -> relay. On failure `refused(reason)`.
func join_online(lobby_id: String, p_rtc := false) -> void:
	lobby = true
	_join_cancelled = false
	if p_rtc and not NetTransport.webrtc_available():
		refused.emit("relay")   # no webrtc-native extension (tools/fetch_webrtc.mjs)
		return
	var r := await _rendezvous().client_join(lobby_id, _transport(), func() -> bool: return _join_cancelled or _closed, p_rtc)
	if _join_cancelled or _closed or not is_inside_tree():
		return
	if not bool(r.ok):
		_closed = true
		net.close()
		refused.emit(str(r.reason))
	else:
		join_via = str(r.get("via", ""))
		print("net: joined by %s (%s)" % [join_via, str(r.get("addr", ""))])

func join_code(code: String) -> void:   # the 6-character invite code
	lobby = true
	_join_cancelled = false
	var r := await _rendezvous().by_code(code)
	if _join_cancelled or _closed or not is_inside_tree():
		return
	if not rv.ok(r) or not (r.data is Dictionary) or not r.data.has("id"):
		refused.emit(NetRendezvous.error_reason(r))
		return
	join_online(str(r.data.id), bool(r.data.get("rtc", false)))

# Quick Match: join the best waiting team of the unlocked chapters, or create a public one (max 6, this console's chapter / difficulty).
func quick_match(p_settings: Dictionary, port := NetTransport.PORT) -> void:
	lobby = true
	_join_cancelled = false
	var r := await _rendezvous().quickmatch(unlocked_chapters(bool(p_settings.get("hard", false))), bool(p_settings.get("hard", false)),
		"survival" if bool(p_settings.get("survival", false)) else "coop")
	if _join_cancelled or _closed or not is_inside_tree():
		return
	if not rv.ok(r) or not (r.data is Dictionary):
		refused.emit(NetRendezvous.error_reason(r))
		return
	if r.data.get("id") != null:
		quick_done.emit(false)
		join_online(str(r.data.id), bool(r.data.get("rtc", false)))
		return
	var s := p_settings.duplicate()
	s["online"] = true
	s["public"] = true
	if host_lobby(s, port) != OK:
		refused.emit("unreachable")
		return
	quick_done.emit(true)

func cancel_join() -> void:   # B on the "Searching..." screen
	_join_cancelled = true

static func unlocked_chapters(hard := false) -> Array:   # chapter numbers this save has open on that difficulty
	return NetLobbyRules.unlocked_chapters(hard)

# Play mode of the team (SURVIVAL.md "Mode flag"): the host sets it when the session is created (0x8240f870: session +4 != 0 -> 1, == 0 -> 2), a client when
# it joins (0x8240fda8 state 3, from the host's Survival flag). Online lobby sessions are never mode 0; the one static getter is `StageSession.survival()`.
func play_mode() -> int:
	return StageSession.MODE_SURVIVAL if bool(settings.get("survival", false)) else StageSession.MODE_COOP

func apply_play_mode() -> void:
	StageSession.play_mode = play_mode()

# Members needed to Finalize Team / Start the Game: 2 in Survival, 1 in Co-op (MENU_REFERENCE.md; SURVIVAL.md "Lobby differences").
func min_members() -> int:
	return 2 if bool(settings.get("survival", false)) else 1

func join_lobby(ip: String, port := NetTransport.PORT) -> Error:
	lobby = true
	return join(ip, port)

func _send_hello() -> void:
	if lobby:
		net.send(1, [HELLO, char_id, my_name, my_color, PROTOCOL, my_mask])
	else:
		net.send(1, [HELLO, char_id])

func slot_of(peer: int) -> int:
	for i in roster.size():
		if int(roster[i][R_PEER]) == peer:
			return i
	return -1

func any_ready() -> bool:
	for r in roster:
		if bool(r[R_READY]):
			return true
	return false

func all_ready() -> bool:
	for r in roster:
		if not bool(r[R_READY]):
			return false
	return not roster.is_empty()

func is_full() -> bool:
	return roster.size() >= int(settings.max)

func _send_members(msg: Array) -> void:   # to every client in the roster (not to peers that are being kicked)
	for r in roster:
		if int(r[R_PEER]) != 1:
			net.send(int(r[R_PEER]), msg)

func _kick_later(id: int) -> void:   # disconnect after a moment so the REFUSE / KICKED message gets out first
	if is_inside_tree():
		await get_tree().create_timer(0.3).timeout
	if net != null:
		net.kick(id)

func _broadcast_roster() -> void:
	if is_host() and net != null:
		_send_members([ROSTER, roster, int(state)])
	_rv_dirty()
	roster_changed.emit()

func _broadcast_settings() -> void:
	if is_host() and net != null:
		_send_members([SETTINGS, settings])
	_rv_dirty()
	settings_changed.emit()

func _set_state(s: int) -> void:
	if state != s:
		state = s as State
		_rv_dirty()
		state_changed.emit(s)

# ---- host side
func _lobby_hello(from: int, m: Array) -> void:
	var why := ""
	if started or state == State.STARTED:
		why = "started"
	elif m.size() < 6 or int(m[4]) != PROTOCOL:
		why = "version"
	elif state == State.FINALIZED:
		why = "closed"
	elif is_full():
		why = "full"
	if why != "":
		net.send(from, [REFUSE, why])
		_kick_later(from)   # lets the REFUSE out first
		return
	var chosen := int(m[1]) if CharacterRegistry.has(int(m[1])) else CharacterRegistry.SOMA
	roster.append([from, chosen, str(m[2]).left(OnlineConfig.NAME_MAX), posmod(int(m[3]), CharacterDef.COLOURS), false, 0, false, 0, int(m[5])])
	print("net: peer %d joined lobby slot %d" % [from, roster.size() - 1])
	net.send(from, [WELCOME, roster.size() - 1, settings])
	_broadcast_roster()

func _lobby_host_msg(from: int, m: Array) -> void:
	if not is_host() or not lobby:
		return
	var i := slot_of(from)
	if i < 0:
		return
	match int(m[0]):
		CHAR:
			if started or bool(roster[i][R_READY]):
				return   # Preparations is exclusive with Ready
			if not CharacterRegistry.has(int(m[1])):
				return
			roster[i][R_CHAR] = int(m[1])
			roster[i][R_COLOR] = posmod(int(m[2]), CharacterDef.COLOURS)
			_broadcast_roster()
		READY:
			if state != State.FINALIZED:
				return
			roster[i][R_READY] = bool(m[1])
			_broadcast_roster()
		REQUEST:
			if state != State.FINALIZED or bool(roster[i][R_READY]):
				return
			roster[i][R_REQ_CH] = int(m[1])
			roster[i][R_REQ_HARD] = bool(m[2])
			_broadcast_roster()
		LEAVE:
			_lobby_remove(from, "")
			_kick_later(from)

# Removes a member (left, dropped or kicked); the roster compacts before START. `kick_reason` != "" tells the peer first.
func _lobby_remove(peer: int, kick_reason: String) -> void:
	var i := slot_of(peer)
	if i <= 0:
		return
	var nm := str(roster[i][R_NAME])
	if kick_reason != "":
		net.send(peer, [KICKED, kick_reason])
		_kick_later(peer)
	roster.remove_at(i)
	print("net: %s left the lobby (slot %d)" % [nm, i])
	_send_members([NOTICE, nm])
	member_left.emit(nm)
	_broadcast_roster()

func set_settings(max_players: int, hard: bool, chapter: int) -> bool:
	if not is_host() or any_ready() or state == State.STARTED:
		return false
	max_players = clampi(max_players, maxi(roster.size(), 2), LOBBY_MAX)
	var surv := bool(settings.get("survival", false))
	settings = {"max": max_players, "hard": hard, "chapter": 1 if surv else maxi(chapter, 1), "survival": surv}
	_broadcast_settings()
	return true

# Finalize Team: closes the session, ANDs every member's unlocked-chapter mask into the team table and lowers the chosen chapter (and Hard)
# to one everybody has (exe 0x8240cb68); clears every requested chapter.
func finalize() -> bool:
	if not is_host() or state != State.WAITING or roster.size() < min_members():
		return false   # Survival needs 2+ members (NG sound), Co-op works alone
	for r in roster:
		r[R_REQ_CH] = 0
		r[R_REQ_HARD] = false
		r[R_READY] = false
	apply_team_chapter(false)
	_set_state(State.FINALIZED)
	_broadcast_settings()
	_broadcast_roster()
	return true

# The team chapter rule (exe 0x8240cb68 + the fallback of 0x8240b700 / 0x824073a0): AND of every member's unlocked-chapter mask, then the host's chapter /
# difficulty fall to the first chapter open for the whole team (Survival: Hard only). Host only; runs at Finalize and on every Preparations entry
# (back from Change Characters / Select a Chapter / Main Menu / Shop / a stage). Returns true when the settings changed (and were sent, when `send`).
func apply_team_chapter(send := true) -> bool:
	if not is_host():
		return false
	var team := -1
	for r in roster:
		team &= int(r[R_MASK])
	var res := finalize_choice(team, int(settings.chapter), bool(settings.hard), bool(settings.survival))
	var changed: bool = int(settings.chapter) != int(res[0]) or bool(settings.hard) != bool(res[1])
	settings.chapter = res[0]
	settings.hard = res[1]
	if changed and send:
		_broadcast_settings()
	return changed

# "Search for more members": FINALIZED -> WAITING; refused when the team is full. Ready flags are cleared (INFERRED: the exe record is unread).
func reopen() -> bool:
	if not is_host() or state != State.FINALIZED or is_full() or bool(roster[0][R_READY]):
		return false
	for r in roster:
		r[R_READY] = false
	_set_state(State.WAITING)
	_broadcast_roster()
	return true

# Start the Game: only when every member, host included, is ready. A lone host may start (Co-op).
func try_start() -> bool:
	if not is_host() or not lobby or state != State.FINALIZED or not all_ready() or roster.size() < min_members():
		return false
	start_seed = randi()
	started = true
	for r in roster:
		r[R_REQ_CH] = 0
		r[R_REQ_HARD] = false
	_set_state(State.STARTED)
	_ready_peers.clear()
	_send_members([START, roster, start_seed])
	start.emit(roster, local_slot)
	return true

func kick_member(slot: int) -> bool:   # Remove a Member (host only, not while ready, needs 2+ members)
	if not is_host() or slot <= 0 or slot >= roster.size() or bool(roster[0][R_READY]) or roster.size() < 2:
		return false
	_lobby_remove(int(roster[slot][R_PEER]), "kicked")
	return true

# Break up this team: every client gets DISBAND, then the host closes (a short delay lets the message out).
func disband() -> void:
	if is_host() and net != null:
		_send_members([DISBAND, "disbanded"])
	_close_later()

func leave() -> void:   # client: Leave This Team
	if net != null and not is_host():
		net.send(1, [LEAVE])
	_close_later()

func _close_later() -> void:
	_closed = true
	_rv_stop()
	if is_inside_tree():
		await get_tree().create_timer(0.25).timeout
	if net != null:
		net.close()

# ---- both sides: own choices
func set_ready(on: bool) -> bool:
	if state != State.FINALIZED:
		return false
	if is_host():
		roster[0][R_READY] = on
		_broadcast_roster()
	else:
		net.send(1, [READY, on])
	return true

func set_character(p_char: int, p_color: int) -> void:
	char_id = p_char
	my_color = p_color
	if roster.is_empty() or local_slot < 0:
		return
	if is_host():
		if not bool(roster[0][R_READY]):
			roster[0][R_CHAR] = p_char
			roster[0][R_COLOR] = p_color
			_broadcast_roster()
	else:
		net.send(1, [CHAR, p_char, p_color])

func request_chapter(chapter: int, hard: bool) -> void:   # client: Request a Chapter (shown on the card, cleared by Finalize and Start)
	if is_host():
		return
	net.send(1, [REQUEST, chapter, hard])

# After the stage: the team is back in the lobby (V 2026-11-07): FINALIZED, nobody ready, members that left during the stage are gone.
func return_to_lobby() -> void:
	_enemy_sounds_end()
	_barrier_release()
	players = []
	objs = null
	session = null
	chests = []
	own_loot.clear()
	_interp.clear()
	started = false
	state = State.FINALIZED
	for r in roster:
		r[R_READY] = false
		r[R_REQ_CH] = 0
	if is_host():
		for id in _gone.keys():
			var i := slot_of(int(id))
			if i > 0:
				roster.remove_at(i)
		_gone.clear()
		_announced.clear()
		_broadcast_roster()

func shutdown() -> void:   # drop the connection now (the screens call it when they leave the online flow)
	_loops_stop()
	_enemy_sounds_end()
	_barrier_release()
	_closed = true
	_join_cancelled = true
	_rv_stop()
	if lobby:
		StageSession.play_mode = StageSession.MODE_SOLO   # back to a local game (0x822233d8)
	if net != null:
		net.close()

func _lobby_tick(dt: float) -> void:
	_ping_t += dt
	if _ping_t < 1.0 or not is_host() or net == null:
		return
	_ping_t = 0.0
	var changed := false
	for r in roster:
		if int(r[R_PEER]) == 1:
			continue
		var p := net.ping_ms(int(r[R_PEER]))
		if ping_bars(p) != ping_bars(int(r[R_PING])):
			changed = true
		r[R_PING] = p
	if changed:
		_broadcast_roster()

# ---- client side
func _lobby_client_msg(m: Array) -> void:
	if is_host() or not lobby:
		return
	match int(m[0]):
		WELCOME:
			in_team = true
			local_slot = int(m[1])
			settings = m[2]
			apply_play_mode()
			settings_changed.emit()
			roster_changed.emit()
		REFUSE:
			_closed = true
			net.close()
			refused.emit(str(m[1]))
		ROSTER:
			roster = m[1]
			local_slot = slot_of(net.my_id())
			if not started:
				_set_state(int(m[2]))
			roster_changed.emit()
		SETTINGS:
			settings = m[1]
			apply_play_mode()
			settings_changed.emit()
		DISBAND, KICKED:
			if started:
				return
			_closed = true
			net.close()
			disbanded.emit(str(m[1]))
		NOTICE:
			member_left.emit(str(m[1]))

# A VIS message above one packet (a new node's full variable set, a keyframe) goes reliable: unreliable fragments are dropped often enough that a new
# replica came late (attack_visual_sync_test). Small diffs stay unreliable (the next one replaces a lost one).
## VIS = [VIS, slot, data, number]. Every slot has one sender, so its numbers only rise; a relayed message keeps its own.
func _next_vis(slot: int, data: Array) -> Array:
	_vis_seq += 1
	return [VIS, slot, data, _vis_seq]

var _vis_seq := 0

func _send_vis(to: int, msg: Array) -> void:
	net.send(to, msg, false)   # NetTransport promotes large keyframes after serialization.

func _relay(from: int, m: Array) -> void:   # host: a PLAYER / VIS message on to the other clients (a client only talks to the host)
	for r in roster:
		if int(r[R_PEER]) != 1 and int(r[R_PEER]) != from:
			if int(m[0]) == VIS:
				_send_vis(int(r[R_PEER]), m)
			elif int(m[0]) == ATK or int(m[0]) == STAGE_END:
				net.send(int(r[R_PEER]), m)   # attack records and stage-end reports are reliable
			else:
				net.send(int(r[R_PEER]), m, false)
