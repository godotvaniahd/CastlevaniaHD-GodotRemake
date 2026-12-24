# Headless test: godot --headless --path godot --script res://tests/net/attack_visual_gaps_test.gd
# Attack objects the visual stream used to miss (docs/COOP.md "Attack visuals"; ours): classes defined inside another script, player attacks that reuse an
# enemy script, line trails and ribbons, Charlotte's fire trail, Luminatio's disc, and the dust of a copy's slide, back-dash and landings.
# The attacker is the client in every case but one: the host also streams what enemies make, a client does not.
extends SceneTree
var th := TestHarness.new(self)
const PORT := 25320
const SOUND_ID := 7   # HeavensSwordFlare._ready
var ld: Array = []
var t: Array = []

func _shown(console: int, slot: int, part: String) -> bool:   # a visible mirror sprite whose texture path holds `part`
	var vis: NetVisuals = t[console].vis
	for root_ in [vis.mirror(slot), vis._holder(slot).get_node("sprites")]:
		if root_ == null:
			continue
		for s in root_.get_children():
			if s is Sprite2D and s.visible and s.texture != null:
				var path: String = s.texture.atlas.resource_path if s.texture is AtlasTexture else s.texture.resource_path
				if path.contains(part):
					return true
	return false

func _replica(console: int, slot: int, sc: Script) -> Node2D:
	for r in t[console].vis.replicas(slot):
		if r.get_script() == sc:
			return r
	return null

func _shot(own: Player, s: Node2D, at := Vector2(40, -30)) -> void:   # the call every spell and soul uses
	s.position = own.position + at
	(own.soul as CharacterSpells)._add_shot(s, 2, 0.4)
	s.process_mode = Node.PROCESS_MODE_DISABLED

## Every class that draws itself, its object variables filled as in play: the other console must show it, not keep it hidden for an object it cannot have.
func _sweep(own: Player) -> void:
	var level: Node2D = own.get_parent()
	var other := Node2D.new()   # some object of this console only (a target, a caster's part)
	level.add_child(other)
	var stand := {"RandomNumberGenerator": RandomNumberGenerator.new(), "StageHit": ld[1].objs.hit, "StageObjects": ld[1].objs, "CharacterAttack": own.attack,
		"Player": own, "Node2D": other, "Node": other, "ShaderMaterial": ShaderMaterial.new(), "SpriteFrames": own.spr.sprite_frames, "CharlotteBound": CharlotteBound.new()}
	var vis: NetVisuals = t[1].vis
	var classes := []
	for c: Dictionary in ProjectSettings.get_global_class_list():
		var path := String(c.path)
		if (path.begins_with(NetVisuals.SCRIPTS) or path.begins_with(NetVisuals.COMBAT)) and not path.contains("/union/") and vis._replicable_script(load(path), path):
			classes.append(load(path))
	var hidden := []
	for sc: Script in classes:
		var n: Node2D = sc.new()
		n.process_mode = Node.PROCESS_MODE_DISABLED
		n.position = own.position
		if sc.resource_path.begins_with(NetVisuals.COMBAT):
			AttackFx.tag(n)
		level.add_child(n)
		for p in n.get_property_list():
			if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and int(p.type) == TYPE_OBJECT and n.get(p.name) == null and stand.has(String(p["class_name"])):
				n.set(p.name, stand[String(p["class_name"])])
		if not n.visible:
			n.visible = true
		if not await th.wait_for(func():
			var r := _replica(0, 1, sc)
			return r != null and r.visible, 40):
			hidden.append(sc.resource_path.get_file())
		n.free()
	(stand["CharlotteBound"] as Object).free()
	other.free()
	th.check("every drawing class (%d) is shown on the other console" % classes.size(), classes.size() > 15 and hidden.is_empty(), str(hidden))

func _init() -> void:
	await th.setup()
	t = [th.net_node("H"), th.net_node("C")]
	t[0].char_id = CharacterRegistry.SOMA
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 2}, PORT)
	t[1].char_id = CharacterRegistry.SOMA
	t[1].join_lobby("127.0.0.1", PORT)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	for n in t:
		var specs := []
		for r in n.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": 0})
		seed(n.start_seed)
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_01", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	await th.step(20)
	var own: Player = ld[1].players[1]
	var level: Node = own.get_parent()
	th.check("the client's Soma casts through CharacterSpells", own.soul is CharacterSpells)

	# Souls whose shot is a class inside the soul's script
	_shot(own, SomaSoulSniper.Arrow.new())
	th.check("Sniper soul: the arrow shows on the host", await th.wait_for(func(): return _shown(0, 1, SomaSoulSniper.SPR_DIR), 90))
	_shot(own, SomaSoulSpittle.Flame.new())
	th.check("Spittle Bone soul: the flame shows on the host", await th.wait_for(func(): return _shown(0, 1, SomaSoulSpittle.COM_DIR), 90))
	# ... and effects of that kind that draw themselves or are sprites
	var ring := CharlotteFlameShot.StartRing.spawn(level, own.position, 5)
	ring.process_mode = Node.PROCESS_MODE_DISABLED
	ring.tt = 0.25
	th.check("Flame Shot: the start ring is replicated with its age", await th.wait_for(func():
		var r := _replica(0, 1, CharlotteFlameShot.StartRing)
		return r != null and r.visible and is_equal_approx(r.tt, 0.25), 90))

	# A player's shot made from an enemy script
	var skull := EnemyYorickSkull.new()
	_shot(own, skull)
	th.check("an enemy-script soul object is marked as this player's", skull.has_meta(AttackFx.META))
	var arc := ThunderDemonArc.make(own.position, own.position + Vector2(80, 0), RandomNumberGenerator.new())
	level.add_child(AttackFx.tag(arc))
	arc.process_mode = Node.PROCESS_MODE_DISABLED
	th.check("Indra's arc (enemy script) is replicated", await th.wait_for(func(): return _replica(0, 1, ThunderDemonArc) != null and _replica(0, 1, ThunderDemonArc).visible, 90))

	# Trails: the same line on both consoles, in a small message
	var knife := BelmontShot.new()
	level.add_child(knife)
	knife.process_mode = Node.PROCESS_MODE_DISABLED
	knife.position = own.position
	knife.add_trail(0.5, 0.2, Color.RED, Color(1, 0, 0, 0), 5)
	await th.step(2)
	var line: LineTrail = knife.trail
	line.process_mode = Node.PROCESS_MODE_DISABLED
	line.clock = 0.6
	line.pts = []
	for i in 30:
		line.pts.append({"pos": own.position + Vector2(i * 3, 0), "t": 0.1 + i / 60.0})
	th.check("a line trail is replicated", await th.wait_for(func():
		var r := _replica(0, 1, LineTrail)
		return r != null and r.visible and r.pts.size() == 30, 90))
	var rl: LineTrail = _replica(0, 1, LineTrail)
	if rl != null:
		th.check("... with the same points and colours", range(30).all(func(i): return rl.pts[i].pos.distance_to(line.pts[i].pos) < 0.01 and rl.colour_at(rl.pts[i].t).is_equal_approx(line.colour_at(line.pts[i].t))))
	var size := var_to_bytes(t[1].vis._state(line, line, "")).size()
	th.check("... in less than 700 bytes", size < 700, str(size))
	line.free()
	knife.free()
	var ribbon := AttackFx.tag(EdgeRibbon.make(level, 0.9, [0x4488cc88, 0x2266aa00, 0x4488cc88, 0x2266aa00], 0.1, 0.3)) as EdgeRibbon
	ribbon.process_mode = Node.PROCESS_MODE_DISABLED
	ribbon.clock = 1.0
	ribbon.add(own.position, own.position + Vector2(0, 9))
	ribbon.clock = 1.2
	ribbon.add(own.position + Vector2(9, 0), own.position + Vector2(9, 9))
	th.check("an edge ribbon is replicated", await th.wait_for(func():
		var r := _replica(0, 1, EdgeRibbon)
		return r != null and r.visible and r.segs.size() == 2, 90))
	var rr: EdgeRibbon = _replica(0, 1, EdgeRibbon)
	if rr != null and rr.segs.size() == 2:
		th.check("... with the same edges and colours", range(2).all(func(i): return rr.segs[i][0].distance_to(ribbon.segs[i][0]) < 0.01 and rr.segs[i][1].distance_to(ribbon.segs[i][1]) < 0.01 \
			and rr._seg_cols(rr.segs[i][2])[0].is_equal_approx(ribbon._seg_cols(ribbon.segs[i][2])[0])))
	ribbon.free()

	# Shared effects
	var fire := CharlotteFireball.new()
	level.add_child(fire)
	fire.process_mode = Node.PROCESS_MODE_DISABLED
	fire.position = own.position
	fire.trail_t = 1.0
	fire.state = 1
	fire._physics_process(0.02)
	th.check("Fireball: its fire trail shows on the host", await th.wait_for(func(): return _replica(0, 1, FxBlob) != null and _replica(0, 1, FxBlob).visible, 60))
	fire.free()
	var blob := AttackFx.blob(level, own.position, Vector2(1, 0), Vector2(0.9, 0.9), FxBlob.COLOR, 0.6)
	var blob_id := blob.get_instance_id()
	var blobs := {"sent": 0, "bytes": 0}
	var watch := func(_f: int, m: Array) -> void:
		if int(m[0]) == NetSession.VIS and int(m[1]) == 1:
			for e: Array in m[2][2]:
				if int(e[0]) == blob_id:
					blobs.sent += 1
					blobs.bytes = var_to_bytes(e).size()
	t[0].net.packet.connect(watch)
	var twin := func() -> FxBlob:
		return t[0].vis._reps[1].get(blob_id) if is_instance_valid(t[0].vis._reps[1].get(blob_id)) else null
	th.check("a flame blob starts on the host", await th.wait_for(func(): return twin.call() != null, 60))
	if twin.call() != null:
		await th.step(20)
		var a: FxBlob = twin.call()
		th.check("... runs there by itself, close to the original", a != null and a.t > 0.2 and absf(a.t - blob.t) < 0.15 and a.position.distance_to(blob.position) < 6.0 and a.subs.size() == 5, str([a.t, blob.t, a.position, blob.position] if a != null else null))
		th.check("... and ends by itself", await th.wait_for(func(): return twin.call() == null, 300))
	th.check("... sent %d times, %d bytes" % [blobs.sent, blobs.bytes], blobs.sent == NetVisuals.RUN_SENDS and blobs.bytes < 600)
	t[0].net.packet.disconnect(watch)

	# Luminatio's disc
	var lum: ShanoaLuminatio = ShanoaDlcShot.make_cast(ShanoaDlcShot.LUMINATIO, 1, 10.0, own.position, 0)[0]
	level.add_child(lum)
	await th.step(8)
	lum.process_mode = Node.PROCESS_MODE_DISABLED
	th.check("Luminatio: the disc has grown on the owner's console", lum.disc.r > 0.0)
	th.check("Luminatio: the host draws the same disc", await th.wait_for(func():
		var r := _replica(0, 1, ShanoaLuminatio)
		return r != null and r.visible and r.get_children().any(func(k): return k is ShanoaLuminatio._Disc and k.visible and is_equal_approx(k.r, lum.disc.r)), 90))
	var parts := _replica(0, 1, ShanoaLuminatio).get_child_count()
	await th.wait_seconds(0.5)
	th.check_eq("... without making the disc again with every message", _replica(0, 1, ShanoaLuminatio).get_child_count(), parts)
	lum.free()

	# Movement dust: the copy makes its own from the state it is sent
	var copy: Player = ld[0].players[1]
	own.set_physics_process(false)
	for st: int in [6, 0xa, 0x13, 0x14]:
		own.exe_state = 0
		await th.wait_until(func(): return copy.exe_state == 0, 90, "copy idle")
		own.exe_state = st
		var kind: int = Player.DUST_KIND[st]
		th.check("state %x: the copy raises dust kind %d" % [st, kind], await th.wait_for(func(): return copy.get_children().any(func(k): return k is PlayerDust and k.kind == kind and not k.stopped), 60))
	own.exe_state = 0
	th.check("the dust fades when the state ends", await th.wait_for(func(): return copy.get_children().all(func(k): return not k is PlayerDust or k.stopped), 60))

	await _sweep(own)

	# An effect that sounds when it is built: its owner announces the cue, the copy built from the stream says nothing
	var said := {"from_guest": 0, "back": 0}
	var hear := func(key: String) -> Callable:
		return func(_f: int, m: Array) -> void:
			if int(m[0]) == NetSession.SOUND and String(m[2]) == SePlayer.cue(SOUND_ID):
				said[key] += 1
	var up: Callable = hear.call("from_guest")
	var down: Callable = hear.call("back")
	t[0].net.packet.connect(up)
	t[1].net.packet.connect(down)
	SePlayer.played.clear()
	own.set_physics_process(true)   # a sound belongs to the player that runs on its console
	var flare := HeavensSwordFlare.new()
	flare.position = own.position
	level.add_child(flare)
	flare.process_mode = Node.PROCESS_MODE_DISABLED
	await th.wait_until(func(): return _replica(0, 1, HeavensSwordFlare) != null, 90, "the flare's copy")
	await th.wait_seconds(0.3)
	th.check_eq("a sounding effect: announced once, not sent back, heard once per console", [said.from_guest, said.back, SePlayer.played.count(SePlayer.cue(SOUND_ID))], [1, 0, 2])
	t[0].net.packet.disconnect(up)
	t[1].net.packet.disconnect(down)
	flare.free()

	# The host as the attacker: its own inner-class shot goes out as its player's, not as an enemy's
	var hp: Player = ld[0].players[0]
	_shot(hp, SomaSoulSniper.Arrow.new())
	th.check("the host's arrow shows on the client", await th.wait_for(func(): return _shown(1, 0, SomaSoulSniper.SPR_DIR), 90))
	# An enemy's trail goes out only while a guest is near its owner
	var guest: Player = ld[0].players[1]
	var foe := Node2D.new()
	hp.get_parent().add_child(foe)
	var tail := AfterimageTrail.new()
	tail.top_level = true
	foe.add_child(tail)
	t[0].vis._wroots.append(tail)
	foe.position = guest.position + Vector2(200, 0)
	th.check("an enemy's trail near the guest is sent", await th.wait_for(func(): return t[1].vis._listed.get(NetVisuals.WORLD, {}).has(tail.get_instance_id()), 60))
	foe.position = guest.position + Vector2(NetSession.INTEREST + 200, 0)
	th.check("... and not while its owner is far away", await th.wait_for(func(): return not t[1].vis._listed.get(NetVisuals.WORLD, {}).has(tail.get_instance_id()), 60))
	for n in t:
		n.shutdown()
	th.finish()
