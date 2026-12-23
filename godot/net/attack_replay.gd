# Online attack replay, Survival (docs/SURVIVAL.md "Sonnet fix list: replication" RP-1..6, "RP build notes"). The exe replays every player's attack records on every console
# (real objects owned by the copy, 0x8244ca98 / 0x824626f0) and judges the damage on the VICTIM's console. Here:
# - the owner's attack code calls `record_*` / `record` (a recorded class sets OWNED on its own object: the attacker-side PvpTarget path is off for it, its VIS mirror and sound relay are off);
# - NetSession sends up to MAX_PER_TICK records per PLAYER tick in the reliable ordered ATK message [ATK, slot, [record, ...]], the host relays it when the roster is above 2;
# - the receiver calls `apply`: the registry `type -> Callable(copy, record)` spawns the same class on the copy. The object is the VISIBLE one on that console (the owner's VIS stream skips
#   OWNED objects, NetVisuals._walk), carries a ReplayVictim (tests only the LOCAL player, calls Pvp.victim_hit and sends PVP_REPORT, RP-2); bones / scythes are also listed in
#   `stage.bones` (local attacks break them, RP-3, sending nothing).
# Unregistered classes keep the VIS visual and the attacker-side PvpTarget path. Record = [id, type, kind, slot, args].
class_name AttackReplay extends RefCounted
const ReplayShots := preload("res://net/replay_shots.gd")
enum { SWING = 1, BONE, SCYTHE, CUT, CAST, BODY, SHOT, RELEASE, REGION, BITE }   # record types
enum Region { ROPE = 1, SHIELD, MAIL }                   # REGION kinds (replay_region.gd)
const SCOPE := "replay_scope"             # meta on a world that has its ReplayScope pair
const SCOPE_PRIO := 100                   # physics priority of the recorded / replayed objects (between the two ReplayScope nodes)
const Cast := ReplayKinds.Cast                           # CAST subtypes (the record's kind)
const Cut := ReplayKinds.Cut                             # CUT kinds: the owner's console ended the swing early
const MAX_PER_TICK := 32
const OWNED := "replayed"                 # meta on the owner's own object: this attack was recorded (attacker-side PvpTarget hits, VIS mirror and sound relay are off)
const COPY := "replay_copy"               # meta on a replayed object on the receiving console: PlayerDamage skips it (ReplayVictim judges it through Pvp.victim_hit)

var net: NetSession = null
var queue: Array = []                     # records not sent yet
var registry := {}                        # type -> Callable(copy: Player, rec: Array) -> void
var shots := ReplayShots.new()            # the shot walk (SHOT / RELEASE records)
var received := 0                         # records applied here (tests)
var max_batch := 0                        # the largest ATK batch received (tests)
var _next_id := 0
var _body_frame := -10                    # physics frame / animation of the last body-box record (record_body: one record per run of the animation)
var _body_anim := ""

func _init() -> void:
	registry[SWING] = _spawn_swing
	registry[BONE] = _spawn_bone
	registry[SCYTHE] = _spawn_scythe
	registry[CUT] = _cut
	registry[CAST] = _spawn_cast
	registry[BODY] = _spawn_body
	registry[SHOT] = _spawn_shot
	registry[RELEASE] = _release
	registry[REGION] = _spawn_region
	registry[BITE] = _bite

func setup(p_net: NetSession) -> void:
	net = p_net
	queue.clear()

# ---- owner side
## Queues one record of `player`'s attack. false = nothing recorded (offline, not Survival, a copy): the caller keeps its attacker-side path.
static func record(player: Player, type: int, kind: int, args: Array) -> bool:
	return record_id(player, type, kind, args) >= 0

## `record`, returning the record's id (-1 = nothing recorded).
static func record_id(player: Player, type: int, kind: int, args: Array) -> int:
	var r: AttackReplay = player.replay if player != null else null
	if r == null or r.net == null or player.use_script:
		return -1
	r.queue.append([r._next_id, type, kind, r.net.local_slot, args])
	r._next_id += 1
	return r._next_id - 1

## A player-owned shot / spell / soul / glyph / subweapon object (CharacterSpells._add_shot, before it enters the tree): see replay_shots.gd.
## `stepped`: an object its owner's driver steps (the guardian's familiars), so the copy is stepped too.
static func record_shot(player: Node, s: Node2D, key: int, rt: float, stepped := false) -> void:
	var p := player as Player
	if p != null and p.replay != null:
		p.replay.shots.record(p, s, key, rt, stepped)

## Send only a bite accepted in hover. A swing during emergence or recovery does nothing.
static func record_bite(player: Node, dragon: Node) -> void:
	if dragon.has_meta(ReplayShots.ID):
		record(player as Player, BITE, int(dragon.get_meta(ReplayShots.ID)), [])

## A held shot is let go at the cast end (CharacterSpells._end): the copies let theirs go.
static func record_release(player: Node, s: Node, blocked := false) -> void:
	var p := player as Player
	if p != null and p.replay != null:
		p.replay.shots.record_release(p, s, blocked)

## A weapon cast / art object of `atk` that goes through the shot walk (Alucard cast objects, the weapon-art objects: katana wave, Laevatain flames, ...): its `power` and hit flags come from
## the "snap" meta the caller set. Marks the object and its snapshot like `record_cast` when recorded.
static func record_object(atk: CharacterAttack, o: Node2D) -> void:
	var p := atk.player as Player
	var snap: Dictionary = o.get_meta("snap", {})
	if p == null or p.replay == null or not ("power" in o):
		return
	o.power = float(snap.get("power", atk.power()))
	o.set_meta("hit_flags", int(snap.get("flags", atk.flags)))
	p.replay.shots.record(p, o, int(snap.get("kind", atk.kind)), float(snap.get("rehit_time", atk.rehit_time)))
	if o.has_meta(OWNED):
		snap["replayed"] = true
		o.set_meta("snap", snap)

## Hit regions that follow the body (the held whip's rope links, the shield's bash box; replay_region.gd): `rects` are world boxes. Records every other frame; true while it is
## recording at all (the caller then skips its attacker-side PvP walk).
static func record_region(player: Player, tag: int, rects: Array, power: float, flags: int, rehit: float) -> bool:
	var r: AttackReplay = player.replay if player != null else null
	if r == null or r.net == null or player.use_script:
		return false
	if Engine.get_physics_frames() % 2 == 0:
		var rel := []
		for b in rects:
			if b is HitQuad:
				var points := PackedVector2Array()
				for pt in b.pts:
					points.append(pt - player.position)
				# Keep the rectangle field readable by receivers predating rotated mail.
				var bounds: Rect2 = b.bounds()
				record(player, REGION, tag, [tag, [Rect2(bounds.position - player.position, bounds.size)], power, flags, rehit, points])
				return true
			rel.append(Rect2((b as Rect2).position - player.position, (b as Rect2).size))
		record(player, REGION, tag, [tag, rel, power, flags, rehit])
	return true

## Marks the owner's object of a recorded attack and puts it in the effect scope (replay_scope.gd). An object that already sets its own physics priority stays out of the scope.
static func own(o: Node, player: Node) -> void:
	o.set_meta(OWNED, true)
	_scope(o, player.get_parent())

static func _scope(o: Node, world: Node) -> void:
	if o.process_physics_priority == 0:
		o.process_physics_priority = SCOPE_PRIO
		ReplayScope.ensure(world)

## The weapon swing (any item type; docs/SURVIVAL.md "Build status"): weapon folder, power, flags, re-hit, weapon offset, facing, air / crouch, item id, anim, pivot, speed, loop.
## A swing whose region is the body animation box (Yoko) is a BODY record. Marks the weapon sprite (the VIS stream skips it).
static func record_swing(a: CharacterAttack) -> bool:
	if not a.attacking or not a.replayable():
		return false
	if a.replayed:   # replaces a swing still running (a press that cut it): its replay ends first
		record_cut(a.player as Player, Cut.SWING)
	if a.replay_body():
		return record(a.player as Player, BODY, 1, [a.power(), a.flags, a.rehit_time, a.body_anim()])
	if a.sf == null or a.weapon_dir == "" or a.art_mode != 0:
		return false
	return _record_weapon(a, a.power(), a.flags, a.rehit_time, a.replay_offset(), 1.0, false)

## A weapon art's hit object (art_start mode 2): the weapon animation at the art's speed with the art's numbers.
static func record_art(a: CharacterAttack, snap: Dictionary, speed: float, loop: bool) -> bool:
	if a.sf == null or a.weapon_dir == "":
		return false
	return _record_weapon(a, float(snap.get("power", 0.0)), int(snap.get("flags", 0)), float(snap.get("rehit_time", 0.0)), a.replay_offset() + a._draw_off(), speed, loop)

static func _record_weapon(a: CharacterAttack, power: float, flags: int, rehit: float, off: Vector2, speed: float, loop: bool) -> bool:
	if not record(a.player as Player, SWING, a.kind, [a.weapon_dir, power, flags, rehit, off, a._facing(), a.air, a.crouch, a.weapon_id, String(a.anim), a.replay_pivot(), speed, loop]):
		return false
	a.spr.set_meta(OWNED, true)
	return true

## The owner's console ended an attack early (CharacterAttack._end / art_stop outside a normal run-out): the copies cut their replay.
static func record_cut(player: Player, what: int) -> void:
	record(player, CUT, what, [])

## A body-animation-box attack (dive kick, spin, martial art): one record per run of the body animation (called every frame of the attack, true while it is recorded).
## `kind` 2 = the copy's whole body rect instead of the animation box (Sonic Strike's second box), ending after `life` seconds (0 = with the animation).
static func record_body(player: Player, power: float, flags: int, rehit: float, kind := 0, life := 0.0) -> bool:
	var r: AttackReplay = player.replay if player != null else null
	if r == null or r.net == null or player.use_script or player.spr == null:
		return false
	var f := Engine.get_physics_frames()
	var anim := String(player.spr.animation)
	var fresh := f - r._body_frame > 1 or r._body_anim != anim
	r._body_frame = f
	r._body_anim = anim
	if fresh:
		record(player, BODY, kind, [power, flags, rehit, anim, life])
	return true

## A weapon cast object (slash, sickle, chakram, tomahawk, nunchaku, bullet) of `atk`'s player: `args` = the spawn extras of its subtype. Marks the owner's object and its weapon snapshot.
static func record_cast(atk: CharacterAttack, sub: int, o: Node2D, args: Array) -> void:
	var snap: Dictionary = o.get_meta("snap", {})
	var head := [float(snap.get("power", atk.power())), int(snap.get("flags", atk.flags)), float(snap.get("rehit_time", atk.rehit_time))]
	if record(atk.player as Player, CAST, sub, head + args):
		own(o, atk.player)
		snap["replayed"] = true   # CharacterAttack._apply_boxes: no attacker-side PvpTarget hit for this object
		o.set_meta("snap", snap)

## A bone (the Skeleton soul's, also the skeleton form's): tier, facing, power, re-hit, spin, launch point. Marks the owner's bone.
static func record_bone(player: Node, b: SomaSoulShot, rehit: float, key: int) -> void:
	if record(player as Player, BONE, key, [b.position, b.facing, b.type, b.power, rehit, absf(b.spin)]):
		own(b, player)

## A Death soul scythe (variant 1): start point, heading, spin side, power, direction, re-hit. Marks the owner's scythe.
static func record_scythe(player: Node, s: CharlotteDeathscythe, rehit: float) -> void:
	if record(player as Player, SCYTHE, 1, [s.position, s.heading, s.flipped, s.power, s.dir, rehit]):
		own(s, player)

## True when `n` or an ancestor is an object of a recorded attack (owner side) or a replayed copy: its sound cues are local only (Player.attack_cue), the other consoles play their own copy's.
static func in_replay(n: Node) -> bool:
	var a := n
	while a != null:
		if a.has_meta(OWNED) or a.has_meta(COPY):
			return true
		a = a.get_parent()
	return false

## Up to MAX_PER_TICK queued records (the rest wait for the next PLAYER tick).
func take() -> Array:
	var n := mini(queue.size(), MAX_PER_TICK)
	var out := queue.slice(0, n)
	queue = queue.slice(n)
	return out

# ---- receiver side
## A member left: its attacks end here. Its console sends no RELEASE, a held one would go on for good.
func drop(slot: int) -> void:
	if net == null or not is_instance_valid(net.objs) or not is_instance_valid(_world()):
		return
	for v: ReplayVictim in _world().find_children("*", "ReplayVictim", true, false):
		if v.attacker == slot:
			v.get_parent().queue_free()

func apply(slot: int, recs: Array) -> void:
	if net == null or net.objs == null or slot == net.local_slot or slot < 0 or slot >= net.players.size() or net.slot_gone(slot):
		return
	var copy: Player = net.players[slot]
	max_batch = maxi(max_batch, recs.size())
	AttackFx.mute(1)   # a copy's _ready effects are made by every console's own copy (not tagged for the VIS stream)
	for rec in recs:
		if not (rec is Array and NetSession.packet_ok(rec, 5, [0, 1, 2, 3]) and rec[4] is Array):
			continue   # a malformed record (modified client) is dropped, the rest of the batch still applies
		var f: Callable = registry.get(int(rec[1]), Callable())
		if f.is_valid():
			f.call(copy, rec)
			received += 1
	AttackFx.mute(-1)

func local_player() -> Player:
	if net == null or net.local_slot < 0 or net.local_slot >= net.players.size():
		return null
	return net.players[net.local_slot]

func _world() -> Node2D:
	return net.objs.get_parent() as Node2D

# The spawn helpers the shot walk (replay_shots.gd) shares.
func world() -> Node2D:
	return _world()

func adopt_copy(o: Node) -> void:
	_mark_copy(o)

func add_victim(o: Node, rec: Array, regions: Callable, power: float, flags: int, rehit: float, on_touch := Callable()) -> void:
	_victim(o, rec, regions, power, flags, rehit, on_touch)

func _spawn_shot(copy: Player, rec: Array) -> void:
	shots.spawn(self, copy, rec)

func _bite(copy: Player, rec: Array) -> void:
	shots.bite(net.players.find(copy), int(rec[2]))

func _release(_copy: Player, rec: Array) -> void:
	var a: Array = rec[4]
	shots.release(int(rec[3]), int(a[0]), a.size() > 1 and bool(a[1]))

func _spawn_region(copy: Player, rec: Array) -> void:
	var a: Array = rec[4]
	for c in copy.get_children():   # the same tag: the newest set replaces the old one
		if c is ReplayRegion and c.tag == int(a[0]) and not c.is_queued_for_deletion():
			c.update(a)
			return
	var g := ReplayRegion.new()
	g.copy = copy
	g.tag = int(a[0])
	_mark_copy(g)
	_victim(g, rec, Callable(g, "boxes"), float(a[2]), int(a[3]), float(a[4]))
	for c in g.get_children():
		if c is ReplayVictim:
			g.victim = c
	g.update(a)
	copy.add_child(g)

## Marks a replayed bone / scythe (never re-collected by this console's VIS stream, skipped by PlayerDamage), adds it to the world, lists it in `stage.bones` and gives it its victim walk.
func _adopt(o: Node2D, rec: Array, regions: Callable, power: float, flags: int, rehit: float) -> void:
	_mark_copy(o)
	_victim(o, rec, regions, power, flags, rehit)
	net.objs.bones = net.objs.bones.filter(func(b): return is_instance_valid(b))
	net.objs.bones.append(o)
	o.tree_exiting.connect(_forget.bind(o))

func _mark_copy(o: Node) -> void:
	o.set_meta(NetVisuals.REPLICA, true)
	o.set_meta(COPY, true)
	_scope(o, _world())

## The victim walk of a replayed object: a child that tests `regions` against the local player only (RP-2).
func _victim(o: Node, rec: Array, regions: Callable, power: float, flags: int, rehit: float, on_touch := Callable()) -> void:
	var v := ReplayVictim.new()
	v.replay = self
	v.attacker = int(rec[3])
	v.regions = regions
	v.on_touch = on_touch
	v.power = power
	v.flags = flags
	v.rehit = TargetRehit.clamp_time(rehit)
	o.add_child(v)

func _forget(o: Node) -> void:
	net.objs.bones.erase(o)

func _spawn_swing(copy: Player, rec: Array) -> void:
	var a: Array = rec[4]
	var s := ReplaySwing.new()
	s.setup_swing(copy, a)
	_mark_copy(s)
	_victim(s, rec, Callable(s, "boxes"), float(a[1]), int(a[2]), float(a[3]))
	copy.add_child(s)

func _spawn_body(copy: Player, rec: Array) -> void:
	var a: Array = rec[4]
	var b := ReplayBody.new()
	b.copy = copy
	b.anim = StringName(a[3])
	b.swing = int(rec[2]) == 1
	b.whole_body = int(rec[2]) == 2
	b.life = float(a[4]) if a.size() > 4 else 0.0
	for c in copy.get_children():   # the owner records again after a frame without a box: the same run replaces its running replay
		if c is ReplayBody and c.anim == b.anim and not c.is_queued_for_deletion():
			c.queue_free()
	_mark_copy(b)
	_victim(b, rec, Callable(b, "rects"), float(a[0]), int(a[1]), float(a[2]))
	copy.add_child(b)

## CUT: the owner's console ended its swing early; the copy's swing replays (weapon sprite swing, body-box swing) end.
func _cut(copy: Player, rec: Array) -> void:
	if int(rec[2]) != Cut.SWING:
		return
	for c in copy.get_children():
		if c is ReplaySwing or (c is ReplayBody and c.swing):
			c.queue_free()

func _spawn_bone(_copy: Player, rec: Array) -> void:
	var a: Array = rec[4]
	var b := SomaSoulShot.new()
	b.type = int(a[2])
	b.facing = int(a[1])
	b.vel = SomaSoulShot.launch_vel(b.facing, b.type)
	b.power = float(a[3])
	b.atk = b.power
	b.spin = float(a[5])
	b.set_bone_contact(true)
	b.position = a[0]
	var h := net.objs.hit
	if h != null:
		b.is_solid = h.point
		b.room_of = h.room_px
		b.overlay_at = h.overlay_point
		b.pre_hit = h
	_adopt(b, rec, Callable(b, "hit_rects"), b.power, b.flags, float(a[4]))
	_world().add_child(b)

func _spawn_scythe(copy: Player, rec: Array) -> void:
	var a: Array = rec[4]
	var s := ReplayScythe.new()
	s.variant = 1
	s.dir = int(a[4])
	s.power = float(a[3])
	s.owner_node = copy
	s.heading = a[1]
	s.flipped = bool(a[2])
	s.position = a[0]
	s.set_meta("hit_flags", SomaSoulDeath.FLAGS)
	s.set_meta("knock_speed", SomaSoulDeath.KNOCK)
	var tgt := _nearest_other(copy, s.position)
	if tgt != null:
		s.target_pt = _target_point.bind(tgt)
	_adopt(s, rec, Callable(s, "hit_rects"), s.power, SomaSoulDeath.FLAGS, float(a[5]))
	_world().add_child(s)

## CAST: args = [power, flags, re-hit, extras...] (record_cast). The object is the same weapon class at the owner's spawn point, drawn by itself; it is not breakable by other players
## (rule 9: weapon objects carry no flag-8 region), so it is not listed in `stage.bones`. A contact ends the sickle / chakram / tomahawk / bullet as on the owner's console.
func _spawn_cast(copy: Player, rec: Array) -> void:
	var a: Array = rec[4]
	var o: Node2D = null
	var touch := Callable()
	var hit_pt: Variant = net.objs.hit.point if net.objs.hit != null else null
	match int(rec[2]):
		Cast.SLASH:
			var s := WeaponSlash.new()
			s.setup(int(a[3]), int(a[4]), 0.0)
			s.position = a[5]
			o = s
		Cast.THROWN:
			var t := WeaponThrown.new()
			t.setup(int(a[3]), int(a[4]))
			t.position = a[5]
			if hit_pt != null:
				t.is_solid = hit_pt
			touch = t.stop.bind(false)
			SePlayer.play(WeaponThrown.CAST_SE, t.position)
			o = t
		Cast.TOMAHAWK:
			var h := WeaponTomahawk.new()
			h.setup(int(a[3]))
			h.position = a[4]
			h.terrain = net.objs.hit
			touch = h.struck
			o = h
		Cast.NUNCHAKU:
			var n := WeaponNunchaku.new()
			n.setup(int(a[3]), copy)
			o = n
		Cast.GUN_SHOT:
			var g := WeaponGunShot.new()
			g.setup(int(a[3]), a[4], bool(a[5]))
			if hit_pt != null:
				g.is_solid = hit_pt
			touch = g.struck
			SePlayer.play(WeaponGunShot.SE_SHOT, g.position)
			o = g
		Cast.ROCKET:   # the copy flies and ends on a tile or the local player; its explosion is the owner's BURST records
			var k := WeaponRocket.new()
			k.silent = true
			k.setup(int(a[3]), a[4], bool(a[5]))
			if hit_pt != null:
				k.is_solid = hit_pt
			touch = k.struck
			o = k
		Cast.BURST:
			var u := WeaponRocketBurst.new()
			u.setup(int(a[3]), a[4], float(a[5]))
			o = u
		Cast.NEBULA:
			var nb := WeaponNebula.new()
			nb.setup_copy(copy, int(a[3]), bool(a[4]), float(a[5]))
			o = nb
	if o == null:
		return
	_mark_copy(o)
	_victim(o, rec, Callable(o, "hit_rects"), float(a[0]), int(a[1]), float(a[2]), touch)
	_world().add_child(o)

## Survival target of a replayed scythe: the nearest player other than its owner (from the throw point, as the owner's does).
func _nearest_other(copy: Player, from: Vector2) -> Player:
	var best: Player = null
	var bd := 100000.0   # 0x824f19d0 start distance (SomaSoulDeath._nearest)
	for p in net.players:
		if p == copy or not is_instance_valid(p):
			continue
		var d := from.distance_to(p.target_point())
		if d < bd:
			bd = d
			best = p
	return best

func _target_point(p: Player) -> Variant:
	if not is_instance_valid(p) or p.dead:
		return null
	return p.target_point()
