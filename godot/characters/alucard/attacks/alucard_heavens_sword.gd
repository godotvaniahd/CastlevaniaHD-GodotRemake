## Heaven's Sword (weapon cast row 0x78; docs/attacks/cast-object/heavens-sword.md, ctor 0x82581eb8, update 0x825824d8, box 0x82582e18): the P_ARSW01 anim 5 sword flies out at
## 1066.67 px/s braking to 0 in 0.3 s (state 0, the only state with the frame boxes), turns back up and behind (v = (-200 f, -160), accel (0, 22.5), spinning 18.85 f rad/s) for 0.4 s
## (state 1), homes on the owner body centre at +500 px/s^2 capped at 500 (state 3), then fades on the owner over 0.3 s (state 4). A wall in state 0 turns it at once.
## Afterimages (AlucardSwordGhost) every 0.03 s in every state with the palette cycle CYCLE; the wall contact spawns HitSpark type 0x20 (2026-11-17).
class_name AlucardHeavensSword extends AlucardCastObject

const OUT_SPEED := 1066.67
const OUT_TIME := 0.3
const TURN_V := Vector2(-200.0, -160.0)
const TURN_A := Vector2(0.0, 400.0)   # 160 / 0.4: the rise is braked to 0 over the turn (code run 2026-12-28)
const SPIN := 18.85
const TURN_TIME := 0.4
const HOME_ACCEL := 500.0
const HOME_MAX := 500.0
const FADE_TIME := 0.3
const GHOST_EVERY := 0.03
const CYCLE := [1, 2, 3, 4, 5, 6, 7, 8, 7, 6, 5, 4, 3, 2]

var state := 0
var t := 0.0
var vel := Vector2.ZERO
var acc := Vector2.ZERO
var speed := 0.0
var is_solid: Callable = Callable()
var part := AlucardArPart.new()
var _ghost_t := 0.0
var _ghost_k := 0

func setup_sword(facing: int, point: Callable, cast_point: Vector2, crouching: bool) -> void:
	setup_cast(facing, point, cast_point + Vector2(0.0, -3.0 if crouching else -8.0))
	vel = Vector2(OUT_SPEED * dir, 0.0)
	acc = Vector2(-OUT_SPEED * dir / OUT_TIME, 0.0)

func _ready() -> void:
	part.play(self, "arsw01", 5, dir)

func hit_rects() -> Array:
	if dead or state != 0 or part.box.size == Vector2.ZERO:
		return []
	return [part.world_box(position)]

func _turn() -> void:
	state = 1
	t = 0.0
	vel = Vector2(TURN_V.x * dir, TURN_V.y)
	acc = TURN_A

## Wall (+0x6c 0x82582ff8) and guard (+0x90 0x825831a8) contact, state 0 only: the stop spark (AttackFx.stop_spark) at the sword + (4 f, 0) (`+0x34` x, `+0x38` 0), then the turn.
func _contact_turn() -> void:
	if dead or state != 0:
		return
	if get_parent() != null:
		AttackFx.stop_spark(self, get_parent(), position + Vector2(4.0 * dir, 0.0))
	_turn()

## +0x90 / +0x94 (WeaponCasts.hits): a guard region on the way out turns the sword; ordinary body contact (+0x94) does nothing.
func contacts(atk: Object) -> void:
	if dead or state != 0:
		return
	if ArtContact.touch(atk, hit_rects()) == ArtContact.GUARD:
		_contact_turn()

func _ghost() -> void:
	if get_parent() == null:
		return
	var rot := part.sprite.rotation if part.sprite != null else 0.0
	get_parent().add_child(AlucardSwordGhost.make(position, rot, dir, CYCLE[_ghost_k]))
	_ghost_k = (_ghost_k + 1) % CYCLE.size()

func _spin(dt: float) -> void:
	if part.sprite != null:
		part.sprite.rotation -= SPIN * dir * dt   # part angles are counter-clockwise

func _update(dt: float) -> void:
	part.advance(dt)
	t += dt
	_ghost_t += dt
	while _ghost_t >= GHOST_EVERY:   # HS-B1 (a): a copy every 0.03 s in every state
		_ghost_t -= GHOST_EVERY
		_ghost()
	match state:
		0:
			position += vel * dt   # base 0x824823a0 moves first, the update accelerates after it
			vel += acc * dt
			if t >= OUT_TIME:
				_turn()
			elif ShotTileHit.touch(is_solid, position + Vector2(4.0 * dir, 0.0)) != 0:   # tile offset +0x34 = 4 f (0x82581eb8)
				ShotTileHit.once(self, position + Vector2(4.0 * dir, 0.0))
				_contact_turn()   # +0x6c: a wall turns it at once, with the slash spark
		1:
			position += vel * dt   # base 0x824823a0 moves first, the update accelerates after it
			_spin(dt)
			if t >= TURN_TIME:   # this update leaves the speed alone
				speed = vel.length()
				state = 3
				t = 0.0
			else:
				vel += acc * dt
		3:
			position += vel * dt
			speed = minf(speed + HOME_ACCEL * dt, HOME_MAX)
			_spin(dt)
			if not owner_point.is_valid():
				state = 4
				t = 0.0
				return
			var target: Vector2 = owner_point.call()
			var d := target - position
			if speed * dt >= d.length():
				position = target
				state = 4
				t = 0.0
			else:
				vel = d.normalized() * speed
		4:
			if owner_point.is_valid():
				position = owner_point.call()
			if part.sprite != null:
				part.sprite.modulate.a = clampf(1.0 - 3.333 * t, 0.0, 1.0)
			if t >= FADE_TIME:
				finish()
