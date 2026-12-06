# DLL_FuHbsr "Hibashira" (Extra Stage "The Legend of Fuma" fire pillar), docs/enemies/DLL_FuHbsr.md. Class code = the DLC DLL (_scratch/dllpe2, tools/dll_params.mjs): base 0x89300000,
# factory 0x893113e8 (name "DLL_FuHbsr", vtable 0x89301d68), Load 0x893115b0 (vt+0x8), Init 0x893116f8 (vt+0xc), set.dat param 0x89311558 (vt+0x10), spawn drop 0x89311838 (vt+0x14),
# Think 0x893119a0 (vt+0x1c). Fields: +0x44c0 state, +0x44c4 clock, +0x44c8 drop done, +0x44cc mode (param & 0xf), +0x44d0 orientation ((param >> 4) & 0xf), +0x44d4 wait, +0x44d8 start delay.
# A pillar waits (start delay, then 2 s / Hard 1 s or the param), erupts a flame (OPD anim 0 / 1 / 2 = 75 / 50 / 30 px tall) played once from 0.45 s in, holds it 0.9 / 0.6 / 0.4 s while the
# first box of the current frame is registered as a percent attack (20 %, Hard 40 % of max HP), hides it and waits again. The orientation turns the flame (up, down, right, left).
class_name EnemyDllFuHbsr extends EnemyDllBase
const S_START := 0
const S_WAIT := 1
const S_FLAME := 2
const S_DYING := 9
const WAIT := 2.0               # 0x89301cd0 (Hard 1.0 = 0x89301cd4): the default of the wait time when the param leaves it 0
const WAIT_HARD := 1.0
const POWER := 20.0             # Load: vt+0x230(20), Hard 40 (0x89301ce4 / 0x89301ce8) -> region power vt+0x260
const POWER_HARD := 40.0
const SKIP := 0.45              # 0x89301cc8: the flame anim starts 0.45 s in (frame 0, the 0.53 s empty frame, is nearly skipped)
const HOLD := [0.9, 0.6, 0.4]   # 0x89301ce0 / 0x89301cdc / 0x89301cd8 by anim id (the anim length minus the 0.45 s skip)
const ANIM_TICKS_FIRST := 32.0  # frame 0 of every flame anim lasts 32 ticks
const PERCENT_FLAGS := 0x30101  # Load: vt+0x220(0x30101); bit 0x10000 = percent attack
const DROP_STEP := 2.0          # spawn drop (orientation 0): +2 px per call while airborne
const DROP_OFS := 8.0           # then 8 px along the flame direction (up for orientation 0)

var orient := 0                 # +0x44d0
var mode := 0                   # +0x44cc
var t_wait := WAIT              # +0x44d4
var t_start := 0.0              # +0x44d8
var power := POWER              # vt+0x260
var drop_on := true             # event 4 mask +0x44a0 (0x24012 in Load, 0 from the first state-1 update)
var drop_fin := false           # +0x44c8
var flame_anim := 0
var region_on := false          # the region pushed by the last state-2 update
var region := Rect2()
var dead_hits := false          # killed: host +0x1d2 set, the DLL goes on (its death slots are stubs)

func _init() -> void:
	part_layer = 3; part_depth = 5000.0   # Init: depth u16 +0x43fe x 0.002 + 5000 (0x89331070)
	drop_done = true   # the DLL's own spawn drop below replaces the generic +8 px drop of the walker base
	walker = true   # the exe order mover -> Think -> base resolve (the drop reads the registered 4 x 4 rect's airborne flag +0x126)
	dying_state = S_DYING
	wake_from = -1

func _init_state() -> void:   # Load 0x893115b0 + Init 0x893116f8 (the param is set before: spawner 0x8224c478, wrapper +0x4c)
	orient = (param >> 4) & 0xf
	mode = param & 0xf
	t_wait = float((param >> 8) & 0xff) * 0.1
	t_start = float((param >> 16) & 0xff) * 0.1
	if t_wait < 0.00001:
		t_wait = WAIT_HARD if hard else WAIT
	power = POWER_HARD if hard else POWER
	atk = power   # vt+0x230 = DLL +0x1f0 = host ATK +0xa8 (sync-out 0x822555b8, CONFIRMED 2026-11-08): the body box (power int(+0xa8)) and the DLL region (vt+0x260) both use it
	flags = PERCENT_FLAGS
	facing = art_dir   # the part is never flipped
	rotation = -_angle()   # part angle +0x50 (game angle is counter-clockwise, Godot clockwise)
	spr.visible = false   # Init: part +0x29 = 0
	set_gravity(false)   # vt+0x28c(0)
	terrain.in_air = true   # host +0x126 starts at 1 (base ctor 0x8223fbb0): the first drop call sees an airborne object even on the floor
	terrain.register_rect(-2, -2, 2, 2)   # Init: flag +0x2b0 = 1, rect +0x29c..+0x2a8 = (-2, -2, 2, 2) stored as is (no +1, unlike FCskl): head (0, -1), feet y 1 -> the base resolve's airborne flag +0x126 is the airborne source of the drop (probe y + 2)
	var a := "a002"   # Load: vt+0x388(2, 0, 0)
	sf.set_animation_loop(a, false)
	spr.play(a)
	spr.stop()
	_place_sprite()

func _angle() -> float:   # Init: 0, pi, -pi/2 (orientation 2), +pi/2 (3); any other value leaves the angle 0 (never 4+ in set.dat)
	match orient:
		1: return PI
		2: return -PI * 0.5
		3: return PI * 0.5
	return 0.0

func _rot(p: Vector2) -> Vector2:   # the corner order of 0x893119a0 per orientation
	match orient:
		1: return Vector2(-p.x, -p.y)
		2: return Vector2(-p.y, p.x)
		3: return Vector2(p.y, -p.x)
	return p

func _box_rect(b) -> Rect2:   # a frame box (x, y, w, h in art space) turned like the part
	var c0 := _rot(Vector2(b.x, b.y))
	var c1 := _rot(Vector2(b.x + b.w, b.y + b.h))
	var r := Rect2(position + c0, Vector2.ZERO)
	return r.expand(position + c1)

# Host registration 0x82256b88 (read 2026-11-08): the box comes from part vt+0x84 -> 0x823d34e0, which applies the pivot, the draw offset and the flip
# (+0x30, never set here) but not the part angle +0x50: the body box stays the upright OPD box for every orientation. Only the DLL's own region is turned.
func boxes() -> Array:
	if not spr.visible:
		return []
	var out := []
	for b in HitCheck.frame_boxes(sf, spr.animation, spr.frame):
		out.append(Rect2(position + Vector2(b.x, b.y), Vector2(b.w, b.h)))
	return out

func contact_flags() -> int:
	return PERCENT_FLAGS

# Touch damage: the host body box (power = the Load value 20 / Hard 40, flags 0x30101 = percent) and the DLL's own region (same power, turned).
func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], cf := PERCENT_FLAGS) -> float:
	var d := super.contact_damage(player_rect, player_def, player_mnd, player_max_hp, p_resist, cf)
	if d > 0.0:
		return d
	if region_on and not removed and HitCheck.overlap(region, player_rect):   # the DLL region is pushed after death too
		return CvDamage.enemy_hits_player(power, PERCENT_FLAGS, player_def, player_mnd, player_max_hp, p_resist)
	return 0.0

func _drop() -> void:   # vt+0x14 0x89311838
	if drop_fin:
		return
	if orient == 0:
		if _floor_airborne():
			position.y += DROP_STEP
			return
		position.y -= DROP_OFS
	else:
		match orient:
			1: position.y += DROP_OFS
			2: position.x += DROP_OFS
			3: position.x -= DROP_OFS
	drop_fin = true
	terrain.clear()   # then vt+0x12c(1) = DLL +0x2b1: the sync-out clears the host probe lists (+0x125 = 0, counts 0), and vt+0x28c(0) = gravity off (already off)

func _run(dt: float) -> void:   # Think 0x893119a0
	region_on = false
	if drop_on and not drop_fin:
		_drop()
	match state:
		S_START:
			clock += dt
			if clock > t_start:
				clock -= t_start
				state = S_WAIT
		S_WAIT:
			clock += dt
			drop_on = false
			if clock <= t_wait:
				return
			clock -= t_wait
			match mode:
				0: flame_anim = rng.randi_range(0, 2)   # callback (0, 30000) / 10000
				1: flame_anim = 2
				2: flame_anim = 1
				3: flame_anim = 0
			var n := "a%03d" % flame_anim
			sf.set_animation_loop(n, false)
			spr.play(n)
			spr.set_frame_and_progress(0, SKIP * 60.0 / ANIM_TICKS_FIRST)
			spr.visible = true
			state = S_FLAME
		S_FLAME:
			var hold: float = HOLD[flame_anim] if flame_anim < 3 else 0.9
			clock += dt
			var ending := false
			if hold < clock:
				clock -= hold
				ending = true
			var bs := HitCheck.frame_boxes(sf, spr.animation, spr.frame)
			if not bs.is_empty():
				region = _box_rect(bs[0])
				region_on = true
			if ending:
				spr.visible = false
				state = S_WAIT

# Death (CONFIRMED 2026-11-15): the lethal hit in 0x82246df0 sets host +0x1d2 / +0x15, gives the rewards (drops, soul, EXP) and calls the wrapper's
# vt+0x98 0x82254578 = the generic 0x82247990 (ailments cleared, item / soul drop, kill count) + DLL vt+0x80 = the empty stub 0x893129f0; the DLL
# Update never reads its dead flag (+0x40) and the wrapper draw / box registration never check +0x1d2: the pillar keeps erupting, drawing and
# registering both boxes. Later hits still run 0x82246df0 (damage number, spark, sound; the +0x1d2 branch calls vt+0x94 = DLL vt+0x7c, also a stub).
func _on_death() -> void:
	dead_hits = true
	# exe HP goes below 0 while the object stays fully live; Godot's attack code skips hp <= 0 targets, so a token HP keeps it reachable
	hp = 0.001

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	if not dead_hits or removed:
		return super(power, flags, dragon_helm, berserker)
	mark_hit()
	var d := CvDamage.player_hits_enemy(power, flags, def, max_hp, resist, dragon_helm, berserker, petrified)
	if int(d) > 0:
		_hit_feedback(d, flags)
	return d

func _dying() -> void:   # never entered: the DLL has no death state (vt+0x80 is a stub)
	pass

func _reset() -> void:
	super._reset()
	dead_hits = false
	spr.visible = false
	drop_on = true
	drop_fin = false
	region_on = false
