# Shared OPD frame-box lookup and box overlap tests (task 65; the only copy). Box roles: PLAYER_PHYSICS.md "Hitboxes",
# EnemyBase.hurt_boxes/contact_boxes (hurt_shapes / contact_shapes may hold HitQuad regions, exe 0x821e1948); overlap is the exe pair test 0x826005e8: INCLUSIVE
# (boxes that only share an edge hit, HC-E1), except that a rect with no area never hits (Rect2() = "no box"); or HitQuad.intersects.
class_name HitCheck

## Ordered player attacks for this physics frame. Retain the registered geometry
## so a later projectile can query it even after an earlier one has moved.
class PlayerAttacks extends RefCounted:
	var _frame: int = -1
	var _sources: Array[Node] = []
	var _regions: Array[Array] = []

	func register(source: Node, regions: Array) -> void:
		if regions.is_empty():
			return
		var frame: int = Engine.get_physics_frames()
		if frame != _frame:
			_frame = frame
			_sources.clear()
			_regions.clear()
		_sources.append(source)
		_regions.append(regions)

	## Does any player attack region registered in this or the last physics step meet the box? (An enemy's own Think may run before the players' step.)
	func touches(box: Rect2, hit: StageHit = null) -> bool:
		if Engine.get_physics_frames() - _frame > 1:
			return false
		for i: int in _sources.size():
			if not is_instance_valid(_sources[i]) or _sources[i].is_queued_for_deletion():
				continue
			for region: Variant in _regions[i]:
				if HitCheck.overlap(box, region) and (hit == null or hit.scope_sees_px(box.get_center(), region.get_center())):
					return true
		return false

	## The first contact wins, even if the caller later rejects the object.
	func first_overlap(source: Node, box: Rect2, hit: StageHit = null) -> Node:
		if _frame != Engine.get_physics_frames():
			return null
		for i: int in _sources.size():
			var other: Node = _sources[i]
			if not is_instance_valid(other) or other == source or other.is_queued_for_deletion():
				continue
			for region: Variant in _regions[i]:
				if HitCheck.overlap(box, region) and (hit == null or hit.scope_sees_px(box.get_center(), region.get_center())):
					return other
		return null

# OPD boxes [{x, y, w, h}, ...] of a step of a baked anim (opd_loader metas "steps"/"frames"); [] when the anim has no OPD steps.
static func frame_boxes(sf: SpriteFrames, anim: StringName, step: int) -> Array:
	if sf == null or not sf.has_meta("steps"):
		return []
	var steps: Dictionary = sf.get_meta("steps")
	if not steps.has(anim) or step < 0 or step >= steps[anim].size():
		return []
	return sf.get_meta("frames")[int(steps[anim][step])].boxes

# The hit rect list of a candle-list entry (candle: the static rect list of 0x82382268, several rects; break walls / switches / cells: the one hurt_rect()).
static func rects_of(c: Object) -> Array:
	return c.hurt_rects() if c.has_method("hurt_rects") else [c.hurt_rect()]

static func any_of(boxes: Array, rs: Array) -> bool:   # some box overlaps some rect of the list
	for r in rs:
		if any(boxes, r):
			return true
	return false

static func any(boxes: Array, r) -> bool:   # some box of the list overlaps r (Rect2 or HitQuad)
	return first(boxes, r) != null

static func overlap(a, b) -> bool:   # Rect2 / HitQuad / HitCircle pair, all five as the exe's 0x823c5528 (2,000 random pairs run, hit_pair_test)
	if a is HitCircle and b is HitCircle:
		# Native pair dispatcher 0x823c5528: do not substitute one circle's bounds.
		var radius: float = a.radius + b.radius
		return a.center.distance_squared_to(b.center) <= radius * radius
	if a is HitCircle:
		return a.intersects(b) if b is Rect2 else a.intersects_quad(b)
	if b is HitCircle:
		return b.intersects(a) if a is Rect2 else b.intersects_quad(a)
	if a is HitQuad:
		return a.intersects(b) if b is Rect2 else a.intersects_quad(b)
	if b is HitQuad:
		return b.intersects(a)
	if a.size.x <= 0.0 or a.size.y <= 0.0 or b.size.x <= 0.0 or b.size.y <= 0.0:
		return false   # HC-E1: a frame without boxes registers none; with borders included an empty rect at a shared point would start to hit
	return a.intersects(b, true)

# Index of the first enemy hurt box that `test` (Callable(Rect2) -> bool) accepts, -1 when none. Every damage source finds the box this way and
# passes it on with mark_part() before receive_hit(), so the part rules of multi-part enemies (Gergoth legs) apply to all of them.
static func first_hurt_by(hurt: Array, test: Callable) -> int:
	for i in hurt.size():
		if test.call(hurt[i]):
			return i
	return -1

static func first_hurt(rects: Array, hurt: Array) -> int:   # first hurt box any of the attack rects overlaps
	return first_hurt_by(hurt, func(hb) -> bool: return any(rects, hb))

# The feedback point of the coming hit (0x823c70a8 between the attack box and the hurt shape actually touched), read once by EnemyBase._hit_feedback
# so the spark / number sit on the struck part, not on hurt box 0 (Gergoth leg hit showed on the head). INF clears it.
static func mark_contact(e: Object, attacks: Array, index: int) -> void:   # index -1 clears
	var en := e as EnemyBase
	if en == null:
		return
	en.hit_at = Vector2.INF
	var hurt := en.hurt_shapes()
	if index < 0 or index >= hurt.size():
		return
	var a: Variant = first(attacks, hurt[index])
	if a != null:
		en.hit_at = contact_point(a, hurt[index])

# The same point for what is no enemy but shows the hit effect (HitSpark.on_object): it has `hit_at`, read once by its hit routine.
static func mark_object_contact(o: Object, attacks: Array) -> void:
	if not "hit_at" in o:
		return
	o.hit_at = Vector2.INF
	for r in o.shapes() if o.has_method("shapes") else rects_of(o):
		var a: Variant = first(attacks, r)
		if a != null:
			o.hit_at = contact_point(a, r)
			return

static func mark_part(e: Object, index: int) -> void:   # tells the enemy which box the coming hit landed on (EnemyGergoth.hit_part)
	if index >= 0 and "hit_part" in e:
		e.hit_part = index

# The attacker data the enemy hit handler 0x82246df0 stores per hit (+0x1b4 direction source, +0x1cc = the attack object's +0x18 knock speed): the attacker's box centre and knock speed, for
# enemies that read them (DLL_FcDracula hit_from / hit_knock: head fling octant and speed). `knock_vec` = the attacking region's own +0x20 vector (region call 0x823c4c40 last arg):
# weapon swings / body attacks (0x8244a450) pass the character DLL vt+0x3e0 output = (held x latched at the press, 0), else (+-facing, 0); shots pass their velocity +0x44; (0, 0) = none
# (then +0x1b4 = unit(victim centre - attacker centre)). Enemies with `hit_vec` receive it.
static func mark_attack(e: Object, from_center: Vector2, knock_speed: float, knock_vec := Vector2.ZERO, attacker: Node2D = null) -> void:
	if "hit_attacker" in e:
		e.hit_attacker = attacker   # the attacking player (the attacker's owner): hit hooks like 0x8231c6f8 / 0x8232a690 take it as the new target
	if "hit_knock" in e:
		e.hit_from = from_center
		e.hit_knock = knock_speed
	if "hit_vec" in e:
		e.hit_vec = knock_vec

## One player hit on an enemy with the Dragon Helm (t 0x29) and Berserker Mail (t 0x2b) of its attackers (0x8245f328): the player, a shot's owner, or both players of a
## Dual Crush object. The lists are only passed when somebody wears one, so a target without the two arguments still works.
static func strike(e: Object, power: float, flags: int, attackers: Array) -> float:
	TargetPass.strikes += 1
	var helm := []
	var mail := []
	for a in attackers:
		var stat: Variant = a.get("equip_stat") if is_instance_valid(a) else null
		if stat is Dictionary:
			if stat.get(0x29, 0) > 0:
				helm.append(float(stat[0x29]))
			if stat.get(0x2b, 0) > 0:
				mail.append(float(stat[0x2b]))
	return e.receive_hit(power, flags) if helm.is_empty() and mail.is_empty() else e.receive_hit(power, flags, helm, mail)

static func first(boxes: Array, r) -> Variant:   # first box overlapping r, or null
	for b in boxes:
		if overlap(b, r):
			return b
	return null

#823c7228 shape centre/radius and823c70a8 weighted feedback point.
static func shape_center_radius(shape) -> Vector3:
	if shape is HitCircle:
		return Vector3(shape.center.x, shape.center.y, shape.radius)
	var centre: Vector2
	var corner: Vector2
	if shape is Rect2:
		centre = shape.get_center()
		corner = shape.position
	else:
		# The exe means the crossing of the diagonals, but its numerator repeats the denominator (0x823c7374 / 0x823c737c multiply the same two registers), so
		# the "centre" is always the third corner and the size the whole diagonal. Run in the emulator 2026-12-28: kept as it is (hit_pair_test).
		var p: PackedVector2Array = shape.pts
		centre = p[2]
		corner = p[0]
	return Vector3(centre.x, centre.y, centre.distance_to(corner))

# 0x823c70a8: point on the line between shape centres, weighted by their radii.
# This is the original feedback point, not an intersection-rectangle midpoint.


static func contact_point(a, b) -> Vector2:
	var ca := shape_center_radius(a)
	var cb := shape_center_radius(b)
	return Vector2(ca.x, ca.y).lerp(Vector2(cb.x, cb.y), ca.z / (ca.z + cb.z))

# Enemy hit handler82246df0: normalize explicit region+20 vector when
# present; otherwise823c7010 normalizes defender-centre minus attack-centre.

## May this player be grabbed (iron maiden, Imp, Succubus, Creature, Astarte, Dracula's heart)? Not while untouchable or while any protection after a hit runs
## (0x82451df8; COMBAT.md "Protection after a hit"). Who else holds the player is each grab's own question.
static func grab_safe(p: Object) -> bool:
	var ail: Variant = p.get("ailments")
	if ail != null and ail.untouchable():
		return false
	var dmg: Variant = p.get("damage")
	return dmg == null or not "rehit_list" in dmg or (dmg.rehit_list as Dictionary).is_empty()

static func petrified(p: Object) -> bool:   # DLL vt+0x148(2)
	var ail: Variant = p.get("ailments")
	return ail != null and bool(ail.has[PlayerAilments.STONE])
