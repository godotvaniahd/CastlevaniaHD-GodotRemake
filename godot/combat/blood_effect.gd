# Blood of a hit (docs/COMBAT.md "Hit spark", CHARACTERS.md "Alucard spells" Dark Metamorphosis). CONFIRMED from default.xex (title update) unless tagged.
# Hit effect 0x82228d38 -> 0x82228938: the first element of the hit flags in table 0x821de560 is slash 0x20 or spear 0x80 (effect type 6) and the enemy's
# blood index (EnemyParam o4a, enemy hit handler 0x82246df0 passes record +0x4a) is >= 0 -> blood emitter 0x822287d8 (class 0x821e0850, 0x8c bytes) instead of the
# spark; o4a < 0 (bones, ghosts, armour) -> the plain spark. Colour = table 0x828f5928[o4a] (RGBA, alpha in the low byte).
# - Emitter (0x8222b568 / 0x8222bb30, params from 0x82228938): 100 droplets over 0.1 s, each at a uniform point of a 6 px disc around the hit point
#   (0x8222b658: angle rand[0, 2pi), r = sqrt(rand[0, 36])); velocity (0x8222bbb8) = speed x rand[0.5, 1] at an angle rand[c - 0.1pi, c + 0.1pi], c = -pi/4
#   (up-right) when the hit direction x < 0, else -3pi/4 (up-left); speed = the length of the vector the caller passes: unit hit direction x HIT_SPEED (0x82246df0 for
#   enemies, 0x8244bf10 for players; Menace 0x822aa030 / 0x822aa278 passes the plain unit vector: his blood only drops);
#   acceleration (0, 200) px/s^2 (0x821d7aa4).
# - Droplet (0x8222bee8, update 0x8222c230): size = rand[1, 2] x rand[1, 3], life 1 falling at rand[2, 4] per s; pos += v dt, v += a dt; gone when life <= 0 or
#   size x life < 0.75 (0x82103380). Drawn as a quad of side size x life, colour alpha x life (0x8222c7d0; plain square: the 3 passed to 0x8223d410 is the render layer, the texture the default white).
# - Heal (Dark Metamorphosis): while the local player can blood-heal (0x82448600: DLL vt+0x250 true (Alucard: always) and an effect slot holds dark magic id 0 =
#   the Dark Metamorphosis object), a droplet inside the player's body box (0x82448dc8) adds 0.1 to the emitter once (+0x88, 0x821037d8); when the emitter is
#   destroyed (0x8222bd18) with an amount > 0 it sends 0x112 to the local player with ceil(amount): HP + amount, x (1 + Bloodstone stat 0x2a x 0.01) rounded up
#   when the stat is set (0x82460b38 case 0x112, 0x82755140 = ceil), sound 0x17e (0x82453918).
# - Attractor (class 0x821e5798, made by the Dual Crush Bloody Cross; read 2026-12-25): every droplet registers an object of category 1 (0x82225db0). While an attractor is active each droplet, however
#   far, gets v += (d / |d|^2) x 50000 dt towards it (0x822271e8 / 0x822272b8 / 0x822273e0). It first goes on as before for 0.2 s, waits 0.1 s, then blends from its place to the pulled one over
#   1 s and grows back to full life; closer than 16 px less its size it sticks to the attractor for 2 s (0x82227420, 0x82226908). When the attractor goes it falls again.
class_name BloodEffect extends Node2D
const COLORS := [0xff0000ff, 0x0c5ab0ff, 0x05742dff, 0x7807b3ff, 0xd0ce10ff]   # 0x828f5928..
const COUNT := 100
const EMIT_TIME := 0.1
const RADIUS := 6.0                # 0x821bd5bc
const SPREAD := 0.3141593          # 0x821df950
const GRAVITY := 200.0             # 0x821d7aa4
const HEAL_PER_DROP := 0.1         # 0x821037d8
const HIT_SPEED := 150.0           # 0x821f8fd0
const KILL_SIZE := 0.75            # 0x82103380

class Attractor:
	var pos := Vector2.ZERO        # world
	var active := true
const PULL := 50000.0
const CATCH := 16.0
const STICK := 2.0
static var attractors: Array = []

# The local player's blood heal hook (AlucardSpells sets itself): blood_heal_active() -> bool, blood_box() -> Rect2, heal_blood(amount: float).
static var healer: Object = null

class Drop:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var size := 1.0
	var life := 1.0
	var rate := 3.0
	var counted := false
	var pull_t := 0.0                 # object +0x30
	var pull_v := Vector2.ZERO        # +0x10
	var stuck: Attractor = null       # +0x20, state 2
	var stuck_at := Vector2.ZERO
	var stuck_t := 0.0

var color := Color.RED
var center := -0.75 * PI
var speed := 1.0
var drops: Array = []
var emitted := 0
var emit_t := 0.0
var amount := 0.0
var dead := false
var radius := RADIUS               # emitter param +0x08 (other users of the emitter class 0x822287d8 pass their own block, e.g. Brauner's death 0x82270fc8)
var gravity := GRAVITY             # +0x20
var spread := SPREAD               # +0x1c

# Spawns the blood of one hit; returns null when this hit has no blood (no slash / spear element first, or a bloodless enemy).
static func spawn(parent: Node, pos: Vector2, hit_dir: Vector2, flags: int, blood: int) -> BloodEffect:
	if parent == null or not bleeds(flags, blood):
		return null
	var b := BloodEffect.new()
	b.position = pos
	b.color = _rgba(COLORS[clampi(blood, 0, COLORS.size() - 1)])
	b.center = -0.25 * PI if hit_dir.x < 0.0 else -0.75 * PI
	b.speed = hit_dir.length() if hit_dir.length() > 0.0 else 1.0
	b.z_index = DrawOrder.EFFECT
	parent.add_child(b)
	return b

# Emitter 0x822287d8 with an explicit parameter block {pos, radius +0x08, duration 0.1 +0x0c, count 100 +0x10, speed +0x14, angle +0x18, spread +0x1c,
# gravity +0x20}; colour = the ctor default 0xff0000ff unless the caller writes +0x84.
static func emitter(parent: Node, pos: Vector2, p_radius: float, p_speed: float, p_center: float, p_spread: float, p_gravity: float, rgba := 0xff0000ff) -> BloodEffect:
	if parent == null:
		return null
	var b := BloodEffect.new()
	b.position = pos
	b.color = _rgba(rgba)
	b.radius = p_radius
	b.speed = p_speed
	b.center = p_center
	b.spread = p_spread
	b.gravity = p_gravity
	b.z_index = DrawOrder.EFFECT
	parent.add_child(b)
	return b

static func bleeds(flags: int, blood: int) -> bool:
	if blood < 0:
		return false
	for e in HitSpark.ELEMENT_TYPE:
		if flags & int(e[0]):
			return int(e[0]) == 0x20 or int(e[0]) == 0x80
	return false

static func _rgba(c: int) -> Color:
	return Color8((c >> 24) & 0xff, (c >> 16) & 0xff, (c >> 8) & 0xff, c & 0xff)

func _emit() -> void:
	var d := Drop.new()
	var a := randf_range(0.0, TAU)
	var r := sqrt(randf_range(0.0, radius * radius))
	d.pos = Vector2(cos(a), sin(a)) * r
	var ang := randf_range(center - spread, center + spread)
	var v := speed * randf_range(0.5, 1.0)
	d.vel = Vector2(cos(ang), sin(ang)) * v
	d.size = randf_range(1.0, 2.0) * randf_range(1.0, 3.0)
	d.rate = randf_range(2.0, 4.0)
	drops.append(d)
	emitted += 1

func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	emit_t += dt
	var due := COUNT if emit_t >= EMIT_TIME else 1 + int(emit_t / (EMIT_TIME / float(COUNT - 1)))
	while emitted < mini(due, COUNT):
		_emit()
	var h: Object = healer if is_instance_valid(healer) else null
	var heal_on: bool = h != null and h.blood_heal_active()
	var box: Rect2 = h.blood_box() if heal_on else Rect2()
	var pullers: Array = attractors.filter(func(a): return a.active)
	for d in drops:
		if d.stuck != null or not pullers.is_empty():
			_pulled(d, pullers, dt)
		else:
			d.pull_t = 0.0
			_fall(d, dt)
			if d.size * d.life < KILL_SIZE:
				d.life = 0.0
		if heal_on and not d.counted and box.has_point(position + d.pos):
			amount += HEAL_PER_DROP
			d.counted = true
	drops = drops.filter(func(d): return d.life > 0.0)
	queue_redraw()
	if emitted >= COUNT and drops.is_empty():
		dead = true
		if amount > 0.0 and h != null:
			h.heal_blood(ceilf(amount - 0.00001))   # 0x8222bd18: ceil of the summed 0.1 steps
		queue_free()

func _fall(d: Drop, dt: float) -> void:
	d.pos += d.vel * dt
	d.vel.y += gravity * dt
	d.life -= d.rate * dt

func _pulled(d: Drop, pullers: Array, dt: float) -> void:
	if d.stuck != null:
		d.pos = d.stuck.pos + d.stuck_at - position
		d.stuck_t += dt
		if d.stuck_t >= STICK:
			d.life = 0.0
		return
	d.pull_t += dt
	var at := position + d.pos
	var dv := Vector2.ZERO
	for a: Attractor in pullers:
		var to: Vector2 = a.pos - (at + d.pull_v * dt)
		if to.length_squared() >= 1e-5:
			dv += to * (PULL / to.length_squared() * dt)
	d.pull_v += dv
	at += d.pull_v * dt
	for a: Attractor in pullers:
		if at.distance_squared_to(a.pos) < pow(CATCH - d.size, 2.0):
			d.stuck = a
			d.stuck_at = at - a.pos
			d.pos = at - position
			return
	if d.pull_t < 0.2:
		_fall(d, dt)
	elif d.pull_t >= 0.3:
		d.pos = d.pos.lerp(at - position, clampf(d.pull_t - 0.3, 0.0, 1.0))
		d.life = minf(d.life + dt, 1.0)

func _draw() -> void:
	for d in drops:
		var s: float = d.size * d.life
		var c := color
		c.a = color.a * clampf(d.life, 0.0, 1.0)
		draw_rect(Rect2(d.pos - Vector2(s, s) * 0.5, Vector2(s, s)), c)
