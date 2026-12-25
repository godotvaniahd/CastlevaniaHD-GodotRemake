# DLL shot (type 0, id 0x4b) = `dllshotSoulFCmedusa` (Origins/dll/shot, base 0x84300000, Init 0x84311ad0 / Update 0x84311d28), the snakes DLL_FCmedusa throws at
# the start of every flight (docs/enemies/DLL_FCmedusa.md "Shots"). Attack role only (spec word != 0); the player-soul role is not read / not built.
# Own sprite list 0 = p_FCmedusa.opd (anim 2 `snake`, frames 3 / 4, 9 ticks each, 16 x 16 art, box (-5, -8, 12 x 8)), FCcommon (anim 2 fire small = the pop).
# Init: state 1 (fall), part 0 anim 2 looped, layer 5, part 1 = pop, hidden, random flip, dir = -1 when the spec facing flag (+0x18) is set else +1 (CONFIRMED pass 3: the BOSS negates
# the x of the flag-1 spec itself, the spec velocity is used as is); wall probes (-4, -8) / (4, -8), floor probe at the point (0, 0). Update: life clock 3.0 s -> pop. State 1 (fall):
# vy += 640 dt (vx kept from the spec); a wall on the move side (dir >= 0: right probe, else left) -> pop, also while falling; else a floor result != 0 -> y += result (snapped onto the
# floor), vy 0, floor probe -> (0, 8), state 0. State 0 (crawl): vx = dir x 90; a wall on the move side -> pop; no floor result -> vx 0, probe (0, 0), state 1; floor found -> y += 8 + result
# EVERY update (follows slopes and steps). Pop request (contact, wall, 3 s life): latch, v 0, hit box off at once; the NEXT update is state 4 (v 0, body hidden, pop shown) -> 5 (waits its anim
# end) -> 6 (removed the update after). Contacts (all three slots 0x84312388): the first contact of any kind (player touch or player attack) pops it. Rule 9: BREAKABLE YES (flag bit 3 of
# 0x4000800a, the contact handler). Probes (CONFIRMED 2026-11-14, the shot shell update 0x82490310 before DLL vt+0x24): floor 0x823c2d80 = StageHit.floor_ofs -> +0x234, left wall 0x823c2468 =
# edge_l -> +0x23c, right wall 0x823c2720 = edge_r -> +0x240, each at (int)(x + probe x), (int)(y + probe y); the shell then moves the shot by its velocity. Without a StageHit (unit tests)
# the walls fall back to point tests on is_solid.
class_name DllShotSoulFcMedusa extends DllShotBase
const OWN_DIR := "res://assets/enemies_dlc/02/dll_fcmedusa/fcmedusa"
const COMMON_DIR := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const ANIM := "a002"          # `snake`
const POP_ANIM := "a002"      # FCcommon anim 2 "fire small"
const LIFE := 3.0
const GRAVITY := 640.0
const CRAWL := 90.0
const WALL_DX := 4.0         # wall probes (+-4, -8)
const WALL_DY := -8.0

var vel := Vector2.ZERO
var atk := 0.0
var flags := 0x4000800a
var dir := 1.0
var state := 1                # +0x318: 1 fall, 0 crawl, 4 pop, 5 waits the pop anim, 6 removal
var life_t := 0.0             # +0x320
var burst_flag := false       # +0x329 latch
var pop_req := false          # +0x328 pop request (taken by the next update)
var is_solid: Callable = Callable()
var stage_hit = null          # the owner's StageHit (floor probe 0x823c2d80), null = point tests on is_solid
var floor_dy := 0.0           # floor probe offset: 0 while falling, 8 while crawling
var spawn_shot: Callable = Callable()
var spr: AnimatedSprite2D = null
var _sf: SpriteFrames
var _fx_done := false

# spec: {pos, vel (as pushed by the boss), power, flags, mirror (the spec byte +0x18 facing flag: 1 -> dir -1)}
static func make(spec: Dictionary, p_rng: RandomNumberGenerator = null) -> DllShotSoulFcMedusa:
	var s := DllShotSoulFcMedusa.new()
	s.position = spec.get("pos", Vector2.ZERO)
	s.atk = float(spec.get("power", 0.0))
	s.flags = int(spec.get("flags", 0x4000800a))
	s.vel = spec.get("vel", Vector2.ZERO)   # the boss already negated x for the flag-1 snake
	s.dir = -1.0 if bool(spec.get("mirror", false)) else 1.0   # the facing flag: set -> -1
	var r := p_rng if p_rng != null else RandomNumberGenerator.new()
	s._fx_mirror = r.randi_range(0, 999) < 500
	return s

static func emit(e: Node2D, rec: Dictionary) -> DllShotSoulFcMedusa:
	var s := make(rec, e.get("rng"))
	if "is_solid" in e:
		s.is_solid = e.is_solid
	if "hit" in e:
		s.stage_hit = e.hit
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
	spr = StepSprite.new()
	spr.sprite_frames = _sf
	spr.material = OpdLoader.make_material(OWN_DIR)
	spr.centered = false
	add_child(spr)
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
		return Rect2(-5, -8, 12, 8)
	var b := Rect2(bs[0].x, bs[0].y, bs[0].w, bs[0].h)
	if dir < 0.0:
		b.position.x = -(b.position.x + b.size.x)
	return b

func hit_rects() -> Array:
	if dead or not harmful or state >= 4:
		return []
	var b := box_local()
	return [Rect2(position + b.position, b.size)]

func hurt_rect() -> Rect2:   # rule 9
	return box_rect()

func take_player_hit(_power: float, _flags: int, _from: Vector2, _kick := false) -> float:
	_contact()
	return 0.0

func on_player_hit() -> void:
	_contact()

func _contact() -> void:   # 0x84312388 / the life and wall pops: pop request +0x328, latch +0x329, v 0, hit box off (vt+0x19c(0)); the pop itself is the next update's state 4
	if burst_flag or state >= 4:
		return
	burst_flag = true
	pop_req = true
	harmful = false
	vel = Vector2.ZERO

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

func _floor_result(dy: float) -> int:   # host floor probe at (point + (0, dy)): <= 0, the offset that lifts the point out of the floor, 0 = no floor
	var p := position + Vector2(0.0, dy)
	if stage_hit != null:
		return stage_hit.floor_ofs(int(p.x), int(p.y), false, true)
	if not _solid(p):
		return 0
	var n := 0
	while _solid(Vector2(p.x, p.y - float(n))) and n < 17:
		n += 1
	return -n

func _wall_on_move_side() -> bool:   # dir >= 0: the right probe (4, -8) = 0x823c2720 edge_r -> +0x240, else the left probe (-4, -8) = 0x823c2468 edge_l -> +0x23c
	var sx := WALL_DX if dir >= 0.0 else -WALL_DX
	var p := position + Vector2(sx, WALL_DY)
	if stage_hit != null:   # the shot shell 0x82490310 probes (int)(x + ofs), (int)(y + ofs)
		return (stage_hit.edge_r(int(p.x), int(p.y), true) if dir >= 0.0 else stage_hit.edge_l(int(p.x), int(p.y), true)) != 0
	return _solid(p)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	if dead:
		return
	_build()
	position += vel * dt   # DLC shot frame order (souls pass 7): the base tick 0x824823a0 moves by the previous update's v BEFORE the DLL update
	_update(dt)

func _update(dt: float) -> void:   # 0x84311d28 (the host moved the shot by its velocity before it)
	if pop_req:   # the request of the previous update (+0x328) -> state 4
		pop_req = false
		state = 4
	life_t += dt
	if life_t > LIFE and state < 4 and not burst_flag:
		_contact()
	match state:
		4:   # pop: v 0, body hidden, pop part shown
			vel = Vector2.ZERO
			spr.visible = false
			_pop()
			state = 5
		5:   # waits for the pop anim end
			if _fx_done:
				if fx != null:
					fx.visible = false
				state = 6
		6:   # removal (vt+0x158)
			_remove()
			return
		1:   # fall
			vel.y += GRAVITY * dt
			vel = shell_cap(vel)
			if _wall_on_move_side():   # a wall on the move side pops it, also while falling
				_contact()
			else:
				var r := _floor_result(floor_dy)
				if r != 0:
					position.y += floor_dy + float(r)   # snapped onto the floor; vx stays (state 0 sets it next update)
					vel.y = 0.0
					floor_dy = 8.0
					state = 0
		0:   # crawl
			vel.x = dir * CRAWL
			var r := _floor_result(floor_dy)
			if _wall_on_move_side():
				_contact()
			elif r == 0:   # no floor under it: falls
				vel.x = 0.0
				floor_dy = 0.0
				state = 1
			if r != 0:
				position.y += floor_dy + float(r)   # follows slopes and steps: y += 8 + result every update (also on the popping update)

func _pop() -> void:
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


## SH-G3 (shield.md "Shot guard reaction", CONFIRMED DLL vt+0x40 0x84312388): the shot touched Alucard's guard region.
func on_guarded() -> void:
	on_player_hit()
