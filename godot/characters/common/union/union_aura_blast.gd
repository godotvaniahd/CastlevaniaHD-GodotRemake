# Dual Crush Aura Blast (union index 8, ctor 0x82509f30, vtable 0x821edf60; ray ctor 0x8250a8f0; docs/attacks/union/aura-blast.md, roadmap M5/14).
# At the owner's body centre (+12 px in x, -12 for the joiner): three p_com00 parts, SE 0x1ce, and 13 steps of rays 0.0583 s apart (25 rays, 11.25 deg apart).
# The object lives by its own clock (1.7 s and no ray left), not by the player's o1a lock. Same effect family as Dracula's ray fan (DraculaRayFan), whose ray
# (draw, end sprite, sparks, SE 0x1cf) the rays here extend with the exe's terrain march, surface angle and hit shapes.
# The rays carry the parent's hit key (+0x9f = 0x20, passed to every ray), so all 25 share one re-hit list per target: the base object's. Rule 9: not breakable
# (no hurt box; flags without bit 3).
class_name UnionAuraBlast extends UnionObject

const POINT_X := 12.0                 # 0x821f8a00
const STEP_S := 0.058333334           # 0x821dff60
const STEPS := 13
const FADE_END := 1.7                 # 0x821de35c
const PART_ANIMS := [0x25, 0x20, 0x12]   # Load 0x824bc020 (p_com00)
const TICK := 1.0 / 60.0
const PART2_SPEED := 0.7              # part 2 anim speed (vt+0xec(0.7) = 0x8225d170), not alpha
const PART_Z := 2                     # DrawOrder.layer_depth(3, 17998.0) = WEAPON + 1
const RAY_PART_DEPTH := 15065.536     # ray impact / spark parts (0x8250ab78)

var rays: Array = []
var steps_done := 0
var fx: CharlotteSpellObj = null      # holder of the three p_com00 parts
var parts: Array = []
var _rot := 0.0
var _acc := 0.0

## Angles of step n (radians, y-up): [a] and, while n < 12, [a, b] (0x8250a450).
static func step_angles(n: int) -> Array:
	var k := float(n) * PI / 16.0
	var out := [fposmod(5.0 * PI / 4.0 - k, TAU)]
	if n < STEPS - 1:
		out.append(fposmod(-PI / 4.0 + k, TAU))
	return out

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # the host's cast point 0x82448730
		position = _spawn_point()
	position.x += -POINT_X if param != 0 else POINT_X

func _ready() -> void:
	super._ready()
	fx = CharlotteSpellObj.new()
	fx.harmful = false
	fx.z_as_relative = false
	fx.z_index = PART_Z   # layer 3, depths 17998 / 17998 / 17999 (0x8250a1a8)
	add_child(fx)
	var add := OpdLoader.make_material(DraculaRayFan.COM, OpdLoader.BLEND_ADD)
	for i in 3:
		var p := fx.make_part(DraculaRayFan.COM, PART_ANIMS[i], i < 2)
		p.spr.material = add
		p.spr.scale = Vector2(2, 2)
		parts.append(p)
	SePlayer.play_cue(DraculaRayFan.SE_START, position)

func regions() -> Array:
	var out := []
	for r in rays:
		if is_instance_valid(r) and not r.dead:
			out.append_array(r.shapes())
	return out

func _spawn_step(n: int) -> void:
	var parent := get_parent()
	if parent == null:
		return
	for a in step_angles(n):
		var r := UnionAuraBlast.Ray.new()
		r.boss = owner_player
		r.stage_hit = _owner_hit()
		r.angle = a
		r.position = position
		r.harmful = false
		r.z_index = DrawOrder.layer_depth(3, 15000.0)   # beam quads: layer 3, depth 15000 (0x8250ba58)
		parent.add_child(r)
		r.set_physics_process(false)   # stepped by this object
		rays.append(r)

func _life_step(dt: float) -> bool:
	for i in 3:
		fx.tick_part(parts[i], dt * (PART2_SPEED if i == 2 else 1.0))
	var burst: Dictionary = parts[2]
	var total := 0.0
	for st in burst.steps:
		total += float(st.dur)
	if total > 0.0 and burst.t >= total:
		burst.spr.visible = false
	_acc += dt
	while _acc >= TICK:   # parts 0 / 1 turn pi/16 per update, opposite ways (0x82900778)
		_acc -= TICK
		_rot = wrapf(_rot + PI / 16.0, -PI, PI)
	parts[0].spr.rotation = -_rot   # 0x8250a690: part 0 angle +, part 1 -: counter-clockwise
	parts[1].spr.rotation = _rot
	for r in rays:
		if not is_instance_valid(r):
			continue
		r.step(dt)
		if r.dead:
			r.queue_free()
	rays = rays.filter(func(r): return is_instance_valid(r) and not r.dead)
	if steps_done < STEPS:
		if life >= float(steps_done) * STEP_S:   # one step per update at most (0x8250a450)
			_spawn_step(steps_done)
			steps_done += 1
		return false
	var a := clampf(FADE_END - life, 0.0, 1.0)
	for i in 3:
		parts[i].spr.modulate.a = a
	return life >= FADE_END and rays.is_empty()

func _clear() -> void:
	for r in rays:
		if is_instance_valid(r):
			r.queue_free()
	rays.clear()

func finish() -> void:
	_clear()
	super.finish()

func _exit_tree() -> void:
	_clear()

func _draw() -> void:
	pass   # the parts and rays draw themselves

# ---- one ray 0x8250a8f0
class Ray extends DraculaRayFan.FanRay:
	func _ready() -> void:
		super._ready()
		var z := DrawOrder.layer_depth(3, UnionAuraBlast.RAY_PART_DEPTH)   # impact and spark parts sit in front of the beam (0x8250ab78)
		impact.spr.z_index = z
		for s in sparks:
			s.part.spr.z_index = z
