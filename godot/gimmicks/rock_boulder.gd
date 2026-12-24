# Rock boulder (shot class vtable 0x821ede38, ctor 0x82508b38, Update 0x82509048, tile contact 0x82509878), docs/gimmicks/Rock.md. Exe 0.0.2.4, CONFIRMED unless tagged.
# States: 0 appear (0.2 s), 1 fall, 2 roll, 3 break (one tick), 4 pieces fly, 5 removed. Life 25 s. Region (states 1 and 2 only): circle r 21, players only,
# percent attack power 10 flags 0x30001 = 10 % of max HP, 0.5 s re-hit. NOT breakable (CLAUDE.md rule 9: no target bit 8, no HP, stubs at vt+0x7c..0x88).
# Terrain: y >= 42 uses a body mover (box half 21, floor probe x offset -0.2 x 21 sign, approximation of 0x82484eb0 as in EnemyYorickSkull); above y 42 every frame
# is a flat contact (tile 3), so factor 1.0 there.
# Appear state: palette shifts 5 (0.1 s) then 6 (0.1 s) on every pixel (part shift 2 + int(10 x clock), clock starts 0.3), then the plain palette (fix 10).
# SE 0x101: one play of a non-loop cue per ground contact (handle kept in +0x194), stopped in the air and at the break (fix 12).
# Break pieces: one per part of OPD frame 10 via RockPieces.burst_parts (fix 9).
# Gaps: the 0.5 s re-hit is one gate for all players (the exe keeps it per player); the landing dust is the exe positional puff emitter (PlayerDust.spawn_at, fix 13).
class_name RockBoulder extends Node2D
const DIR := "res://assets/gimmicks/paobj"
const R := 21.0                 # region radius, probe offset 0x821c4518
const ACC := 133.333            # 0x829006d4
const MAX_SPEED := 400.0        # 0x821eb7e0
const LAND_DUST_SPEED := 80.0   # 0x821d64d0
const Y_LIMIT := 42.0           # 0x829382dc
const LIFE := 25.0
const SPIN := 2.73              # degrees per px (0x821f96f0)
const SLOPE_FACTOR := {1: 1.4, 2: 1.2, 3: 1.1}
const SLOPE_RUN := {1: 1.0, 2: 2.0, 3: 4.0}
const REHIT := 0.5
const SE_LAND := 0x100
const SE_ROLL := 0x101
const SE_BREAK := 0xfe
const FRAME_BALL := 8
const FRAME_BREAK := 10

var hit: StageHit = null
var state := 0
var life := 0.0
var clock := 0.3
var speed := 0.0
var vel := Vector2.ZERO
var factor := 2.0
var dir0 := -1.0                # +0x180 spawn direction x
var dir := Vector2.LEFT         # +0x188
var probe_x := -R               # +0x34
var first_contact := true       # +0x190
var airborne := true            # +0x10c
var was_air := false            # +0x1e4
var angle := 0.0                # deg
var rolling_sound := false
var roll_handle: AudioStreamPlayer2D = null   # SE 0x101 instance (limit 1)
var _sf: SpriteFrames = null
var _mat_plain: Material = null
var _mat_shift := {}            # appear-state palette shift (5, 6) -> material
var rehit_t := 0.0
var flags := 0x30001
var player_rehit := 0.5   # 0x823c4c40 re-hit 0.5 s (0x829006d8) = the victim's re-hit time (PlayerDamage re-hit list)
var atk := 10.0
var harmful := false
var dead := false
var pieces: RockPieces = null
var spr: Sprite2D = null
var _tex := {}

static func spawn(so: Node, at: Vector2, dir_x: int) -> RockBoulder:
	var b := RockBoulder.new()
	b.position = at
	b.dir0 = 1.0 if dir_x > 0 else -1.0
	b.dir = Vector2(b.dir0, 0.0)
	b.probe_x = R * b.dir0
	b.hit = so.hit
	so.add_child(b)
	if "bones" in so:
		so.bones.append(b)
	return b

func _ready() -> void:
	z_index = DrawOrder.WEAPON + 1   # over players (depth 20131 > 15000 + slot)
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	for fi in [FRAME_BALL, FRAME_BREAK]:
		var f = data.frames[fi]
		_tex[fi] = {"tex": load(DIR + "/" + f.png), "off": Vector2(f.ox, f.oy)}
	_sf = OpdLoader.load_object(DIR)
	_mat_plain = OpdLoader.make_material(DIR)
	for sh in [5, 6]:
		var m := OpdLoader.make_material(DIR)
		if m != null:
			m.set_shader_parameter("palette_offset", sh)
			m.set_shader_parameter("shift_all", true)
		_mat_shift[sh] = m
	spr = Sprite2D.new()
	spr.material = _mat_shift.get(5, _mat_plain)
	spr.centered = false
	add_child(spr)
	_frame(FRAME_BALL)

func _frame(fi: int) -> void:
	var t: Dictionary = _tex[fi]
	spr.texture = t.tex
	spr.offset = t.off
	spr.set_meta("frame", fi)

func _physics_process(dt: float) -> void:
	if not dead:
		step(minf(dt, Player.DT_MAX))

# ---- terrain ----
func _type(p: Vector2) -> int:
	return hit.type_at(floori(p.x) >> 4, floori(p.y) >> 4) if hit != null else 0

func _solid(p: Vector2) -> bool:
	return hit != null and hit.solid(floori(p.x), floori(p.y))

func _wall(p: Vector2) -> bool:
	var t := _type(p)
	return t & 2 != 0 and t & 0xc0 == 0 and _solid(p)

func _mover(dt: float) -> void:   # 0x82484eb0 (shared: ShellMover)
	var r := ShellMover.run(hit, Callable(), position, vel, dt, Vector4(probe_x * -0.2, R, R, 0))
	position = r.pos
	airborne = r.airborne
	if not airborne:
		_contact(r.type)

func _contact(t: int) -> void:   # vt+0x6c 0x82509878
	if t & 0xc0 == 0:
		factor = 1.0
		var x := dir0 if first_contact else dir.x
		dir = Vector2(x, 0.0).normalized()
		return
	first_contact = false
	if t & 2 != 0:   # ceiling slope
		factor = 0.0
		_start_break()
		return
	var sg := -1.0 if t & 4 != 0 else 1.0
	var k := t >> 6
	factor = SLOPE_FACTOR.get(k, 1.0)
	dir = Vector2(SLOPE_RUN.get(k, 1.0) * sg, 1.0).normalized()

# ---- tick ----
func step(dt: float) -> void:
	life += dt   # pre-step 0x82508f00
	if life > LIFE and state < 3:
		state = 5
	position += vel * dt   # base update 0x824823a0
	_update(dt)
	if state >= 5:
		return
	if position.y >= Y_LIMIT:
		_mover(dt)
	else:
		_contact(3)
	harmful = state == 1 or state == 2
	rehit_t = maxf(rehit_t - dt, 0.0)

func _update(dt: float) -> void:   # 0x82509048
	match state:
		0:
			clock += dt
			if clock >= 0.5:
				clock = 0.3
				state = 1
				spr.material = _mat_plain
			else:
				spr.material = _mat_shift.get(2 + int(10.0 * clock), _mat_plain)   # 5 then 6
		1:
			speed = minf(speed + ACC * factor * dt, MAX_SPEED)
			vel = Vector2(0.0, speed)
			if not airborne:
				if speed >= LAND_DUST_SPEED:
					_dust(5)
				state = 2
				factor = 1.0
				speed = 0.0
				vel = Vector2.ZERO
				SePlayer.play(SE_LAND, position)
				_roll_se()
		2:
			var heading: Vector2
			if not airborne:
				_roll_se()
				heading = dir
				if was_air:
					_dust(0)
					was_air = false
			else:
				heading = Vector2(dir.x, 1.3)
				_stop_roll_se()
				was_air = true
			heading = heading.normalized()
			speed = minf(speed + ACC * factor * dt, MAX_SPEED)
			var wall := false
			if dir0 <= 0.0:
				wall = hit != null and hit.edge_l(floori(position.x + 1.2 * probe_x), floori(position.y), true) != 0
			else:
				wall = hit != null and hit.edge_r(floori(position.x + 1.2 * probe_x), floori(position.y), true) != 0
			if wall:
				_stop_roll_se()
				SePlayer.play(SE_BREAK, position)
				_start_break()
				return
			vel = heading * speed
			angle = fmod(angle + speed * dt * dir0 * SPIN + 360.0, 360.0)
			spr.rotation = deg_to_rad(angle)   # Godot rotation = -exe angle; the exe angle runs -2.73 deg/px x sign
		3:
			_burst()
			state = 4
		4:
			if pieces == null or not is_instance_valid(pieces):
				state = 5
	if state == 5:
		_remove()

# SE 0x101 (fix 12): one play of a non-loop cue per ground contact; the handle is kept until a stop (air, break, removal), no replay.
func _roll_se() -> void:
	if rolling_sound:
		return
	roll_handle = SePlayer.play_loop(SE_ROLL, position)
	rolling_sound = true

func _stop_roll_se() -> void:
	SePlayer.stop(roll_handle)
	roll_handle = null
	rolling_sound = false

func _exit_tree() -> void:   # a loop voice must not outlive its owner (audit 2026-11-28)
	SePlayer.stop(roll_handle)

func _start_break() -> void:
	_stop_roll_se()
	speed = 0.0
	vel = Vector2.ZERO
	clock = 1.0
	_frame(FRAME_BREAK)
	spr.rotation = deg_to_rad(angle)
	state = 3

func _burst() -> void:   # 0x82378fa0: pieces fly against the roll direction: (-heading.x, -1.3 heading.y)
	var h := dir
	spr.visible = false
	pieces = RockPieces.burst_parts(get_parent(), _sf, DIR, FRAME_BREAK, _mat_plain, position, Vector2(-h.x, -1.3 * h.y), hit, 120.0, 400.0)

func _remove() -> void:
	dead = true
	harmful = false
	if get_parent() != null and "bones" in get_parent():
		get_parent().bones.erase(self)
	queue_free()

# Landing dust 0x825099d8: the positional puff emitter (PlayerDust.spawn_at) at the boulder's bottom (x, y + 21); kind 5 = a pair spreading both ways, kind 0 = one puff.
func _dust(kind: int) -> void:
	PlayerDust.spawn_at(get_parent(), position + Vector2(0, R), kind, dir0, 1.2, 1.5)

# ---- player hit region (vt+0x78 0x82508fa0): circle r 21, flags 0x30001, power 10, only in states 1 / 2 ----
func hit_rects() -> Array:
	if not harmful or rehit_t > 0.0:
		return []
	return [Rect2(position - Vector2(R, R), Vector2(R, R) * 2.0)]

func hits_rect(r: Rect2) -> bool:   # exact circle / rect test
	if not harmful or rehit_t > 0.0:
		return false
	var c := Vector2(clampf(position.x, r.position.x, r.end.x), clampf(position.y, r.position.y, r.end.y))
	return c.distance_to(position) < R

func on_player_hit() -> void:
	rehit_t = REHIT
