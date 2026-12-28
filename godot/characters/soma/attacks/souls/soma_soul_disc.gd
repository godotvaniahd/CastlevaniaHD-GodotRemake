# Soma's Disc Armor soul (local 0x1d; SO-B1, docs/attacks/soul/disc-armor.md): own class `0x825219f8` (not the Disc Armor enemy's disc). Made at the cast point - (0, 16): the static
# frame 1 of p_ub02 (48 x 48 disc), spin += 6 pi dt (part angle spin x dir, x mirror when facing left), one per cast. speed = 400 + 25 type (type = level - 1). Outward phase p (from 0):
# while the old p <= pi: p += pi dt and vx = speed cos(p) dir (vy kept) -- the disc goes out for 0.5 s and is already coming back at 1.0 s (vx falls from +speed to -speed); then the
# homing return: v = the vector to Soma's body centre - (0, 16), speed += 150 dt while the vector is longer than the speed and the vector is scaled to the speed. Caught (removed) within
# 20 px of that point once p >= pi/2. SE 0xc7 every 0.2 s (timer starts at 0.2). Region: one 36 x 36 square centred at (x, y + bob), bob = 10 sin(2 p) (also the draw offset); no frame boxes.
# Flags 0x80020022 (row: element bit 0, knock 300), re-hit 15 f, power `soul_damage` (7 .. 49). Pierces enemies. Rule 9: BREAKABLE NO (no hurt record, flags bit 3 clear).
# Draw (SO-G19, gap pass 4, CONFIRMED from the draw 0x825225a8 + update 0x82521fb8): one untextured ("dchd_notex") white additive quad, the tether: vertices (0, -0.3) (0, +0.3)
# (L, +0.3) (L, -0.3) rotated by the angle +0x198 = atan2(dy, dx) and placed at the home point (Soma's body centre - 16), where (dx, dy) = (disc x, disc y + bob) - home and L = +0x19c
# = |(dx, dy)|, both written by the update every frame: a 0.6 px white line from the home point to the bobbing disc centre, behind the disc (depth part - 327.68, layer 3).
# Owner gone (CONFIRMED pass 8, 0x82521fb8 / 0x82534b18 / 0x82482128; V 2026-11-23: match the exe): when the owner lookup fails the update skips the owner block: the home stays at
# the last point, the return phase sets velocity = the zero vector and the catch never happens; there is no removal path and no life timer, so the disc stops, keeps spinning (SE too)
# and keeps its region until the stage is freed (reached only when an online player leaves mid-cast).
class_name SomaSoulDisc extends SomaDllShot
const FLAGS := 0x80020022
const SHEET := "res://assets/fx/skill/ub/ub02"
const FRAME := 1
const SPIN := 6.0 * PI
const OUT_RATE := PI
const OUT_END := PI
const CATCH_ARM := PI / 2.0
const CATCH_DIST := 20.0
const ACCEL := 150.0
const SE_SPIN := 0xc7
const HALF := 18.0
const TETHER_HALF := 0.3
var speed := 400.0
var phase := 0.0
var spin := 0.0
var se_timer := 0.2
var home := Vector2.ZERO
var centre := Vector2.ZERO   # the owner's body centre: where it returns to
var caught := false
var orphan := false   # owner lookup failed (caster gone): see the header
var tether: Node2D = null

func _init() -> void:
	dll_shell = false   # own exe class 0x825219f8, no host shell
	sheet = SHEET
	frame = FRAME
	spawn_offset = Vector2(0, -16)

func _init_soul() -> void:
	speed = 400.0 + 25.0 * float(rank)
	vel = Vector2(speed * dir, 0)
	flip_x = dir < 0
	tag(FLAGS, 300.0)

func _placed() -> void:
	home = position
	centre = position + Vector2(0, 16)

func bob() -> float:
	return 10.0 * sin(phase * 2.0)

func box_shapes() -> Array:
	var c := position + Vector2(0, bob())
	return [Rect2(c - Vector2(HALF, HALF), Vector2(HALF * 2.0, HALF * 2.0))]

func _ready() -> void:
	draw_layer = 3; draw_depth = 24934.5   # an exe class: the shot base 0x82481d60
	super._ready()
	tether = Node2D.new()
	tether.name = "Tether"
	tether.z_index = -1
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	tether.material = m
	tether.draw.connect(_draw_tether)
	add_child(tether)

# The quad's corners in the disc's local space (empty when the length is 0).
func tether_quad() -> PackedVector2Array:
	var a := home - position
	var b := Vector2(0, bob())
	var d := b - a
	var l := d.length()
	if l <= 0.0:
		return PackedVector2Array()
	var u := d / l
	var n := Vector2(-u.y, u.x) * TETHER_HALF
	return PackedVector2Array([a - n, a + n, b + n, b - n])

func _draw_tether() -> void:
	var q := tether_quad()
	if q.size() == 4:
		tether.draw_colored_polygon(q, Color.WHITE)

func _redraw() -> void:
	super._redraw()
	if spr != null:
		spr.position = Vector2(0, bob())
		spr.rotation = -spin * float(dir)
	if tether != null:
		tether.queue_redraw()

func _update(dt: float) -> void:
	if owner_point.is_valid() and not orphan:
		var c = owner_point.call()
		if c == null:
			orphan = true
		else:
			centre = c
			home = centre - Vector2(0, 16)   # the tether's end
	var turned := phase >= CATCH_ARM   # asked before the phase goes on
	spin += SPIN * dt
	se_timer -= dt
	if se_timer <= 0.0:
		se_timer += 0.2
		Player.attack_se(self, SE_SPIN, position)
	if phase <= OUT_END:
		phase += OUT_RATE * dt
		vel.x = speed * cos(phase) * float(dir)
		if turned and not orphan:   # from the turning point on it already sinks to the height of the body centre (run in the emulator 2026-12-28)
			vel.y = centre.y - position.y
	elif orphan:
		vel = Vector2.ZERO
	else:
		var v := centre - position   # the body centre itself, not the tether's end
		if v.length() > speed:
			speed += ACCEL * dt
			v = v.normalized() * speed
		vel = v
	if tether != null:
		tether.queue_redraw()
	if not orphan and turned and (position + Vector2(0, bob())).distance_to(centre) < CATCH_DIST:
		caught = true
		remove()

func remove() -> void:
	super.remove()
