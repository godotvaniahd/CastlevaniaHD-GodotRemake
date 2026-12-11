# Dual Crush Bloody Cross (union index 1, ctor 0x8250fa28, vtable 0x821ee340; PS3 class Shot_BloodyCross; docs/attacks/union/bloody-cross.md, roadmap M5/14).
# PS3 demo pass (CLAUDE.md rule 3): the EBOOT symbol table names this whole object `Shot_BloodyCross` (Make/Draw CenterLine, SideLine, Cross, Rubble, Aura;
# SetAttackCollision / RegistAttackCollision(D3DRECT); OnNoneShieldHitCallback(uint, Hit::HitResult*); non-virtual StartAbsorb/UpdateAbsorb/EndAbsorb, whose PS3 role is open --
# Xenon has no HP-absorb code, 0x8253de08 registers a 0-power quad). It is a SHOT, NOT a
# status-ailment move: the earlier doc's "two status ailments via 0x8253D6D0" was WRONG (re-read 2026-12-08). slot5 tick 0x82510548 walks the frame's hit list and,
# for each hit ENEMY, spawns a per-target drawn+hitbox sub-object via 0x8253D6D0 -- ONCE owned by the caster (field +0x5e = owner handle = ctor param_2) and ONCE owned
# by the partner (+0x5f = +0xa70, non-zero only in co-op). The "+0x5e/+0x5f ids" are game-object HANDLES, not ailment ids (base ctor 0x82534a18 resolves +0x5e via
# FUN_8245cd58 and reads its +0xa70 = the union partner). The sub-object (vtable 0x821efd00, ctor 0x8253d748, category 2, size 0x1d4) is placed at the enemy body
# centre (0x82448730), loads two OPDs and registers its own attack collision -> the crimson cross that erupts on each struck enemy. HoD has NO extra status here (FACTS 767).
#
# At the owner BODY CENTRE (0x82448730 = target_point(), NOT feet): a Grand Cross whose OWN 3-phase clock +0x5c (NOT the player o1a / 59.94 = 3.5 s lock) runs:
#   grow 0.5 s (DAT_82103838) -> hold 3.0 s (DAT_821be748) -> fade 0.2 s (partial zero at 0.1 s DAT_821037d8, end at 0.2 s DAT_82103d38). Total ~3.7 s. +0xbf phase word.
#   +0x16d is the host slot-0 release (0x82487e28 -> vt+0x5c 0x8249c260), not an enemy hit; normal lock end / hits do not set it. Own region 0x82515088 registers the cross attack rects (vt+0x74 RegistAttackCollision): phase 1 grows the arms, phase 2 is a
#   fixed set of ~6 boxes forming the cross. Particles 0x82510E78: up to 5/frame every 0.1 s in the hold, blood debris floor-probed around the point, x sign-alternating.
#   Init 0x825103f8 builds the cross vertex lists (10 sub-inits) and spawns a blood decal/pool child (vtable 0x821e5798, obj 0x8228E5C0) stored +0x2cc.
# power +0x110 d = o0e 130 (TU), formula as shared; re-hit o18/59.94 = 0.834 s; flags 0x80020022 (player | o0c=1 -> 0x20 | 0x20000); knock |o08| 300; shared hit key +0x9f = 0x20. No own SE (SE is the
#   DLL state 0x24 SE 0x186 + voice WAZA02, and the blood child). Rule 9: NOT breakable (flags carry no bit 3 / 8; registers hit boxes, no hurt box).
# 2D approximation (roadmap M5/14): the exe's 3D-projected cross sprite stack (center/side lines, rolls, auras, rubble) + the per-frame Grand Cross boxes + the per-enemy
#   sub-object (and its co-op double) collapse here to one upright crimson cross (vertical + horizontal bars = the hit region), blood debris, a ground blood pool, and a short
#   crimson cross burst on each newly struck enemy (visual; the sub-object's own hit geometry is approximated -- roadmap; Xenon has no HP-absorb code). Exact box offsets / arm lengths are the sp OPD, unread.
class_name UnionBloodyCross extends UnionObject

const GROW := 0.5                     # DAT_82103838: phase 1 -> 2 (clock +0x5c)
const HOLD := 3.0                     # DAT_821be748: phase 2 -> 3
const FADE := 0.2                     # DAT_82103d38: phase 3 end (DAT_821037d8 = 0.1 s partial fade)
const FADE_PART := 0.1                # DAT_821037d8
const PARTICLE_INT := 0.1             # DAT_821037d8: a blood-debris batch each, up to 5/frame
const PARTICLE_MAX := 5               # 0x82510768: the do/while cap of 5 spawns per frame
const TICK := 1.0 / 60.0
# ---- 2D approximation (roadmap M5/14): the exe cross extents are a 3D-projected sprite; the phase-2 fixed boxes span roughly x in [-165, +60], y up to -156 round the point.
const ARM_V_UP := 168.0               # vertical arm reach above the body centre (the long top of the cross)
const ARM_V_DOWN := 72.0              # vertical arm reach below
const ARM_H := 104.0                  # horizontal arm reach each side
const BAND := 22.0                    # arm half-thickness (hit band + draw)
const CROSSBAR_Y := -92.0             # the horizontal bar sits above the centre (an upright cross), relative to the point
const CRIMSON := Color(0.80, 0.06, 0.12)
const CRIMSON_DEEP := Color(0.45, 0.02, 0.06)
const BLOOD := Color(0.35, 0.0, 0.04)

var phase := 0                        # 0 grow, 1 hold, 2 fade, 3 done (collapses the exe +0xbf 1/2/3)
var t := 0.0                          # phase clock (+0x5c)
var grow := 0.0                       # 0..1 arm growth (phase 0), 1 in hold, shrinks in fade
var part_acc := PARTICLE_INT
var debris: Array = []                # [{pos, vel, life, max, seed}] blood debris (0x82510E78 approximation)
var bursts: Array = []                # per-enemy crimson cross bursts (the 0x8253D6D0 sub-object, visual approximation)
var _flip := false                    # +0x298 x sign alternation of the debris spawn
var _seed := 0

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = _spawn_point()
	life_max = GROW + HOLD + FADE      # own clock (~3.7 s), NOT o1a / 59.94
	_seed = randi()

func _ready() -> void:
	super._ready()
	material = DraculaFx.add_material()   # additive crimson glow

## Current arm growth 0..1: ramps up over the grow phase, full in the hold, shrinks back in the fade.
func _grow_factor() -> float:
	match phase:
		0: return clampf(t / GROW, 0.0, 1.0)
		1: return 1.0
		2: return clampf(1.0 - t / FADE, 0.0, 1.0)
	return 0.0

## World hit shapes: the Grand Cross = a vertical bar + a horizontal bar round the body centre (base 0x824844b8 walks them against the owner's targets with key 0x20).
## Active in grow + hold only; the fade registers no box (the exe zeroes the alpha and stops the arms).
func regions() -> Array:
	if phase >= 2 or grow <= 0.0:
		return []
	var vtop := -ARM_V_UP * grow
	var vbot := ARM_V_DOWN * grow
	var hx := ARM_H * grow
	return [
		Rect2(position + Vector2(-BAND, vtop), Vector2(2.0 * BAND, vbot - vtop)),                       # vertical bar
		Rect2(position + Vector2(-hx, CROSSBAR_Y - BAND), Vector2(2.0 * hx, 2.0 * BAND)),               # horizontal bar (crossbar)
	]

func _life_step(dt: float) -> bool:
	t += dt
	match phase:
		0:   # grow
			if t >= GROW:
				phase = 1
				t = 0.0
		1:   # hold: blood debris batches; +0x16d (host slot-0 release, not an enemy hit) forces the fade early
			part_acc += dt
			var n := 0
			while part_acc >= PARTICLE_INT and n < PARTICLE_MAX:
				part_acc -= PARTICLE_INT
				_spawn_debris()
				n += 1
			if t >= HOLD or _hit_flag():
				phase = 2
				t = 0.0
		2:   # fade
			if t >= FADE:
				phase = 3
	grow = _grow_factor()
	for d in debris:
		d.life += dt
		d.pos += d.vel * dt
		d.vel.y += 900.0 * dt   # gravity on the thrown blood
	debris = debris.filter(func(d): return d.life < d.max)
	for b in bursts:
		b.life += dt
	bursts = bursts.filter(func(b): return b.life < b.max)
	queue_redraw()
	return phase == 3

## The exe forces the fade on +0x16d, the host slot-0 release (0x82487e28 -> vt+0x5c 0x8249c260), not an enemy hit. Slot 0 is not polled per-frame (0x8244ce88), so normal lock end / hits never set it here.
func _hit_flag() -> bool:
	return false

func _spawn_debris() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + debris.size() * 2654435761
	_flip = not _flip
	var x := (1.0 if _flip else -1.0) * rng.randf_range(10.0, ARM_H)   # 0x298 sign alternation, x range round the point
	debris.append({
		"pos": Vector2(x, rng.randf_range(-ARM_V_UP * 0.4, 0.0)),
		"vel": Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(-220.0, -60.0)),
		"life": 0.0, "max": rng.randf_range(0.35, 0.7), "seed": rng.randi(),
	})

## slot5 tick 0x82510548: each newly struck enemy gets a per-target crimson cross sub-object (0x8253D6D0). Here a short visual burst at the enemy (co-op double / own hit unread).
func apply_hits(shapes: Array) -> bool:
	var before := rehit_list.keys()
	var touched := super.apply_hits(shapes)
	for e in rehit_list.keys():
		if not before.has(e) and is_instance_valid(e):
			bursts.append({"pos": (e.position - position), "life": 0.0, "max": 0.3, "seed": randi()})
	return touched

func _draw() -> void:
	if phase >= 3 or grow <= 0.0:
		return
	# alpha envelope: in over the grow, full in the hold, out over the fade (the exe per-channel ramps)
	var a := 1.0
	match phase:
		0: a = clampf(t / GROW, 0.0, 1.0)
		2: a = clampf(1.0 - t / FADE, 0.0, 1.0)
	_draw_pool(a)
	_draw_cross(a)
	_draw_debris()
	_draw_bursts()

func _draw_pool(a: float) -> void:   # the blood decal / pool child (0x8228E5C0 at +0x2cc): a dark pool under the cross on the ground
	var w := (ARM_H + 20.0) * grow
	draw_colored_polygon(
		PackedVector2Array([Vector2(-w, ARM_V_DOWN), Vector2(-w * 0.6, ARM_V_DOWN - 8.0), Vector2(w * 0.6, ARM_V_DOWN - 8.0), Vector2(w, ARM_V_DOWN)]),
		Color(BLOOD, 0.3 * a))

func _draw_cross(a: float) -> void:
	var vtop := -ARM_V_UP * grow
	var vbot := ARM_V_DOWN * grow
	var hx := ARM_H * grow
	# soft crimson halo, then the solid bars, then a bright core line (additive)
	for layer in [[BAND * 1.8, Color(CRIMSON_DEEP, 0.22 * a)], [BAND, Color(CRIMSON, 0.7 * a)], [BAND * 0.4, Color(1.0, 0.55, 0.6, 0.9 * a)]]:
		var hw: float = layer[0]
		var col: Color = layer[1]
		draw_rect(Rect2(-hw, vtop, 2.0 * hw, vbot - vtop), col)                         # vertical
		draw_rect(Rect2(-hx, CROSSBAR_Y - hw, 2.0 * hx, 2.0 * hw), col)                 # crossbar
	# the crossing glow
	var core := (10.0 + 18.0 * grow)
	draw_circle(Vector2(0.0, CROSSBAR_Y), core, Color(1.0, 0.6, 0.65, 0.5 * a))
	draw_circle(Vector2(0.0, CROSSBAR_Y), core * 0.5, Color(1, 1, 1, 0.7 * a))

func _draw_debris() -> void:
	for d in debris:
		var f := clampf(1.0 - d.life / d.max, 0.0, 1.0)
		draw_circle(d.pos, 2.0 + 2.0 * f, Color(CRIMSON, 0.85 * f))
		draw_circle(d.pos, 1.0, Color(1.0, 0.5, 0.55, 0.9 * f))

func _draw_bursts() -> void:   # the per-enemy crimson cross (0x8253D6D0 sub-object), a brief erupting + at the struck enemy
	for b in bursts:
		var f := clampf(1.0 - b.life / b.max, 0.0, 1.0)
		var r := 10.0 + 34.0 * (1.0 - f)   # expands outward
		var p: Vector2 = b.pos
		var col := Color(CRIMSON, 0.8 * f)
		draw_line(p + Vector2(-r, 0.0), p + Vector2(r, 0.0), col, 3.0 * f + 1.0)
		draw_line(p + Vector2(0.0, -r), p + Vector2(0.0, r), col, 3.0 * f + 1.0)
		draw_circle(p, 5.0 * f + 1.0, Color(1.0, 0.6, 0.65, f))
