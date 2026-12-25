# Dual Crush Thousand Blades (union index 3, ctor 0x8254f5e0, vtable 0x821f0928; blade child 0x8252b0d8 -> 0x8252b158, vt 0x821ef2f8; docs/attacks/union/thousand-blades.md, roadmap M5/14).
# At the owner's BODY CENTRE (0x82448730 = target_point(), NOT feet): a one-shot parent spawner. Its Tick (0x8254f790) runs an interval clock (+0x174) and, every
# DAT_821d5368 = 0.04 s while the blades-left counter (+0x178, ctor = 0x32 = 50) > 0, spawns ONE knife via 0x8252b0d8 and decrements. The exe resets the timer to 0 after each
# spawn, so at ~60 fps the 0.04 s interval crosses every 3 frames (0.05 s) -- 50 knives over ~2.5 s in game (the nominal 50 x 0.04 = 2.0 s is only the interval sum). The
# parent ends when the counter hits 0 (safety cap DAT_821c3000 = 60 s). Each knife spawns at the body centre + (sign * (16 + rand[-8,8]), rand[-18,-5]) (DAT_821bdd38=16,
# DAT_821c0320/0328=[-8,8], DAT_821dfa64/821d8f54=[-18,-5]); sign = -1 if side (+0x17c) else +1. The parent copies its power (+0x110) / re-hit (+0x114) / flags (+0xb0) /
# partner (+0xa8) and the shared hit key +0x9f = 0x20 onto every knife, so all 50 knives share ONE re-hit list on this object (re-hit o18/59.94 = 0.017 s = 1 frame: a target
# inside the flurry is hit almost every frame). Rule 9: NOT breakable (flags 0x80200082 carry no bit 3 / 8; the knives register a hit box, no hurt box).
#
# The blade child is the Knife subweapon itself (`0x8252b0d8`, vtable 0x821ef2f8, category 1 row 0, level byte 0, index -1 = no spawn offset; read again 2026-12-25), so
# BelmontKnife: p_uy00 frame 15, SE 0xb4, 600 px/s straight, no life limit but 60 s; the first enemy, candle or breakable shot it touches ends it, a wall bounces it off
# (SE 0x32, fading over 0.6 s). The older reading (a spinning blade that homes in and lives 0.6 s) took the knife's line trail (0x82235320) for a homing path and the bounce
# state's 0.6 s fade and spin for the flight. The parent only overwrites power / re-hit / flags / partner. A hit by a Belmont's knife counts for the Knife's use counter
# (0x82534b38, category 1 row 0).
class_name UnionThousandBlades extends UnionObject

const COUNT := 50                  # ctor +0x178 = 0x32
const INTERVAL := 0.04             # DAT_821d5368: one knife per this
const SAFETY := 60.0               # DAT_821c3000: parent +0x170 cap
const X_BASE := 16.0               # DAT_821bdd38: x offset magnitude
const X_RAND := 8.0                # DAT_821c0320 / 0328 = [-8, 8]
const Y_LO := -18.0                # DAT_821dfa64
const Y_HI := -5.0                 # DAT_821d8f54
const SE_KNIFE := 0xb4             # knife Load 0x8252b578

var blades: Array = []
var spawned := 0                   # knives spawned so far (<= COUNT)
var interval_t := 0.0
var sign_x := 1.0                  # -1 if side (+0x17c = param != 0), else +1

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = _spawn_point()
	sign_x = -1.0 if param != 0 else 1.0   # ctor +0x17c = (param != 0); spawn sign = (+0x17c) ? -1 : +1
	life_max = SAFETY + BelmontKnife.LIFE   # a cap; the real end is "all spawned and no knife left" (_life_step)

func _ready() -> void:
	super._ready()

## The knives hit one by one (_knife_hits), not as one region.
func regions() -> Array:
	return []

func _spawn_blade() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var k := BelmontKnife.new()
	k.setup_knife(-1 if sign_x < 0.0 else 1, power, position + Vector2(sign_x * (X_BASE + randf_range(-X_RAND, X_RAND)), randf_range(Y_LO, Y_HI)))
	k.set_meta("hit_flags", flags)
	k.set_meta("knock_speed", knock)
	k.set_meta(NetVisuals.LOCAL, true)   # every console runs the union itself
	var hit := _owner_hit()
	if hit != null:
		CharacterSpells.wire_stage(k, hit)
	parent.add_child(k)
	k.set_physics_process(false)   # stepped by this object
	if k.trail != null:
		k.trail.set_meta(NetVisuals.LOCAL, true)   # its line trail is a node of its own beside it
	blades.append(k)
	spawned += 1

## One knife against every target. The shared re-hit list (key 0x20) lets one knife per frame hit a target; the knife that lands ends (vt+0x94), one that meets a guard
## region bounces (vt+0x90). Another player's copy (no walker) only looks whether the knife touches an enemy.
func _knife_hits(k: BelmontKnife, w: CharacterAttack, near: Array) -> void:
	var rects := k.hit_rects()
	if rects.is_empty() or not rects.any(func(r): return not (r is Rect2) or may_hit(r, near)):
		return
	var guard := false
	var free := {}
	for e in w._targets():
		if not is_instance_valid(e) or rehit_list.get(e, 0.0) > 0.0:
			continue
		var bi := w.first_hurt_in_scope(rects, e, rects[0].get_center())
		if bi >= 0:
			free[e] = bi
			guard = guard or CharacterSpells._is_guard(e, bi)
	if walker == null:
		if not free.is_empty():
			k._on_enemy(free.keys()[0])
		return
	var before := rehit_list.duplicate()
	done = {}   # each knife is its own object: candles and enemy shots take every one
	apply_hits(rects)
	var landed := not done.is_empty()
	for e in rehit_list:
		landed = landed or rehit_list[e] > before.get(e, 0.0)
	if not landed:
		return
	if guard:
		k._on_solid()
	else:
		k._on_enemy(null)
	if not free.is_empty() and owner_player is Player and (owner_player as Player).soul is BelmontSubweapons:
		((owner_player as Player).soul as BelmontSubweapons).add_points(BelmontSubweapons.KNIFE)

func _life_step(dt: float) -> bool:
	if spawned < COUNT:   # the parent Tick 0x8254f790: one knife per 0.04 s until the counter is 0
		interval_t += dt
		if interval_t > INTERVAL:
			interval_t = 0.0   # the exe resets +0x174 to 0 after each spawn (leftover time discarded)
			_spawn_blade()
	var w := walker if walker != null and is_instance_valid(walker) else ((owner_player as Player).attack if owner_player is Player else null)
	var near: Array = outlines_near(w, blades.filter(func(b): return is_instance_valid(b)).map(func(b): return Rect2(b.position - Vector2(16, 16), Vector2(32, 32))), 14.0) if w != null else []
	for b in blades:
		if is_instance_valid(b) and not b.dead:
			b.step(dt)
			if not b.dead and w != null:
				_knife_hits(b, w, near)
	blades = blades.filter(func(b): return is_instance_valid(b) and not b.dead)
	return spawned >= COUNT and blades.is_empty()   # end when all 50 thrown and the last knife is gone

func _clear() -> void:
	for b in blades:
		if is_instance_valid(b):
			b.queue_free()
	blades.clear()

func finish() -> void:
	_clear()
	super.finish()

func _exit_tree() -> void:
	_clear()

func _draw() -> void:
	pass   # the knives draw themselves
