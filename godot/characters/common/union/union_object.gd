# One Dual Crush union object (object kind 0xb -> factory category 9 0x82488880 -> ctor by index; docs/COOP.md "Each player spawns their own union object",
# roadmap M5/14). Each player's console pushes its own (0x830ab720(index, 0xb, joiner ? 1 : 0, ...), local instance only), so a Dual Crush is two objects.
# CONFIRMED core, shared by all nine ctors through the skill base 0x82534a18: power +0x110 = 0x82533878 (UnionTable.power), re-hit +0x114 = o18 / 59.94 s
# (per target, per object: each object has its own re-hit list), flags +0xb0 = 0x82533088 (UnionTable.flags), knock |o08|, partner handle +0xa8 = the owner's
# +0xa70 at creation (the INT average). The target walk is the player's (CharacterAttack.hit_targets: enemies, candles, enemy shots).
# All nine union moves are now built as their own subclasses (M5/14 done 2026-12-08); this base is no longer reached through make() for any index. It is kept as the shared
# core (power / re-hit / flags / knock / target walk) every subclass extends, and its PLACEHOLDER region / draw below serve only the direct-construction base test (one box
# PLACEHOLDER_BOX round the spawn point, live for the move's o1a / 59.94 s, and a placeholder glow draw).
# Rule 9: union objects are NOT breakable by player attacks (the flags carry no bit 3 / 8 and the objects register no hurt box; confirmed for all nine in their topic docs).
# Megiddo (2) and Thor's Hammer (5) reuse DRA3's objects (UnionMegiddo / UnionThor); Aura Blast (8, 0x82509f30) is UnionAuraBlast;
# Holy Cross (0, 0x82523f48) is UnionHolyCross; Thunder Cross (4, 0x8254f9c0) is UnionThunderCross; Cocytus (6, 0x82518020) is UnionCocytus;
# Thousand Blades (3, 0x8254f5e0) is UnionThousandBlades; Bloody Cross (1, 0x8250fa28) is UnionBloodyCross; Phlegethon (7, 0x8252e370) is UnionPhlegethon (PS3 Shot_Phlegethon).
class_name UnionObject extends Node2D

const PLACEHOLDER_BOX := Rect2(-96.0, -112.0, 192.0, 128.0)   # INFERRED placeholder (ours): 192 x 128 px round the spawn point (feet), until the object's regions are read
const PLACEHOLDER_COLOUR := [Color(1.0, 0.95, 0.6), Color(0.9, 0.2, 0.25), Color(0.6, 0.3, 0.9), Color(0.85, 0.85, 1.0), Color(0.6, 0.8, 1.0),
	Color(0.7, 0.8, 1.0), Color(0.6, 0.9, 1.0), Color(1.0, 0.5, 0.15), Color(1.0, 1.0, 1.0)]   # by index, placeholder draw only

var owner_player: Node2D = null   # the pushing player (its console runs this object)
var push_point := Vector2.ZERO    # where it was pushed: some moves shift themselves when they start
var partner: Node2D = null        # +0xa8: the owner's +0xa70 at creation (null = none)
var index := 0
var param := 0                    # the push's param: 1 for the joiner (Thousand Blades: own id != 3); what it changes per move is unread (M5/14 "Left open")
var power := 0.0
var rehit_t := 0.0
var flags := 0
var knock := 0.0
var life := 0.0
var life_max := 0.0               # placeholder lifetime = the move's o1a / 59.94 s
var dead := false
var harmful := false              # never hurts a player (co-op)
var rehit_list := {}              # target -> seconds left (0x8224ae48 per object)
var done := {}                    # candles / shots this object already hit (once per object)
var walker: CharacterAttack = null   # the owner's target walk

## Factory 0x82488880 (category 9): the ctor by index.
static func make(i: int) -> UnionObject:
	match i:
		UnionTable.HOLY_CROSS:
			return UnionHolyCross.new()
		UnionTable.BLOODY_CROSS:
			return UnionBloodyCross.new()
		UnionTable.MEGIDDO:
			return UnionMegiddo.new()
		UnionTable.THOR:
			return UnionThor.new()
		UnionTable.AURA_BLAST:
			return UnionAuraBlast.new()
		UnionTable.THUNDER_CROSS:
			return UnionThunderCross.new()
		UnionTable.COCYTUS:
			return UnionCocytus.new()
		UnionTable.THOUSAND_BLADES:
			return UnionThousandBlades.new()
		UnionTable.PHLEGETHON:
			return UnionPhlegethon.new()
	return UnionObject.new()

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	owner_player = p_owner
	partner = p_partner if p_partner != null and is_instance_valid(p_partner) and not (p_partner is Player and (p_partner as Player).dead) else null
	index = p_index
	param = p_param
	var pi := UnionTable.int_of(partner) if partner != null else -1.0
	power = UnionTable.power(index, UnionTable.int_of(owner_player), pi, hard)
	rehit_t = UnionTable.rehit(index)
	flags = UnionTable.flags(index)
	knock = UnionTable.knock(index)
	life_max = UnionTable.duration(index)
	walker = (owner_player as Player).attack if owner_player is Player else null
	position = owner_player.position if owner_player != null else Vector2.ZERO
	name = "Union%d" % index

func _ready() -> void:
	z_index = DrawOrder.EFFECT_ORTHO

func _owner_gone() -> bool:
	return owner_player == null or not is_instance_valid(owner_player) or owner_player.get("removed") == true

## The owner's body centre (0x82448730), where the host pushes every move; an owner without target_point() (tests): 20 px above its feet.
func _spawn_point() -> Vector2:
	return owner_player.target_point() if owner_player.has_method("target_point") else owner_player.position + Vector2(0.0, -20.0)

## The owner's hit walk (null: no owner, or not a Player).
func _owner_hit() -> StageHit:
	return (owner_player as Player).hit if is_instance_valid(owner_player) and owner_player is Player else null

## World attack shapes of this frame (Rect2 / HitCircle / HitQuad). Placeholder for the unbuilt moves.
func regions() -> Array:
	return [Rect2(position + PLACEHOLDER_BOX.position, PLACEHOLDER_BOX.size)] if life < life_max else []

## The object's own lifetime (virtual): true when it is over.
func _life_step(_dt: float) -> bool:
	return life >= life_max

func _physics_process(delta: float) -> void:
	step(minf(delta, Player.DT_MAX))

func step(dt: float) -> void:
	if dead:
		return
	if _owner_gone():
		finish()
		return
	for e in rehit_list.keys():   # target Tick before the frame's hits
		if not is_instance_valid(e):
			rehit_list.erase(e)
			continue
		rehit_list[e] -= dt
		if rehit_list[e] <= 0.0:
			rehit_list.erase(e)
	life += dt
	if _life_step(dt):
		finish()
		return
	apply_hits(regions())
	queue_redraw()

## The shapes against every target through the owner's walk, with this object's power / flags / re-hit list and knock |o08|.
func apply_hits(shapes: Array) -> bool:
	if walker == null or not is_instance_valid(walker) or shapes.is_empty():
		return false
	var keep_knock := walker.knock_speed
	var keep_pvp := walker.skip_pvp
	walker.knock_speed = knock
	walker.skip_pvp = true   # co-op only (Survival has no Dual Crush)
	walker.hit_partner = partner
	var touched := walker.hit_targets(shapes, done, power, flags, rehit_list, rehit_t)
	walker.hit_partner = null
	walker.knock_speed = keep_knock
	walker.skip_pvp = keep_pvp
	return touched

const REACH := 200.0
## The outlines of everything `boxes` could touch in this frame (each grown by `margin`), for the moves made of many small shots: the full target walk (about 0.4 ms in a busy
## stage) then runs only for a shot inside one of them that it could hit now (`may_hit`). [outline, object] each.
static func outlines_near(w: CharacterAttack, boxes: Array, margin := 2.0) -> Array:
	var out: Array = []
	if boxes.is_empty():
		return out
	var area: Rect2 = boxes[0]
	for b: Rect2 in boxes:
		area = area.merge(b)
	area = area.grow(margin)
	var wide := area.grow(REACH)
	var all: Array = w._targets().duplicate()
	if w.stage != null:
		all.append_array(w.stage.candles)
		all.append_array(w.stage.bones)
	for e in all:
		if not is_instance_valid(e) or (e is Node2D and not wide.has_point(e.position)):
			continue
		var r := _outline(e)
		if r.size == Vector2.ZERO:
			continue
		r = r.grow(margin)
		if r.intersects(area, true):
			out.append([r, e])
	return out

## False while `box` is inside no outline, or only inside enemies that are still in this object's re-hit time.
func may_hit(box: Rect2, near: Array) -> bool:
	for n in near:
		if (n[0] as Rect2).intersects(box, true) and is_instance_valid(n[1]) and (rehit_list.get(n[1], 0.0) <= 0.0 or n[1].has_method("weapon_query_parts")):
			return true
	return false

static func _outline(e: Object) -> Rect2:
	if not e.has_method("weapon_query_parts"):   # Dullahan: armour outside its hurt boxes
		var known := false
		for m: String in ["hurt_shapes", "hurt_boxes", "hurt_rects", "shapes", "hit_rects", "hurt_rect", "rect"]:
			if not e.has_method(m):
				continue
			known = true
			var v: Variant = e.call(m)
			var r := Rect2()
			for q in (v if v is Array else [v]):
				var b: Rect2 = q if q is Rect2 else (q.bounds() if q is Object and q.has_method("bounds") else Rect2())
				if b.size != Vector2.ZERO:
					r = b if r.size == Vector2.ZERO else r.merge(b)
			if r.size != Vector2.ZERO:
				return r
		if known:   # nothing to hit now
			return Rect2()
	return Rect2(e.position - Vector2(REACH, REACH), Vector2(REACH, REACH) * 2.0) if e is Node2D else Rect2()

## Host release / finish (+0x16d = 1 via 0x824ce540 / vt+0x5c 0x8249c260): a no-op for most moves; UnionHolyCross blasts early.
func request_release() -> void:
	pass

func finish() -> void:
	if dead:
		return
	dead = true
	queue_free()

func _draw() -> void:   # placeholder draw (ours) until the object's draw is read
	if life >= life_max or life_max <= 0.0:
		return
	var f := clampf(minf(life / 0.2, (life_max - life) / 0.3), 0.0, 1.0)
	var c: Color = PLACEHOLDER_COLOUR[clampi(index, 0, 8)]
	draw_rect(PLACEHOLDER_BOX, Color(c, 0.18 * f))
	draw_rect(PLACEHOLDER_BOX, Color(c, 0.6 * f), false, 2.0)
