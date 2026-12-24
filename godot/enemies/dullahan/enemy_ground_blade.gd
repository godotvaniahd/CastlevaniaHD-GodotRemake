# Dullahan ground blade (vtable 0x821ebb88, 0x178 B, base 0x82481d60; docs/enemies/dula00.md "Ground blade"). The Dullahan's driver makes the
# first one when its jump stab sticks in the floor; each blade makes the next one 14 px further along the floor, so a row of blades runs
# out at 140 px/s until a wall or a ledge stops it. Sprite p_dula00.opd: part 0 anims 8 (rise) -> 9 (loop) -> 10 (sink), part 1 anims 12 -> 13.
# Owned by the enemy: hurts players through stage.bones (harmful, dead, atk, flags, hit_rects()).
class_name EnemyGroundBlade extends CharlotteSpellObj

const SPR := "res://assets/enemies/dula00"
const STEP_X := 14.0      # Spawn821f8aa0; probe828ff814 initializes to14 in TU2 image.
const NEXT_T := 0.1       # 0x821037d8: next blade + SE 0xa2 after 0.1 s (sub 1)
const HOLD_T := 0.2       # 0x82103d38: anim 9 loop time (sub 2)
const SE_BLADE := 0xa2    # SE_EN_FINALGUARD_FURIOROSHI: each blade
const FLOOR_SCAN := 10    # 824c7d70: 10 cells of 8 px down from the blade y for the next blade's floor

var atk := 0.0
## Every blade gains 0x80 during initialization, including the first one.
var flags: int = 0x40000081
var sub := 0              # +0x164
var t := 0.0              # +0x16c
var spawned := false      # +0x175
var is_solid := Callable()
var hit: StageHit
var spawn_shot := Callable()   # adds the next blade to the stage (bones list)
var p0: Dictionary = {}
var p1: Dictionary = {}
var count := 0            # tests: blades in this row before this one

static func make(at: Vector2, d: int, p_atk: float) -> EnemyGroundBlade:
	var b := EnemyGroundBlade.new()
	b.dir = -1 if d < 0 else 1
	b.position = at
	b.atk = p_atk
	b.power = p_atk
	b.z_index = DrawOrder.SHOT
	return b

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

func _ready() -> void:
	if hit != null:
		var offset := hit.floor_ofs(int(position.x), int(position.y), false, true)
		if (hit.tile_px(int(position.x), int(position.y) + offset) & 3) != 0:
			dead = true
			harmful = false
			return
		position.y += offset
	# load 0x824c7b10: snapped down onto the floor (0x823c2d80); a start point inside a wall ends it at once (feet = first solid row here,
	# so "inside" = the pixel above the feet is solid)
	if hit == null and _solid(position - Vector2(0, 1)):
		dead = true
		harmful = false
		return
	if hit == null and is_solid.is_valid():
		position.y = BodyProbe.drop_to_floor(is_solid, position, 16)
	p0 = make_part(SPR, 8, false)
	p1 = make_part(SPR, 12, false)
	for p in [p0, p1]:
		p.spr.flip_h = dir > 0   # +0x170: 0 left / 2 right; the art faces left

func _anim_done(p: Dictionary) -> bool:
	var total := 0.0
	for st in p.steps:
		total += float(st.dur)
	return not p.loop and p.t >= maxf(total - 1.0, 0.0)

func _switch(p: Dictionary, anim: int, loop: bool) -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SPR + "/object.json"))
	p.steps = data.anims[anim].steps
	p.loop = loop
	p.t = 0.0
	p.cur = -1
	_show(p, 0.0)

func _flip_off(f) -> Vector2:
	return Vector2(-f.ox - f.w, f.oy) if dir > 0 else Vector2(f.ox, f.oy)

func step(dt: float) -> void:
	t += dt
	tick_part(p0, dt)
	tick_part(p1, dt)
	for p in [p0, p1]:
		if p.cur >= 0:
			p.spr.offset = _flip_off(p.frames[p.cur])
	match sub:
		0:   # update 0x824c7fa0 sub 0: both parts shown, part 0 anim 8, part 1 anim 12
			sub = 1
		1:
			if not spawned and t >= NEXT_T:
				spawned = true
				SePlayer.enemy_play(self, SE_BLADE, position)
				if _next_ok():
					_spawn_next()
			if _anim_done(p0):
				_switch(p0, 9, true)
				t = 0.0
				sub = 2
		2:
			if t >= HOLD_T:
				_switch(p0, 10, false)
				_switch(p1, 13, false)
				sub = 3
		3:
			if _anim_done(p0) and _anim_done(p1):
				dead = true

# 0x824c82c8: no wall between here and 14 px ahead (ray 0x8224eaf8) and floor under the next spot (0x8224e7c0). Start y-2; 3 px down at the endpoint (828ff814=float14,828ff818=float3 in TU2 image).
func _next_ok() -> bool:
	if hit != null:
		var start := position + Vector2(0, -2)
		if hit.floor_ofs(int(start.x), int(start.y), false, true) != 0: return false
		var end := start + Vector2(STEP_X * dir, 0)
		return not hit.ray_hit(start, end, 3) and hit.ray_hit(end, end + Vector2(0, 3), 0x103)
	var nx := position + Vector2(STEP_X * dir, 0.0)
	if _solid(nx + Vector2(0, -8)):
		return false
	for i in FLOOR_SCAN:
		if _solid(nx + Vector2(0, i * 8)):
			return true
	return false

# vt+0x64 0x824c7d70: the next blade 14 px ahead, on the first solid 8 px cell below (snapped to the floor).
func _spawn_next() -> void:
	var nx := position + Vector2(STEP_X * dir, 0.0)
	var y := nx.y
	for i in FLOOR_SCAN:
		if hit != null:
			if (hit.tile_px(int(nx.x), int(y)) & 3) != 0:
				y += hit.floor_ofs(int(nx.x), int(y), false, true)
				break
			y += 8.0
			continue
		if _solid(Vector2(nx.x, y)):
			y = BodyProbe.drop_to_floor(is_solid, Vector2(nx.x, y - 8.0), 16)
			break
		y += 8.0
	var b := EnemyGroundBlade.make(Vector2(nx.x, y), dir, atk)
	b.hit = hit
	b.is_solid = is_solid
	b.spawn_shot = spawn_shot
	b.count = count + 1
	if spawn_shot.is_valid():
		spawn_shot.call(b)
	elif get_parent() != null:
		get_parent().add_child(b)

# vt+0x9c (base 0x825008a0): the boxes of the shown frames (part 0 frames 50..53 carry the blade box), mirrored by dir.
func hit_rects() -> Array:
	if dead or not harmful:
		return []
	var out := []
	for p in [p0, p1]:
		if p.is_empty() or p.cur < 0:
			continue
		for bx in p.frames[p.cur].boxes:
			var x0 := -float(bx.x) - float(bx.w) if dir > 0 else float(bx.x)
			out.append(Rect2(position + Vector2(x0, float(bx.y)), Vector2(float(bx.w), float(bx.h))))
	return out
