## Shots of the Daybreak units (docs/attacks/art/weapon-art-alucard.md "Row 9"; WA-AL09g / h). Power copied from the unit (its snapshot). All flip when f > 0 (the art faces left).
## ARROW (ctor 0x8255c6e8, update 0x8255c990): P_ARSW08 frame 99 + its box; vx 500 f, vy += 100 dt, tilted along the path, SE 0x57 at t = 0, 30 s. Tile at position + normalize(v) x 0.1
##   or a guard region: SE 0xa9, v = -0.2 v, hit off, falls with 500 px/s^2 spinning 4 pi f rad/s, alpha 1 - 2 t, removed at 0.5 s. Enemy contact: v 0, hit off, 0.5 s fade in place.
## SPELL (ctor 0x8255df88, update 0x8255e430): frame 99, angle (pi / 2) f, default target (x + 1000 f, y); state 0 (1.0 s): SE 0xcc, spins -4 pi f rad/s, picks the nearest enemy within
##   450 px; state 1: speed += 1500 dt up to 500; for 1.0 s the angle turns toward the target at 2 pi rad/s (velocity along it), then straight. Overlay byte (0x823c2230, AL-I-2) at position + 7 px ahead, a room
##   change 40 px ahead or a foreign guard region: the arrow bounce (SE 0xa9); enemy contact: stop, fade 0.5 s; 30 s.
## FIRE (ctor 0x8255fec8, update 0x82560188): p_x1dr00 anim 9 once, SE 0x161; anim 7 looped from 0.59 s; unlaunched it ends at 3.0 s; `launch` (the witch at 4.46 s): v 0, vx += 150 f dt
##   capped at 150 px/s, a p_x1dr00 anim 10 puff every 0.1 s (+-16 px, 0.48 s, alpha fade), probe 10 f, 30 s. Tile / guard / contact / the ends: SE 0xa9, v 0, hit off, anim 9 played
##   backwards from 0.5 s (mode 2 = backwards, CONFIRMED `0x823d3330` / `0x823d1f10`), removed at 0.5 s. Box = the frame boxes of the part.
## Frees itself when its owner is removed.
class_name DaybreakShot extends AlucardCastObject

enum { ARROW, SPELL, FIRE }

const X1DR := "res://assets/enemies/"
const ARROW_PROBE := 7.0   # 0x821f8b80 (0x8255c990)

var kind := ARROW
var terrain: StageHit = null
var part := WeaponArtPart.new()
var vel := Vector2.ZERO
var state := 0
var st := 0.0
var hit_on := true
var ang := 0.0           # exe sprite angle (Godot rotation = -ang)
var speed := 0.0
var home_t := 0.0
var target: Object = null
var target_pt := Vector2.ZERO
var probe := Vector2.ZERO
var _atk: WeakRef = null
var _puff_t := 0.0

func setup_shot(p_kind: int, facing: int, at: Vector2, point: Callable) -> void:
	setup_cast(facing, point, at)
	free_with_owner = point.is_valid()
	kind = p_kind
	z_index = DrawOrder.FRONT   # layer 5 (0x8255c8a0, 0x8255e150)

func _ready() -> void:
	match kind:
		ARROW:
			part.use_pivot = true
			part.play_frame(self, WeaponArtPart.AR, "arsw08", 99, -dir)
			vel = Vector2(500.0 * dir, 0.0)
		SPELL:
			part.use_pivot = true
			part.play_frame(self, WeaponArtPart.AR, "arsw08", 99, -dir)
			ang = PI / 2.0 * dir
			target_pt = position + Vector2(1000.0 * dir, 0.0)
		FIRE:
			part.use_pivot = true
			part.play(self, X1DR, "boss_x1dr00", 9, -dir)
	_apply_angle()

func _apply_angle() -> void:
	if part.pivot != null:
		part.pivot.rotation = -ang

func _tile(p: Vector2) -> int:
	if terrain == null:
		return 0
	var t := terrain.shot_type(int(p.x), int(p.y))
	return t if t != 0 else terrain.tile_px(int(p.x), int(p.y)) & 0x37   # +0x160 = 1 in these units: half cells count too; plain water does not

## 0x823c2230 (spell tile test 0x8255eb68): the dynamic overlay byte only (AL-I-2).
func _overlay(p: Vector2) -> int:
	return terrain.overlay_px(int(p.x), int(p.y)) if terrain != null else 0

func _room(p: Vector2) -> int:
	return terrain.room_px(p) if terrain != null else 0

func _update(dt: float) -> void:
	st += dt
	match kind:
		ARROW: _arrow(dt)
		SPELL: _spell(dt)
		FIRE: _fire(dt)
	position += vel * dt
	_apply_angle()

func _arrow(dt: float) -> void:
	match state:
		0:
			if st <= dt:
				Player.attack_se(self, 0x57, position)
			vel.y += 100.0 * dt
			ang = -dir * atan2(vel.y, absf(vel.x))
			probe = vel.normalized() * ARROW_PROBE
			if age >= 30.0:
				_stop()
			elif _tile(position + probe) != 0:
				ShotTileHit.once(self, position + probe)
				_bounce()
		1:
			_falling(dt)
		2:
			_fade_in_place()

func _falling(dt: float) -> void:
	vel.y += 500.0 * dt
	ang += 4.0 * PI * dir * dt
	if part.pivot != null:
		part.pivot.modulate.a = clampf(1.0 - 2.0 * st, 0.0, 1.0)
	if st >= 0.5:
		finish()

func _fade_in_place() -> void:
	if part.pivot != null:
		part.pivot.modulate.a = clampf(1.0 - 2.0 * st, 0.0, 1.0)
	if st >= 0.5:
		finish()

## Tile / guard end of the arrow and the spell (0x8255cde0 / 0x8255f200): SE 0xa9, bounce back at -0.2 v, hit off, fall + spin + fade.
func _bounce() -> void:
	Player.attack_se(self, 0xa9, position)
	vel = -vel * 0.2
	hit_on = false
	state = 1 if kind == ARROW else 2
	st = 0.0

## Enemy contact / life end: stop in place, hit off, 0.5 s fade.
func _stop() -> void:
	vel = Vector2.ZERO
	hit_on = false
	state = 2 if kind == ARROW else 3
	st = 0.0

func _find_target() -> void:
	if target != null and (not is_instance_valid(target) or target.removed or target.hp <= 0.0):
		target = null
	if target == null and _atk != null and _atk.get_ref() != null:
		target = RingFinder.pick(position, 450.0, _atk.get_ref()._targets())   # WA-AL09j: 16 px rings, list order inside a ring
	if target != null:
		var hb: Array = target.hurt_boxes()
		if not hb.is_empty() and hb[0] is Rect2:
			target_pt = (hb[0] as Rect2).get_center()

func _spell(dt: float) -> void:
	match state:
		0:
			if st <= dt:
				Player.attack_se(self, 0xcc, position)
			_find_target()
			ang -= 4.0 * PI * dir * dt
			if st >= 1.0:
				speed = 0.0
				state = 1
				st = 0.0
				home_t = 0.0
		1:
			_find_target()
			speed = minf(speed + 1500.0 * dt, 500.0)
			if home_t < 1.0:
				home_t += dt
				var d := target_pt - position
				var want := -dir * atan2(d.y, dir * d.x)
				ang = _turn(ang, want, 2.0 * PI * dt)
				var q := -dir * ang
				vel = Vector2(dir * cos(q), sin(q)) * speed
				probe = Vector2(dir * cos(q), sin(q)) * 7.0
			else:
				vel = vel.normalized() * speed if vel != Vector2.ZERO else Vector2(speed * dir, 0.0)
				probe = vel.normalized() * 7.0
			if age >= 30.0:
				_stop()
			elif _overlay(position + probe) != 0 or (vel != Vector2.ZERO and _room(position) != _room(position + vel.normalized() * 40.0)):
				_bounce()
		2:
			_falling(dt)
		3:
			_fade_in_place()

## The angle stepper 0x825c0ef8: turn `a` toward `want` by at most `step` along the short way.
static func _turn(a: float, want: float, step: float) -> float:
	var d := wrapf(want - a, -PI, PI)
	if absf(d) <= step:
		return a + d
	return a + signf(d) * step

func _fire(dt: float) -> void:
	match state:
		0:
			if st <= dt:
				Player.attack_se(self, 0x161, position)
			part.advance(dt)
			if st >= 0.59:
				part.play(self, X1DR, "boss_x1dr00", 7, -dir, true)
				state = 1
		1:
			part.advance(dt)
			if age >= 3.0:
				_fire_end()
		2:
			part.advance(dt)
			vel.x += 150.0 * dir * dt
			if vel.length() > 150.0:
				vel = vel.normalized() * 150.0
			_puff_t += dt
			while _puff_t >= 0.1:
				_puff_t -= 0.1
				_puff()
			var wall := _tile(position + probe) != 0
			if wall:
				ShotTileHit.once(self, position + probe)
			if age >= 30.0 or wall:
				_fire_end()
		3:
			part.seek(0.5 - st)
			if st >= 0.5:
				finish()

## The witch at her 4.46 s: anim 7 looped, velocity 0, state 2, probe 10 f.
func launch() -> void:
	if state > 1:
		return
	part.play(self, X1DR, "boss_x1dr00", 7, -dir, true)
	vel = Vector2.ZERO
	state = 2
	st = 0.0
	probe = Vector2(10.0 * dir, 0.0)

func _fire_end() -> void:
	if state == 3:
		return
	Player.attack_se(self, 0xa9, position)
	vel = Vector2.ZERO
	hit_on = false
	state = 3
	st = 0.0
	part.play(self, X1DR, "boss_x1dr00", 9, -dir)
	part.seek(0.5)

func _puff() -> void:
	var sp := ArtSparkle.new()
	sp.setup_cast(-dir, owner_point if free_with_owner else Callable(), position + Vector2(randf_range(-16.0, 16.0), randf_range(-16.0, 16.0)))
	sp.free_with_owner = free_with_owner
	sp.src_base = X1DR
	sp.src_part = "boss_x1dr00"
	sp.pivoted = true
	sp.anim = 10
	sp.additive = true   # effect +0x5b = 1 (0x82560188)
	sp.life = 0.48
	sp.fade = true
	(get_parent() if get_parent() != null else self).add_child(sp)

## Guard (+0x90) and enemy contact (+0x94).
func contacts(atk: Object) -> void:
	_atk = weakref(atk)
	if not hit_on or dead:
		return
	var c := ArtContact.touch(atk, hit_rects(), true)
	if c == ArtContact.NONE:
		return
	match kind:
		ARROW, SPELL:
			if c == ArtContact.GUARD:
				_bounce()
			else:
				_stop()
		FIRE:
			_fire_end()

## AL-I-1 candle contact (message 2, slots 0x8255cda0 / 0x8255f188 / 0x82560718): the BODY branch of `contacts` (the spell's owner-handle compare passes on a candle).
func on_candle(_c: Node2D) -> void:
	if dead or not hit_on:
		return
	match kind:
		ARROW, SPELL:
			_stop()
		FIRE:
			_fire_end()

func hit_rects() -> Array:
	if dead or not hit_on or part.pivot == null:
		return []
	return part.world_boxes(position + part.pivot.position)

func finish() -> void:
	part.free_part()
	super.finish()
