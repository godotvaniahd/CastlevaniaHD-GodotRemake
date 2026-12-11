# Dual Crush Cocytus (union index 6, ctor 0x82518020, vtable 0x821ee620; ice-field child 0x82519DB8, vt 0x821ee780; docs/attacks/union/cocytus.md, roadmap M5/14).
# At the owner's BODY CENTRE (0x82448730 = target_point(), NOT feet), offset +-12 px in x by side (_UNK_821f8a00, the same point const as Aura Blast): a one-shot parent
# (slot5 0x82518290) spawns ONE ice-field child (0x82519DB8) that reads union row 6 through the skill base 0x82534a18, so the child carries the Cocytus power / flags / re-hit
# and the hit key +0x9f = 0x20. The child's state machine (0x8251a9a8, +0x180 = 0..6) plays the sp06 "frozen hell" OPD on the ground: rise (SE 0x1cb) -> field present (SE 0x1cc) ->
# per-frame hit2 boxes read into a box list (+0x1a4) that the base region 0x824844b8 gathers -> fade, waiting for its spawned ice shards to clear; every 0.2 s (DAT_82103d38) it
# spawns ice-crystal particles and secondary ice sub-objects plus a screen palette flash. Element o0c = 16 = ICE (weapon flag 0x200, same element as Frozen Shade / Ice Fang);
# HoD has NO freeze / stun status (FACTS: only poison / curse / stone), so the element only picks the ice hit SE and the enemy's ice resist -- nothing is actually frozen.
# flags 0x80000202, re-hit o18 / 59.94 = 0.2003 s, power d = o0e 40, knock |o08| 300. Own clock (not the player's o1a / 59.94 = 3.003 s state lock).
# 2D approximation (roadmap M5/14): the exe's 3D-projected ground sprite + per-frame hit2 boxes + the many spawned ice sub-objects collapse here to one expanding ground ice band
# (drawn only) with drawn crystals. Clock and hit window are the sp06 values (rise 1.2179 s, wait 0.2 s, field 3.0447 s; box = frame 7 hit2 only); the shards' own boxes stay unbuilt. Rule 9: not breakable (flags carry no bit 3 / 8; the child registers hit boxes, no hurt box).
class_name UnionCocytus extends UnionObject

const POINT_X := 12.0                 # _UNK_821f8a00: body-centre x offset by side (same const as Aura Blast)
const SE_RISE := 0x1cb                # state 0 cast (SE_WAZA_COCYTUS1)
const SE_FIELD := 0x1cc               # state 2 field present (SE_WAZA_COCYTUS2)
const TICK := 1.0 / 60.0
# ---- the sp06 clock (CONFIRMED, docs/attacks/union/cocytus.md: p_sp06.opd anim 0 = 7 x 3 + 52 = 73 ticks at 1/59.94 s; state machine 0x8251a9a8)
const CLIP_TICKS := 73.0
const TICK_S := 1.0 / 59.94           # DAT_821d4848
const SLOW := 0.4                     # state 3: vt+0xec(DAT_82900a54)
const RISE := CLIP_TICKS * TICK_S     # states 0..1: anim at 1.0x = 1.2179 s
const WAIT := 0.2                     # state 2 (DAT_82103d38)
const FIELD := CLIP_TICKS * TICK_S / SLOW   # state 4: the same clip at 0.4x = 3.0447 s
const BOX_DELAY := 21.0 * TICK_S / SLOW     # frames 0..6 (no hit2 box) at 0.4x = 0.876 s; frame 7 is live for the rest
const FIELD_START := RISE + WAIT
const FIELD_END := FIELD_START + FIELD
const BOX := Rect2(-29.0, -96.0, 56.0, 96.0)   # frame 7 hit2 (-29, -48, 56, 96) on the point lifted 48 px (state 0)
# ---- 2D approximation (roadmap M5/14)
const FADE := 0.4                     # INFERRED: state 5, the 150 ShotCocytusCrystal shards clear (their flight is unread in 2D)
const FIELD_HALF_W := 120.0           # INFERRED 2D: drawn field reach each side of the point
const FIELD_TOP := -10.0              # INFERRED 2D: drawn band top relative to the body-centre point
const FIELD_H := 46.0                 # INFERRED 2D: drawn band height (down to the ground)
const CRYSTALS := 11                  # INFERRED 2D: drawn ice shards across the field
const ICE_CORE := Color(0.72, 0.88, 1.0)
const ICE_EDGE := Color(0.45, 0.68, 0.95)

var t := 0.0                          # life clock mirror (= base `life`)
var field_on := false                 # SE_FIELD fired
var _seed := 0

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = _spawn_point()
	position.x += -POINT_X if param != 0 else POINT_X   # side offset +-12 (+0x5d direction)
	life_max = FIELD_END + FADE          # own sp06 clock, not o1a (o1a only locks the player)
	_seed = randi()

func _ready() -> void:
	super._ready()
	material = DraculaFx.add_material()   # additive crystals
	SePlayer.play(SE_RISE, position)

## World hit shapes: only sp06 frame 7's hit2 rect, live for the last 2.169 s of state 4 (base 0x824844b8 walks it against the owner's targets with key 0x20).
func regions() -> Array:
	if life < FIELD_START + BOX_DELAY or life >= FIELD_END:
		return []
	return [Rect2(position + BOX.position, BOX.size)]

func _life_step(dt: float) -> bool:
	t = life
	if not field_on and life >= FIELD_START:   # state 2 -> 3: anim restarts, SE 0x1cc
		field_on = true
		SePlayer.play(SE_FIELD, position)
	queue_redraw()
	return life >= life_max

func _draw() -> void:
	if life >= life_max:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var rise := clampf(life / RISE, 0.0, 1.0)
	var fade := 1.0 if life < FIELD_END else clampf(1.0 - (life - FIELD_END) / FADE, 0.0, 1.0)
	var hw := FIELD_HALF_W * rise if life < FIELD_END else FIELD_HALF_W * fade
	var base_y := FIELD_TOP + FIELD_H   # the ground line of the band
	# a cold mist along the ground
	draw_rect(Rect2(-hw, FIELD_TOP + 6.0, 2.0 * hw, FIELD_H - 6.0), Color(ICE_CORE, 0.12 * fade))
	# ice crystals/shards rising from the ground across the field width
	for i in CRYSTALS:
		var fx := (float(i) / float(CRYSTALS - 1)) * 2.0 - 1.0   # -1..1
		var x := fx * hw
		var grow := clampf((rise - absf(fx) * 0.5) * 1.5, 0.0, 1.0)   # outer shards appear later
		if grow <= 0.0:
			continue
		var h := (14.0 + rng.randf() * 18.0) * grow
		var w := 3.0 + rng.randf() * 3.0
		var tip := Vector2(x, base_y - h)
		var a := fade * (0.55 + 0.35 * grow)
		draw_colored_polygon(
			PackedVector2Array([Vector2(x - w, base_y), tip, Vector2(x + w, base_y)]),
			Color(ICE_EDGE, a))
		draw_line(Vector2(x, base_y), tip, Color(ICE_CORE, a), 1.0)
	# central cold burst at the cast point
	var core := (8.0 + 18.0 * rise) * fade
	if core > 0.0:
		draw_circle(Vector2(0.0, base_y - 6.0), core, Color(ICE_CORE, 0.22 * fade))
		draw_circle(Vector2(0.0, base_y - 6.0), core * 0.45, Color(1, 1, 1, 0.45 * fade))
