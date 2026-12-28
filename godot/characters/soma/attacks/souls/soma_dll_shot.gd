# Base of Soma's DLC soul shots built from the shot DLLs (soma.md "Sonnet fix list (souls batch 2 Part B)", SO-B2-12..25): one baked OPD sheet drawn by frame / anim,
# the frame boxes as the attack regions (mirrored / scaled / turned with the part), the shell's terrain probes and tile test, a pop part (FCcommon anim 2), the
# afterimage trails (SoulTrail) and a few helpers (nearest enemy, puff). The soul host (SomaSoulAttack / SomaGuardian) reads: power, dead, hit_rects(), meta hit_flags /
# knock_speed / rehit_*, vel, step(dt), remove(), release() (familiars).
# Host sync (DLC_ENEMIES.md "Shell <-> DLL sync phases"): rank = soul level - 1 at the DLL Init; the children carry the soul ROW flags / power / re-hit.
# "Anim" of the first base-library layout (vt+0x2d0) = an OPD ENTRY (frame) index: p_ub0f 3, p_ub05 0x1d, p_FCarmor 6 are single frames (checked on the baked sheets);
# the second layout (vt+0x2cc) takes a real anim number.
class_name SomaDllShot extends Node2D
const COMMON := "res://assets/enemies_dlc/02/dll_fccommon/fccommon"
const COM00 := "res://assets/fx/common/com00"

var dir := 1
var level := 1
var rank := 0
var power := 0.0
var vel := Vector2.ZERO
var dead := false
var box_on := true
enum BoxMode { PLAIN, SCALED, QUAD }
var box_mode := BoxMode.PLAIN   # SO-G5: the shell frame-box walk mode (DLL vt+0x17c = QUAD, vt+0x178 = SCALED, neither = PLAIN)
var shown := true                # part shown byte (+0x29)
var alpha := 1.0
var scl := 1.0
var rot := 0.0                   # exe angle (positive = counter-clockwise on screen); Godot rotation = -rot
var flip_x := false
var flip_y := false
var t := 0.0
var state := 0
var stage_hit: StageHit = null
var tile_precheck := false          # shell +0x15e = 1 (exe ctor of the Skeleton bone etc.): the contact passes only after the forward room trace (ShotTilePrecheck)
var launch_room := -1               # shell +0x15f
var tile_hit_fx := false           # DLL vt+0x1b0(1) (shell +0x15b): element tile-hit effect on a passed tile contact (only dllshotSoulFCfishman)
var tile_hit_state := {}           # {once, done} = shell +0x15c / +0x15d (+0x15c stays 0: the effect comes on every passed contact)
var is_solid := Callable()
var targets := Callable()
var shot_owners := Callable()   # () -> Array of {node, owner}: the stage's tracked enemy shots with the enemy that made them (SO-G4: breakable shots count in the shell search and hand back their owner)
var owner_point := Callable()       # familiars: () -> Soma body middle
var owner_facing := Callable()      # familiars: () -> 1 right / -1 left
var sheet := ""
var frame := 0
var cur_frame := 0
var anim := -1                   # >= 0: the frame follows this anim of the sheet
var anim_loop := true
var anim_speed := 1.0
var ticks := 0.0
var palette_row := 0
var spawn_offset := Vector2.ZERO
var draw_layer := 5              # layer and depth the shot DLL gives part 0 in its Init (docs/attacks/soul/*.md)
var draw_depth := 25000.0
var body_mover := false          # SO-G1: the DLL's vt+0x150(1): the shell body mover 0x82484eb0 runs after every position step
var body_rect := Vector4.ZERO    # vt+0x148 rect (r0 x of the vertical probes, r1 vertical half, r2 side half width, r3 side probe y)
var airborne := true             # shell byte +0x10c copied into the DLL getter vt+0x214: set when the floor test under the body fails
var dll_shell := true            # the host shell limits the speed to 600 px/s (0x82490310); false = an exe shot class built on this base
var self_step := true         # false: the host (SomaGuardian) steps it
var dtrail: SoulTrail = null     # SO-G6: the DLL's afterimage record (vt+0x488 / 0x494 make, move, release), a child node
var _trail_move := false
var pop_at := Vector2.ZERO
var pop_ticks := -1.0            # >= 0: the pop part is running
var pop_anim := 2                # FCcommon anim of the pop part (2 = fire small, the R. Phantom Bat uses 4)
var pop_sheet := COMMON          # the pop part's sheet
var pop_done := false
var pop_mirror := randi_range(0, 999) < 500   # SO-G7: the Origins soul DLL Init picks part 1's flip with vt+0x4cc(0, 1000) < 500 (flip 2), else 0
var spr: Sprite2D = null
var pop_spr: Sprite2D = null

func setup_soul(lv: int, facing: int, dmg: float) -> void:
	level = lv
	rank = lv - 1
	dir = -1 if facing < 0 else 1
	power = dmg
	_init_soul()

## Subclass: velocity, meta flags, part setup (called by setup_soul once level / dir / power are known).
func _init_soul() -> void:
	pass

func tag(flags: int, knock: float) -> void:
	set_meta("hit_flags", flags)
	set_meta("knock_speed", knock)

func place(cast_point: Vector2) -> void:
	position = cast_point + Vector2(spawn_offset.x * dir, spawn_offset.y)
	_placed()

func _placed() -> void:
	pass

func _ready() -> void:
	z_index = DrawOrder.layer_depth(draw_layer, draw_depth)
	set_physics_process(self_step)
	if sheet != "" and FileAccess.file_exists(sheet + "/object.json"):
		spr = Sprite2D.new()
		spr.centered = false
		spr.material = OpdLoader.make_material(sheet)
		if spr.material is ShaderMaterial and palette_row != 0:
			(spr.material as ShaderMaterial).set_shader_parameter("palette_offset", palette_row)
		add_child(spr)
	_redraw()

func remove() -> void:
	dead = true
	box_on = false
	queue_free()

func release() -> void:   # familiars: the RB release
	pass

func play(a: int, loop := true) -> void:   # restart the part's anim (vt+0x280)
	anim = a
	anim_loop = loop
	ticks = 0.0

func anim_total() -> float:
	var d := SomaSoulFx.data(sheet)
	if d.is_empty() or anim < 0 or anim >= d.anims.size():
		return 0.0
	var s := 0.0
	for st in d.anims[anim].steps:
		s += float(st.dur)
	return s

func anim_ended() -> bool:   # part byte +0x28: a non-looping anim has run its ticks
	return not anim_loop and anim >= 0 and ticks >= maxf(anim_total() - 1.0, 0.0)

func start_pop(at := Vector2.ZERO) -> void:   # FCcommon anim 2 at an offset, once
	pop_at = at
	pop_ticks = 0.0
	if pop_spr == null and FileAccess.file_exists(pop_sheet + "/object.json"):
		pop_spr = Sprite2D.new()
		pop_spr.centered = false
		pop_spr.material = OpdLoader.make_material(pop_sheet)
		add_child(pop_spr)
	_redraw()

func _pop_step(dt: float) -> void:
	if pop_ticks < 0.0:
		return
	pop_ticks += dt * OpdLoader.TICK_RATE
	var d := SomaSoulFx.data(pop_sheet)
	var tot := 0.0
	if not d.is_empty():
		for st in d.anims[pop_anim].steps:
			tot += float(st.dur)
	pop_done = pop_ticks >= maxf(tot - 1.0, 0.0)

func _redraw() -> void:
	if spr != null:
		var f := frame
		if anim >= 0:
			f = SomaSoulFx.anim_frame(sheet, anim, ticks, anim_loop)
		cur_frame = f
		_set_frame(spr, sheet, f, flip_x, flip_y)
		spr.scale = Vector2.ONE * scl
		spr.rotation = -rot
		spr.visible = shown and not dead
		spr.modulate.a = clampf(alpha, 0.0, 1.0)
	if pop_spr != null:
		var pf := SomaSoulFx.anim_frame(pop_sheet, pop_anim, pop_ticks, false)
		_set_frame(pop_spr, pop_sheet, pf, pop_mirror, false)
		pop_spr.position = pop_at
		pop_spr.visible = pop_ticks >= 0.0 and not pop_done
	else:
		cur_frame = frame if anim < 0 else cur_frame

static func _set_frame(s: Sprite2D, dir_path: String, f: int, fx: bool, fy: bool) -> void:
	var d := SomaSoulFx.data(dir_path)
	if d.is_empty() or f < 0 or f >= d.frames.size() or d.frames[f].png == null:
		s.texture = null
		return
	var fr: Dictionary = d.frames[f]
	s.texture = OpdLoader.held(dir_path + "/" + fr.png)
	s.flip_h = fx
	s.flip_v = fy
	var ox := float(fr.ox) - float(fr.get("px", 0))
	var oy := float(fr.oy) - float(fr.get("py", 0))
	s.offset = Vector2(-(ox + float(fr.w)) if fx else ox, -(oy + float(fr.h)) if fy else oy)

## The current frame's boxes (the shell frame-box walk, DLC_ENEMIES.md "Frame-box mode of a DLL shot"): PLAIN = box - pivot mirrored by the part flip, not scaled, not turned;
## SCALED = the same rect scaled about the object point by `scl`, axis-aligned even when turned; QUAD = scaled, then turned like the sprite (a HitQuad when turned).
func box_shapes() -> Array:
	var out: Array = []
	var d := SomaSoulFx.data(sheet)
	if d.is_empty() or cur_frame < 0 or cur_frame >= d.frames.size():
		return [Rect2(position - Vector2(4, 4), Vector2(8, 8))]
	var fr: Dictionary = d.frames[cur_frame]
	var k := 1.0 if box_mode == BoxMode.PLAIN else scl
	for b in fr.get("boxes", []):
		var x := float(b.x) - float(fr.get("px", 0))
		var y := float(b.y) - float(fr.get("py", 0))
		var w := float(b.w)
		var h := float(b.h)
		if flip_x:
			x = -(x + w)
		if flip_y:
			y = -(y + h)
		var r := Rect2(Vector2(x, y) * k, Vector2(w, h) * k)
		if box_mode != BoxMode.QUAD or is_zero_approx(rot):
			out.append(Rect2(position + r.position, r.size))
		else:
			var q := PackedVector2Array()
			for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
				q.append(position + c.rotated(-rot))
			out.append(HitQuad.new(q))
	return out

func hit_rects() -> Array:
	if dead or not box_on or not shown:
		return []
	return box_shapes()

# ---- terrain: the shell's probes and tile test (DLC_ENEMIES.md "Shot terrain probes" / DllShotBase._shell_tile_hit) ----
func _sol(p: Vector2) -> bool:
	return is_solid.is_valid() and bool(is_solid.call(p))

func probe_floor(o: Vector2) -> bool:   # 0x823c2d80 at (x + o.x, y + o.y)
	var p := position + o
	return stage_hit.floor_ofs(int(p.x), int(p.y), false, true) != 0 if stage_hit != null else _sol(p)

func probe_ceil(o: Vector2) -> bool:    # 0x823c29c8
	var p := position + o
	return stage_hit.ceil_ofs(int(p.x), int(p.y), true) != 0 if stage_hit != null else _sol(p)

func probe_left(o: Vector2) -> bool:    # 0x823c2468
	var p := position + o
	return stage_hit.edge_l(int(p.x), int(p.y), true) != 0 if stage_hit != null else _sol(p)

func probe_right(o: Vector2) -> bool:   # 0x823c2720
	var p := position + o
	return stage_hit.edge_r(int(p.x), int(p.y), true) != 0 if stage_hit != null else _sol(p)

## The floor probe result at offset `o` (0x823c2d80: <= 0, the lift out of the floor); without a StageHit a solid point lifts by 1.
func floor_dist(o: Vector2) -> int:
	var p := position + o
	if stage_hit != null:
		return stage_hit.floor_ofs(int(p.x), int(p.y), false, true)
	return -1 if _sol(p) else 0

## Floor snap of the walkers: y += probe y + the floor distance at that probe (hopper / zombie / Hellmont "y += 8 + floor distance").
func floor_snap(probe_y: float) -> void:
	position.y += probe_y + float(floor_dist(Vector2(0.0, probe_y)))

## The shell tile test at p (vt+0x38 is reached): the base update 0x824823a0 + contact check 0x82482ac0.
func shell_tile(p: Vector2) -> bool:
	if tile_precheck and stage_hit != null and launch_room < 0:   # fallback when shell_tile is called outside step(): +0x15f = the room id under the spawn point
		launch_room = stage_hit.room_px(position)
	var hit: bool = _sol(p) if stage_hit == null else stage_hit.shot_contact(int(p.x), int(p.y))
	if hit and tile_precheck and stage_hit != null and not ShotTilePrecheck.passes(stage_hit, p, vel, launch_room):   # +0x15e = 1 (SO-P6-2): the forward room trace drops the contact
		hit = false
	if hit and tile_hit_fx and get_parent() != null:   # SO-P6-3: DLL vt+0x1b0(1) = shell +0x15b: the element tile-hit effect 0x82482d38 before vt+0x38
		ShotTileHit.spawn(get_parent(), position, int(get_meta("hit_flags", 0)), tile_hit_state)
	return hit

# ---- targets ----
## The shell target search for a player owner (SO-G4, DLC_ENEMIES.md "Shell target search for player-owned shots"): circles of radius 16 k (k = 1 .. range / 16) plus
## `range` when it is not a multiple of 16, smallest first; per circle the enemy list in registration order, the first enemy hurt region that meets the circle (centre
## inside the rect or the rect's closest point within the radius) decides: a dead / dying owner -> no result this frame (larger circles are not looked at). `room_ref`
## (a point, or null = room test off): the room id of the reference point must equal that of the target point. Returns the enemy or null.
func shell_search(centre: Vector2, range_px: float, room_ref = null) -> Node2D:
	if not targets.is_valid() or range_px <= 0.0:
		return null
	var radii: Array = []
	var k := 1
	while 16.0 * k <= range_px:
		radii.append(16.0 * k)
		k += 1
	if fmod(range_px, 16.0) != 0.0:
		radii.append(range_px)
	var list: Array = targets.call()
	var shots: Array = shot_owners.call() if shot_owners.is_valid() else []
	for r in radii:
		var cands: Array = list.duplicate()
		for rec in shots:
			cands.append(rec)
		for e0 in cands:
			var e = e0
			var shot = null
			if e0 is Dictionary:   # a breakable enemy shot: it hands back its owner enemy
				shot = e0["node"]
				e = e0["owner"]
				if not is_instance_valid(shot) or shot.dead or not shot.has_method("take_player_hit") or not _circle_rect(shot.hurt_rect(), centre, r):
					continue
				if not is_instance_valid(e) or e.removed or e.hp <= 0.0:
					return null
				if room_ref != null and stage_hit != null:
					var sp := enemy_point(e)
					if stage_hit.room_px(Vector2(int(room_ref.x), int(room_ref.y))) != stage_hit.room_px(Vector2(int(sp.x), int(sp.y))):
						return null
				return e
			if not is_instance_valid(e) or e.removed or not e.visible:
				continue
			if e.has_method("hittable") and not e.hittable():
				continue
			if not _circle_meets(e, centre, r):
				continue
			if e.hp <= 0.0:
				return null
			if room_ref != null and stage_hit != null:
				var tp := enemy_point(e)
				if stage_hit.room_px(Vector2(int(room_ref.x), int(room_ref.y))) != stage_hit.room_px(Vector2(int(tp.x), int(tp.y))):
					return null
			return e
	return null

static func _circle_rect(rc: Rect2, c: Vector2, r: float) -> bool:
	if rc.has_point(c):
		return true
	return c.distance_to(Vector2(clampf(c.x, rc.position.x, rc.end.x), clampf(c.y, rc.position.y, rc.end.y))) <= r

static func _circle_meets(e: Node2D, c: Vector2, r: float) -> bool:
	var shapes: Array = e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes()
	for sh in shapes:
		var rc: Rect2 = sh if sh is Rect2 else sh.bounds()
		if rc.has_point(c):
			return true
		var q := Vector2(clampf(c.x, rc.position.x, rc.end.x), clampf(c.y, rc.position.y, rc.end.y))
		if c.distance_to(q) <= r:
			return true
	return false

## The tracker latency: a search armed in update N reports in update N + 2 (posted + queried at N + 1, validated at N + 2); a failed validation retries every update.
var _search_age := -1            # -1 = not armed
func search_arm() -> void:
	_search_age = 0

func search_armed() -> bool:
	return _search_age >= 0

func search_cancel() -> void:
	_search_age = -1

## Arms on the first call, then polls (the usual caller shape). Cancel with search_cancel() when the state no longer wants the search.
func search_tick(centre: Vector2, range_px: float, room_ref = null) -> Node2D:
	if _search_age < 0:
		_search_age = 0
		return null
	return search_poll(centre, range_px, room_ref)

## One update of an armed search: null until the latency has passed or while nothing is found; the enemy (and disarmed) once found.
func search_poll(centre: Vector2, range_px: float, room_ref = null) -> Node2D:
	if _search_age < 2:   # not armed (-1) or the posting / query update has not passed yet (the age counts in step())
		return null
	var e := shell_search(centre, range_px, room_ref)
	if e != null:
		_search_age = -1
	return e

static func enemy_point(e: Node2D) -> Vector2:
	return e.target_point() if e.has_method("target_point") else e.position + Vector2(0, -20)

## Heading turn of the exe (0x8224ee38): step toward the target angle the short way round, snap within the step.
static func turn_toward(h: float, to: float, step_rad: float) -> float:
	var a := wrapf(to - h, -PI, PI)
	return to if absf(a) <= step_rad else wrapf(h + signf(a) * step_rad, -PI, PI)

# ---- shell body mover (SO-G1) ----
## The shell mover on this object: probes from body_rect (floor (x + r0, y + r1 + 1), ceiling (x + r0, y - r1 - 1), sides x +- (r2 + 1) at y + r3); sets `airborne`.
func run_body_mover(dt: float) -> void:
	var r := ShellMover.run(stage_hit, is_solid, position, vel, dt, body_rect)
	position = r.pos
	airborne = r.airborne

func set_body(r0: float, r1: float, r2: float, r3: float) -> void:   # vt+0x150(1) + vt+0x148(r0, r1, r2, r3)
	body_mover = true
	body_rect = Vector4(r0, r1, r2, r3)

# ---- step ----
func step(dt: float) -> void:
	if dead:
		return
	t += dt
	ticks += dt * OpdLoader.TICK_RATE * anim_speed
	_pop_step(dt)
	if tile_precheck and stage_hit != null and launch_room < 0:   # SO-P7-4: shell first update 0x82482128 records the room under the spawn point before the first move
		launch_room = stage_hit.room_px(position)
	position += vel * dt   # base tick 0x824823a0: moves by the previous update's v before the DLL update (probes + logic), then the body mover (SO-P7-1, AT-P3-2)
	_update(dt)
	if dead:
		return
	if dll_shell:
		vel = DllShotBase.shell_cap(vel)
	if _search_age >= 0:
		_search_age += 1
	if body_mover:
		run_body_mover(dt)
	_redraw()
	_trail_update(dt)

func _update(_dt: float) -> void:
	pass

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

# ---- afterimage trails (SO-G6): the shared AfterimageTrail through SoulTrail ----
func trail_make(life: float, scale0: float, interval: float, col := Color8(255, 255, 255, 0x40)) -> void:   # vt+0x488 / vt+0x494 (an older released trail keeps expiring on its own)
	if spr == null:
		return
	dtrail = SoulTrail.make(self, spr, life, scale0, interval, col)
	_trail_move = true

func trail_move() -> void:   # vt+0x48c / vt+0x498: takes the point / frame / flip / angle the part has after this update
	_trail_move = true

func trail_release() -> void:   # vt+0x49c
	if dtrail != null and is_instance_valid(dtrail):
		dtrail.stop()

func _trail_update(dt: float) -> void:
	if dtrail == null or not is_instance_valid(dtrail):
		dtrail = null
		return
	if _trail_move:
		_trail_move = false
		dtrail.move(spr)
	dtrail.tick(dt)

func trail_count() -> int:   # live trail nodes of this shot (the running one and released ones still fading)
	var n := 0
	for c in get_children():
		if c is SoulTrail and not c.is_queued_for_deletion():
			n += 1
	return n

## A p_com00 puff at `pos` (anim `a`), playing once and freeing itself.
static func puff(parent: Node, pos: Vector2, a: int, sheet_dir := COM00) -> Node2D:
	var p := Puff.new()
	p.position = pos
	p.a = a
	p.sheet = sheet_dir
	parent.add_child(p)
	return p

class Puff extends Node2D:
	var a := 1
	var sheet := SomaDllShot.COM00
	var ticks := 0.0
	var spr: Sprite2D = null
	func _ready() -> void:
		z_index = DrawOrder.FRONT   # layer 5, depth 25000
		if FileAccess.file_exists(sheet + "/object.json"):
			spr = SomaSoulFx.frame_sprite(sheet, 0)
			if spr != null:
				add_child(spr)
		_draw_frame()
	func _draw_frame() -> void:
		if spr != null:
			SomaSoulFx.set_frame(spr, sheet, SomaSoulFx.anim_frame(sheet, a, ticks, false), false)
	func _physics_process(dt: float) -> void:
		ticks += minf(dt, Player.DT_MAX) * OpdLoader.TICK_RATE
		var d := SomaSoulFx.data(sheet)
		var tot := 0.0
		if not d.is_empty() and a < d.anims.size():
			for st in d.anims[a].steps:
				tot += float(st.dur)
		if ticks >= maxf(tot - 1.0, 0.0):
			queue_free()
			return
		_draw_frame()
