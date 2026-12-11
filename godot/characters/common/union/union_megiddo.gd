# Dual Crush Demonic Megiddo (union index 2, ctor 0x8251ddb8; docs/COOP.md "Dual Crush", enemies/DRA3.md "RE pass 4 / 5 / 8"). The player's object IS the
# dome DRA3 casts (DraculaMegiddo: rise 1 s, hold to 3.0 s, collapse 2 s, three circles of radius 0.75 R sin u while rising / holding, particles, dome draw),
# with the ctor defaults DRA3 overrides: radius +0x170 = 0x60 = 96 (DRA3 sets 0xc0 = 192), so the circles are 72 sin u. CONFIRMED from the ctor read.
# Power / re-hit / flags / partner INT: the union core (UnionObject; player owner: d = o0e, not DRA3's ATK). Region test = the dome's circles (HitCircle).
# The push passes the owner's BODY CENTRE (0x82448730 = target_point(), the host 0x8246fb18, like all unions); the dome's base y (+0x210) = spawn.y + 16 (no floor snap).
# CONFIRMED from Xenon 0x8251ddb8 / 0x8251ede0: the dome rises 16 px (+0x208 = DAT_821bdd38, DRA3 overrides 58) from spawn.y + 16 (_UNK_821f89f0), so at full rise its centre is back at spawn.y.
# INFERRED (M5/14 "Left open"): what the joiner's param 1 changes (nothing here).
# Rule 9: not breakable (no hurt box; flags without bit 3).
class_name UnionMegiddo extends UnionObject

const CTOR_RADIUS := 96.0   # 0x8251ddb8: +0x170 = 0x60
const CTOR_RISE := 16.0   # 0x8251ddb8: +0x208 = DAT_821bdd38
const CTOR_BASE_Y := 16.0   # _UNK_821f89f0

var dome: DraculaMegiddo = null

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet (like all unions)
		position = _spawn_point()

func _ready() -> void:
	super._ready()
	dome = DraculaMegiddo.new()
	dome.boss = owner_player   # frees itself when the owner is gone (DraculaMegiddo._physics_process)
	dome.radius = CTOR_RADIUS
	dome.rise_px = CTOR_RISE
	dome.atk = power
	dome.floor_pt = position + Vector2(0.0, CTOR_BASE_Y)
	var parent := get_parent()
	if parent != null:
		parent.add_child.call_deferred(dome)

func regions() -> Array:
	if dome == null or not is_instance_valid(dome) or dome.dead or not dome.harmful:
		return []
	var out := []
	for c in dome.circles():
		if float(c[1]) > 0.0:
			out.append(HitCircle.new(c[0], c[1]))
	return out

func _life_step(_dt: float) -> bool:   # the dome's own clock ends the object (3.0 s + 2 s collapse, no region in the collapse)
	return dome == null or not is_instance_valid(dome) or dome.dead

func finish() -> void:
	if dome != null and is_instance_valid(dome) and not dome.dead and _owner_gone():
		dome.queue_free()
	super.finish()

func _draw() -> void:
	pass   # the dome draws itself
