# Dual Crush Thor's Hammer (union index 5, ctor 0x8254b470; docs/COOP.md "Dual Crush", enemies/DRA3.md "Thor's Hammer" + "RE pass 5 / 6 / 8"). The player's
# object IS the one DRA3 casts (DraculaThor): at the point + (0, -16), the hammer object 0x82568508 on the first update, after the delay four lightning bolts
# (bolt 0 fixed, bolts 1..3 circling), bolts ended at 3.0 s, the object at 4.0 s; with the ctor default delay +0x188 = 1.0 s (DRA3 sets 1.5). CONFIRMED.
# Power: the bolts use the union core (UnionObject: d = o0e with the INT term); the hammer object takes the union's p' x 1.2 (int) with its own re-hit 0.0667 s
# (weapon skill row 10 o26 = 4 f) and flags 0x80000002 | 0x400 (category 4 row 10 for a player owner: element bit 5), each object its own re-hit list.
# The push passes the owner's BODY CENTRE (0x82448730 = target_point(), the host 0x8246fb18, like all unions); the hammer sits at that point + (0, -16).
# The hammer's knock = weaponskillset id 124 (category 4 row 10, Mjollnir) o08 = 100 -> hammer +0x18 via 0x82533088 (CONFIRMED); the bolts keep union row 149's knock 300.
# INFERRED (M5/14 "Left open"): the joiner's param 1 = the ctor's kind 1 (mirrored, `+0x184` = -1, as DRA3's two calls use it).
# Rule 9: not breakable (the union has no region of its own, bolts and hammer carry no bit 3 and no hurt box).
class_name UnionThor extends UnionObject

const CTOR_DELAY := 1.0             # 0x8254b470: +0x188 = 1.0
const HAMMER_KNOCK := 100.0   # weaponskillset id 124 o08 -> hammer +0x18 (0x82533088)
const HAMMER_REHIT := DraculaThorHammer.REHIT
const HAMMER_FLAGS := UnionTable.PLAYER_OWNER | 0x400

var thor: DraculaThor = null
var hammer_rehit := {}
var hammer_done := {}

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet (like all unions)
		position = _spawn_point()

func _ready() -> void:
	super._ready()
	thor = DraculaThor.new()
	thor.boss = owner_player   # the object ends by its own clock, also when the owner is gone (no owner test in the exe)
	thor.kind = 1 if param == 1 else 0
	thor.sgn = -1.0 if thor.kind == 1 else 1.0
	thor.delay = CTOR_DELAY
	thor.atk = power
	thor.flags = flags
	thor.position = position + Vector2(0.0, -16.0)
	var hit := _owner_hit()
	if hit != null:
		thor.is_solid = func(p: Vector2) -> bool: return hit.solid(int(floor(p.x)), int(floor(p.y)))
	var parent := get_parent()
	if parent != null:
		parent.add_child.call_deferred(thor)

func regions() -> Array:   # the four bolts' bands (0x8254cb40)
	var out := []
	if thor == null or not is_instance_valid(thor):
		return out
	for b in thor.bolts:
		if is_instance_valid(b):
			out.append_array(b.hit_rects())
	return out

func hammer_power() -> float:   # the union overwrites the hammer's power with p' x 1.2 (DraculaThorHammer.set_union_power)
	return float(int(power * DraculaThorHammer.POWER_MULT))

func step(dt: float) -> void:
	for e in hammer_rehit.keys():
		if not is_instance_valid(e):
			hammer_rehit.erase(e)
			continue
		hammer_rehit[e] -= dt
		if hammer_rehit[e] <= 0.0:
			hammer_rehit.erase(e)
	super.step(dt)
	if dead or thor == null or not is_instance_valid(thor) or thor.hammer == null or not is_instance_valid(thor.hammer):
		return
	var hb: Array = thor.hammer.boxes
	if hb.is_empty() or walker == null or not is_instance_valid(walker):
		return
	var keep_knock := walker.knock_speed
	var keep_pvp := walker.skip_pvp
	walker.knock_speed = HAMMER_KNOCK
	walker.skip_pvp = true
	walker.hit_partner = partner
	walker.hit_targets(hb, hammer_done, hammer_power(), HAMMER_FLAGS, hammer_rehit, HAMMER_REHIT)
	walker.hit_partner = null
	walker.knock_speed = keep_knock
	walker.skip_pvp = keep_pvp

func _life_step(_dt: float) -> bool:   # DraculaThor ends itself at 4.0 s
	return thor == null or not is_instance_valid(thor) or thor.dead

func _draw() -> void:
	pass   # bolts / hammer draw themselves
