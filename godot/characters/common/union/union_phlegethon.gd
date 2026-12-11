# Dual Crush Phlegethon (union index 7, ctor 0x8252e370, vtable 0x821ef5c8; PS3 class Shot_Phlegethon + sub-object Shot_PhlegethonProminence; docs/attacks/union/phlegethon.md, roadmap M5/14).
# PS3 demo pass (CLAUDE.md rule 3): the EBOOT symbol table names the whole object Shot_Phlegethon (AddFlame/UpdateFlame/DrawFlame/GetNextFlameInfo/InitFlameAnim over a
# dc::list<_tagFlameInfo*, Allocator<...,11>>; SetAttackCollisionFromPoint / SetAttackCollisionFromTwoPoints / EntryFlameCollision; GetSlopeNormal / GetNormal / IsGround /
# GetAdjust / RotVector = flames laid along the floor slope; ShotProminence -> Shot_PhlegethonProminence, a rising flame pillar with its own SetAttackCollision + OnHitObject).
# The Xenon routines agree: ctor 0x8252e370 stores the body-centre point at +0x2c and dir (+1 / -1) at +0x174, builds two flame providers +0x62 (+dir) / +0x65 (-dir) ->
# the field spreads BOTH ways from the caster. Update 0x8252e750 is a 4-phase machine (phase word +0x1a4): phase 0 projects the 3D field; phase 1 lays flames into both lists
# every 0.02 s (DAT_821c2cb4) while each list < 30 (DAT_82900f64), -> phase 2 after the clock reaches (30+2)*0.02 = 0.64 s; phase 2 (slot5 spawner 0x8252e620, gated on phase==2)
# re-adds a flame every 0.15 s (DAT_821c448c) while the clock is in (0.6, 3.5 s) (DAT_82900f64*DAT_821c2cb4 .. DAT_821ca2ac), kills the flames at clock 5.0 s (DAT_821d8700);
# +0x16d (the host slot-0 release 0x82487e28 -> vt+0x5c 0x8249c260, not an enemy hit) forces the kill. Net active ~0.64 + 5.0 = 5.6 s; a hard safety cap 60 s on the +0x178 clock (DAT_821c3000). The field vastly outlives the 1.001 s player lock.
# Values (skill base 0x82534a18, category 9, index 7): power d = o0e 40 (TU), element o0c 8 -> FIRE 0x100 -> flags 0x80000102 (o08 200 >= 0, no 0x20000), re-hit o18/59.94 = 0.500 s,
# knock |o08| 200, shared hit key +0x9f = 0x20, cost o14 60. Own clock, NOT the player o1a/59.94 = 1.001 s state lock.
# 2D approximation (roadmap M5/14): the exe's 3D-projected flame field + the per-flame swept collision (SetAttackCollisionFromTwoPoints) + the rising prominence pillars collapse
# here to one ground flame band both sides of the point (the hit region) drawn as flame tongues with occasional rising prominences; the exact field geometry / slope-follow and the
# prominence's own hit are the OPD / 3D data, unread (approximated). SE: none -- the ctor pair 0x825c0558 / 0x825c07c8 is per-object ID registration + RNG seed init (not an SE handle), and no parent / prominence routine plays an SE.
# Rule 9: NOT breakable (flags 0x80000102 carry no bit 3 / 8; the object registers attack collisions only, no hurt box).
class_name UnionPhlegethon extends UnionObject

const TICK := 1.0 / 60.0
# ---- own clock (exe 0.64 + 5.0 s), tagged to the exe constants
const BUILD := 0.64                   # phase 0/1: (30 + 2) * DAT_821c2cb4 (0.02) -> the field fills
const HOLD := 3.5                     # phase 2 spawn window upper (DAT_821ca2ac): full field, flames re-fed every 0.15 s
const FADE := 1.5                     # 5.0 (DAT_821d8700 kill) - 3.5: flames stop spawning and burn out
const SPAWN_INT := 0.15               # DAT_821c448c: phase-2 re-spawn cadence
# ---- 2D approximation (roadmap M5/14): the exe field reach is a 3D-projected sprite; _UNK_821f8f10 = 100 px each side
const REACH := 100.0                  # the flame band's reach each side of the point
const FIELD_TOP := -12.0              # band top relative to the body-centre point
const FIELD_H := 44.0                 # band height (down to the ground line)
const TONGUES := 15                   # drawn flame tongues across the field width
const PROMINENCES := 5                # rising flame pillars (ShotProminence)
const FIRE_CORE := Color(1.0, 0.92, 0.45)
const FIRE_MID := Color(1.0, 0.55, 0.12)
const FIRE_DEEP := Color(0.75, 0.16, 0.05)

var dir := 1.0                        # +0x174: +1 (param 0) / -1 (param 1); the field is symmetric, dir leans the flames
var spawn_acc := 0.0                  # phase-2 re-spawn accumulator (visual flicker reseed)
var _seed := 0
var _flicker := 0

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = _spawn_point()
	dir = 1.0 if param == 0 else -1.0   # ctor +0x174 = DAT_82102fdc (+1) / DAT_821030c8 (-1)
	life_max = BUILD + HOLD + FADE      # own clock (~5.64 s), NOT o1a / 59.94
	_seed = randi()

func _ready() -> void:
	super._ready()
	material = DraculaFx.add_material()   # additive fire glow

## Current field half-reach: grows over the build, holds full, shrinks over the fade.
func _reach() -> float:
	if life < BUILD:
		return REACH * clampf(life / BUILD, 0.0, 1.0)
	if life < BUILD + HOLD:
		return REACH
	return REACH * clampf(1.0 - (life - BUILD - HOLD) / FADE, 0.0, 1.0)

## World hit shapes: one ground flame band spanning [-reach, +reach] round the body centre (base 0x824844b8 walks it against the owner's targets with key 0x20).
func regions() -> Array:
	var r := _reach()
	if r <= 0.0:
		return []
	return [Rect2(position + Vector2(-r, FIELD_TOP), Vector2(2.0 * r, FIELD_H))]

func _life_step(dt: float) -> bool:
	spawn_acc += dt
	if spawn_acc >= SPAWN_INT:   # the 0.15 s phase-2 re-feed: reseed the flame flicker
		spawn_acc -= SPAWN_INT
		_flicker += 1
	queue_redraw()
	return life >= life_max

func _draw() -> void:
	if life >= life_max:
		return
	var r := _reach()
	if r <= 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var env := clampf(life / BUILD, 0.0, 1.0)
	if life >= BUILD + HOLD:
		env = clampf(1.0 - (life - BUILD - HOLD) / FADE, 0.0, 1.0)
	var base_y := FIELD_TOP + FIELD_H   # the ground line of the band
	# a low heat haze along the ground
	draw_rect(Rect2(-r, FIELD_TOP + 8.0, 2.0 * r, FIELD_H - 8.0), Color(FIRE_DEEP, 0.14 * env))
	# flame tongues licking up from the ground across the whole field width
	for i in TONGUES:
		var fx := (float(i) / float(TONGUES - 1)) * 2.0 - 1.0   # -1..1
		var x := fx * r
		var grow := clampf((clampf(life / BUILD, 0.0, 1.0) - absf(fx) * 0.35) * 1.6, 0.0, 1.0)   # outer flames catch later
		if grow <= 0.0:
			continue
		var phase := (_flicker + i) * 1.37 + rng.randf() * TAU
		var h := (16.0 + rng.randf() * 20.0 + 6.0 * sin(phase)) * grow
		var lean := dir * (2.0 + rng.randf() * 4.0)   # flames lean toward the cast direction
		var tipx := x + lean
		var w := 3.5 + rng.randf() * 3.0
		var a := env * (0.55 + 0.35 * grow)
		draw_colored_polygon(
			PackedVector2Array([Vector2(x - w, base_y), Vector2(tipx, base_y - h), Vector2(x + w, base_y)]),
			Color(FIRE_MID, a))
		draw_colored_polygon(
			PackedVector2Array([Vector2(x - w * 0.5, base_y), Vector2(tipx, base_y - h * 0.65), Vector2(x + w * 0.5, base_y)]),
			Color(FIRE_CORE, a * 0.9))
	# rising prominence pillars (Shot_PhlegethonProminence): a few taller flame columns within the field
	for i in PROMINENCES:
		var px := (rng.randf() * 2.0 - 1.0) * r * 0.85
		var up := clampf(sin((_flicker * 0.7 + i * 2.1)) * 0.5 + 0.5, 0.0, 1.0)
		var ph := (30.0 + 24.0 * up) * env
		if ph <= 0.0:
			continue
		var pw := 5.0 + 3.0 * up
		draw_colored_polygon(
			PackedVector2Array([Vector2(px - pw, base_y), Vector2(px + dir * 4.0, base_y - ph), Vector2(px + pw, base_y)]),
			Color(FIRE_MID, env * 0.5))
		draw_circle(Vector2(px, base_y - ph * 0.5), pw * 0.8, Color(FIRE_CORE, env * 0.4))
	# central burst at the cast point
	var core := (10.0 + 20.0 * clampf(life / BUILD, 0.0, 1.0)) * env
	if core > 0.0:
		draw_circle(Vector2(0.0, base_y - 8.0), core, Color(FIRE_MID, 0.22 * env))
		draw_circle(Vector2(0.0, base_y - 8.0), core * 0.45, Color(FIRE_CORE, 0.5 * env))
