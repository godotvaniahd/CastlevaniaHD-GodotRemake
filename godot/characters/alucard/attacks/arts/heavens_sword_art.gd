## Weapon art row 0x13, Heaven's Sword sword rain, both hands (docs/attacks/art/weapon-art-alucard.md "Row 19"; ctor 0x82563738, start 0x82563b80, pre-step 0x82564138, update 0x825647d8,
## stop 0x825659a0, box 0x82565c08, tile 0x82565760, guard 0x82565980; WA-AL19). One object holds the leader (sub-index 0) and its child blades (the exe makes one object per blade).
## Leader: at the cast point, v0 (-200 f, 100), a (571.43 f, -546.94) for 0.7 s (ends exactly at start + (0, -64)), angle -= 17.952 f dt, then angle 0. While it flies, a child blade per
## 0.02667 s of accumulated time (at most 5 per update) at p(n x 0.02667) with angle -17.952 f n 0.02667, palette row ROWS[sub % 14], alpha 0xbb, additive; every blade has its own
## delay rand(0, 0.2). The whole formation follows the owner's body point until the strike (states < 5). Aim = start + (172 f, 0), wall-clipped to (hit - 20) by the tile ray (mode 3).
## Leader state 3 -> every blade state 4 -> 5: waits its delay, then a = 2 (aim - p) / 0.09, afterimage trail (0.2, 1.0, 0.05), re-hit 0.01 s, SE 0x41 -> state 6 (0.3 s strike: parks on the
## aim, angle -> 0 at 4 pi rad/s; box = frame 5 box 0, flight only; room change 18 px ahead once past the start x -> spark 0x20 + stop) -> state 7 hold (2.1 - delay s) -> state 8 fade 0.2 s.
## Guard region -> stop. No enemy end (blades pass through). 0.6 s after the leader's state 4: the finisher flare (HeavensSwordFlare) at the aim unless every blade already stopped while
## the leader is hidden / ending; then all blades get the stop. 60 s cap. SE 0x1d at the start. Frees itself when its owner is removed.
class_name HeavensSwordArt extends AlucardCastObject

const ROWS := [1, 2, 3, 4, 5, 6, 7, 8, 7, 6, 5, 4, 3, 2]
const SPAWN_DT := 0.02667
const PROBE := 20.0          # 0x821f8990: tile probe ahead
const ROOM_AHEAD := 100.0    # 0x821f8f10 (0x82565760): room test ahead
const SPIN := 17.952
const LEAD_T := 0.7
const STRIKE_T := 0.3
const FIN_DELAY := 0.6
const LIFE_CAP := 60.0
const REHIT := 0.01

var terrain: StageHit = null
var spawner: Callable = Callable()
var start := Vector2.ZERO
var aim := Vector2.ZERO
var v0 := Vector2.ZERO
var acc0 := Vector2.ZERO
var blades: Array = []     # {sub, pos, vel, acc, ang, state, t, delay, part, shown, hit, wall, passed, stopped, room}
var _acc := 0.0
var _children := 0
var _fin_on := false
var _fin_t := 0.0
var finisher: Node2D = null
var _last_owner := Vector2(INF, INF)

func setup_art(facing: int, point: Callable, cast_point: Vector2, p_terrain: StageHit = null, p_spawner := Callable()) -> void:
	setup_cast(facing, point, cast_point)
	free_with_owner = true
	terrain = p_terrain
	spawner = p_spawner
	start = cast_point
	v0 = Vector2(-200.0 * dir, 100.0)
	acc0 = 2.0 * (Vector2(0.0, -64.0) - LEAD_T * v0) / (LEAD_T * LEAD_T)
	aim = start + Vector2(172.0 * dir, 0.0)
	if terrain != null:
		var hit := terrain.ray_cast(start, aim, 3, true)
		if hit != Vector2.INF and absf(hit.x - start.x) < 192.0:
			aim.x = start.x + dir * (absf(hit.x - start.x) - 20.0)
	blades.append(_blade(0, start, 0.0))
	blades[0].vel = v0
	blades[0].acc = acc0
	blades[0].state = 0
	if point.is_valid():
		_last_owner = point.call()

func _blade(sub: int, at: Vector2, ang: float) -> Dictionary:
	return {"sub": sub, "pos": at, "vel": Vector2.ZERO, "acc": Vector2.ZERO, "ang": ang, "state": 3, "t": 0.0, "delay": randf_range(0.0, 0.2), "part": null,
		"shown": true, "hit": true, "wall": true, "passed": false, "stopped": false, "done": false}

func _ready() -> void:
	Player.attack_se(self, 0x1d, start)
	_make_part(blades[0])

func _make_part(b: Dictionary) -> void:
	var pt := WeaponArtPart.new()
	pt.use_pivot = true
	if b.sub > 0:
		pt.blend = OpdLoader.BLEND_ADD
	if pt.play_frame(self, WeaponArtPart.AR, "arsw01", 5, dir):
		pt.pivot.top_level = true
		pt.pivot.z_index = DrawOrder.FRONT   # layer 5 (0x82563b80)
		if b.sub > 0:
			pt.set_row(ROWS[b.sub % 14])
			pt.pivot.modulate.a = float(0xbb) / 255.0
	b.part = pt
	_draw_blade(b)

func leader() -> Dictionary:
	return blades[0]

func _update(dt: float) -> void:
	var ld := leader()
	# the formation follows the owner's body point (states < 5)
	if owner_point.is_valid() and ld.state < 5:
		var now: Vector2 = owner_point.call()
		if _last_owner.x != INF:
			var d := now - _last_owner
			if d != Vector2.ZERO:
				for b in blades:
					if b.state < 5:
						b.pos += d
				start += d
				aim += d
		_last_owner = now
	# pre-step (leader only)
	if ld.state == 0 and ld.shown:
		_acc += dt
		var n := 0
		while _acc > SPAWN_DT and n < 5:
			_acc -= SPAWN_DT
			n += 1
			var tn := float(_children) * SPAWN_DT
			_children += 1
			var b := _blade(_children, start + v0 * tn + 0.5 * acc0 * tn * tn, -(dir * SPIN * tn))
			blades.append(b)
			_make_part(b)
	if ld.state == 3:
		for b in blades:
			if b.state == 3:
				b.state = 4
				b.t = 0.0
	if _fin_on:
		_fin_t += dt
		if _fin_t >= FIN_DELAY:
			_fin_on = false
			var all_stopped := blades.slice(1).all(func(b): return b.stopped)
			if not ((ld.state == 8 or not ld.shown) and all_stopped):
				_finisher()
			for b in blades:
				if b.sub == 0:
					if b.state == 8:
						b.done = true
					else:
						_to_fade(b)
				else:
					_stop(b)
	for b in blades:
		if not b.done:
			_step(b, dt)
	if age > LIFE_CAP:
		for b in blades:
			_stop(b)
	if blades.all(func(b): return b.done) and not is_instance_valid(finisher):
		finish()

func _step(b: Dictionary, dt: float) -> void:
	b.t += dt
	var f := float(dir)
	match b.state:
		0:
			b.vel += b.acc * dt
			b.pos += b.vel * dt
			b.ang -= f * SPIN * dt
			if b.t >= LEAD_T:
				b.pos = start + Vector2(0.0, -64.0)
				b.vel = Vector2.ZERO
				b.ang = 0.0
				b.state = 3
				b.t = 0.0
		4:
			if b.sub == 0:
				_fin_on = true
				_fin_t = 0.0
			b.state = 5
			b.t = 0.0
		5:
			if b.t >= b.delay:
				b.acc = 2.0 * (aim - b.pos) / (STRIKE_T * STRIKE_T)
				b.vel = Vector2.ZERO
				var pt: WeaponArtPart = b.part
				if b.shown and pt != null and pt.pivot != null:
					pt.trail_on(self, 0.2, 1.0, 0.05, Color8(0, 0, 0xff), true)   # 0x825647d8
				Player.attack_se(self, 0x41, b.pos)
				b.state = 6
				b.t = 0.0
		6:
			b.vel += b.acc * dt
			if (aim - b.pos).length() < b.vel.length() * dt:
				b.vel = Vector2.ZERO
			b.pos += b.vel * dt
			b.ang = DaybreakShot._turn(b.ang, 0.0, 4.0 * PI * dt)
			if (start.x - b.pos.x) * f < 0.0:
				b.passed = true
			var probe: Vector2 = b.vel.normalized() * PROBE if b.vel != Vector2.ZERO else Vector2.ZERO
			if b.wall and _tile(b.pos + probe) == 0:
				b.wall = false
			if b.passed and b.vel != Vector2.ZERO and _room(b.pos) != _room(b.pos + b.vel.normalized() * ROOM_AHEAD):
				AttackFx.stop_spark(self, get_parent() if get_parent() != null else self, b.pos)
				_stop(b)
			elif b.t >= STRIKE_T:
				b.pos = aim
				b.vel = Vector2.ZERO
				b.state = 7
				b.t = 0.0
		7:
			b.ang = DaybreakShot._turn(b.ang, 0.0, 4.0 * PI * dt)
			if b.t >= 2.1 - b.delay:
				_to_fade(b)
		8:
			b.pos += b.vel * dt
			var pt: WeaponArtPart = b.part
			if pt != null and pt.pivot != null:
				pt.pivot.modulate.a = (1.0 - clampf(5.0 * b.t, 0.0, 1.0)) * (float(0xbb) / 255.0 if b.sub > 0 else 1.0)
			if b.t >= 0.2 and not (b.sub == 0 and _fin_on):
				b.done = true
				if pt != null:
					pt.trail_stop()
					pt.free_part()
				return
	_draw_blade(b)

func _draw_blade(b: Dictionary) -> void:
	var pt: WeaponArtPart = b.part
	if pt == null or pt.pivot == null:
		return
	pt.pivot.visible = b.shown
	pt.pivot.global_position = b.pos
	pt.pivot.rotation = -b.ang
	pt.trail_record()

func _to_fade(b: Dictionary) -> void:
	b.state = 8
	b.t = 0.0
	b.hit = false

## Stop 0x825659a0 (once, not in state 8, part shown): the leader before state 6 hides (trail off, hit off, stays in its state); else trail off, state 8, hit off, v x 0.1.
func _stop(b: Dictionary) -> void:
	if b.done or b.state == 8 or not b.shown:
		return
	var pt: WeaponArtPart = b.part
	if pt != null:
		pt.trail_stop()
	b.hit = false
	if b.sub == 0 and b.state < 6:
		b.shown = false
		return
	b.state = 8
	b.t = 0.0
	b.stopped = true
	b.vel *= 0.1

func _tile(p: Vector2) -> int:
	return terrain.tile_px(int(p.x), int(p.y)) if terrain != null else 0

func _room(p: Vector2) -> int:
	return terrain.room_px(p) if terrain != null else 0

func _finisher() -> void:
	var fl := HeavensSwordFlare.new()
	fl.setup_flare(dir, owner_point, aim, terrain)
	finisher = fl
	if spawner.is_valid():
		spawner.call(fl)
	else:
		(get_parent() if get_parent() != null else self).add_child(fl)

func _box(b: Dictionary) -> Array:
	var pt: WeaponArtPart = b.part
	if pt == null or pt.pivot == null:
		return []
	return pt.world_boxes(b.pos).slice(0, 1)

## Box 0x82565c08: state 6 only, frame 5 box 0 at the blade (re-hit 0.01 s: `rehit_time` of the snapshot set by AlucardArtObjects).
func hit_rects() -> Array:
	var out := []
	if dead:
		return out
	for b in blades:
		if b.state == 6 and b.hit and b.shown:
			out.append_array(_box(b))
	return out

## +0x90 `0x82565980`: a guard region stops the blade. No +0x94: enemies do not end it.
func contacts(atk: Object) -> void:
	for b in blades:
		if b.state == 6 and b.hit and b.shown and ArtContact.touch(atk, _box(b)) == ArtContact.GUARD:
			_stop(b)

func finish() -> void:
	for b in blades:
		if b.part != null:
			b.part.trail_stop()
			b.part.free_part()
	super.finish()
