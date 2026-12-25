# Ceiling base class (shared by ceilingGuillotine / ceilingEgypt / ceilingPocky): base ctor 0x8239cde8 (vtable 0x821e6b80, abstract), Init 0x8239cf58,
# Update 0x8239d2b8, region slot 0x8239d138, message handler 0x8239d640. docs/gimmicks/ceilingGuillotine.md "Ceiling base class". Exe 0.0.2.4, CONFIRMED.
# set.dat: p0 = mode (0 message, 1 timer: p1 f32 = wait s, 2 zone: p1..p4 ints = rect (p1, p2)..(p3, p4) in world px); x / y = placement, top = y + vt+0xac.
# ceiling = snapCeil(x, y, 0) - 1, floor = snapFloor(x, y + 16, 0), max drop = floor - top. Falls at 800 px/s^2, bounces at -0.5 x the impact speed, rests 1.5 s,
# rises at 80 px/s, waits 1.0 s, re-arms. One neutral hurt box (flags 0x30081, power 10 = 10 % max HP, re-hit 0.5 s) from arming on; no solid box; not breakable.
# Subclass hooks (the exe's vtable slots): _top_offset (+0xac), _flags (+0xb0), _pose (+0xa0, the region box), _on_armed (+0x78), _on_fall_start (+0x7c),
# _on_land1 (+0x80), _on_land2 (+0x84), _on_rise_start (+0x88), _on_rise_end (+0x8c), _on_rearmed (+0x90).
# snapCeil / snapFloor third argument 0 = no search limit (read from 0x82377178 / 0x82377208, CONFIRMED); the surface heights are the exe helpers StageObjects.snap_ceil / snap_floor with limit 0 (fix 7, 2026-12-06). The update gap (states 0 / 1 take two steps before the
# timer starts counting) is kept; state 1 also waits for the stage start (vt+0x50, StageObjects.on_stage_start), so a timer ceiling drops p1 s after the stage start.
class_name GimmickCeiling extends Node2D

const GRAVITY := 800.0           # 0x821d64c4
const BOUNCE := 0.5              # vt+0xa8 0x8239d690
const RISE_SPEED := 80.0         # 0x821d64d0
const FLOOR_WAIT := 1.5          # 0x821c67c8
const TOP_WAIT := 1.0
const REHIT := 0.5               # vt+0xb8 0x8239d6b0
const POWER := 10.0              # vt+0xb4 0x82464fe0
const BASE_FLAGS := 0x30081      # vt+0xb0 0x8239d6a0
const DIR := "res://assets/gimmicks/needleCeil/"
const COM := "res://assets/fx/common/com00"

var state := 0                   # +0xe4
var started := false             # stage_start() called (vt+0x50 "stage not started" false)
var clock := 0.0                 # +0xe8
var mode := 0                    # +0xec
var wait := 0.0                  # +0xf0
var zone := Rect2()              # +0xf8..+0x104
var local_in_zone := false       # +0xf4
var speed := 0.0                 # +0x114
var drop := 0.0                  # +0x118
var max_drop := 0.0              # +0x11c
var ceiling_y := 0.0             # +0x120
var floor_y := 0.0               # +0x124
var region_on := false           # +0x128
var trigger := false             # +0x144
var x0 := 0.0                    # +0x108
var top := 0.0                   # +0x10c
var box := Rect2()               # shape +0x12c, world px (from _pose)
var rehit_t := 0.0
var atk := POWER
var flags := BASE_FLAGS
var player_rehit := 0.5   # 0x8239d284
var harmful := false             # a bones entry hurts only once the region is on
var dead := false
var knock_strong := true         # flags 0x20000 without bit 31 = strong (resolver 0x8244c6f8)
var stage: Node = null
var players: Array = []
var sounds: Array = []           # [id, pos] log (tests)
var dust_log: Array = []         # [n, a, b] per call (tests)
var landings := 0
var anim_play := false           # ceilingPocky +0x14c
var depth_index := 0             # handle: depth +0x110 = handle x 0.001 + 20393.216

static func _make(so: Node, o: Dictionary, g: GimmickCeiling) -> GimmickCeiling:
	var p: Array = o.params
	g.stage = so
	if "players" in so:
		g.players = so.players
	g.depth_index = int(o.index) if o.has("index") else 0
	g.x0 = float(int(o.x))
	g.flags = g._flags()
	g.atk = POWER
	var y := int(o.y)
	g.top = float(y) + g._top_offset()
	var ceil_y := y
	var floor_y := y + 16
	if "hit" in so and so.hit != null:
		ceil_y = so.snap_ceil(int(o.x), y, 0)
		floor_y = so.snap_floor(int(o.x), y + 16, 0)
	g.ceiling_y = float(ceil_y) - 1.0
	g.floor_y = float(floor_y)
	g.max_drop = g.floor_y - g.top
	var m := int(p[0]) if p.size() > 0 else 0
	if m >= 0 and m < 3:
		g.mode = m
	if g.mode == 1 and p.size() > 1:
		g.wait = GimmickPendulum._f32(p[1])
	elif g.mode == 2 and p.size() > 4:
		g.zone = Rect2(float(_s32(p[1])), float(_s32(p[2])), float(_s32(p[3]) - _s32(p[1])), float(_s32(p[4]) - _s32(p[2])))
	g.position = Vector2(g.x0, g.top)
	g.z_index = DrawOrder.layer_depth(2, 20393.216 + g.depth_index * 0.001)
	g.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	so.add_child(g)
	if "bones" in so:
		so.bones.append(g)
	g._load()
	if so.has_method("on_stage_start"):
		so.on_stage_start(g.stage_start)   # Update state 1 waits while vt+0x50 is set
	else:
		g.stage_start()                     # a test parent without the hook: started at once
	return g

func stage_start() -> void:   # 0x8247c3b0 clears vt+0x50: state 1 arms on the next update (region on, timer clock 0)
	started = true

static func _s32(v) -> int:
	var n := int(v) & 0xffffffff
	return n - 0x100000000 if n >= 0x80000000 else n

# ---- subclass hooks (vtable slots)
func _top_offset() -> float:
	return 0.0

func _flags() -> int:
	return BASE_FLAGS

func _load() -> void:
	pass

func _pose() -> void:   # +0xa0: set box (world) from top + drop
	pass

func _on_armed() -> void:
	pass

func _on_fall_start() -> void:
	pass

func _on_land1() -> void:
	pass

func _on_land2() -> void:
	pass

func _on_rise_start() -> void:
	pass

func _on_rise_end() -> void:
	pass

func _on_rearmed() -> void:
	pass

# ---- messages (0x8239d640): 0x209 -> trigger; 0x20a byte != 0 -> trigger (byte 0 ignored). Accepted in every state.
func message(b = null) -> void:
	if b == null or bool(b):
		trigger = true

func ref_y() -> float:
	return top + drop

func se(id: int) -> void:   # every ceiling sound plays at (x, floor)
	var at := Vector2(x0, floor_y)
	sounds.append([id, at])
	SePlayer.play(id, at)

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))
	queue_redraw()

func step(dt: float) -> void:   # 0x8239d2b8
	rehit_t = maxf(rehit_t - dt, 0.0)
	match state:
		0:   # load step; loaded -> after-load, Init slot -> 1
			state = 1
		1:   # waits while vt+0x50 is set; then pose, region on, armed
			if not started:
				return
			_pose()
			region_on = true
			harmful = true
			_on_armed()
			clock = 0.0
			state = 2
		2:   # armed, at the top
			if mode == 1:
				clock += dt
				if clock >= wait:
					trigger = true
			elif mode == 2:
				if local_in_zone:
					trigger = true
			if trigger:
				_on_fall_start()
				clock = 0.0
				speed = 0.0
				state = 3
		3:   # fall
			speed += GRAVITY * dt
			drop += speed * dt
			if drop > max_drop:
				drop = max_drop
				landings += 1
				_on_land1()
				clock = 0.0
				speed = -speed * BOUNCE
				state = 4
			_pose()
		4:   # bounce
			speed += GRAVITY * dt
			drop += speed * dt
			if speed > 0.0 and drop > max_drop:
				_on_land2()
				drop = max_drop
				clock = 0.0
				state = 5
			_pose()
		5:   # on the floor
			clock += dt
			if clock >= FLOOR_WAIT:
				_on_rise_start()
				clock = 0.0
				speed = 0.0
				state = 6
		6:   # rise
			drop -= RISE_SPEED * dt
			if drop <= 0.0:
				trigger = false
				_on_rise_end()
				drop = 0.0
				clock = 0.0
				state = 7
		7:   # top wait
			clock += dt
			if clock >= TOP_WAIT:
				_on_rearmed()
				clock = 0.0
				state = 2
	if region_on:
		_pose()
		_refresh_zone()
	position.y = ref_y()

func _refresh_zone() -> void:   # region slot 0x8239d138 (mode 2): local player = the first player slot
	if mode != 2:
		return
	local_in_zone = false
	for p in players:
		if is_instance_valid(p) and p.has_method("body_rect"):
			local_in_zone = LeverSwitch.centre_in(zone, p)   # 0x82372980
		break

# ---- hurt region (neutral list, players only)
func hit_rects() -> Array:
	return []

func hits_rect(r: Rect2) -> bool:
	return region_on and rehit_t <= 0.0 and box.intersects(r)

func on_player_hit() -> void:
	rehit_t = REHIT

# ---- dust 0x82372ef0(0.5, 0.2, A, B, n): n puffs 0x82372d80 (p_com00 anim 0x21) evenly from A to B, each moved rand(+-0.5) x s along and rand(+-0.2) x s across
const DUST_ANIM := 0x21
static var _com: SpriteFrames
static var _com_mat: ShaderMaterial

func dust(a: Vector2, b: Vector2, n: int) -> Array:
	dust_log.append([n, a, b])
	var out := []
	if stage == null or not is_instance_valid(stage) or not FileAccess.file_exists(COM + "/object.json"):
		return out
	if _com == null:
		_com = OpdLoader.load_object(COM)
		_com_mat = OpdLoader.make_material(COM)
	var an := "a%03d" % DUST_ANIM
	var line := b - a
	var s := line.length() / float(maxi(n - 1, 1))
	var along := line.normalized() if line.length() > 0.0 else Vector2.RIGHT
	var across := Vector2(-along.y, along.x)
	for i in n:
		var pos := a + (line * (float(i) / float(maxi(n - 1, 1))) if n > 1 else Vector2.ZERO)
		pos += along * randf_range(-0.5, 0.5) * s + across * randf_range(-0.2, 0.2) * s
		var sp := StepSprite.new()
		sp.sprite_frames = _com
		sp.material = _com_mat
		sp.centered = false
		sp.play(an)
		var offs: Array = _com.get_meta("offsets")[an]
		sp.offset = offs[0]
		sp.frame_changed.connect(func(): sp.offset = offs[sp.frame])
		sp.self_modulate = Color8(0xcc, 0xcc, 0xcc)
		sp.position = pos
		sp.z_index = DrawOrder.FRONT
		var life := randf_range(0.5, 1.5)
		var s0 := randf_range(0.5, 0.8)
		var s1 := s0 + randf_range(0.2, 1.0)
		sp.scale = Vector2.ONE * s0
		stage.add_child(sp)
		var tw := sp.create_tween()
		tw.set_parallel()
		tw.tween_property(sp, "modulate:a", 0.0, life)
		tw.tween_property(sp, "scale", Vector2.ONE * s1, life)
		tw.tween_property(sp, "position:y", sp.position.y - randf_range(2.0, 16.0) * life, life)
		tw.chain().tween_callback(sp.queue_free)
		out.append(sp)
	return out

static func tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return null

# a textured vertical strip (world coords relative to this node, whose origin is (x, top + drop)); v0 / v1 = texture rows at y0 / y1
func strip(x0_: float, x1_: float, y0: float, y1: float, v0: float, v1: float, t: Texture2D) -> void:
	if t == null or y1 <= y0:
		return
	var pts := PackedVector2Array([Vector2(x0_, y0), Vector2(x1_, y0), Vector2(x1_, y1), Vector2(x0_, y1)])
	var uvs := PackedVector2Array([Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1)])
	draw_colored_polygon(pts, Color.WHITE, uvs, t)
