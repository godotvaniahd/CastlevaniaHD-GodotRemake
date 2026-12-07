# Dual Crush Thousand Blades (union index 3, ctor 0x8254f5e0, vtable 0x821f0928; blade child 0x8252b0d8 -> 0x8252b158, vt 0x821ef2f8; docs/attacks/union/thousand-blades.md, roadmap M5/14).
# At the owner's BODY CENTRE (0x82448730 = target_point(), NOT feet): a one-shot parent spawner. Its Tick (0x8254f790) runs an interval clock (+0x174) and, every
# DAT_821d5368 = 0.04 s while the blades-left counter (+0x178, ctor = 0x32 = 50) > 0, spawns ONE knife via 0x8252b0d8 and decrements. The exe resets the timer to 0 after each
# spawn, so at ~60 fps the 0.04 s interval crosses every 3 frames (0.05 s) -- 50 knives over ~2.5 s in game (the nominal 50 x 0.04 = 2.0 s is only the interval sum). The
# parent ends when the counter hits 0 (safety cap DAT_821c3000 = 60 s). Each knife spawns at the body centre + (sign * (16 + rand[-8,8]), rand[-18,-5]) (DAT_821bdd38=16,
# DAT_821c0320/0328=[-8,8], DAT_821dfa64/821d8f54=[-18,-5]); sign = -1 if side (+0x17c) else +1. The parent copies its power (+0x110) / re-hit (+0x114) / flags (+0xb0) /
# partner (+0xa8) and the shared hit key +0x9f = 0x20 onto every knife, so all 50 knives share ONE re-hit list on this object (re-hit o18/59.94 = 0.017 s = 1 frame: a target
# inside the flurry is hit almost every frame). Rule 9: NOT breakable (flags 0x80020004 carry no bit 3 / 8; the knives register a hit box, no hurt box).
#
# Blade child (0x8252b158, vt 0x821ef2f8): Load (slot2 0x8252b578) plays SE 0xb4 (knife) and seeds x-velocity +0x44 = sign * DAT_821c6d4c = +-600; Init (slot24 0x8252b6a8)
# sets the base forward drift +0x34 = +-2 px/f and dies if it spawns inside a wall (823C29C8); Tick (slot5 0x8252b7b0) is only the 60 s safety cap; Update (slot26 0x8252b7e8)
# is a +0x180 state machine (0 seek a target via a path object 0x82235320, 1 the grounded bounce, 2 die) and dies when its life +0x174 passes DAT_821c5144 = 0.6 s; it spins
# its sprite (angle +0x178 += sign * DAT_821df978 = 10*pi rad/s). On a wall hit slot27 (0x8252bc00) bounces it (+0x44=+-120, +0x48=-160) and plays SE 0x32 (clink).
#
# 2D approximation (roadmap M5/14): the exe knife SEEKS the nearest enemy along a path object (0x82235320, unread) and, on a wall, bounces to a falling clink (slot27, SE 0x32);
# here each knife flies straight in the throw direction at 600 px/s, spinning, for its 0.6 s life (no homing curve, no wall bounce). The blade hit box is a small rect
# (the exact sp OPD box 0xf via the base region 0x824844b8 is unread). The knife is drawn as a simple 2D spinning blade, not the exe's projected sprite.
class_name UnionThousandBlades extends UnionObject

const COUNT := 50                  # ctor +0x178 = 0x32
const INTERVAL := 0.04             # DAT_821d5368: one knife per this
const SAFETY := 60.0               # DAT_821c3000: parent +0x170 cap
const X_BASE := 16.0               # DAT_821bdd38: x offset magnitude
const X_RAND := 8.0                # DAT_821c0320 / 0328 = [-8, 8]
const Y_LO := -18.0                # DAT_821dfa64
const Y_HI := -5.0                 # DAT_821d8f54
const SE_KNIFE := 0xb4             # blade Load 0x8252b578
const BLADE_LIFE := 0.6            # DAT_821c5144: +0x174 death threshold
const BLADE_SPEED := 600.0         # DAT_821c6d4c: +0x44 x-velocity magnitude
const SPIN := 10.0 * PI            # DAT_821df978 = 31.4159 rad/s
const DRIFT := 120.0               # +0x34 = +-2 px/f (Init 0x8252b6a8) = 120 px/s; the base forward drift

var blades: Array = []
var spawned := 0                   # knives spawned so far (<= COUNT)
var interval_t := 0.0
var sign_x := 1.0                  # -1 if side (+0x17c = param != 0), else +1

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host passes the body centre 0x82448730, not the feet
		position = owner_player.target_point() if owner_player.has_method("target_point") else owner_player.position + Vector2(0.0, -20.0)
	sign_x = -1.0 if param != 0 else 1.0   # ctor +0x17c = (param != 0); spawn sign = (+0x17c) ? -1 : +1
	life_max = COUNT * INTERVAL + BLADE_LIFE + 0.5   # a cap; the real end is "all spawned and no knife left" (_life_step)

func _ready() -> void:
	super._ready()

## World hit shapes of this frame: the box of every live knife (base region 0x824844b8 = the children's boxes). Shared re-hit list, key 0x20.
func regions() -> Array:
	var out := []
	for b in blades:
		if is_instance_valid(b) and not b.dead:
			out.append(b.world_rect())
	return out

func _spawn_blade() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var b := UnionThousandBlades.Blade.new()
	b.owner_obj = self
	b.sign_x = sign_x
	b.position = Vector2(sign_x * (X_BASE + randf_range(-X_RAND, X_RAND)), randf_range(Y_LO, Y_HI))
	b.vel = Vector2(sign_x * BLADE_SPEED, 0.0)
	b.z_index = DrawOrder.EFFECT_ORTHO
	add_child(b)   # a child of this object so it frees with the owner (and co-ordinates stay local to the body centre)
	b.set_physics_process(false)   # stepped by this object
	blades.append(b)
	spawned += 1
	SePlayer.play(SE_KNIFE, position + b.position)   # blade Load SE 0xb4, per knife

func _life_step(dt: float) -> bool:
	if spawned < COUNT:   # the parent Tick 0x8254f790: one knife per 0.04 s until the counter is 0
		interval_t += dt
		if interval_t > INTERVAL:
			interval_t = 0.0   # the exe resets +0x174 to 0 after each spawn (leftover time discarded)
			_spawn_blade()
	for b in blades:
		if is_instance_valid(b):
			b.step(dt)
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

# ---- one thrown knife (0x8252b158, vt 0x821ef2f8): flies in the throw direction, spins, lives 0.6 s. 2D approximation (no homing / no wall bounce; roadmap M5/14).
class Blade extends Node2D:
	const HALF := Vector2(10.0, 5.0)   # 2D hit box half-size (the exe OPD box is unread; roadmap M5/14)
	const LEN := 13.0                  # drawn blade half-length
	const W := 3.0                     # drawn blade half-width
	const COL_BLADE := Color(0.85, 0.88, 0.95)
	const COL_EDGE := Color(1.0, 1.0, 1.0)

	var owner_obj: UnionThousandBlades = null
	var sign_x := 1.0
	var vel := Vector2.ZERO
	var life := 0.0
	var angle := 0.0
	var dead := false

	func _ready() -> void:
		z_index = DrawOrder.EFFECT_ORTHO

	func world_rect() -> Rect2:
		var c := (owner_obj.position if owner_obj != null and is_instance_valid(owner_obj) else Vector2.ZERO) + position
		return Rect2(c - HALF, HALF * 2.0)

	func step(dt: float) -> void:
		if dead:
			return
		if owner_obj == null or not is_instance_valid(owner_obj) or owner_obj._owner_gone():
			dead = true
			queue_free()
			return
		position += vel * dt
		angle += sign_x * UnionThousandBlades.SPIN * dt   # +0x178 spin, sign by direction
		life += dt
		if life >= UnionThousandBlades.BLADE_LIFE:   # +0x174 > DAT_821c5144 = 0.6 s -> +0x180 = 2 -> die
			dead = true
			queue_free()
			return
		queue_redraw()

	func _physics_process(delta: float) -> void:
		step(minf(delta, Player.DT_MAX))

	func _draw() -> void:
		if dead:
			return
		var a := clampf(1.0 - life / UnionThousandBlades.BLADE_LIFE, 0.0, 1.0)   # fade over the 0.6 s life (approximation)
		draw_set_transform(Vector2.ZERO, angle, Vector2.ONE)
		# a slim double-edged knife: tip, two shoulders, tail
		var poly := PackedVector2Array([Vector2(LEN, 0.0), Vector2(LEN * 0.2, -W), Vector2(-LEN, -W * 0.5), Vector2(-LEN, W * 0.5), Vector2(LEN * 0.2, W)])
		draw_colored_polygon(poly, Color(COL_BLADE, 0.9 * a))
		draw_line(Vector2(-LEN, 0.0), Vector2(LEN, 0.0), Color(COL_EDGE, 0.9 * a), 1.0)
