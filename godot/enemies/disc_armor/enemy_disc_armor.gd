# Disc Armor ("disk00") per docs/enemies/disk00.md (vtable 0x821e3338, Think 0x822dae38, state entry 0x822daef0, sensor 0x822dc150, wall / ledge probe 0x822dc6a8,
# death 0x822db7f8, OnDeath 0x822dbea8, Draw 0x822dbcf8). An armour that walks at 28 px/s, keeps 64..128 px from the player and throws a spinning disc
# (DiscArmorDisc) that lands near the player, grinds on the floor and flies back to its hand. On death the 16 parts of the shown frame fall straight down
# at 80..120 px/s and each vanishes in a fire spark when it reaches the floor.
# Position = the exe object point = the frame origin (pivot (0, 0)) at the feet: the body box is y -60..+1, mirror axis x = 0; the art faces LEFT, flip 2 = faces
# right. set.dat flag is not read (Init picks the facing with rand(-10, 10) <= 0 -> right); set.dat param bit 0 = +0xf3b1 (a stationary thrower).
# Hooks (stage_objects): is_solid, hit (StageHit), staged (first-frame exe drop: floor probe (0, 0) -> EXE_DROP 1), spawn_shot (the disc joins the stage's bones).
class_name EnemyDiscArmor extends EnemyBase

const S_IDLE := 0
const S_WALK := 1
const S_BACK := 2
const S_THROW := 3
const S_DEATH := 6
const S_GONE := 7

const WALK_SPEED := 28.0               # 0x821dd938
const POLL := 0.4                      # 0x828f65d8
const IDLE_FIRST := 4.0                # 1.0 x 4.0 (0x82102fdc x 0x821c070c); x 0.3 (0x821c1240) with the param
const IDLE_FIRST_PARAM := 1.2
const IDLE_TURN := 4.0                 # idle seconds before it turns round and walks (0x821c070c)
const WALK_TIME := 4.0                 # state 1 timer [1] (0x821dbabc)
const BACK_TIME := 2.0                 # state 2 timer [1] (0x828f65dc)
const NEAR := 64.0                     # 0x821d6c94
const FAR := 128.0                     # 0x828f65e0
const SEE_RANGE := 256.0               # 0x821d9a34
const EYE_DY := 16.0                   # sensor ray starts 16 px above the object point (0x821f89f0)
const WALL_DY := 40.0                  # wall probe height (0x821f8910 / 0x821f8914)
const LEDGE_STEP := 7.0                # ledge probes y + 7, +14, +21 (0x821f8b80, 0x821d87bc)
const STILL_FRAMES := [7, 8, 11, 12, 13]   # walk frames with speed 0 (anim 1)
const THROW_FRAME := 21                # anim 2 frame that releases the disc
const ANIM_IDLE := 0
const ANIM_WALK := 1
const ANIM_THROW := 2
const ANIM_CATCH := 3
const BACK_MODE := 2                  # state 2 starts the walk anim with the last argument of 0x8225cec0 = 2 (listing 0x822db07c, r23): part +0x4c = 2 = play BACKWARDS at normal speed
const FALL_MIN := 80.0                 # death parts: frand(80, 120) px/s straight down (0x821d64d0, 0x821c3110)
const FALL_MAX := 120.0
const SPARK_DX := 24.0                 # landing spark x +- 24 (0x821d62b0, 0x821cba90)
const SE_CATCH := 0xc5
const SE_DEATH := 0x55
const FEET := 0.0                      # floor probe (0, 0): box bottom (+1) - 1

var param := 0                         # set.dat param, +0xf3b1 = param & 1
var spawn_shot: Callable = Callable()  # stage hook: adds the disc to the stage and its bones
var on_se: Callable = Callable()
var staged := false

var next := 0                          # +0xf3a8 (-1 none)
var sub := -1                          # +0xf3ac
var cur_anim := 0                      # +0xf3b4
var t: Array = [0.0, 0.0, 0.0]         # +0xf3cc vector
var seen := false                      # +0xf3b0
var ty_pos := Vector2.ZERO             # +0xf3b8 / +0xf3bc target point
var disc: DiscArmorDisc = null         # +0xf3c0
var dying := false                     # +0x1d2
var pieces: Array = []                 # {pos, vy, landed, node}
var landed_seen := 0
## the set.dat point is the exe position = the frame origin at the feet (pivot (0, 0)); Init 0x822dabc8 floor probe (0, box bottom - 1 = 0) -> EXE_DROP 0
func place_at(set_point: Vector2) -> void:
	position = set_point
	staged = true   # the stage runs the exe's first-frame drop (StageObjects.EXE_DROP)

func _init() -> void:
	art_dir = -1
	exe_terrain = EnemyTerrain.new()   # BT-3: the base terrain step (EnemyBase._terrain_frame); the exe point = the position (frame origin at the feet)

func _pivot_x() -> float:
	return 0.0

func _stationary() -> bool:
	return (param & 1) != 0

func _se(id: int) -> void:
	if on_se.is_valid():
		on_se.call(id, position)
	else:
		SePlayer.play(id, position)

func _tile(x: int, y: int) -> int:   # 0x823c31d8
	if hit != null:
		return hit.tile_px(x, y)
	return 3 if _solid(Vector2(x, y)) else 0

# Init 0x822dabc8: anim f3b4 (0) looped, facing = rand(-10, 10) <= 0 -> flip 2 (right), probes: top (0, -59), floor (0, 0), gravity on; ctor: state 0 / next 0.
func _init_state() -> void:
	facing = 1 if rng.randi_range(-10, 9) <= 0 else -1
	if not staged:
		position.y = BodyProbe.drop_to_floor(_solid, position + Vector2(0, FEET)) - FEET
	exe_terrain.clear()
	exe_terrain.add_head(Vector2(0.0, -59.0))   # inline head (0, box top + 1)
	exe_terrain.add_foot(Vector2(0.0, 0.0))   # 0x82243ac0 (0, box bottom - 1); +0x11d = 1 at the state entry 0x822daef0
	state = S_IDLE
	next = S_IDLE
	sub = -1
	cur_anim = ANIM_IDLE
	play(ANIM_IDLE, true)
	spr.backwards = false

func boxes() -> Array:
	if state >= S_DEATH:
		return []
	return super.boxes()

func hurt_boxes() -> Array:
	return [] if state >= S_DEATH else super.hurt_boxes()

func contact_boxes() -> Array:
	return [] if state >= S_DEATH else super.contact_boxes()

# 0x822dc058: face the target (flip 2 = right when me.x - target.x <= 0).
func _face_target() -> void:
	facing = 1 if position.x - ty_pos.x <= 0.0 else -1

# ---- state entry 0x822daef0
func _enter(s: int) -> void:
	vel = Vector2.ZERO   # +0x80 = 0
	var anim := -1
	var loop := false
	var rate := 1.0
	var mode := 1
	t = []
	match s:
		S_IDLE:
			t = [IDLE_FIRST_PARAM if _stationary() else IDLE_FIRST, 2.0, 0.0]
			anim = ANIM_IDLE
			loop = true
		S_WALK:
			t = [POLL, WALK_TIME]
			anim = ANIM_WALK
			loop = true
		S_BACK:
			t = [POLL, BACK_TIME]
			anim = ANIM_WALK
			loop = true
			mode = BACK_MODE
			_face_target()
		S_THROW:
			sub = 0
			anim = ANIM_THROW
			_face_target()
		S_DEATH:
			sub = 3
			_release_disc()   # 0x822db0bc: 0x82487e28 -> the disc falls (mode 3) or, when held back, is removed
		_:
			pass
	next = -1
	state = s
	if dying and s != S_DEATH and s != S_GONE:
		next = S_DEATH
	if s == S_GONE:
		removed = true
		visible = false
		return
	if anim >= 0 and anim != cur_anim:
		play(anim, loop, rate)
		spr.backwards = mode == 2   # the anim start 0x8225cec0 writes part +0x4c (1 forward, 2 backwards) on every restart
		cur_anim = anim

func _free_disc() -> void:   # Godot-only reset
	if disc != null and is_instance_valid(disc):
		disc.free_now()
	disc = null

# 0x82487e28(+0xf3c0): the disc's vt+0x5c (+0x16d), handle cleared; the disc lives on (mode 3 knocked fall) or removes itself (mode 2).
func _release_disc() -> void:
	if disc != null and is_instance_valid(disc):
		disc.release()
	disc = null

func _disc_alive() -> bool:
	return disc != null and is_instance_valid(disc) and not disc.gone and not disc.dead

func _exit_tree() -> void:
	_release_disc()   # destructor 0x822daa60: 0x82487e28

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if petrified:   # driver 0x822dad18: a stoned armour releases the disc (0x82487e28)
		_release_disc()

# ---- Think 0x822dae38
func _think(dt: float) -> void:
	if next != -1:
		_enter(next)
		if removed:
			return
	_sense()
	match state:
		S_IDLE: _idle(dt)
		S_WALK, S_BACK: _walk(dt)
		S_THROW: _throw()
		S_DEATH: _dying(dt)

# ---- sensor 0x822dc150: target point, same room, 1 px line from 16 px above the object point to the target (any tile stops it), within 256 px
func _sense() -> void:
	ty_pos = _tp()
	seen = false
	if not (ty_pos.x > 0.00001 or ty_pos.y > 0.00001):
		return
	var eye := position + Vector2(0.0, -EYE_DY)
	if hit != null and hit.room_px(ty_pos) != hit.room_px(eye):
		return
	var dist := position.distance_to(ty_pos)
	var u := (ty_pos - eye)
	u = u.normalized() if u.length() > 0.0 else u
	var acc := 0.0
	var p := eye
	if acc < dist:
		while true:
			p += u
			if _tile(int(p.x), int(p.y)) != 0:
				return
			acc += u.length()
			if dist <= acc:
				break
	if dist <= SEE_RANGE:
		seen = true

# 0x822dbef0
func _dist() -> float:
	return position.distance_to(ty_pos)

# ---- 0 idle 0x822db180
func _idle(dt: float) -> void:
	t[0] -= dt
	t[1] -= dt
	if 0.0 <= t[0]:
		return
	t[0] = POLL
	if not seen:
		t[2] += POLL
		if _stationary():
			return
		if t[2] <= IDLE_TURN:
			return
		facing = -facing
		if next == -1:
			next = S_WALK
		return
	if not _stationary():
		var d := _dist()
		if d < NEAR:
			if next == -1:
				next = S_BACK
			return
		if d > FAR:
			_face_target()
			if next == -1:
				next = S_WALK
			return
	else:
		_face_target()
	if next == -1:
		next = S_THROW

# ---- 1 walk toward / 2 walk away 0x822db318
func _walk(dt: float) -> void:
	t[0] -= dt
	t[1] -= dt
	if 0.0 <= t[1]:
		var s := (1.0 if facing > 0 else -1.0) * WALK_SPEED
		if state == S_BACK:
			s = -s
		if _walk_frame() in STILL_FRAMES:
			s = 0.0
		vel.x = s
		if _blocked():
			facing = -facing
			vel.x = -vel.x
			t[1] = WALK_TIME
			return
		if 0.0 <= t[0]:
			return
		t[0] = POLL
		if not seen:
			return
		var d := _dist()
		if FAR <= d or d <= NEAR:
			return
		if next == -1:
			next = S_THROW
	else:
		if next == -1:
			next = S_IDLE

func _walk_frame() -> int:   # 0x823d4098(player, 1): the frame of anim 1 at the sprite clock
	if spr.animation != &"a001":
		return -1
	var steps: Array = sf.get_meta("steps")["a001"]
	return int(steps[spr.frame]) if spr.frame < steps.size() else -1

func _frame_id() -> int:
	var steps: Dictionary = sf.get_meta("steps")
	if not steps.has(spr.animation):
		return -1
	var a: Array = steps[spr.animation]
	return int(a[spr.frame]) if spr.frame < a.size() else -1

# 0x822dc6a8: a wall edge at the leading body-box edge, 40 px above the feet, or no ground at the object x within 7 / 14 / 21 px below
func _blocked() -> bool:
	var fr = sf.get_meta("frames")[_frame_id()]
	var b = fr.boxes[0]
	var x0: float = float(b.x)
	var x1: float = float(b.x + b.w)
	if facing > 0:   # mirrored about the object x
		var tmp := x0
		x0 = -x1
		x1 = -tmp
	var left := (facing < 0) if state == S_WALK else (facing > 0)
	var wall := 0
	if left:
		var px := int(x0 + position.x)
		wall = hit.edge_l(px, int(position.y - WALL_DY), true) if hit != null else (1 if _solid(Vector2(px, position.y - WALL_DY)) else 0)
	else:
		var px := int(x1 + position.x)
		wall = hit.edge_r(px, int(position.y - WALL_DY), true) if hit != null else (-1 if _solid(Vector2(px, position.y - WALL_DY)) else 0)
	if wall != 0:
		return true
	var py := position.y + LEDGE_STEP
	for i in 3:
		if _tile(int(position.x), int(py)) != 0:
			return false
		py += LEDGE_STEP
	return true

# ---- 3 throw 0x822db568
func _throw() -> void:
	match sub:
		0:
			if spr.animation == &"a002" and _frame_id() == THROW_FRAME:
				sub = 1
				_spawn_disc()
		1:
			if _disc_alive():
				if not disc.returned:
					return
				_release_disc()   # 0x822db6a4: the returned (mode 2) disc removes itself on its next tick
			disc = null
			cur_anim = ANIM_CATCH
			play(ANIM_CATCH, false)
			spr.backwards = false
			sub = 2
			_se(SE_CATCH)
		2:
			if anim_finished():
				var n := S_IDLE
				if not _stationary():
					n = S_BACK if rng.randi_range(-10, 9) <= 0 else S_IDLE
				if next == -1:
					next = n

# Aux update 0x822dad70: the disc at the hand (part 0), thrown the way the sprite faces (flip 0 = left).
func _spawn_disc() -> void:
	var d := DiscArmorDisc.make(position, facing < 0, atk, asset_dir, spr.material)
	d.hit = hit
	d.is_solid = is_solid
	d.on_se = on_se
	disc = d
	if spawn_shot.is_valid():
		spawn_shot.call(d)
	elif get_parent() != null:
		get_parent().add_child(d)

# ---- 6 death 0x822db7f8: sub 3 makes one record per part of the shown frame; sub 4 drops them
func _dying(dt: float) -> void:
	if sub == 3:
		_make_pieces()
		_se(SE_DEATH)
		sub = 4
	if sub != 4:
		return
	var landed := 0
	for p in pieces:
		if p.landed:
			landed += 1
			continue
		p.pos.y += p.vy * dt
		var fl := hit.floor_ofs(int(p.pos.x), int(p.pos.y), false, true) if hit != null else (-1 if _solid(p.pos) else 0)
		if fl != 0:
			p.landed = true
			_landing_spark(p.pos)
	_place_pieces()
	if landed == pieces.size() and next == -1:
		next = S_GONE

func _make_pieces() -> void:
	var fid := _frame_id()
	if fid < 0:
		return
	var fr = sf.get_meta("frames")[fid]
	var mir := facing != art_dir
	spr.visible = false
	for k in fr.parts.size():
		var pr: Array = fr.parts[k]
		var c := Vector2(float(fr.ox) + float(pr[0]) + float(pr[2]) * 0.5, float(fr.oy) + float(pr[1]) + float(pr[3]) * 0.5)   # centre about the object origin
		if mir:
			c.x = -c.x
		var node := Sprite2D.new()
		node.texture = OpdLoader.held("%s/frames/%03d_p%d.png" % [asset_dir, fid, k]) as Texture2D
		node.material = spr.material
		node.centered = true
		node.flip_h = mir
		add_child(node)
		pieces.append({"pos": position + c, "vy": rng.randf_range(FALL_MIN, FALL_MAX), "landed": false, "node": node})
	_place_pieces()

func _place_pieces() -> void:
	for p in pieces:
		var n: Sprite2D = p.node
		n.visible = not p.landed
		n.position = Vector2(int(p.pos.x), int(p.pos.y)) - position   # 0x823d5008 draws at int positions

# a p_com00 fire spark (0x8222d4d0 type 0) at x +- 24: velocity (0, -5), acceleration (0, -frand(100, 400))
func _landing_spark(at: Vector2) -> void:
	var par := get_parent()
	if par == null:
		return
	var f := FxSprite.spark(par, 0, at + Vector2(rng.randf_range(-SPARK_DX, SPARK_DX), 0.0))
	if f != null:
		f.vel = Vector2(0.0, -5.0)
		f.accel = Vector2(0.0, -rng.randf_range(100.0, 400.0))

# OnDeath 0x822dbea8: base OnDeath, then next state 6 unless one is pending.
func _on_death() -> void:
	dying = true
	if next == -1:
		next = S_DEATH

func _reset() -> void:
	dying = false
	exe_terrain.clear()
	exe_terrain.add_head(Vector2(0.0, -59.0))   # inline head (0, box top + 1)
	exe_terrain.add_foot(Vector2(0.0, 0.0))   # 0x82243ac0 (0, box bottom - 1); +0x11d = 1 at the state entry 0x822daef0
	state = S_IDLE
	next = S_IDLE
	sub = -1
	_free_disc()
	for p in pieces:
		p.node.queue_free()
	pieces.clear()
	spr.visible = true
	cur_anim = ANIM_IDLE
	play(ANIM_IDLE, true)
	spr.backwards = false
	_first = true
