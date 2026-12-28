# Headless test: godot --headless --path godot --script res://tests/net/net_session_test.gd
# Online prototype (net/, docs/COOP.md "Prototype"): host + client in one process, each subtree with its own SceneMultiplayer, ENet on
# localhost. Checks: roster slots on both, player copies follow, the client's zombie puppet follows the host's zombie, a client hit lowers
# the host zombie's HP and the client sees it, death and respawn reach the puppet, contact boxes work on the puppet, the gold chest roll
# is the host's and the same on both.
extends SceneTree
const PORT := 24711
var th := TestHarness.new(self)

func _side(nm: String) -> Node:
	var n := Node.new()
	n.name = nm
	root.add_child(n)
	set_multiplayer(SceneMultiplayer.new(), n.get_path())
	return n

func _wait(cond: Callable, max_s: float) -> float:   # physics frames until cond() or timeout; returns the time waited (-1 = timeout)
	var t := 0.0
	while not cond.call():
		if t > max_s:
			return -1.0
		await physics_frame
		t += 1.0 / 60.0
	return t

const SOMA_AXE := 56                 # weaponset 5 (category 3, BASE 51): equip mask bit 0 = Soma only (EQUIP_RULES.md 4)
const SOMA_PAIR := [[(3 << 16) | 5, 1000]]
var soma_chest := {}                 # level -> extra chest holding only the Soma Axe

func _level(side: Node, net: NetSession) -> TestLevel:
	var ps: Array = []
	for i in net.roster.size():
		var p := Player.new()
		if i == 0:
			p.def = CharacterRegistry.kit(3).player_def()   # slot 0 plays Jonathan (whip, subweapons), slot 1 Alucard; the copy matches its owner
		if i == 1:
			p.def = CharacterRegistry.kit(2).player_def()
		ps.append(p)
	var lvl := TestLevel.new()
	side.add_child(lvl)
	lvl.build(ps, false, net.local_slot)
	if net.local_slot == 0:   # the host's own Jonathan gets his kit (a copy never has one)
		var sv := SaveData.new()
		sv.init_character(3, ItemCatalog.START_EQUIPMENT["Jonathan"])
		CharacterRegistry.kit(3).build(ps[0], lvl.objs, sv)
		ps[0].use_script = true
	soma_chest[lvl] = lvl._chest(700, 0, SOMA_PAIR)
	net.attach(ps, lvl.objs, lvl.session, [lvl.gold_chest, lvl.item_chest, lvl.boss_chest, soma_chest[lvl]])
	return lvl

func _tex_paths(n: Node, out: Dictionary) -> void:   # texture paths of the visible sprites under n
	if n is CanvasItem and not n.is_visible_in_tree():
		return
	var t: Texture2D = null
	if n is AnimatedSprite2D and n.sprite_frames != null and n.sprite_frames.has_animation(n.animation):
		t = n.sprite_frames.get_frame_texture(n.animation, n.frame)
	elif n is Sprite2D:
		t = n.texture
	if t is AtlasTexture:
		t = t.atlas
	if t != null and t.resource_path != "":
		out[t.resource_path] = true
	for c in n.get_children():
		_tex_paths(c, out)

func _count(n: Node) -> int:
	var k := 1
	for c in n.get_children():
		k += _count(c)
	return k

func _popups(p: Node) -> int:   # live pick-up lines in this player's speech bubble
	var b := PhraseBubble.of(p)
	return 0 if b == null else b.lines.size()

func _mirror_paths(m: Node2D) -> Array:
	var out := []
	if m != null:
		for s in m.get_children():
			if s.visible and s.texture != null:
				out.append(s.texture.resource_path)
	return out

func _plain(m: Node2D) -> bool:
	if m == null or m.get_child_count() == 0:
		return false
	for s in m.get_children():
		if not (s is Sprite2D) or s.get_script() != null:
			return false
	return true

func _init() -> void:
	GameInput.setup()
	await process_frame   # the root enters the tree: node paths and per-subtree multiplayer resolve from here
	var hs := _side("Host")
	var cs := _side("Client")
	var hn := NetSession.new(); hs.add_child(hn)
	var cn := NetSession.new(); cs.add_child(cn)
	th.check("host opens ENet", hn.host(PORT) == OK)
	th.check("client opens ENet", cn.join("127.0.0.1", PORT) == OK)
	var tw: float = await _wait(func(): return hn.started and cn.started, 5.0)
	th.check("both peers started", tw >= 0.0, "%.2fs" % tw)
	if tw < 0.0:
		th.finish()
		return
	th.check("roster has 2 slots on both", hn.roster.size() == 2 and cn.roster.size() == 2)
	th.check("host is slot 0, client is slot 1", hn.local_slot == 0 and cn.local_slot == 1, "%d %d" % [hn.local_slot, cn.local_slot])
	th.check("host / client roles", hn.is_host() and not cn.is_host())
	var hl := _level(hs, hn)
	var cl := _level(cs, cn)
	th.check("client session is not the host (path-aware multiplayer)", hl.session.is_host() and not cl.session.is_host())
	th.check("client local player = slot 1", cl.session.local_player() == cl.players[1])
	# --- players: each console sees the other's slot move
	var cp: Player = cl.players[1]
	cp.position.x += 120.0; cp.fx = cp.position.x
	var hp_copy: Player = hl.players[1]
	var t1: float = await _wait(func(): return absf(hp_copy.position.x - cp.position.x) < 1.0, 2.0)
	th.check("host sees the client's player (slot 1) move", t1 >= 0.0, "%s vs %s" % [hp_copy.position, cp.position])
	var hp0: Player = hl.players[0]
	hp0.hp = 123.0
	var cp_copy: Player = cl.players[0]
	var t2: float = await _wait(func(): return cp_copy.hp == 123.0 and absf(cp_copy.position.x - hp0.position.x) < 1.0, 2.0)
	th.check("client sees the host's player (slot 0): position + HP", t2 >= 0.0, "hp %s" % cp_copy.hp)
	th.check("copies have no physics of their own", not hp_copy.is_physics_processing() and not cp_copy.is_physics_processing())
	# --- zombie puppet
	var hz: EnemyBase = hl.zombie
	var cz: EnemyBase = cl.zombie
	th.check("client zombie is a puppet, host zombie is not", cz.puppet and not hz.puppet)
	var t3: float = await _wait(func(): return hz.visible and hz.state == EnemyZombie.S_WALK and cz.visible, 6.0)
	th.check("host zombie rises and walks; the puppet shows it", t3 >= 0.0, "state %d" % hz.state)
	for i in 10: await physics_frame
	th.check("puppet position follows the host zombie", cz.position.distance_to(hz.position) < 4.0, "%s vs %s" % [cz.position, hz.position])
	th.check("puppet anim follows the host zombie", cz.spr.animation == hz.spr.animation, "%s / %s" % [cz.spr.animation, hz.spr.animation])
	# contact damage on the client against the puppet's own frame boxes
	var cb := cz.contact_boxes()
	th.check("puppet has contact boxes from its frame", not cb.is_empty())
	if not cb.is_empty():
		th.check("contact damage on the puppet", cz.contact_damage(cb[0], 0.0, 0.0, 300.0) > 0.0)
	# --- hit from the client
	hz.max_hp = 1000.0; hz.hp = 1000.0   # host-owned HP (the zombie has 9): room for a hit that does not kill; replicates to the puppet
	var t3b: float = await _wait(func(): return cz.hp == 1000.0, 2.0)
	th.check("host HP reaches the puppet", t3b >= 0.0, str(cz.hp))
	var h0 := hz.hp
	var d0: float = cz.receive_hit(30.0, 0)
	th.check("puppet hit deals nothing locally", d0 == 0.0 and cz.hp == h0, "%s" % d0)
	var t4: float = await _wait(func(): return hz.hp < h0 and hz.hp > 0.0 and absf(cz.hp - hz.hp) < 0.01, 2.0)
	th.check("client hit lowers the host zombie's HP and the client sees it", t4 >= 0.0, "%s -> host %s client %s" % [h0, hz.hp, cz.hp])
	# --- kill and respawn
	cz.receive_hit(99999.0, 0)
	var t5: float = await _wait(func(): return hz.hp <= 0.0 and cz.hp <= 0.0 and cz._net_dead, 2.0)
	th.check("host kill reaches the puppet (death played there)", t5 >= 0.0 and cz.state == EnemyZombie.S_DEAD, "state %d" % cz.state)
	th.check("puppet is never removed locally (no client respawn)", not cz.removed)
	var t6: float = await _wait(func(): return not hz.removed and hz.hp > 0.0 and cz.hp > 0.0 and not cz._net_dead, 9.0)
	th.check("host respawn reaches the puppet", t6 >= 0.0, "%.2fs" % t6)
	# --- gold chest: the client opens, the host rolls
	var cg := cl.gold_chest
	var gold0 := cp.gold
	var hgold0 := hp0.gold
	cp.position = cg.position + Vector2(0, -1); cp.fx = cp.position.x; cp.fy = cp.position.y
	th.check("client open is forwarded, not rolled locally", not cg.try_open(cp) and not cg.opened)
	var t7: float = await _wait(func(): return hl.gold_chest.opened and cg.opened, 2.0)
	th.check("chest opened on both", t7 >= 0.0)
	_check_duplicate_open(hn, cn, hl.gold_chest, cg)
	await _wait(func(): return hl.gold_chest.state >= GimmickChest.S_OPEN_END and cg.state >= GimmickChest.S_OPEN_END, 4.0)   # the item is delivered when the open anim has ended
	th.check("chest result is the same on both", hl.gold_chest.item == 5 and cg.item == 5, "%d / %d" % [hl.gold_chest.item, cg.item])
	th.check("host records the client as the opener", hl.gold_chest.opener == hl.players[1])
	th.check("client's own player got the gold", cp.gold == gold0 + 500, str(cp.gold - gold0))
	th.check("host's player got its own gold too (every player rolls)", hp0.gold == hgold0 + 500 and hn.own_loot.get(hl.gold_chest) == 5, str(hp0.gold - hgold0))
	th.check("loot popup above each console's own player", _popups(cp) > 0 and _popups(hp0) > 0, "%d %d" % [_popups(cp), _popups(hp0)])
	th.check("no loot popup above a copy on either console (original: own loot only)", _popups(hl.players[1]) == 0 and _popups(cl.players[0]) == 0, "%d %d" % [_popups(hl.players[1]), _popups(cl.players[0])])
	th.check("the host's copy of the opener got nothing", hl.players[1].gold == 0, str(hl.players[1].gold))
	# --- host opens: the client mirrors it and rolls its own
	var hi := hl.item_chest
	var n0 := cp.save.count(7321)
	hp0.position = hi.position + Vector2(0, -1); hp0.fx = hp0.position.x; hp0.fy = hp0.position.y
	th.check("host opens its own chest", hi.try_open(hp0))
	var t8: float = await _wait(func(): return cl.item_chest.opened, 2.0)
	await _wait(func(): return hi.state >= GimmickChest.S_OPEN_END and cl.item_chest.state >= GimmickChest.S_OPEN_END, 4.0)
	th.check("client mirrors the host's chest", t8 >= 0.0 and cl.item_chest.item == hi.item and cl.item_chest.opener == cl.players[0], str(cl.item_chest.item))
	th.check("client's player got its own roll of the item chest", cn.own_loot.get(cl.item_chest) == 7321 and cp.save.count(7321) == n0 + 1, "%s, count %d" % [cn.own_loot.get(cl.item_chest), cp.save.count(7321)])
	th.check("still no popup above a copy after the host's open", _popups(hl.players[1]) == 0 and _popups(cl.players[0]) == 0)
	# --- per character pool: a Soma-only chest gives Alucard (slot 1) the empty-pool fallback, not the Soma item
	th.check("Soma Axe is Soma-only", GimmickChest.allowed(SOMA_AXE, 1) and not GimmickChest.allowed(SOMA_AXE, 2))
	var hs_c: GimmickChest = soma_chest[hl]
	hp0.position = hs_c.position + Vector2(0, -1); hp0.fx = hp0.position.x; hp0.fy = hp0.position.y
	th.check("host (Soma) opens the Soma chest", hs_c.try_open(hp0, 1) and hs_c.item == SOMA_AXE, str(hs_c.item))
	var cs_c: GimmickChest = soma_chest[cl]
	var t8b: float = await _wait(func(): return cs_c.opened, 2.0)
	await _wait(func(): return cs_c.state >= GimmickChest.S_OPEN_END, 4.0)
	th.check("client (Alucard) rolls its own pool: fallback, not the Soma Axe", t8b >= 0.0 and cn.own_loot.get(cs_c) == GimmickChest.FALLBACK_ITEM, str(cn.own_loot.get(cs_c)))
	# --- attack visuals: the copy shows the owner's whip and subweapon shot, visual only
	var jon: Player = hl.players[0]
	jon.position = Vector2(300, TestLevel.FLOOR_Y); jon.fx = 300.0; jon.fy = jon.position.y
	th.check("Jonathan's whip lash starts on the host", jon.attack.request(0))
	var whip_paths := {}
	var t10: float = await _wait(func():
		_tex_paths(jon.attack, whip_paths)
		return not whip_paths.is_empty() and _mirror_paths(cn.vis.mirror(0)).any(func(x): return whip_paths.has(x)), 2.0)
	th.check("client's copy of slot 0 shows the whip sprite", t10 >= 0.0, str(whip_paths.keys().slice(0, 1)))
	th.check("mirror nodes are plain Sprite2D without a script (cannot hit)", _plain(cn.vis.mirror(0)))
	await _wait(func(): return not jon.attack.attacking, 3.0)
	for i in 10: await physics_frame
	jon.mp = jon.max_mp
	th.check("Jonathan throws a subweapon (B)", jon.soul.request(CharacterSpells.SLOT_B))
	var shot_paths := {}
	var t11: float = await _wait(func():
		for s in jon.soul.shots:
			if is_instance_valid(s): _tex_paths(s, shot_paths)
		return not shot_paths.is_empty() and _mirror_paths(cn.vis.mirror(0)).any(func(x): return shot_paths.has(x)), 3.0)
	th.check("client's copy shows the subweapon shot", t11 >= 0.0, str(shot_paths.keys().slice(0, 1)))
	for i in 8: await physics_frame   # the shot's light trail is a replica of its own and may arrive a packet after the picture
	var nodes0 := _count(cl)
	for i in 20: await physics_frame
	th.check("the shot is still flying", jon.soul.shots.any(func(s: Variant) -> bool: return is_instance_valid(s) and not s.dead))
	th.check("copy side creates no nodes per tick while the shot flies (mirror pool reused)", _count(cl) <= nodes0, "%d -> %d" % [nodes0, _count(cl)])
	th.check("the copy has no attack of its own (no kit, no shots)", cl.players[0].attack == null and cl.players[0].soul == null)
	var zhp := cz.hp
	for i in 20: await physics_frame
	await _wait(func(): return cz.hp == hz.hp, 1.0)   # a hit of the host just now is still on its way
	th.check("mirror deals no damage on the client (puppet HP only from the host)", cz.hp == hz.hp, "%s / %s (was %s)" % [cz.hp, hz.hp, zhp])
	# --- disconnect: the client's stage is over with no result (the network notice follows, host_loss_test)
	hn.net.close()
	var t9: float = await _wait(func(): return cl.session.net_lost, 3.0)
	th.check("client: host lost -> no result, no splash", t9 >= 0.0 and cl.session.result == 0 and cl.session.splash == null, str(cl.session.result))
	th.finish()


## Replay the opener's press after a newer movement snapshot and before either
## opening animation finishes. Neither copy should move or queue another reward.
func _check_duplicate_open(host: NetSession, client: NetSession, chest: GimmickChest, copy: GimmickChest) -> void:
	var index: int = host.chests.find(chest)
	var peer: int = host.roster[1][NetSession.R_PEER]
	var player: Player = host.players[1]
	var at_press: Vector2 = chest.position + Vector2.UP
	var latest: Vector2 = at_press + Vector2(80, 0)
	player.position = latest
	var count: int = copy._pending.size()
	host._on_packet(peer, [NetSession.CHEST_REQ, index, 1, at_press.x, at_press.y, 0, 0, 0, 2])
	client._on_packet(1, [NetSession.CHEST, index, 1, chest.item])
	th.check("duplicate request preserves newer player position", player.position == latest)
	th.check("duplicate response queues no second reward", count == 1 and copy._pending.size() == count)
