## Weapon art row 9, Daybreak summoned army (docs/attacks/art/weapon-art-alucard.md "Row 9", object 0x82558520, start 0x82558830, update 0x82558fb0, probe 0x82559948, pre-step 0x82558998;
## WA-AL09 + pass 3 WA-AL09b..e). The blade is P_ARSW08 static frame 101, part offset (20 f, -10) from the cast point (start 0x82558830: vt+0x38 with (f x 20, -10), read 2026-11-19),
## shown from the start (no fade-in). NO box (the summons hit). Variant = host rand % 13 (the Enter push p4); slots = 6 for variant 12, else 1.
## State 0 (0.3 s): SE 0x31 at t = 0. State 1 (0.2 s). States 1..3: every 0.3 s a red BraunerGhost copy of the blade (D6 ghost class 0x82271b78). State 2 (search, 1.5 s limit): per slot
## the probe (up to 10 rays from the blade point = part + (0, -34), 20 steps of 5 px) finds a floor spot; the floor probe and the left-edge probe at the spot must read the same 4 updates in a
## row for every slot, then each spot y += the floor probe (snapped onto the surface). State 3 (0.5 s): one streak per slot, slot index stepping per 1/30 s. State 4: waits until
## t >= 0.2 - count / 30, then the summon step (marker, unit; variant 12: per 1/30 s marker i, unit i with sub-variant 2). State 5 (0.3 s): cut, removed (no fade).
## Frees itself when its owner is removed.
class_name DaybreakArt extends AlucardCastObject

const STATE0 := 0.3
const STATE1 := 0.2
const SEARCH_MAX := 1.5
const STREAK_T := 0.5
const END_T := 0.3
const STEP_T := 1.0 / 30.0
const PROBE_STEP := 5.0
const PROBE_STEPS := 20
const PROBE_TRIES := 10
const STABLE := 4
const GHOST_T := 0.3
const PART_OFS := Vector2(20.0, -10.0)   # x mirrored by f
const BLADE_UP := -34.0

var terrain: StageHit = null
var variant := 0
var count := 1
var spawn_child: Callable = Callable()
var feet_point: Callable = Callable()     # () -> owner's feet point (0x82448998)
var feet0 := Vector2(INF, INF)            # the feet point saved by the ctor (+0x210 / +0x214)
var state := 0
var st := 0.0
var part := WeaponArtPart.new()
var spots: Array = []        # per slot: {spot, a, b, stable}
var _ghost_t := 0.0
var _slot := 0               # +0x220
var _step_t := 0.0           # +0x178
var _sum_step := 0           # summon step index (variant 12: 2 per slot)
var _ghost_mat: Material = null

func setup_art(facing: int, point: Callable, cast_point: Vector2, p_variant: int, spawner: Callable, p_feet := Callable()) -> void:
	setup_cast(facing, point, cast_point)
	free_with_owner = true
	variant = p_variant
	count = 6 if variant == 12 else 1
	spawn_child = spawner
	feet_point = p_feet
	if feet_point.is_valid():
		feet0 = feet_point.call()
	for i in count:
		spots.append({"spot": Vector2.ZERO, "a": 0, "b": 0, "stable": 0})

func _ready() -> void:
	Player.attack_se(self, 0x31, position)
	part.play_frame(self, WeaponArtPart.AR, "arsw08", 101, dir)
	if part.pivot != null:
		part.pivot.position = Vector2(PART_OFS.x * dir, PART_OFS.y)

func blade() -> Vector2:
	return position + Vector2(PART_OFS.x * dir, PART_OFS.y + BLADE_UP)

func _floor(p: Vector2) -> int:
	return terrain.floor_ofs(int(p.x), int(p.y), false, true) if terrain != null else 0

func _edge(p: Vector2) -> int:
	return terrain.edge_l(int(p.x), int(p.y), true) if terrain != null else 0

## The spot probe 0x82559948: up to 10 rays from the blade point; Vector2.INF when none finds a spot (and the owner moved since the cast).
func probe() -> Vector2:
	if terrain != null:
		var o := blade()
		for k in PROBE_TRIES:
			var a := randf_range(0.0, PI / 4.0) + (PI / 4.0 if k < 5 else PI / 2.0)
			var d := Vector2(cos(a) * dir, sin(a))
			var air := false
			for j in range(1, PROBE_STEPS + 1):
				var p := o + d * PROBE_STEP * float(j)
				var t := terrain.tile_px(int(p.x), int(p.y))
				var fp := _floor(p)
				if fp >= 0:
					air = true
				elif air and ((t & 0xc0) != 0 or -fp < 5):
					return Vector2(floorf(p.x), floorf(p.y))
	if feet_point.is_valid() and feet_point.call() == feet0:
		return feet0
	return Vector2.INF

func _update(dt: float) -> void:
	st += dt
	if state >= 1 and state <= 3:
		_ghost_t += dt
		while _ghost_t >= GHOST_T:
			_ghost_t -= GHOST_T
			_ghost()
	match state:
		0:
			if st >= STATE0:
				state = 1
				st = 0.0
		1:
			if st >= STATE1:
				state = 2
				st = 0.0
		2:
			for s in spots:
				if s.stable == 0:
					var sp := probe()
					if sp.x == INF:
						_to_end()
						return
					s.spot = sp
					s.a = _floor(sp)
					s.b = _edge(sp)
					s.stable = 1
				else:
					var a := _floor(s.spot)
					var b := _edge(s.spot)
					s.stable = s.stable + 1 if a == s.a and b == s.b else 0
			if spots.all(func(s): return s.stable >= STABLE):
				for s in spots:
					s.spot = s.spot + Vector2(0.0, float(s.a))
				state = 3
				st = 0.0
				_slot = 0
				_step_t = 0.0
			elif st >= SEARCH_MAX:
				_to_end()
		3:
			while _slot < count and _step_t <= 0.0:
				_streak(spots[_slot].spot)
				_slot += 1
				_step_t += STEP_T
			_step_t -= dt
			if st >= STREAK_T:
				state = 4
				st = 0.0
				_slot = 0
				_step_t = 0.0
				_sum_step = 0
		4:
			if st >= 0.2 - float(count) / 30.0:
				_summon_step(dt)
		5:
			if st >= END_T:
				finish()

func _to_end() -> void:
	state = 5
	st = 0.0

## Pre-step 0x82558998: v < 12: marker at slot 0, next update class v / 2 with sub-variant v % 2; v = 12: per 1/30 s marker i, then the unit of class i with sub-variant 2.
func _summon_step(dt: float) -> void:
	if variant < 12:
		if _sum_step == 0:
			_marker(spots[0].spot)
		else:
			_unit(spots[0].spot, variant / 2, variant % 2)
			_to_end()
		_sum_step += 1
		return
	_step_t -= dt
	if _step_t > 0.0:
		return
	_step_t += STEP_T
	var i := _sum_step / 2
	if _sum_step % 2 == 0:
		_marker(spots[i].spot)
	else:
		_unit(spots[i].spot, i, 2)
		if i >= count - 1:
			_to_end()
	_sum_step += 1

func _world() -> Node:
	return get_parent() if get_parent() != null else self

func _marker(at: Vector2) -> void:
	var m := DaybreakMarker.new()
	m.setup_marker(at, -1 if at.x < blade().x else 1, owner_point)
	_world().add_child(m)

func _unit(at: Vector2, cls: int, sub: int) -> void:
	var o := DaybreakSoldier.new()
	o.setup_unit(dir, at, cls, sub, owner_point)
	o.terrain = terrain
	o.spawner = spawn_child
	if spawn_child.is_valid():
		spawn_child.call(o)
		var snap: Dictionary = o.get_meta("snap", {})
		if not snap.is_empty():
			snap["power"] = float(int(float(snap.power) * o.power_mult))   # per-class multiplier of the sub-variant (1.0 / 1.1 / 1.2)
	else:
		_world().add_child(o)

## The afterimage 0x8255a1b8 = the Brauner D6 ghost class: a red additive copy of the blade's frame at the blade position.
func _ghost() -> void:
	if part.sprite == null or part.sprite.texture == null:
		return
	if _ghost_mat == null:
		_ghost_mat = OpdLoader.make_material(WeaponArtPart.AR + "arsw08", OpdLoader.BLEND_ADD)
	var g := BraunerGhost.make(part.sprite.texture, part.pivot.position + part.sprite.position, part.sprite.flip_h, _ghost_mat, position, z_index - 1)
	_world().add_child(AttackFx.tag(g))

## Streak class 0x82250340: a head thrown up from the blade point that lands on the spot exactly at 0.5 s (a = (spot - blade - 0.5 v0) x 8), drawing a 1 px line trail
## (0x82235320: new 0xff0000ff, old 0xff000000, keep 0.5 s, colour lerped by age over 0.5 s), layer 3.
func _streak(to: Vector2) -> void:
	var b := randf_range(PI / 4.0, 3.0 * PI / 4.0)
	var s := DaybreakStreak.new()
	s.from_pt = blade()
	s.v0 = Vector2(cos(b) * 600.0, sin(b) * -600.0)
	s.acc = (to - s.from_pt - 0.5 * s.v0) * 8.0
	s.position = s.from_pt
	_world().add_child(s)

func hit_rects() -> Array:
	return []   # no box (+0x78 = 0x8255a1a8 registers nothing): the summons hit

func finish() -> void:
	part.free_part()
	super.finish()


## The streak head (class 0x82250340, 0x68 B): moves along its parabola for 0.5 s feeding a LineTrail, which outlives it until its points age out.
class DaybreakStreak extends Node2D:
	const LIFE := 0.5
	var from_pt := Vector2.ZERO
	var v0 := Vector2.ZERO
	var acc := Vector2.ZERO
	var t := 0.0
	var trail: LineTrail = null

	func _ready() -> void:
		trail = AttackFx.tag(LineTrail.new()) as LineTrail
		trail.setup(0.5, 0.0, Color(1, 0, 0, 1), Color(1, 0, 0, 0), DrawOrder.EFFECT_ORTHO)
		trail.owner_ref = weakref(self)
		get_parent().add_child.call_deferred(trail)
		trail.feed(position)

	func _physics_process(dt: float) -> void:
		t += minf(dt, Player.DT_MAX)
		var u := minf(t, LIFE)
		position = from_pt + v0 * u + 0.5 * acc * u * u
		if is_instance_valid(trail):
			trail.feed(position)
		if t >= LIFE:
			queue_free()
