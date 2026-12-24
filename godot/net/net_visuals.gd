# Attack visuals of remote players, VISUAL ONLY (docs/COOP.md "Prototype"). The owner's console runs the real attack objects (whip lash, held
# whip links, subweapon shots, spells, their effects) and applies their hits; a copy shows what they draw and nothing else. Generic, no
# class list: the owner collects every visible textured Sprite2D / AnimatedSprite2D of (a) its player's subtree except the body sprite
# (weapon sprite, held-whip links, ...) and (b) every node from a res://characters/ script it adds to the level (shots, spell objects and
# their children), and sends texture path, atlas region, transform relative to the player, offset / flip / centered, z, modulate and
# material at the state rate. The copy draws them as plain Sprite2D nodes (no script, no boxes: they cannot hit anything), placed at the
# copy's interpolated position so the whip stays in the copy's hand.
# Shared combat effects of an attack (HitSpark, FxSprite, FxBlob made through AttackFx, tagged) are sprites too, but anchored in the world (item[10]).
# Nodes that draw with _draw() (res://characters/ and res://combat/ scripts, M5/34 "VIS gaps", INFERRED, ours): the owner sends the node's script path,
# its pose in the level and its script variables (VIS [2]: [[id, script, full, transform, z, modulate, material, vars], ...]; encodable values only: numbers,
# vectors, colours, textures (path + region), a Player reference, arrays / dictionaries of those; changed variables only, all of them every KEYFRAME
# messages). The copy builds a replica of the same script (processing disabled, its children hidden: the sprites come through the item path), sets the
# variables and redraws it. A replica has no process, so it never hits, sounds or frees itself; it is removed when the owner stops listing it or
# when the owner's messages stop for EXPIRE_MS (owner left, stage ended).
# Gaps: textures without a resource path, shader materials built in code, Callable / Node variables (a _draw that needs one draws nothing), changes
# to the body sprite itself (Mist hiding it), scripts whose _init takes arguments.
class_name NetVisuals extends RefCounted
const SCRIPTS := "res://characters/"
const COMBAT := "res://combat/"
const SKIP := ["res://characters/common/player_status_look.gd", "res://combat/stone_dust.gd",   # the copies run these themselves (NetSession._copy_looks)
	"res://combat/player_dust.gd"]   # Belmont arts' own dust is a gap
const ENEMY_NODES := "res://enemies/"   # world source: nodes of enemy scripts (M5/34 "enemy objects")
const TILE_HIT := "res://stage/shot_tile_hit.gd"   # its inner classes are effects of a player's shot
const WORLD := 255                # VIS slot of the host's world source (no player has it)
const INNER := "net_inner"       # meta on an inner-class node an enemy adds to the level: the res:// path of the script that holds the class (NetVisuals.tag_inner)
const LOCAL := "net_local"       # meta on a node every console makes for itself (Dual Crush unions): neither it nor what is below it is streamed
const REPLICA := "net_replica"    # meta on the holders and replicas: never collected again (two consoles in one test process)
const KEYFRAME := 20              # messages between full variable sets of one node
const EXPIRE_MS := 2000
const RUN_SENDS := 2              # messages that carry a self-running effect (the second covers a lost first one)
const RUN_META := "net_runs"      # on such an effect: messages sent; on its replica: it ends by itself

var level: Node2D
var players: Array = []
var local_slot := 0
var _roots: Array = []            # owner: world nodes of the local player's attacks
var _wroots: Array = []           # host (world source): enemy-script nodes added while an enemy thought
var world_source := false         # host: stream _wroots (set by NetSession on the host)
var _world_sent := false          # host: the last world message listed something
var _cands: Array = []            # owner: combat/ nodes added since the last collect (kept when AttackFx tagged them)
var _pools := {}                  # copy slot -> Node2D holding the mirror sprites
var _holders := {}                # copy slot -> Node2D (world anchored): "sprites" (tagged effects) and "replicas"
var _reps := {}                   # copy slot -> {owner node id -> replica node}
var _seen := {}                   # copy slot -> msec of its last VIS
var _applied := {}                # copy slot -> number of the newest VIS applied
var _listed := {}                 # copy slot -> {node id: true} of the newest VIS
var stale_count := 0              # messages that arrived after a newer one (tests)
var _shot_sent := {}              # host: shot id -> variables sent last time
var _sent := {}                   # owner: node id -> variables sent last time
var _sent_n := {}                 # owner: node id -> messages since its keyframe
var _sent_ids := {false: {}, true: {}}   # owner: world source? -> {node id: true} it listed last time
var _mats := {}                   # material definition (var_to_str) -> Material
var _tex := {}                    # [path, region] (var_to_str) -> Texture2D
var _outer := {}                  # inner class script -> path of the script that holds it (_outer_path)
var _repl_ok := {}                # script -> bool (draws with _draw and can be built without arguments)
var _bad := false                 # _enc met a value that cannot cross
var _incomplete := false          # _enc dropped an object reference: the replica is kept hidden (a _draw that reads it would fail)
var _dec_bad := false             # _dec could not resolve a node path
var _ctx: Node = null              # _enc: the replicated root (references to nodes below it cross as paths)
var _dec_root: Node = null         # _dec: the replica

func setup(p_level: Node2D, p_players: Array, p_local: int) -> void:
	level = p_level
	players = p_players
	local_slot = p_local
	_applied.clear()
	_listed.clear()
	_roots.clear()
	var t := level.get_tree()
	if not t.node_added.is_connected(_on_node_added):
		t.node_added.connect(_on_node_added)

func _on_node_added(n: Node) -> void:
	if not (n is CanvasItem) or n is Player or level == null or not is_instance_valid(level) or not level.is_ancestor_of(n) or n.has_meta(REPLICA) or AttackFx.muted() > 0:
		return   # muted: made by a recorded attack object or its replayed copy (AttackFx.muted)
	var s: Script = n.get_script()
	if s == null or _made_everywhere(n):
		return
	if world_source and _world_made(n, s):
		_add_world_root(n)
		return
	var attack := s.resource_path.begins_with(SCRIPTS)
	if s.resource_path == "" and not n.has_meta(INNER) and int(level.get_tree().get_meta(EnemyBase.THINK, 0)) == 0:
		var outer := _outer_path(s)
		if outer != "":
			n.set_meta(INNER, outer)
			attack = true
	if not attack and not s.resource_path.begins_with(COMBAT) and not s.resource_path.begins_with(ENEMY_NODES):
		return
	var a := n.get_parent()   # nodes inside a Player are collected through the player walk; replicas never
	while a != null and a != level:
		if a is Player or a.has_meta(REPLICA):
			return
		a = a.get_parent()
	if attack:
		_roots.append(n)
	else:
		_cands.append(n)   # a shared class: AttackFx tags it (at the latest right after the add) when an attack made it

## The characters/ script (or TILE_HIT) that holds the inner class `s`, "" when it is none of theirs. An instance exists, so its outer script is loaded.
func _outer_path(s: Script) -> String:
	if not _outer.has(s):
		var found := ""
		for c: Dictionary in ProjectSettings.get_global_class_list():
			var path := String(c.path)
			if (path.begins_with(SCRIPTS) or path == TILE_HIT) and ResourceLoader.has_cached(path) and _inner_name(load(path) as Script, s) != "":
				found = path
				break
		_outer[s] = found
	return _outer[s]

## A union, a node below one, or an enemy's effect class that a union runs (its `boss` is the player).
func _made_everywhere(n: Node) -> bool:
	var a := n
	while a != null and a != level:
		if a.has_meta(LOCAL) or ("boss" in a and a.boss is Player):
			return true
		a = a.get_parent()
	return false

## Host: does this new node belong to the world source? An enemy-script node or one of the effects (hit sparks, blood, FxSprite / FxBlob) added in an enemy's
## think (not the puppets' death scatter, nor a hit's feedback, which run outside it), or an inner-class node an enemy tagged (tag_inner).
func _world_made(n: Node, s: Script) -> bool:
	if n.has_meta("net_shot"):   # the shot stream carries it (an inner-class shot is tagged INNER too)
		return false
	if n.has_meta(INNER):
		return true
	if n is AfterimageTrail:   # a trail of an enemy / enemy shot (its child): drawn from its own samples, so the copy replicates it
		return _enemy_owned(n)
	if _late_part(n):
		return true
	if n is EnemyBase or n.has_meta("net_shot"):
		return false
	if s.resource_path.begins_with(ENEMY_NODES):   # enemy-script nodes: made in a think, or by a shot's step (brauner / disc armor sparks, specter glow; the shot is
		return true                                # streamed itself, its cosmetic product is not and no puppet makes it)
	return int(level.get_tree().get_meta(EnemyBase.THINK, 0)) > 0 and (n is HitSpark or n is FxSprite or n is FxBlob or n is BloodEffect)

## A part sprite an enemy (or a plain Node2D below it) gets after its own _ready (Persephone's parts, the Sniper's, Spittle Bone's head, the Imp's smoke): the
## puppet never builds it (its setup / think does not run), so the world source streams it. Not the body `spr`, nor anything built in _ready (the puppet has it).
func _late_part(n: Node) -> bool:
	var sc: Script = n.get_script()
	if not (n is AnimatedSprite2D or (n is Node2D and sc != null and sc.resource_path.begins_with(ENEMY_NODES) and not (n is EnemyBase) and _draws(sc))):   # a sprite, or a _draw part (the Merman's spit holder)
		return false
	var a := n.get_parent()
	while a != null and a.get_script() == null and a.get_class() == "Node2D":   # plain containers (the Sniper's glow layers)
		a = a.get_parent()
	var e := a as EnemyBase
	return e != null and n != e.spr and e.is_node_ready() and e.streams_late_parts()

func _enemy_owned(n: Node) -> bool:   # below an enemy or a streamed enemy shot
	var a := n.get_parent()
	while a != null and a != level:
		if a is EnemyBase or a.has_meta("net_shot"):
			return true
		a = a.get_parent()
	return false

## Marks an inner-class node an enemy adds to the level (no res:// path of its own): `outer` = the script that holds the class. Call before add_child.
static func tag_inner(n: Node, outer: Script) -> void:
	n.set_meta(INNER, outer.resource_path)

func _add_world_root(n: Node) -> void:
	if _world_root_ok(n):
		_wroots.append(n)

func _world_root_ok(n: Node) -> bool:   # not below an enemy (the puppet has its own parts), a replica or a streamed shot
	var a := n.get_parent()
	var trail := n is AfterimageTrail or n is DllPuff or _late_part(n)   # a trail, a DLL effect (pop / death flame of a shot or enemy) or a late part sits below its owner by design
	while a != null and a != level:
		if a is Player or a.has_meta(REPLICA) or (not trail and (a is EnemyBase or a.has_meta("net_shot"))):
			return false
		a = a.get_parent()
	return true

## Would the host's world source stream this new node? (the puppet audit lists the nodes that are not streamed)
func streams_world(n: Node) -> bool:
	var s: Script = n.get_script()
	return world_source and s != null and n is CanvasItem and _world_made(n, s) and _world_root_ok(n)

# ---- owner side
## Host: what its enemies made in their think (a thrown scythe, a spell glyph, the mold's threads) as one VIS message for slot WORLD: world anchored sprites and
## replicas, like a player's tagged effects. [] once after the last one went (the copies drop theirs).
func collect_world() -> Array:
	_wroots = _wroots.filter(func(r: Variant) -> bool: return is_instance_valid(r) and r.is_inside_tree())
	if _wroots.is_empty() and not _world_sent:
		return []
	var mats := []
	var items := []
	var nodes := []
	var seen := {}
	for r in _wroots:
		# An enemy's part or trail is there all the time: only when someone else can see it. A trail draws at world points, its owner tells where it is.
		var at := (r.get_parent() if r is AfterimageTrail and r.get_parent() is Node2D else r) as Node2D
		if (r is AfterimageTrail or _late_part(r)) and not _near_remote_player(at):
			continue
		_walk(r, Transform2D(), mats, [items, nodes, seen], null, true)
	_forget_sent(nodes, true)
	_world_sent = not _wroots.is_empty()
	return [mats, items, nodes]

func _near_remote_player(n: Node2D) -> bool:   # within the enemy snapshot's interest box of a player that is not this console's
	for i in players.size():
		if i != local_slot and absf(players[i].position.x - n.global_position.x) <= NetSession.INTEREST and absf(players[i].position.y - n.global_position.y) <= NetSession.INTEREST:
			return true
	return false

func collect() -> Array:
	var me: Player = players[local_slot]
	var mats := []
	var items := []
	var nodes := []
	var seen := {}
	_roots = _roots.filter(func(r: Variant) -> bool: return is_instance_valid(r) and r.is_inside_tree())
	for c in _cands:
		if is_instance_valid(c) and c.is_inside_tree() and c.has_meta(AttackFx.META):
			_roots.append(c)
	_cands.clear()
	var origin := Transform2D(0.0, -me.position) * level.global_transform.affine_inverse()
	for c in me.get_children():
		if c != me.spr:
			_walk(c, origin, mats, [items, nodes, seen], me, false)
	for r in _roots:
		_walk(r, origin, mats, [items, nodes, seen], me, false)
	_forget_sent(nodes, false)
	return [mats, items, nodes]

func _walk(n: Node, origin: Transform2D, mats: Array, out: Array, me: Player, world: bool) -> void:   # out = [items, nodes, seen]; world: no player, everything world anchored
	if n is CanvasItem and not (n as CanvasItem).visible:
		return
	if n.has_meta(AttackReplay.OWNED) or n.has_meta(REPLICA):   # a recorded attack object is drawn by the copy its replay spawns on every other console; a replayed copy is never sent on
		return
	if (n is Sprite2D or n is AnimatedSprite2D) and not out[2].has(n):
		out[2][n] = true
		var it := _item(n, origin, mats, world)
		if not it.is_empty():
			out[0].append(it)
	var drivers := []
	if _replicable(n, me, drivers) and not out[2].has(n):
		out[2][n] = true
		if _runs(n):
			var sent := int(n.get_meta(RUN_META, 0))
			if sent < RUN_SENDS:
				n.set_meta(RUN_META, sent + 1)
				out[1].append(_node_entry(n, mats, drivers, true))
		else:
			out[1].append(_node_entry(n, mats, drivers))
	for c in n.get_children():
		_walk(c, origin, mats, out, me, world)

func _item(n, origin: Transform2D, mats: Array, p_world := false) -> Array:   # n = Sprite2D or AnimatedSprite2D (same draw fields)
	var tex: Texture2D = null
	if n is AnimatedSprite2D:
		var a := n as AnimatedSprite2D
		if a.sprite_frames == null or not a.sprite_frames.has_animation(a.animation) or a.frame >= a.sprite_frames.get_frame_count(a.animation):
			return []
		tex = a.sprite_frames.get_frame_texture(a.animation, a.frame)
	else:
		tex = (n as Sprite2D).texture
	if tex == null or not n.is_visible_in_tree():
		return []
	var enc := _enc_texture(tex)
	if enc.is_empty():
		return []
	var world: bool = p_world or n.has_meta(AttackFx.META)   # a shared effect of an attack: stays where it was spawned
	var xf: Transform2D = (level.global_transform.affine_inverse() if world else origin) * n.global_transform
	var lk := _look(n)
	var region: Variant = enc[2]
	if region == null and n is Sprite2D and (n as Sprite2D).region_enabled:
		region = (n as Sprite2D).region_rect
	return [enc[1], region, xf, n.offset, n.centered, n.flip_h, n.flip_v, lk[0], lk[1], _mat_index(n.material, mats), world]

func _look(n: CanvasItem) -> Array:   # [absolute z, accumulated modulate (self modulate included)]
	var mod := Color.WHITE
	var z := 0
	var p: Node = n
	var z_rel := true
	while p != null and p != level and p is CanvasItem:
		var ci := p as CanvasItem
		mod *= ci.modulate
		if z_rel:
			z += ci.z_index
			z_rel = ci.z_as_relative
		p = p.get_parent()
	return [z, mod * n.self_modulate]

# [path, region] of a texture the copy can load again, [] when it has none.
func _enc_texture(tex: Texture2D) -> Array:
	if tex is AtlasTexture:
		var at := tex as AtlasTexture
		return ["@t", at.atlas.resource_path, at.region] if at.atlas != null and at.atlas.resource_path != "" else []
	return ["@t", tex.resource_path, null] if tex.resource_path != "" else []

# ---- owner side: script replicas of nodes that draw with _draw()
# A node is replicated when its script (res:// path: characters/ or combat/) draws with _draw(), or when scripted nodes below it do (inner classes
# have no path: they are driven through the replica's own copy of them, found by node path). `drivers` gets those descendants.
func _replicable(n: Node, me: Player, drivers: Array) -> bool:
	if not (n is Node2D) or n is Player or (me != null and n == me.body_trail) or n.get_script() == null:
		return false
	var s: Script = n.get_script()
	if n.has_meta(INNER):   # an enemy's inner-class node on the level: replicated from the outer script's constant map (script_ref)
		return _draws(s)
	if SKIP.has(s.resource_path) or not (s.resource_path.begins_with(SCRIPTS) or s.resource_path.begins_with(COMBAT) or s.resource_path.begins_with(ENEMY_NODES)):
		return false
	_find_drivers(n, drivers)
	return _draws(s) or not drivers.is_empty()

func _replicable_script(s: Script, path: String) -> bool:   # a class on its own (the audit tool)
	return s != null and not SKIP.has(path) and (path.begins_with(SCRIPTS) or path.begins_with(COMBAT) or path.begins_with(ENEMY_NODES)) and _draws(s)

func _find_drivers(n: Node, out: Array) -> void:
	for c in n.get_children():
		var s: Script = c.get_script()
		if c is Node2D and s != null and s.resource_path == "" and _draws(s):
			out.append(c)
		if not (c is Node2D and s != null and s.resource_path != ""):   # a node with its own path is its own entry
			_find_drivers(c, out)

func _draws(s: Script) -> bool:   # defines _draw somewhere in its chain and every _init argument has a default (cached)
	if _repl_ok.has(s):
		return _repl_ok[s]
	var draws := false
	var ok := true
	var c := s
	while c != null:
		for m in c.get_script_method_list():
			if m.name == "_draw":
				draws = true
			elif m.name == "_init" and m.args.size() > m.default_args.size():
				ok = false
		c = c.get_base_script()
	_repl_ok[s] = draws and ok and s.can_instantiate()
	return _repl_ok[s]

## A cosmetic effect whose script moves and frees it without its owner (const NET_RUNS): sent when it starts, its replica runs by itself.
static func _runs(n: Node) -> bool:
	return (n.get_script() as Script).get_script_constant_map().get("NET_RUNS", false)

func _node_entry(n: Node2D, mats: Array, drivers: Array, whole := false) -> Array:
	var id := n.get_instance_id()
	_incomplete = false
	var driven := []   # [path below the replica, its parent's path, inner class name in the root's script ("" = built by _ready)]
	for k in drivers:
		driven.append([str(n.get_path_to(k)), str(n.get_path_to(k.get_parent())), _inner_name(n.get_script(), k.get_script())])
	var st := {"|@driven": driven}   # first: the replica builds the missing ones before their state arrives
	st.merge(_state(n, n, ""))
	for i in drivers.size():
		var k: Node2D = drivers[i]
		var rel: String = driven[i][0]
		st[rel + "|@xf"] = k.transform
		st[rel + "|@vis"] = k.visible
		st[rel + "|@mod"] = k.modulate * k.self_modulate
		st[rel + "|@z"] = k.z_index
		st[rel + "|@mat"] = _mat_index(k.material, mats)
		st.merge(_state(k, n, rel + "|"))
	st["|@incomplete"] = _incomplete
	var last: Dictionary = _sent.get(id, {})
	var k: int = _sent_n.get(id, KEYFRAME)
	var full := whole or k >= KEYFRAME
	var vars := {}
	for name in st:
		if full or not last.has(name) or last[name] != st[name]:
			vars[name] = st[name]
	_sent[id] = st
	_sent_n[id] = 0 if full else k + 1
	var lk := _look(n)
	return [id, script_ref(n), full, level.global_transform.affine_inverse() * n.global_transform, lk[0], lk[1], _mat_index(n.material, mats), vars]

## Script-drawn shots send drawing state. Sprite-based summons can opt in
## with only the fields needed to reconstruct their changing contact boxes.
func shot_vars(n: Node2D, id: int, full: bool) -> Dictionary:
	var st: Dictionary
	if n.has_method("net_contact_vars"):
		st = n.net_contact_vars()
	elif _draws(n.get_script()):
		st = _state(n, n, "")
	else:
		return {}
	var last: Dictionary = _shot_sent.get(id, {})
	var out := {}
	for k in st:
		if full or not last.has(k) or last[k] != st[k]:
			out[k] = st[k]
	_shot_sent[id] = st
	return out

func forget_shot(id: int) -> void:
	_shot_sent.erase(id)

## Attack replay (net/attack_replay.gd record_shot): the script variables of a freshly made player shot that can cross the net (numbers, vectors, textures, arrays,
## a Player as its roster slot); object references and Callables stay out, the receiver wires them itself.
func replay_state(n: Node2D) -> Dictionary:
	_incomplete = false
	return _state(n, null, "")

## The receiving end of `replay_state`: sets the variables on a shot that is not in the tree yet (a Player slot is the roster's Player, i.e. the copy).
func replay_load(n: Node2D, vars: Dictionary) -> void:
	_dec_root = null
	_dec_bad = false
	for name in vars:
		_set_var(n, String(name), _dec(vars[name]))

func apply_shot_vars(s: Node2D, vars: Dictionary) -> void:   # client: the host's shot variables, then a redraw (visibility stays the stream's)
	var shown := s.visible
	_set_vars(s, vars, [])
	if s.has_method("net_contact_vars"):
		s._place()
	s.visible = shown
	s.queue_redraw()

## Drop the bookkeeping of nodes a source no longer lists. The host has two sources (its player, its enemies), each forgets only its own nodes.
func _forget_sent(nodes: Array, world: bool) -> void:
	var live := {}
	for e in nodes:
		live[e[0]] = true
	for id: int in _sent_ids[world]:
		if not live.has(id):
			_sent.erase(id)
			_sent_n.erase(id)
	_sent_ids[world] = live

func _state(n: Node, root: Node, prefix: String) -> Dictionary:   # script variables the copy can take (keys prefixed for a driven descendant)
	var out := {}
	_ctx = root
	var skip := []   # variables the copy's _draw does not read (object references)
	var c: Script = n.get_script()
	while c != null:
		skip.append_array(c.get_script_constant_map().get("NET_SKIP", []))
		c = c.get_base_script()
	for name in StageObjects.script_vars(n):
		if not skip.has(name):
			_bad = false
			var v: Variant = _enc(n.get(name))
			if not _bad:
				out[prefix + name] = v
	return out

# Net form of a value: itself, a texture / Player as a marker array ["@t", path, region] / ["@p", slot]; sets _bad when something cannot cross.
func _enc(v: Variant) -> Variant:
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_RECT2, TYPE_RECT2I, TYPE_VECTOR3, TYPE_COLOR, \
		TYPE_TRANSFORM2D, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_COLOR_ARRAY:
			return v
		TYPE_STRING_NAME:
			return String(v)
		TYPE_OBJECT:
			if v is Texture2D and not _enc_texture(v).is_empty():
				return _enc_texture(v)
			if v is Player and players.has(v):
				return ["@p", players.find(v)]
			if _ctx != null and v is Node and (v == _ctx or _ctx.is_ancestor_of(v)):
				return ["@n", str(_ctx.get_path_to(v))]
			if v != null and not (v is RandomNumberGenerator or v is StageHit or v is StageObjects or v is CharacterAttack or v is Material):   # no _draw reads these
				_incomplete = true   # an object the copy cannot have: what _draw reads of it is missing
		TYPE_ARRAY:
			return _enc_array(v)
		TYPE_DICTIONARY:
			return _enc_dict(v)
	_bad = true
	return null

func _enc_array(v: Array) -> Array:
	var arr := []
	for e in v:
		arr.append(_enc(e))
	return arr

func _enc_dict(v: Dictionary) -> Dictionary:
	var d := {}
	for k in v:
		d[_enc(k)] = _enc(v[k])
	return d

func _mat_index(m: Material, mats: Array) -> int:
	var d = null
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null and (m as ShaderMaterial).shader.resource_path != "":
		var sm := m as ShaderMaterial
		var params := {}
		for u in sm.shader.get_shader_uniform_list():
			var v = sm.get_shader_parameter(u.name)
			if v is Resource:
				v = "@" + (v as Resource).resource_path if (v as Resource).resource_path != "" else null
			if v != null:
				params[u.name] = v
		d = ["s", sm.shader.resource_path, params]
	elif m is CanvasItemMaterial:
		d = ["c", (m as CanvasItemMaterial).blend_mode]
	if d == null:
		return -1
	var i := mats.find(d)
	if i < 0:
		mats.append(d)
		i = mats.size() - 1
	return i

# ---- copy side
# ---- copy side
## A large keyframe goes out reliable, the small updates unreliable, and the two overtake each other. An update older than the last one applied must not
## free what a newer keyframe built. A keyframe that comes late still builds the replicas the newest message lists and this console is missing.
func receive(slot: int, data: Array, number: int) -> void:
	if not _sane(data):
		return
	if number < 0 or number > int(_applied.get(slot, -1)):
		if number >= 0:
			_applied[slot] = number
		apply(slot, data)
		return
	stale_count += 1
	if level == null or slot == local_slot or data.size() < 3:
		return
	var reps: Dictionary = _reps.get_or_add(slot, {})
	var listed: Dictionary = _listed.get(slot, {})
	for e: Array in data[2]:
		if bool(e[2]) and listed.has(int(e[0])) and not is_instance_valid(reps.get(int(e[0]))):
			_apply_node(slot, reps, e, data[0])

const ITEM := [TYPE_STRING, -1, TYPE_TRANSFORM2D, TYPE_VECTOR2, TYPE_BOOL, TYPE_BOOL, TYPE_BOOL, TYPE_INT, TYPE_COLOR, TYPE_INT, TYPE_BOOL]
const ENTRY := [TYPE_INT, TYPE_STRING, TYPE_BOOL, TYPE_TRANSFORM2D, TYPE_INT, TYPE_COLOR, TYPE_INT, TYPE_DICTIONARY]

## [materials, sprite items, node entries] with every field of the type _fill and _apply_nodes read. A message from a modified client is dropped whole.
static func _sane(data: Array) -> bool:
	if data.size() < 2 or data.size() > 3 or not data.all(func(l: Variant) -> bool: return l is Array):
		return false
	for d: Variant in data[0]:
		if not d is Array or d.is_empty() or not ((d[0] is String and d[0] == "s" and d.size() == 3 and d[1] is String and d[2] is Dictionary) or (d[0] is String and d[0] == "c" and d.size() == 2 and d[1] is int)):
			return false
	for l: Array in [[data[1], ITEM], [data[2] if data.size() > 2 else [], ENTRY]]:
		for e: Variant in l[0]:
			if not e is Array or e.size() < l[1].size():
				return false
			for i: int in l[1].size():
				if l[1][i] >= 0 and typeof(e[i]) != l[1][i]:
					return false
	return data[1].all(func(e: Array) -> bool: return e[1] == null or e[1] is Rect2)

func apply(slot: int, data: Array) -> void:
	if level == null or slot == local_slot or slot < 0 or (slot >= players.size() and slot != WORLD) or data.size() < 2:
		return
	_seen[slot] = Time.get_ticks_msec()
	var pool := _pool(slot)
	var mats: Array = data[0]
	var follow_items := []
	var world_items := []
	for it in data[1]:
		(world_items if it.size() > 10 and it[10] else follow_items).append(it)
	_fill(pool, follow_items, mats)
	_fill(_holder(slot).get_node("sprites"), world_items, mats)
	_apply_nodes(slot, data[2] if data.size() > 2 else [], mats)
	follow()

func _pool(slot: int) -> Node2D:
	var pool: Node2D = _pools.get(slot)
	if pool == null or not is_instance_valid(pool):
		pool = Node2D.new()
		pool.name = "NetVisuals%d" % slot
		pool.set_meta(REPLICA, true)
		level.add_child(pool)
		_pools[slot] = pool
	return pool

func _holder(slot: int) -> Node2D:   # world anchored: "sprites" (tagged effects), "replicas"
	var h: Node2D = _holders.get(slot)
	if h == null or not is_instance_valid(h):
		h = Node2D.new()
		h.name = "NetReplicas%d" % slot
		h.set_meta(REPLICA, true)
		for nm in ["sprites", "replicas"]:
			var c := Node2D.new()
			c.name = nm
			h.add_child(c)
		level.add_child(h)
		_holders[slot] = h
	return h

func _fill(pool: Node2D, items: Array, mats: Array) -> void:
	while pool.get_child_count() < items.size():
		var s := Sprite2D.new()
		s.z_as_relative = false
		pool.add_child(s)
	for i in pool.get_child_count():
		var s: Sprite2D = pool.get_child(i)
		if i >= items.size():
			s.visible = false
			continue
		var it: Array = items[i]
		var tex := _texture(String(it[0]), it[1])
		s.visible = tex != null
		if tex == null:
			continue
		s.texture = tex
		s.region_enabled = false
		s.transform = it[2]
		s.offset = it[3]
		s.centered = it[4]
		s.flip_h = it[5]
		s.flip_v = it[6]
		s.z_index = int(it[7])
		s.modulate = it[8]
		s.material = _material(mats[int(it[9])]) if int(it[9]) >= 0 and int(it[9]) < mats.size() else null

func _texture(path: String, region) -> Texture2D:   # a plain texture, or the atlas region of one
	var key := var_to_str([path, region])
	if _tex.has(key):
		return _tex[key]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
		if tex != null and region != null:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = region
			tex = at
	_tex[key] = tex
	return tex

# Replicas: build on the first full message, set the variables, place, redraw; free what the owner no longer lists.
func _apply_nodes(slot: int, nodes: Array, mats: Array) -> void:
	var reps: Dictionary = _reps.get_or_add(slot, {})
	var live := {}
	for e in nodes:
		var id := int(e[0])
		live[id] = true
		_apply_node(slot, reps, e, mats)
	_listed[slot] = live
	for id in reps.keys():
		if not live.has(id) and not (is_instance_valid(reps[id]) and reps[id].has_meta(RUN_META)):
			_free_replica(reps, id)

func _apply_node(slot: int, reps: Dictionary, e: Array, mats: Array) -> void:
	var id := int(e[0])
	var n: Node2D = reps.get(id)
	if n != null and is_instance_valid(n) and n.has_meta(RUN_META):
		return
	if n == null or not is_instance_valid(n):
		if not bool(e[2]):
			return   # a lost first message: wait for the next keyframe
		n = _make_replica(slot, e, mats)
		if n == null:
			return
		reps[id] = n
	else:
		_set_vars(n, e[7], mats)
	n.transform = e[3]
	n.z_index = int(e[4])
	n.modulate = e[5]
	n.material = _material(mats[int(e[6])]) if int(e[6]) >= 0 and int(e[6]) < mats.size() else null
	n.queue_redraw()

## The class a ref names (a res:// path, or "outer path#class"), null when it cannot be loaded: used by the shot stream for tagged inner-class shots.
static func script_of_ref(ref: String) -> Script:
	return _script_of(ref)

## What a replica entry names: the script's res:// path, or "outer path#class" for a tagged inner-class node.
func script_ref(n: Node) -> String:
	if not n.has_meta(INNER):
		return n.get_script().resource_path
	var outer := String(n.get_meta(INNER))
	return outer + "#" + _inner_name(load(outer) as Script, n.get_script())

static func _script_of(ref: String) -> Script:
	var parts := ref.split("#")
	if not ResourceLoader.exists(parts[0]):
		return null
	var s := load(parts[0]) as Script
	return s if parts.size() == 1 else _inner_script(s, parts[1])

func _make_replica(slot: int, e: Array, mats: Array) -> Node2D:
	var from := String(e[1])
	var known := [SCRIPTS, COMBAT, ENEMY_NODES, TILE_HIT].any(func(d: String) -> bool: return from.begins_with(d)) and not from.contains("..")
	var sc := _script_of(from) if known else null   # only effect scripts: the name comes from another console
	if sc == null:
		return null
	var n: Object = sc.new()
	if not (n is Node2D):
		if n is Node:
			n.free()
		return null
	n.set_meta(REPLICA, true)
	if _runs(n):
		n.set_meta(RUN_META, true)
	else:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	n.z_as_relative = false
	_set_vars(n, e[7], mats)
	_holder(slot).get_node("replicas").add_child(n)
	_set_vars(n, e[7], mats)   # again: references to the nodes its _ready built resolve now
	return n

func _free_replica(reps: Dictionary, id: int) -> void:
	if is_instance_valid(reps[id]):
		reps[id].queue_free()
	reps.erase(id)

# Keys: "name" = a variable of the replica, "path|name" = one of a driven descendant, "path|@xf" / "@vis" / "@mod" / "@z" / "@mat" its pose, "|@driven" = the driven paths.
func _set_vars(n: Node, vars: Dictionary, mats: Array) -> void:
	_dec_root = n
	_dec_bad = false
	for key in vars:
		var raw: Variant = vars[key]
		if raw is Array and raw.size() == 2 and raw[0] is String and raw[0] == "@n" and _part(n, String(raw[1])) == null:
			continue   # a part the replica's own _ready builds (or will build): it keeps its own
		var v: Variant = _dec(raw)
		var target: Node = n
		var name: String = key
		if "|" in key:
			var parts: PackedStringArray = (key as String).split("|", true, 1)
			target = _part(n, parts[0])
			name = parts[1]
		if target == null:
			continue
		if name == "@incomplete":
			n.set_meta("inc", bool(v))
		elif name == "@driven":
			_ensure_drivers(n, v)
			_hide_undriven(n, v.map(func(d: Array) -> Node: return _part(n, String(d[0]))))
		elif name.begins_with("@"):
			_set_pose(target, name, v, mats)
		else:
			_set_var(target, name, v)
	n.visible = not (bool(n.get_meta("inc", false)) or _dec_bad)   # kept hidden while it lacks something its _draw reads

func _set_var(target: Node, name: String, v: Variant) -> void:
	var cur: Variant = target.get(name)
	if cur is Array and v is Array:
		(cur as Array).assign(v)   # typed arrays take it too
	elif cur is Dictionary and v is Dictionary:
		(cur as Dictionary).assign(v)
	else:
		target.set(name, v)

func _set_pose(t: Node, what: String, v: Variant, mats: Array) -> void:   # a driven descendant's own pose
	match what:
		"@xf": t.transform = v
		"@vis": t.visible = v
		"@mod": t.modulate = v
		"@z": t.z_index = int(v)
		"@mat": t.material = _material(mats[int(v)]) if int(v) >= 0 and int(v) < mats.size() else null

# What the replica's own _ready built draws through the sprite items (or its own entry), not here: only the driven nodes and their parents stay shown.
func _hide_undriven(n: Node, driven: Array) -> void:
	for c in n.get_children():
		var keep := driven.any(func(d: Node) -> bool: return d != null and (d == c or c.is_ancestor_of(d)))
		if c is CanvasItem and not keep:
			c.visible = false
		if keep:
			_hide_undriven(c, driven)

func _dec(v: Variant) -> Variant:   # back from the net form: ["@t", path, region] / ["@p", slot] / ["@n", path below the replica]
	if v is Array:
		if v.size() == 3 and v[0] is String and v[0] == "@t":
			return _texture(String(v[1]), v[2])
		if v.size() == 2 and v[0] is String and v[0] == "@p":
			var i := int(v[1])
			return players[i] if i >= 0 and i < players.size() else null
		if v.size() == 2 and v[0] is String and v[0] == "@n":
			var found: Node = _part(_dec_root, String(v[1])) if _dec_root != null else null
			_dec_bad = _dec_bad or found == null
			return found
		return v.map(func(e: Variant) -> Variant: return _dec(e))
	if v is Dictionary:
		var d := {}
		for k in v:
			d[_dec(k)] = _dec(v[k])
		return d
	return v

func follow() -> void:   # every frame: the mirror rides on the copy's interpolated position; a slot whose messages stopped is cleared
	var now := Time.get_ticks_msec()
	for slot in _pools:
		var pool: Node2D = _pools[slot]
		if is_instance_valid(pool) and slot < players.size() and is_instance_valid(players[slot]):
			pool.position = players[slot].position
			pool.visible = players[slot].visible
		if now - int(_seen.get(slot, now)) > EXPIRE_MS:
			drop(slot)

func drop(slot: int) -> void:   # the owner left / went silent: nothing of its attacks stays
	_seen.erase(slot)
	_listed.erase(slot)
	_hide_sprites(_pools.get(slot))
	_hide_sprites(_holders.get(slot))
	var reps: Dictionary = _reps.get(slot, {})
	for id in reps.keys():
		_free_replica(reps, id)

func _hide_sprites(n: Node) -> void:   # every mirror sprite below it (the holders' groups included)
	if n == null or not is_instance_valid(n):
		return
	for c in n.get_children():
		if c is Sprite2D:
			c.visible = false
		else:
			_hide_sprites(c)

func mirror(slot: int) -> Node2D:   # tests: the mirror node of a copy slot (null before its first message)
	return _pools.get(slot)

func replicas(slot: int) -> Array:   # tests: the replica nodes of a copy slot
	return _reps.get(slot, {}).values().filter(func(n: Variant) -> bool: return is_instance_valid(n))

func _material(d: Array) -> Material:
	var key := var_to_str(d)
	if _mats.has(key):
		return _mats[key]
	var m: Material = null
	if d[0] == "s" and ResourceLoader.exists(String(d[1])):
		var sm := ShaderMaterial.new()
		sm.shader = load(String(d[1]))
		for k in (d[2] as Dictionary):
			var v = d[2][k]
			if v is String and (v as String).begins_with("@"):
				v = load((v as String).substr(1)) if ResourceLoader.exists((v as String).substr(1)) else null
			sm.set_shader_parameter(k, v)
		m = sm
	elif d[0] == "c":
		var cm := CanvasItemMaterial.new()
		cm.blend_mode = int(d[1])
		m = cm
	_mats[key] = m
	return m

func _inner_name(root: Script, inner: Script) -> String:   # the constant that holds an inner class in the root's script chain
	var c := root
	while c != null:
		var m := c.get_script_constant_map()
		for k in m:
			if m[k] is Script and m[k] == inner:
				return k
		c = c.get_base_script()
	return ""

static func _inner_script(root: Script, nm: String) -> Script:
	var c := root
	while c != null and nm != "":
		var m := c.get_script_constant_map()
		if m.has(nm) and m[nm] is Script:
			return m[nm]
		c = c.get_base_script()
	return null

## The node of replica `n` that stands for the owner's node at `path`. Parts made here are listed by the owner's path: a generated name ("@Node2D@12") cannot be given
## to another node.
func _part(n: Node, path: String) -> Node:
	if path == "" or path == ".":
		return n
	var made: Variant = (n.get_meta("parts", {}) as Dictionary).get(path)
	return made if is_instance_valid(made) else n.get_node_or_null(path)

func _ensure_drivers(n: Node, driven: Array) -> void:   # build the inner-class children the copy lacks
	for d in driven:
		if _part(n, String(d[0])) != null:
			continue
		var s := _inner_script(n.get_script(), String(d[2]))
		var parent := _part(n, String(d[1]))
		if s != null and parent != null and _draws(s):
			var c: Node = s.new()
			parent.add_child(c)
			var parts: Dictionary = n.get_meta("parts", {})
			parts[String(d[0])] = c
			n.set_meta("parts", parts)
