## Grenade (row 11, global id 1562; ctor 0x82527100, update 0x825276a8, JONATHAN.md 4 "The other eleven objects"). Thrown (150, +100) px/s,
## harmless, a 1 s fuse (at once when spawned in a floor); falls (588 to 300) and bounces off tiles (wall: vx x -0.7, vy x 0.8; floor or
## ceiling: vx x 0.7, vy x -0.8), spinning with the fuse. At 0 it stops and explodes: hurting, one explosion and b + 6 more every 0.05 s,
## sound 0x1a, and an extra box x +-(10 + 0.75 b) reaching 16 + 6 n px up (n = explosions so far). A solid object ends the explosion.
## The explosion is drawn with the fire anim of `p_com01` (effect 0x82527898): a column per blast (0x82527898);
## each (0x82527f78, CONFIRMED 2026-12-25) is anim 0 once, additive, at the spot + (rand(-3, 3), -rand(0, 6)), scale 1. The grenade frame hides at the blast.
## Slope bounce factors 0.9 / -0.8 and box edges: CONFIRMED (docs/attacks/subweapon/grenade.md, pass 2).
class_name BelmontGrenade extends BelmontShot

const SPAWN := Vector2(10, -8)
const V0 := Vector2(150, 100)
const FUSE := 1.0
const TICK := 0.05

var fuse := FUSE             ## +0x178
var exploding := false
var blasts := 0              ## +0x184: explosions after the first
var blast_t := 0.0
var se_t := 0.0              ## +0x180: the blast sound waits 0.05 s

func _start() -> void:
	set_frame("uy02", 18 if b == 8 else 17)
	harmful = false
	probe = Vector2(0, 3)
	vel = Vector2(V0.x * dir, V0.y)
	if solid_at(position):
		fuse = -1.0

func _update(dt: float) -> void:
	if not exploding:
		fuse -= dt
		if fuse < 0.0:
			_explode()
			return
		rotation += fuse * TAU * dt * float(dir)   # 0x825276a8: angle += fuse x 2 pi x (left ? 1 : -1) dt, counter-clockwise
		fall(dt)
		return
	if se_t > 0.0:
		se_t -= dt
		if se_t <= 0.0:
			Player.attack_se(self, 0x1a, position)   # SE_SW_GRENADE, 0x82527734..0x82527770
	blast_t += dt
	if blast_t > TICK:
		blast_t = 0.0
		if blasts < b + 6:
			blasts += 1
			_blast_fx()
		else:
			remove()

func _explode() -> void:
	exploding = true
	harmful = true
	vel = Vector2.ZERO
	rotation = 0.0
	blasts = 0
	se_t = TICK
	spr.visible = false
	_blast_fx()

## The explosion box (0x825274b0) besides the frame box.
func blast_rect() -> Rect2:
	var r := 10.0 + 0.75 * float(b)
	var h := 16.0 + 6.0 * float(blasts)
	return Rect2(position.x - r, position.y - h, 2.0 * r, h)

func hit_rects() -> Array:
	if dead or not exploding:
		return []
	return super() + [blast_rect()]

## Slot +0x6c (0x82527a98): bounce.
func _on_tile(t: int) -> void:
	if exploding:
		return
	if t & 0xc0:   # GR-B1: slope bounce
		var flip := (t & 4) == 0 and vel.x < 0.0 or (t & 4) != 0 and vel.x > 0.0
		vel = Vector2(vel.x * (-0.9 if flip else 0.9), vel.y * -0.8)
	else:   # GR-B2: flat bounce from the contact normal (y up)
		var n := contact_normal()
		if absf(n.y) > 0.5:
			vel = Vector2(vel.x * 0.7, vel.y * -0.8)
		elif absf(n.x) > 0.5:
			vel = Vector2(vel.x * -0.7, vel.y * 0.8)
	position += vel.normalized() * 4.0

## +0x90 (0x82527f10): a solid object ends it (only reachable while its hit region is live, i.e. exploding).
func _on_solid() -> void:
	remove()

const FX_DIR := "res://assets/fx/common/com01"
static var _fx_sf: SpriteFrames = null
static var _fx_mat: ShaderMaterial = null

## Explosion effects (p_com01 fire01, played once), placed as the exe placer 0x82527898 does.
func _blast_fx() -> void:
	var n := int(float(b + 1) / 3.0) + 1   # GR-E1 (0x82527898): column of n effects at the grenade x
	var y := position.y - 4.0 * float(n)
	for i in n:
		y += 4.0 * float(i)
		_fx_at(Vector2(position.x, y))

func _fx_at(at: Vector2) -> void:
	var host := get_parent()
	if host == null or not FileAccess.file_exists(FX_DIR + "/object.json"):
		return
	if _fx_sf == null:
		_fx_sf = OpdLoader.load_object(FX_DIR)
		_fx_mat = OpdLoader.make_material(FX_DIR, OpdLoader.BLEND_ADD)
	var s := StepSprite.new()
	s.sprite_frames = _fx_sf
	s.material = _fx_mat
	s.centered = false
	s.position = at + Vector2(randf_range(-3.0, 3.0), -randf_range(0.0, 6.0))   # GR-E2
	s.z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 25065.536 (0x82528060)
	_fx_sf.set_animation_loop("a000", false)
	host.add_child(s)
	var place := func() -> void:
		s.offset = _fx_sf.get_meta("offsets")["a000"][s.frame]
	s.frame_changed.connect(place)
	s.animation_finished.connect(s.queue_free)
	s.play("a000")
	place.call()
