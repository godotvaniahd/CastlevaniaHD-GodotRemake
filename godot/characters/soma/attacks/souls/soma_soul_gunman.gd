# Soma's Skeleton Gunman soul: one bullet per cast (SO-B2-2, docs/attacks/soul/skeleton-gunman.md; SomaSoulAttack local 0x18).
# Tick 1: at the cast point + (23 dir, -16), SE 0x6d there. Wait 0.1 s (no box, nothing drawn). Flight: v = (750 dir, 0), no gravity, no life limit, box 11 x 6
# (x - 3 .. x + 3 extended 5 px on the facing side, y +-3) in flight only, drawn only as a LineTrail (new 0xffff30ff, old 0xffffff00, hold 0.05 s, fade 0.1 s).
# End: first contact with an enemy hurt box / breakable enemy shot / guard region (the victim takes the hit), or a blocking tile at pos - 10 x normalize(v):
# v = 0, box off, p_com00 anim 0xc (additive) at pos - 10 x normalize(v). The bullet has no owner check: it and its trail outlive Soma.
# Rule 9: BREAKABLE NO (flags 0x80020082 bit 3 clear, no hurt box).
class_name SomaSoulGunman extends Node2D
const SPEED := 750.0
const WAIT := 0.1
const SPAWN_OFFSET := Vector2(23.0, -16.0)
const BACK := 10.0
const SE_SHOT := 0x6d
const IMPACT_ANIM := 0xc
const FLAGS := 0x80020082
const KNOCK := 300.0
const TRAIL_KEEP := 0.15
const TRAIL_FULL := 0.05

var dir := 1
var power := 0.0
var vel := Vector2.ZERO
var state := 0                   # 0 first tick, 1 wait, 2 flight, 3 ended
var clock := 0.0
var dead := false
var harmful := false
var stage_hit: StageHit = null
var is_solid := Callable()
var trail: LineTrail = null
var impact: Node = null

func setup_soul(_level: int, p_facing: int, dmg: float) -> void:
	dir = -1 if p_facing < 0 else 1
	power = dmg
	set_meta("hit_flags", FLAGS)
	set_meta("knock_speed", KNOCK)

func place(cast_point: Vector2) -> void:
	position = cast_point + Vector2(SPAWN_OFFSET.x * dir, SPAWN_OFFSET.y)

var pre_hit: StageHit = null        # set by the soul host (SO-P6-2)
var launch_room := -1               # shell +0x15f; ctor 0x824efb68 sets +0x15e = 1 (SO-P6-2): the contact point is position + (-10 unit(v)) = the probe below
var tile_hit_state := {"once": true}   # +0x15c = 1

func _blocked(p: Vector2) -> bool:
	var b := false
	if stage_hit != null:
		b = stage_hit.solid(int(floor(p.x)), int(floor(p.y)))
	else:
		b = is_solid.is_valid() and is_solid.call(p)
	if b and pre_hit != null and vel.length_squared() > 0.0:
		if not ShotTilePrecheck.passes(pre_hit, p, vel, launch_room):
			return false
		ShotTileHit.spawn(get_parent(), p, FLAGS, tile_hit_state)   # SO-P6-3: base tile contact (+0x15b = 1)
	return b

func hit_rects() -> Array:
	if dead or state != 2:
		return []
	var x0 := position.x - 3.0 - (5.0 if dir < 0 else 0.0)
	return [Rect2(x0, position.y - 3.0, 11.0, 6.0)]

func _ready() -> void:
	z_index = DrawOrder.FRONT
	trail = AttackFx.tag(LineTrail.new()) as LineTrail
	trail.setup(TRAIL_KEEP, TRAIL_FULL, Color8(0xff, 0xff, 0x30, 0xff), Color8(0xff, 0xff, 0xff, 0), DrawOrder.FRONT)
	trail.owner_ref = weakref(self)
	if get_parent() != null:
		get_parent().add_child.call_deferred(trail)

func _end_flight() -> void:
	vel = Vector2.ZERO
	state = 3
	harmful = false
	var at := position - Vector2(float(dir), 0.0) * BACK
	if get_parent() != null and FileAccess.file_exists(FxSprite.DIR + "/object.json"):
		var fx := AttackFx.fx_sprite(get_parent(), IMPACT_ANIM, at)
		if fx != null:
			fx.material = OpdLoader.make_material(FxSprite.DIR, OpdLoader.BLEND_ADD)
			impact = fx
	dead = true
	queue_free()

# Host walk hooks: the first contact (hurt box, breakable shot or guard region) ends the flight; the victim already took the hit.
func on_hit(_e) -> void:
	if state == 2:
		_end_flight()

func _on_solid() -> void:
	on_hit(null)

func step(dt: float) -> void:
	if dead:
		return
	match state:
		0:
			state = 1
			if pre_hit != null:
				launch_room = pre_hit.room_px(position)   # shell first update 0x82482128
			Player.attack_se(self, SE_SHOT, position)
		1:
			clock += dt
			if clock >= WAIT:
				state = 2
				vel = Vector2(SPEED * dir, 0.0)
				harmful = true
				if trail != null:
					trail.feed(position)
		2:
			position += vel * dt
			if trail != null:
				trail.feed(position)
			if _blocked(position - vel.normalized() * BACK):
				_end_flight()

func remove() -> void:
	dead = true
	queue_free()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
