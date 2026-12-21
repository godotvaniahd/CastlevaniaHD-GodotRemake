# The shot walk of the Survival attack replay (docs/SURVIVAL.md "Build status", batch B): every player-owned shot / spell / soul / glyph / subweapon object goes through
# CharacterSpells._add_shot, so ONE record type covers them. Owner side (`record`): the shot's script path and the script variables `setup` made (NetVisuals.replay_state,
# taken before the object enters the tree: its own _ready / _start build the sprites and the first velocity again on the other consoles), the transform, re-hit key / time and
# the hit flags. Receiver side (`spawn`): the same class on the owner's copy, its hooks wired to this console (stage tests, the copy as owner, other players as aim points,
# no child spawning: children are records of their own), a ReplayVictim for the damage. Not a class list: any shot with `power` and `hit_rects()` and a res://characters/ or
# res://combat/ script that builds without arguments, plus the five enemy-script classes of SOUL_SCRIPTS (Soma's Yorick skull, Specter lantern + fire, Cave Troll tongue,
# Mummy ribbon; `_rebuild_look`). Not recorded (stay on the VIS + attacker-side PvpTarget path): inner-class shots, shots with another record (bone, Death scythe),
# the Legion laser (an enemy-script object too).
# Not a class_name script: AttackReplay preloads it.
extends RefCounted

const Stepper := preload("res://net/replay_stepper.gd")
const ID := "replay_id"                    # meta on the owner's shot: its record id (a RELEASE names it)
const ROOTS := ["res://characters/", "res://combat/"]   # scripts a peer may make us load
## The enemy-script classes Soma's souls cast as player shots (Yorick skull, Specter lantern + its fire, Cave Troll tongue, Mummy ribbon): named one by one, no enemy folder is open.
const SOUL_SCRIPTS := ["res://enemies/yorick/enemy_yorick_skull.gd", "res://enemies/specter/specter_lantern.gd", "res://enemies/specter/specter_fire.gd",
	"res://enemies/cave_troll/enemy_cave_troll_tongue.gd", "res://enemies/mum/mum_ribbon.gd"]
const OWNER_VARS := ["owner_player", "thrower", "owner_node"]   # the copy of the owner
const POINT_HOOKS := ["follow", "owner_point", "heal_point", "body_centre"]   # () -> the owner's body centre
const CHILD_HOOKS := ["on_shot", "add_shot", "spawn_child", "spawner", "on_fire"]        # the shot makes a child: the owner's console records the child, so the copy's is dropped
const AIM_HOOKS := ["targets", "targets_fn"]                                   # () -> aim candidates: the other players

var _made := {}          # "slot:record id" -> WeakRef of the replayed shot
var _aim := {}           # Player -> PvpTarget that only marks where the player is (no send callable: a hit through it does nothing)
var _buildable := {}     # script -> bool

# ---- owner side
## Is `s` a shot this walk replays?
func can_record(s: Node2D) -> bool:
	if s.has_meta(AttackReplay.OWNED) or s is SomaSoulShot or s is CharlotteDeathscythe or not ("power" in s) or not s.has_method("hit_rects"):
		return false
	var sc: Script = s.get_script()
	return sc != null and _allowed(sc.resource_path) and _builds(sc)

func _allowed(path: String) -> bool:
	return path.ends_with(".gd") and (SOUL_SCRIPTS.has(path) or ROOTS.any(func(r: String) -> bool: return path.begins_with(r)))

func _builds(sc: Script) -> bool:   # no _init argument without a default
	if not _buildable.has(sc):
		var ok := sc.can_instantiate() and load(sc.resource_path) == sc   # an inner class reports its outer script's path: only the file's own class can be named by path
		var c := sc
		while c != null and ok:
			for m in c.get_script_method_list():
				if m.name == "_init" and m.args.size() > m.default_args.size():
					ok = false
			c = c.get_base_script()
		_buildable[sc] = ok
	return _buildable[sc]

## Queues the record of `s` (made by `player`, not in the tree yet) and marks it: no VIS mirror, no sound relay, no attacker-side PvP walk.
## `stepped`: the owner's driver steps the object (kind 1), so the copy gets a stepper.
func record(player: Player, s: Node2D, key: int, rt: float, stepped := false) -> void:
	var r: AttackReplay = player.replay if player != null else null
	if r == null or r.net == null or player.use_script or not can_record(s):
		return
	var args := [s.get_script().resource_path, r.net.vis.replay_state(s), [s.position, s.rotation, s.scale, s.z_index], key, rt,
		int(s.get_meta("hit_flags", 0)), float(s.get_meta("knock_speed", 0.0))]
	var id := AttackReplay.record_id(player, AttackReplay.SHOT, 1 if stepped and not (s is CharlotteSpellObj) else 0, args)
	if id >= 0:
		AttackReplay.own(s, player)
		if s is SpecterLantern and s.glow != null:   # its glow trail is drawn by the copy's own (no VIS stream of it)
			AttackReplay.own(s.glow, player)
		s.set_meta(ID, id)

func record_release(player: Player, s: Node, blocked := false) -> void:
	if s.has_meta(ID):
		AttackReplay.record(player, AttackReplay.RELEASE, 0, [int(s.get_meta(ID)), blocked])

# ---- receiver side
func spawn(r: AttackReplay, copy: Player, rec: Array) -> void:
	var a: Array = rec[4]
	var path := String(a[0])
	if not _allowed(path) or not ResourceLoader.exists(path):
		return
	var sc := load(path) as Script
	if sc == null or not _builds(sc) or not ClassDB.is_parent_class(sc.get_instance_base_type(), "Node2D"):
		return
	var o: Node2D = sc.new()
	if not ("power" in o) or not o.has_method("hit_rects"):
		o.free()
		return
	r.net.vis.replay_load(o, a[1])
	_rebuild_look(o)
	o.position = a[2][0]
	o.rotation = a[2][1]
	o.scale = a[2][2]
	o.z_index = int(a[2][3])
	o.set_meta("rehit_key", int(a[3]))
	o.set_meta("rehit_time", float(a[4]))
	o.set_meta("hit_flags", int(a[5]))
	o.set_meta("knock_speed", float(a[6]))
	_wire(r, o, copy)
	r.adopt_copy(o)
	r.add_victim(o, rec, Callable(o, "hit_rects"), float(o.power), int(a[5]), float(a[4]), Callable(self, "_touched").bind(r, o))
	if int(rec[2]) == 1:
		var st := Stepper.new()
		o.add_child(st)
	_made["%d:%d" % [int(rec[3]), int(rec[0])]] = weakref(o)
	if _made.size() > 64:
		for k in _made.keys():
			if _made[k].get_ref() == null:
				_made.erase(k)
	r.world().add_child(o)

func bite(slot: int, id: int) -> void:
	var w: WeakRef = _made.get("%d:%d" % [slot, id])
	var o: Node = w.get_ref() if w != null else null
	if o is SomaSoulWhiteDragon or o is SomaSoulSkeleDragon:
		o.attack_flag = _consume_bite.bind(o)

# A delayed spawn and its first bite can arrive together. Keep the event until hover.
func _consume_bite(o: Node) -> bool:
	if o.state != 1 or o.released:
		return false
	o.attack_flag = Callable()
	return true

## The owner's cast ended: a held shot (Merman holder, Wrecking Ball, familiars) is let go on the copy too.
func release(slot: int, id: int, blocked := false) -> void:
	var w: WeakRef = _made.get("%d:%d" % [slot, id])
	var o: Node = w.get_ref() if w != null else null
	if o == null:
		return
	if blocked and o.has_method("host_blocked"):   # a weapon-art object the owner's host removed: the same end on the copy (WeaponArts._host_remove)
		o.host_blocked()
	elif blocked and o.has_method("finish"):
		o.finish()
	elif o.has_method("host_remove"):
		o.host_remove()
	elif o.has_method("release"):
		o.release()

## The enemy-script soul objects build their look in their maker, not in `_ready`: what does not cross the net (frames, material, sprite) is rebuilt here.
func _rebuild_look(o: Node2D) -> void:
	if o is SpecterLantern or o is SpecterFire or o is MumRibbon:
		o.build_replay_look()
	elif o is EnemyCaveTrollTongue:
		o.build_soul_look()

## The hooks the owner's console filled with its own player / stage, pointed at the copy and this console's stage.
func _wire(r: AttackReplay, o: Node2D, copy: Player) -> void:
	CharacterSpells.wire_stage(o, r.net.objs.hit)
	if "terrain" in o:   # the weapon-art objects' tile probes
		o.terrain = r.net.objs.hit
	for n in OWNER_VARS:
		if n in o:
			o.set(n, copy)
	for n in POINT_HOOKS:
		if n in o:
			o.set(n, Callable(copy, "target_point"))
	for n in CHILD_HOOKS:
		if n in o:
			o.set(n, Callable(self, "_drop"))
	for n in AIM_HOOKS:
		if n in o:
			o.set(n, Callable(self, "_aim_list").bind(r, copy))
	if "feet_point" in o:
		o.feet_point = Callable(self, "_feet").bind(copy)
	if "owner_facing" in o:
		o.owner_facing = Callable(self, "_facing").bind(copy)
	if "owner_gone" in o:
		o.owner_gone = Callable(self, "_gone").bind(copy)
	if "guard_regions" in o:   # RP-4: the beam stops at the guard regions of every player but its owner (the local one included)
		o.guard_regions = Callable(self, "_guards").bind(r, copy)
	if o is EnemyYorickSkull:
		o.hit = r.net.objs.hit   # the walls / floor the skull bounces on (not listed in `stage.bones` here: the owner's slide / dive kick is the owner's console's)
	if o is BelmontShot:
		o.host_ref = weakref(self)   # has_host(): a flame / star it makes goes to `add_shot` (dropped), not to the stage as a damage-less copy
		o.add_shot = Callable(self, "_drop")

## The after-hit slot of the shot on a contact with the local player (the same slot an enemy contact runs).
func _touched(r: AttackReplay, o: Node2D) -> void:
	if not is_instance_valid(o):
		return
	var v := r.local_player()
	if o is BelmontShot:
		o._on_enemy(v)
	elif o.has_method("on_hit"):
		o.on_hit(v)

func _drop(c: Variant = null, _b: Variant = null) -> void:
	if c is Node and not (c as Node).is_inside_tree():
		(c as Node).queue_free()

func _feet(copy: Player) -> Variant:
	return copy.position if is_instance_valid(copy) else null

func _facing(copy: Player) -> int:
	return copy.facing if is_instance_valid(copy) else 1

func _gone(copy: Player) -> bool:
	return not is_instance_valid(copy) or copy.dead

func _guards(r: AttackReplay, copy: Player) -> Array:
	var out: Array = []
	for p in r.net.players:
		if p != copy and is_instance_valid(p) and not p.dead and p.guard_region().size != Vector2.ZERO:
			out.append(p.guard_region())
	return out

## Aim candidates of a replayed shot: every player but its owner, as enemy-like points (the local player included; no hit goes through them).
func _aim_list(r: AttackReplay, copy: Player) -> Array:
	var out := []
	for p in r.net.players:
		if p == copy or not is_instance_valid(p):
			continue
		var t: PvpTarget = _aim.get(p)
		if t == null or not is_instance_valid(t):
			t = PvpTarget.create(p, r.net.players.find(p), Callable())
			r.world().add_child(t)
			_aim[p] = t
		t.position = p.position
		out.append(t)
	return out
