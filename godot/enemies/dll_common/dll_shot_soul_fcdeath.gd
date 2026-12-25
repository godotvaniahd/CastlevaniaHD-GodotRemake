# DLL shot (type 0, id 0x4e) = `dllshotSoulFCdeath` (Origins/dll/shot, base 0x84400000, vtable 0x84401db0), the room scythes of DLL_FCdeath
# (docs/enemies/DLL_FCdeath.md "Shots"). Attack role only (spec word 8 = 1); the player-soul role (a 4 s chain of copies) is not built (no player soul here).
# Own sprite list 0 = p_FCdeath.opd (anim 1 `kama`, 16 x 16 art, box (-4, -5, 8 x 8) about the pivot), list 1 = FCcommon (anim 2 fire small = the pop).
# Init: dir +1 (spec facing flag 0) / -1; hit flags = spec flags & ~2 (0x40000028: no damage yet); part 0 hidden, looped; part 1 hidden, random flip.
# Update: spin clock: every 0.05 s the index (+1) mod 4, part angle = -(dir x index x pi/2). Life 10 s -> pop. States: 0 -> 1 -> 2; 2 warning 1.0 s with part 0
# flickering every update, then shown, flags |= 2 (damage on), the target search is armed (own point, range 160, busy), state 4; 4 while busy: a player found (shell tracker 0x82495ab8 /
# 0x82533fa0: living player whose body point is in the first 16 k square, k = 1..10, same room as the scythe) -> heading = unit(player - own point) x 60, state 5; none -> after 1.0 s of
# busy a random heading rand(0, 2 pi) x 60, state 5; 5 drifts 1.0 s, v = 0, state 3; 3 sits 1.0 s, re-arms the search, state 4 (pass 2 build 2026-11-13).
# Pop: 6 v = 0, part 0 hidden, part 1 shown, hit box off; 7 waits the anim end; 8 removes. Tiles are ignored (enemy owner).
# Contacts: one handler pops it on any contact; rule 9: BREAKABLE (flag bit 3 of 0x4000002a / 0x40000028, the attack-slot handler).
# INFERRED: no damage during the warning (bit 1 clear / set pair); the search finds players (enemy owner: region side bit 0x40000000, INFERRED from the side-bit convention); the search region shape
# (0x821e1934 overlap) is read as a square (Chebyshev distance) around the scythe point.
class_name DllShotSoulFcDeath extends DllShotBase
const OWN_DIR := "res://assets/enemies_dlc/02/dll_fcdeath/fcdeath"
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const ANIM := "a001"          # `kama`
const POP_ANIM := "a002"      # FCcommon anim 2 "fire small"
const LIFE := 10.0            # +0x324 limit
const WARN := 1.0
const SIT := 1.0
const DRIFT := 1.0
const SPEED := 60.0
const SPIN_STEP := 0.05

var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x40000028       # spec flags & ~2; |= 2 after the warning
var dir := 1.0
var state := 0                # +0x318
var timer := 0.0              # +0x320 phase timer
var life_t := 0.0             # +0x324
var spin_t := 0.0             # +0x334
var spin_idx := 0             # +0x330
var burst_flag := false       # +0x329
var is_solid: Callable = Callable()
var find_target: Callable = Callable()   # (point, range) -> the living player's body point in the same room, or null (the owner's player records)
var busy := false             # +0x29d: the target search is armed (the shell clears it when a region reports a player)
const RANGE := 160.0
var spawn_shot: Callable = Callable()
var rng: RandomNumberGenerator = null
var piv: Node2D = null
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames
var _fx_done := false

# spec: {pos, power, flags, face_left}
static func make(spec: Dictionary, p_rng: RandomNumberGenerator = null) -> DllShotSoulFcDeath:
	var s := DllShotSoulFcDeath.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x4000002a)) & ~2
	s.dir = -1.0 if bool(spec.get("face_left", false)) else 1.0
	s.rng = p_rng if p_rng != null else RandomNumberGenerator.new()
	s._fx_mirror = s.rng.randi_range(0, 999) < 500
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotSoulFcDeath:
	var s := make(rec, e.get("rng"))
	if e.has_method("scythe_target"):
		s.find_target = e.scythe_target
	var cb = e.get("spawn_shot")
	if cb is Callable and cb.is_valid():
		s.spawn_shot = cb
		cb.call(s)
	elif e.get_parent() != null:
		e.get_parent().add_child(s)
	return s

func _ready() -> void:
	_build()

func _build() -> void:
	if spr != null:
		return
	z_index = DrawOrder.FRONT   # the DLL gives part 0 layer 5
	_sf = OpdLoader.load_object(OWN_DIR)
	_sf.set_animation_loop(ANIM, true)
	piv = Node2D.new()
	add_child(piv)
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(OWN_DIR)
	spr.centered = false
	spr.visible = false
	piv.add_child(spr)
	spr.frame_changed.connect(_place)
	spr.play(ANIM)
	_place()

func _place() -> void:
	if spr == null or spr.sprite_frames == null:
		return
	SpriteFlip.place(spr, _sf.get_meta("offsets")[spr.animation][spr.frame], dir < 0.0, 0.0)

func box_local() -> Rect2:
	_build()
	var bs := HitCheck.frame_boxes(_sf, ANIM, spr.frame)
	if bs.is_empty():
		return Rect2(-4, -5, 8, 8)
	var b := Rect2(bs[0].x, bs[0].y, bs[0].w, bs[0].h)
	if dir < 0.0:
		b.position.x = -(b.position.x + b.size.x)
	return b

func damaging() -> bool:   # flags bit 1 (set after the warning)
	return (flags & 2) != 0

func hit_rects() -> Array:   # damage to the player: only once flags bit 1 is set
	if dead or not harmful or not damaging() or state >= 6:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

# Rule 9: breakable (bit 3 = hurt box). The attack slot is the same handler as the contact slots: pop. Hittable while the hit box is on (also in the warning).
func hurt_rect() -> Rect2:
	return box_rect()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	_contact()
	return 0.0

func on_player_hit() -> void:   # vt+0x40
	_contact()

func _contact() -> void:   # 0x84412458: latch, state 6, hit box off
	if burst_flag or state >= 6:
		return
	burst_flag = true
	harmful = false
	vel = Vector2.ZERO
	_enter_pop()

func _enter_pop() -> void:   # state 6 (applied at once: the box is off from the contact on)
	state = 6
	vel = Vector2.ZERO
	spr.visible = false
	harmful = false
	_pop()
	state = 7

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	position += vel * dt   # AT-P3-3: base tick 0x824823a0 first (old v); the update below has no own move
	_update(dt)

func _update(dt: float) -> void:   # 0x84411cf8 -> 0x84411d10
	life_t += dt
	if life_t > LIFE and state < 6 and not burst_flag:
		_contact()
	spin_t += dt
	if spin_t >= SPIN_STEP:
		spin_t -= SPIN_STEP
		spin_idx = (spin_idx + 1) % 4
		piv.rotation = dir * float(spin_idx) * PI / 2.0
	match state:
		0:
			state = 1
		1:
			state = 2
			timer = 0.0
		2:
			timer += dt
			if timer < WARN:
				spr.visible = not spr.visible   # flickers every update
			else:
				spr.visible = true
				flags |= 2
				timer = 0.0
				busy = true   # search armed at its own point (range 160)
				state = 4
		3:   # after a drift: sits 1.0 s (shown, v = 0), then re-arms the search
			timer += dt
			if timer >= SIT:
				timer = 0.0
				busy = true
				state = 4
		4:
			if busy:
				timer += dt
				var t = _search()
				if t != null:   # the shell found a player: heading = unit(target point - own point) x 60
					busy = false
					var d: Vector2 = t - position
					vel = (d.normalized() if d.length() > 0.0001 else Vector2.ZERO) * SPEED
					timer = 0.0
					state = 5
				elif timer >= SIT:   # no answer for 1.0 s: random heading
					busy = false
					var a := rng.randf_range(0.0, TAU)
					vel = Vector2(cos(a), sin(a)) * SPEED
					timer = 0.0
					state = 5
		5:
			timer += dt
			if timer >= DRIFT:
				vel = Vector2.ZERO
				timer = 0.0
				state = 3
		7:
			if _fx_done:
				if fx != null:
					fx.visible = false
				state = 8
		8:
			_remove()

func _search() -> Variant:   # 0x82533fa0 regions of size 16 k (k = 1..10) around the point: the first ring that holds a living player in the scythe's room -> its body point
	if not find_target.is_valid():
		return null
	return find_target.call(position, RANGE)

func _pop() -> void:   # part 1 shown: FCcommon anim 2 once, random flip
	fx = DllPuff.new()   # co-op: a DllPuff child (enemy-script node) streams to clients as a world sprite (NetVisuals _world_root_ok)
	var fsf := OpdLoader.load_object(COMMON_DIR)
	fsf.set_animation_loop(POP_ANIM, false)
	fx.sprite_frames = fsf
	fx.material = OpdLoader.make_material(COMMON_DIR)
	fx.centered = false
	fx.z_index = 1
	add_child(fx)
	fx.frame_changed.connect(_place_fx)
	fx.animation_finished.connect(func() -> void: _fx_done = true)
	fx.play(POP_ANIM)
	_place_fx()


## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x84412458): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
