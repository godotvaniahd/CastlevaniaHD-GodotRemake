# Dual Crush Holy Cross (union index 0, ctor 0x82523f48, vtable 0x821eecc0; orb child 0x82526520; docs/attacks/union/holy-cross.md, roadmap M5/14).
# At the owner's BODY CENTRE (0x82448730 = target_point(), NOT feet, lifted 60 px): a ~4.0 s charge in which 8 holy orbs (0x82526520) gather and pulse (SE 0x1f),
# then a holy blast — SE 0xbe, 6 beams fan out from the point (3 per side), grow with t^2 and fade to nothing over ~1.67 s. The object lives by its OWN phase clock
# (charge 4.0 s + blast 1.667 s), NOT the player's o1a / 59.94 lock; host release / finish (+0x16d = 1, 0x824ce540 / net packet 7, never an enemy hit) forces the blast early. SE 0x183 opens the charge.
# The exe's 5 phases (+0x290 0..4) collapse here to charge / blast / done. Region (base 0x824844b8) = the object's own hit rects = the 6 beam quads, key +0x9f = 0x20
# (all beams share one re-hit entry per target: the base object's list). Rule 9: not breakable (flags 0x80020802 carry no bit 3 / 8; no hurt box).
# The exe draw (0x825258b8 -> 0x82525900) billboards six 3D-projected quad records; here a clean 2D additive fan (roadmap M5/14: exact on-screen beam length / angles).
class_name UnionHolyCross extends UnionObject

const CHARGE := 4.0                   # DAT_821c070c: phase-2 blast threshold (+0x298 > 4.0); == the player o1a lock
const BLAST := 1.0 / 0.6              # 1 / DAT_821c5144 (0.6): phase 3 ends at +0x298 > 1.667 s (alpha = (1 - 0.6 t) * 255)
const ORBS := 8                       # Init 0x82524208: 8 orb handle slots +0x2d4
const ORB_RELEASE := 0.5              # DAT_82103838: an orb is released every 0.5 s in phase 2
const BEAMS := 6                      # ctor: 6 beam slots +0x170 (0x30 B each)
const RISE := 60.0                    # _UNK_821f89a0: phase-0 one-time shift of the emit point, +y = DOWN 60 px (CONFIRMED, PS3-holy-cross-3)
const ORB_RAMP := 1.0 / 3.0           # grow (3 t)^2 and shrink 1 - (3 t')^2 both span 1/3 s (0x82526760 state 2)
const SE_CHARGE := 0x183              # phase 0
const SE_BLAST := 0xbe                # phase 2 -> 3
const SE_ORB := 0x1f                  # 0x82526760: each orb every 50 frames while active
const PULSE_FRAMES := 5               # phase 2: a flash (0x82525D88) every 5 frames
const ORB_SE_FRAMES := 50             # 0x82526760: (int)(orb_t * 60) % 50 == 0
const BEAM_ACCEL := 0.3               # DAT_821c1240: blast reach t^2 term
const BEAM_BASE := 0.05               # DAT_821bfa40
# ---- 2D approximation (roadmap M5/14): the exe reach / spread (+0x2a0 / +0x2a4) are in a 3D-projected space (~27 units at full reach, not px). Here:
const BEAM_CHARGE_LEN := 40.0         # reach at the end of the charge (short, matches the clamped +0x2a0)
const BEAM_LEN := 360.0               # full blast reach in px
const BEAM_HALF := 12.0               # hit-band / draw half-width
const ORB_RING := 48.0                # orb gather ring radius (exe per-orb offset is a reinterpret-cast, approximated)
const TICK := 1.0 / 60.0
const ORB_HIT_SCALE := 0.2            # DAT_82103d38: the orb registers its attack quad while +0x18c >= 0.2 (0x82526e30)
const ORB_QUAD_HALF_X := 30.0         # _UNK_821f8b50
const ORB_QUAD_UP := 115.0            # _UNK_821f93a0
const ORB_QUAD_DOWN := 15.0           # _UNK_821f8a70 (high word)

# the exe angles fan 3 beams each side from near-horizontal to near-vertical (far-edge offsets +0x2a4 * {75, 225, 300}); y-down, up = negative.
const ANGLES := [-PI / 12.0, -PI / 4.0, -5.0 * PI / 12.0, -7.0 * PI / 12.0, -3.0 * PI / 4.0, -11.0 * PI / 12.0]

var phase := 0                        # 0 charge (exe 0/1/2), 1 blast (exe 3), 2 done (exe 4)
var t := 0.0                          # phase clock
var emit := Vector2.ZERO              # the lifted emit point (local)
var reach := 0.0                      # current beam reach (px)
var orbs: Array = []                  # [{ang, phase0, rel}] gather state per orb (visual)
var released := 0
var release_acc := ORB_RELEASE
var pulse_acc := 0.0
var orb_se_acc := 0.0
var release_requested := false        # +0x16d: set to 1 by host release / finish (0x824ce540, vt+0x5c 0x8249c260), never on an enemy hit
var _flash := 0.0                     # pulse flash decay
var orb_shrink := -1.0                # time since the parent was removed (orb dtor flag +0x19b); < 0 = parent alive

func setup(p_owner: Node2D, p_partner: Node2D, p_index: int, p_param: int, hard := false) -> void:
	super.setup(p_owner, p_partner, p_index, p_param, hard)
	if owner_player != null:   # host passes the body centre 0x82448730, not the feet
		position = _spawn_point()
	emit = Vector2(0.0, RISE)   # phase-0 shift (+0x30 += 60, y-down: 60 px DOWN)
	for i in ORBS:
		orbs.append({"ang": TAU * float(i) / float(ORBS), "t": 0.0, "age": 0.0, "rel": false})

func _ready() -> void:
	super._ready()
	material = DraculaFx.add_material()   # additive
	SePlayer.play(SE_CHARGE, position)

## World hit shapes: the 6 beam quads from the emit point (base 0x824844b8 walks these against the owner's targets with the shared key 0x20).
func regions() -> Array:
	var out := []
	var o := position + emit
	if phase < 2 and reach > 0.0:
		for a in ANGLES:
			var d := Vector2(cos(a), sin(a))
			var n := Vector2(-d.y, d.x) * BEAM_HALF
			var e := o + d * reach
			out.append(HitQuad.new(PackedVector2Array([o + n, e + n, e - n, o - n])))
	for orb in orbs:   # the orbs are their own objects: they keep their quad until their scale falls below 0.2
		if orb.rel and orb_scale(orb.age, orb_shrink) >= ORB_HIT_SCALE:
			out.append(_orb_quad(position + _orb_pos(orb)))
	return out

## Orb scale +0x18c (0x82526760 state 2): grows min(1, (3 t)^2) from release (full at 1/3 s) and holds; once the parent is removed
## (shrink >= 0, dtor flag +0x19b) it shrinks 1 - (3 t')^2 to 0 over 1/3 s. The exe's own absorb gate is never true (PS3-holy-cross-4).
static func orb_scale(age: float, shrink := -1.0) -> float:
	var grow := minf(pow(3.0 * age, 2.0), 1.0)
	if shrink < 0.0:
		return grow
	return minf(grow, maxf(1.0 - pow(3.0 * shrink, 2.0), 0.0))

## The orb's attack quad (0x82526e30): x -/+ 30 (0x821f8b50), y -115 (0x821f93a0) .. +15 (0x821f8a70) about the orb point (axis-aligned).
static func _orb_quad(c: Vector2) -> HitQuad:
	var lo := c + Vector2(-ORB_QUAD_HALF_X, -ORB_QUAD_UP)
	var hi := c + Vector2(ORB_QUAD_HALF_X, ORB_QUAD_DOWN)
	return HitQuad.new(PackedVector2Array([lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)]))

## Local position of a gathering orb (the drawn ring; the exe's per-orb offset is a reinterpret-cast, approximated).
func _orb_pos(orb: Dictionary) -> Vector2:
	var r: float = ORB_RING * (1.0 - (orb.t / ORB_RELEASE) if orb.rel else 1.0)
	return emit + Vector2(cos(orb.ang + t * 3.0), sin(orb.ang + t * 3.0)) * maxf(r, 2.0)

func _life_step(dt: float) -> bool:
	match phase:
		0:   # charge: orbs gather and pulse; the beams stay short
			t += dt
			reach = BEAM_CHARGE_LEN * clampf(t / CHARGE, 0.0, 1.0)
			# release the orbs one at a time (phase-2 +0x29c / 0.5 s), then absorb them
			release_acc += dt
			if released < ORBS and release_acc >= ORB_RELEASE:
				release_acc -= ORB_RELEASE
				orbs[released].rel = true
				released += 1
			for orb in orbs:
				if orb.rel:
					orb.t = minf(orb.t + dt, ORB_RELEASE)
					orb.age += dt
			# pulse flash every 5 frames
			pulse_acc += dt
			if pulse_acc >= PULSE_FRAMES * TICK:
				pulse_acc -= PULSE_FRAMES * TICK
				_flash = 1.0
			# orb SE every 50 frames
			orb_se_acc += dt
			if orb_se_acc >= ORB_SE_FRAMES * TICK:
				orb_se_acc -= ORB_SE_FRAMES * TICK
				if released > 0:
					SePlayer.play(SE_ORB, position)
			_flash = maxf(0.0, _flash - dt / (PULSE_FRAMES * TICK))
			# the blast fires at 4.0 s or when the host released the object (+0x16d)
			if t >= CHARGE or release_requested:
				phase = 1
				t = 0.0
				reach = BEAM_CHARGE_LEN
				SePlayer.play(SE_BLAST, position)
		1:   # blast: 6 beams explode outward (t^2) and fade out over 1.667 s
			t += dt
			var u := clampf(t / BLAST, 0.0, 1.0)
			reach = BEAM_CHARGE_LEN + (u * u) * (BEAM_LEN - BEAM_CHARGE_LEN)
			if t >= BLAST:
				phase = 2
	queue_redraw()
	return phase == 2

## The parent object is removed (end of the blast, or owner gone): the orbs outlive it and shrink 1/3 s, then free themselves.
func finish() -> void:
	if dead:
		return
	dead = true
	phase = 2
	orb_shrink = 0.0
	queue_redraw()

func step(dt: float) -> void:
	if not dead and _owner_gone():   # the owner node is freed: no orb fade, free with it
		dead = true
		queue_free()
		return
	if not dead:
		super.step(dt)
		return
	orb_shrink += dt
	if orb_shrink >= ORB_RAMP:
		queue_free()
		return
	apply_hits(regions())
	queue_redraw()

## Host release / finish (+0x16d = 1, 0x824ce540 / net packet 7): forces the blast on the next charge step; harmless in the blast / done phases.
func request_release() -> void:
	release_requested = true

func _draw() -> void:
	var o := emit
	for orb in orbs:   # released orbs hold full scale through the blast, then shrink once the parent is removed
		var p := _orb_pos(orb)
		var s := orb_scale(orb.age, orb_shrink) if orb.rel else 1.0
		draw_circle(p, 5.0 * s, Color(1.0, 0.98, 0.7, 0.9))
		draw_circle(p, 2.5 * s, Color(1, 1, 1, 0.9))
	if phase == 0:
		var cg := clampf(t / CHARGE, 0.0, 1.0)
		# the central charge glow + pulse flash
		var core := 6.0 + 14.0 * cg + _flash * 8.0
		draw_circle(o, core, Color(1.0, 0.97, 0.8, 0.25 + 0.4 * cg))
		draw_circle(o, core * 0.45, Color(1, 1, 1, 0.5 + 0.4 * cg))
		# short beams during the charge
		_beams(o, 0.9)
	elif phase == 1:
		var fade := clampf(1.0 - 0.6 * t, 0.0, 1.0)   # alpha = (1 - 0.6 t)
		_beams(o, fade)
		draw_circle(o, 20.0 * fade + 6.0, Color(1, 1, 1, fade))

func _beams(o: Vector2, a: float) -> void:
	if reach <= 0.0 or a <= 0.0:
		return
	for ang in ANGLES:
		var d := Vector2(cos(ang), sin(ang))
		var n := Vector2(-d.y, d.x)
		var e := o + d * reach
		# tapered additive quad: wide white core at the base, narrowing to the tip
		var w0 := BEAM_HALF
		draw_primitive(
			PackedVector2Array([o + n * w0, e + n * 1.5, e - n * 1.5, o - n * w0]),
			PackedColorArray([Color(0.8, 0.85, 1.0, a), Color(1, 1, 1, a * 0.3), Color(1, 1, 1, a * 0.3), Color(0.8, 0.85, 1.0, a)]),
			PackedVector2Array())
		draw_line(o, e, Color(1, 1, 1, a), 2.0)
