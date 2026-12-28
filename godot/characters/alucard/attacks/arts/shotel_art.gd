## Weapon art row 15, Shotel boomerang (docs/attacks/art/weapon-art-alucard.md row 15, ctor 0x82574698, update 0x82574c10): P_ARSW0C static frame 0x39 (WA-AL15b) from cast + (3 f, -16), spinning f x 50.3 rad/s,
## trail (0.2, 0.9, 0.05), SE 0x13. Phase 0 (0.5 s): flies out at 520 f px/s losing 1040 px/s^2; phase 1: homes back on the owner's body middle at |v| + 1040 dt capped 520 px/s, snaps on
## arrival -> phase 2 fade (alpha 1 - 5 t, 0.2 s). Phase 3 (alpha 1 - 3.333 t, falls with 1000 px/s^2, removed after 0.3 s) is entered three ways (AL-P4-3, `0x82575520` / `0x82575b20` / `0x82574c10`):
## the 60 s life (only the phase changes), a tile contact (shared shot tile filter at position + 10 x unit(v), 0x821f89d0: mirrored bounce at half speed + 100 px/s down, spin x -0.5) and a touched guard
## region (v x -0.5, spin x 0.5). Both contacts (phases 0 / 1 only) switch the box off for the rest of the life, stop the trail, play SE 0x30 and restart the phase clock.
## Box = the frame boxes of the sprite (the base box path is untraced in the doc).
class_name ShotelArt extends AlucardCastObject

const SPEED := 520.0
const DECEL := 1040.0
const SPIN := TAU * 8.0

var vel := Vector2.ZERO
var terrain: StageHit = null   # set by AlucardArtObjects (tile probe of phase 0 / 1)
var phase := 0
var phase_t := 0.0
var spin := 0.0                # stored spin rate (rad/s), turned by the bounces, applied in every phase (AL-P4-3 f)
var box_on := true             # hit flag +0xc0: off for the rest of the life after a contact (AL-P4-3 d)
var part := WeaponArtPart.new()

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point + Vector2(3.0 * (-1 if facing < 0 else 1), -16.0))
	vel = Vector2(SPEED * dir, 0.0)
	spin = dir * SPIN

func _ready() -> void:
	Player.attack_se(self, 0x13, position)
	part.use_pivot = true   # the frame pivot (15, 7) lies on the object point (0x823d2648, box getter 0x823d34e0): it spins about its middle
	part.play_frame(self, WeaponArtPart.AR, "arsw0c", 0x39, dir)   # WA-AL15b: static frame 0x39, no anim steps
	part.trail_on(self, 0.2, 0.9, 0.05, Color8(0x88, 0, 0), true)   # 0x82574990

const PROBE := 10.0
const FALL := 1000.0

## The shared shot tile filter (0x824823a0 -> 0x82482ac0).
func _tile(p: Vector2) -> bool:
	return terrain != null and terrain.shot_contact(int(p.x), int(p.y))

## The 60 s life: only the phase changes (velocity, spin, box, trail and the phase clock stay).
func _drop() -> void:
	phase = 3

## A contact (tile / guard): box off for the rest of the life, trail off, SE 0x30, phase clock 0, phase 3.
func _contact_end() -> void:
	box_on = false
	part.trail_stop()
	Player.attack_se(self, 0x30, position)
	phase_t = 0.0
	phase = 3

## Wall bounce (0x82575520): n = the tile normal at P (none: -unit(v), v = 0: (0, 1)); v = 0.5 (v - 2 (v.n) n / |n|^2) + (0, 100); spin x -0.5.
func _bounce(n: Vector2) -> void:
	if n == Vector2.ZERO:
		n = -vel.normalized() if vel != Vector2.ZERO else Vector2(0.0, 1.0)
	vel = 0.5 * (vel - 2.0 * vel.dot(n) / n.length_squared() * n)
	vel.y += 100.0
	spin *= -0.5
	_contact_end()

## +0x90 (`0x82575b20`): a touched guard region while flying out / back: v x -0.5, spin x 0.5.
func contacts(atk: Object) -> void:
	if dead or phase > 1 or not box_on:
		return
	if ArtContact.touch(atk, hit_rects()) == ArtContact.GUARD:
		vel *= -0.5
		spin *= 0.5
		_contact_end()

func _update(dt: float) -> void:
	if phase != 2:
		position += vel * dt   # base 0x824823a0 moves first, the update accelerates after it
	if phase <= 1:
		if age >= 60.0:
			_drop()
		else:
			var p := position + (vel.normalized() * PROBE if vel != Vector2.ZERO else Vector2.ZERO)
			if _tile(p):
				ShotTileHit.once(self, p)
				_bounce(terrain.tile_normal(int(p.x), int(p.y)))
	if part.pivot != null:
		part.pivot.rotation += spin * dt
	match phase:
		0:
			if phase_t >= 0.5:   # tested before the brake: the turning update leaves the speed alone
				phase = 1
			else:
				vel = vel.normalized() * (vel.length() - DECEL * dt)   # may end just below 0
				phase_t += dt
		1:
			if owner_point.is_valid():
				var target: Vector2 = owner_point.call()
				var sp := minf(vel.length() + DECEL * dt, SPEED)
				var to := target - position
				if to.length() <= sp * dt:
					position = target
					vel = Vector2.ZERO
					phase = 2
					phase_t = 0.0
					part.trail_stop()
				else:
					vel = to.normalized() * sp
		3:
			phase_t += dt
			vel.y += FALL * dt
			if part.pivot != null:
				part.pivot.modulate.a = clampf(1.0 - 3.3333 * phase_t, 0.0, 1.0)
			if phase_t >= 0.3:
				finish()
				return
		2:
			phase_t += dt
			if part.pivot != null:
				part.pivot.modulate.a = clampf(1.0 - 5.0 * phase_t, 0.0, 1.0)
			if phase_t >= 0.2:
				finish()
				return
	part.trail_record()

func hit_rects() -> Array:
	if dead or phase == 2 or not box_on or part.boxes.is_empty():
		return []
	var out := []
	for b in part.boxes:
		var r: Rect2 = b
		if dir < 0:
			r = Rect2(-(b.position.x + b.size.x), b.position.y, b.size.x, b.size.y)
		out.append(Rect2(position + r.position, r.size))
	return out

func finish() -> void:
	part.trail_stop()
	part.free_part()
	super.finish()
