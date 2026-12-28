## Shared base of the Belmont subweapon objects (shot base 0x82534a18 + object update 0x824823a0; JONATHAN.md 4 "Projectiles").
## Each update: age += dt (pre-step), pos += v dt (no tile blocking), the subclass update (vtable +0x68), then the tile probe: the point
## pos + `probe` touching a tile calls `_on_tile(type)` (slot +0x6c); a touched solid object calls `_on_solid()` (+0x90); an enemy hit
## calls `_on_enemy()` (+0x94, empty = the shot pierces). `harmful` is the hit flag +0xc0. Sprites: a static OPD frame (0x82483918) or an
## OPD anim (0x82483720) of the `uy` parts; the hit box is the frame's OPD box, mirrored with the facing.
## GAP: boxes do not rotate with the sprite.
class_name BelmontShot extends Node2D

const UY := "res://assets/fx/skill/uy/"
const G := 588.011           ## gravity of the falling / fading states (0x821df910)

## Subweapon record row 0..11, level 1..9, level byte b = level - 1 (+0x9e).
var row := 0
var level := 1
var b := 0
var dir := 1                 ## 1 = facing right (+0x17c etc. = facing-left flag)
var power := 0.0
var vel := Vector2.ZERO
var harmful := true
var dead := false
var ended := false            ## end flag (RA-T1 / RD-E1): stopped, box off, removed on the next update (the end anim is one frame)
var age := 0.0               ## +0x170
var probe := Vector2.ZERO    ## tile probe offset +0x34 / +0x38
## Shell byte +0x15e = 1 (SO-P6-2): a tile contact counts only after the forward room trace (ShotTilePrecheck, contact check 0x82482ac0). The subclass ctor sets it;
## `launch_room` (+0x15f) = the room id under the spawn point, recorded on the first update before the move (0x82482128). Solid objects (+0x90) are not checked.
var tile_precheck := false
## Shot DLL behind the host shell (retro subweapons, Javelin, Fuma, Simon): speed limit 600 px/s (0x82490310). The exe's own subweapons have none.
var dll_shell := false
var launch_room := -1
## Hooks the thrower fills (BelmontSubweapons / CharacterSpells._add_shot).
var is_solid: Callable = Callable()      ## Vector2 -> bool (stage.hit.point)
var tile_type: Callable = Callable()     ## Vector2 -> tile type byte touched there, 0 = none (contact_type)
var solid_hit: Callable = Callable()     ## Rect2 -> bool: touching a solid object (region flag 0x10)
var on_enemy_hit: Callable = Callable()  ## enemy -> (use-counter points)
var add_shot: Callable = Callable()      ## BelmontShot -> registers a shot this one spawns (flames, extra stars)
var host_ref: WeakRef = null              ## the cast host that registered this shot (C6)
var thrower: Node2D = null               ## the player (Cross catch, Wrecking Ball pivot)
# sprite
var spr := Sprite2D.new()
var part := ""
var frame := -1
var _box := Rect2()
var _steps: Array = []
var _step := 0
var _tick := 0.0
var anim_done := false

static var _opd := {}

## Common setup: row, level 1..9, facing, power and the spawn point.
func setup(r: int, lvl: int, facing: int, dmg: float, at: Vector2) -> void:
	row = r
	level = clampi(lvl, 1, 9)
	b = level - 1
	dir = -1 if facing < 0 else 1
	power = dmg
	position = at

## C6: the registering hook is usable only while its host (the thrower's cast host) is alive; a child shot of a removed thrower goes to the parent
## node and frees itself like any shot.
func has_host() -> bool:
	return add_shot.is_valid() and host_ref != null and host_ref.get_ref() != null

## A child shot inherits the hooks of this one (power, callbacks, stage access).
func adopt(s: BelmontShot) -> void:
	s.row = row; s.level = level; s.b = b; s.dir = dir; s.power = power
	s.is_solid = is_solid; s.tile_type = tile_type; s.solid_hit = solid_hit; s.stage_hit = stage_hit
	s.on_enemy_hit = on_enemy_hit; s.add_shot = add_shot; s.host_ref = host_ref; s.thrower = thrower if is_instance_valid(thrower) else null
	for m in get_meta_list():
		s.set_meta(m, get_meta(m))

## Folder of the OPD parts this shot draws from (the `uy` sets; Simon's Vampire Killer shot draws from his own player set).
var base_dir := UY
## M-P1: subtract the OPD frame pivot (px, py) from sprite and box (draw 0x823d5008, box getter 0x823d34e0). Off for the other sets, on for Maria's objects.
var use_pivot := false

static func opd(name: String, dir := UY) -> Dictionary:
	var key := dir + name
	if not _opd.has(key):
		var path := dir + name + "/object.json"
		_opd[key] = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
	return _opd[key]

var _art_at := Vector2.ZERO
## The part's scale: it works about the shot's point (sprite matrix 0x823d69e0), the sprite node sits at the picture's corner.
var art_scale := 1.0:
	set(v):
		art_scale = v
		spr.position = _art_at * v
		spr.scale = Vector2.ONE * v

## Shows frame `n` of part `name` (uy00..uy04); its box becomes the hit box.
func set_frame(name: String, n: int) -> void:
	part = name
	frame = n
	var o := opd(name, base_dir)
	if o.is_empty() or n >= o.frames.size():
		return
	var f: Dictionary = o.frames[n]
	var pv := Vector2(float(f.get("px", 0)), float(f.get("py", 0))) if use_pivot else Vector2.ZERO
	var bs: Array = f.get("boxes", [])
	_box = Rect2(bs[0].x - pv.x, bs[0].y - pv.y, bs[0].w, bs[0].h) if bs.size() > 0 else Rect2()
	if f.get("png") == null:
		spr.texture = null
		return
	spr.texture = OpdLoader.held(base_dir + name + "/" + f.png)
	spr.material = OpdLoader.make_material(base_dir + name)
	spr.centered = false
	spr.flip_h = dir < 0
	_art_at = Vector2(f.ox - pv.x, f.oy - pv.y) if dir > 0 else Vector2(-(f.ox - pv.x + f.w), f.oy - pv.y)
	spr.position = _art_at * art_scale
	spr.scale = Vector2.ONE * art_scale

## Plays anim `n` of part `name` (steps of {frame, dur} at 60.0 ticks/s); `anim_done` when a non-looping anim ends.
func set_anim(name: String, n: int) -> void:
	var o := opd(name, base_dir)
	_steps = o.anims[n].steps if not o.is_empty() and n < o.anims.size() else []
	_step = 0
	_tick = 0.0
	anim_done = false
	if not _steps.is_empty():
		set_frame(name, int(_steps[0].frame))

func _anim_step(dt: float, loop: bool) -> void:
	if _steps.is_empty() or anim_done:
		return
	var end := -1.0
	for step in _steps: end += float(step.dur)
	end = maxf(end, 0.0)
	_tick += dt * OpdLoader.TICK_RATE
	if _tick >= end:
		if loop:
			_tick = maxf(_tick - end, 0.0) if end > 0.0 else 0.0
		else:
			_tick = end
			anim_done = true
	var remaining := _tick
	for i in _steps.size():
		if remaining < float(_steps[i].dur) or i == _steps.size() - 1:
			if i != _step:
				_step = i
				set_frame(part, int(_steps[i].frame))
			break
		remaining -= float(_steps[i].dur)

func _ready() -> void:
	z_index = DrawOrder.layer_depth(3, 25065.536)   # every subweapon start: layer 3, depth 25000 + 65.536
	add_child(spr)
	_start()

## Virtual: init (vtable +0x08 / +0x60): sprite, velocity, spawn sounds.
func _start() -> void:
	pass

## Virtual: one update (vtable +0x68) after the move.
func _update(_dt: float) -> void:
	pass

## The base effect of a tile contact (+0x15b, ShotTileHit.once): on in the classes that leave the ctor's 1.
var wall_fx := false

## Virtual: the probe point touched a tile of type `t` (slot +0x6c).
func _on_tile(_t: int) -> void:
	pass

## Virtual: touched a solid object (slot +0x90).
func _on_solid() -> void:
	pass

## Virtual: hit an enemy (slot +0x94); empty = pierce.
func _on_enemy(_e: Node2D) -> void:
	pass

func _physics_process(dt: float) -> void:
	if dead:
		return
	step(minf(dt, Player.DT_MAX))

## One frame of the object (tests call this directly).
func step(dt: float) -> void:
	if ended:
		remove()
		return
	age += dt
	if tile_precheck and launch_room < 0 and stage_hit != null:
		launch_room = stage_hit.room_px(position)
	position += vel * dt
	_update(dt)
	if dll_shell:
		vel = DllShotBase.shell_cap(vel)
	if trail != null and trail_on:
		trail.feed(position)
	if dead:
		return
	if tile_type.is_valid():
		var t: int = tile_type.call(position + probe)
		if t != 0 and (not tile_precheck or stage_hit == null or ShotTilePrecheck.passes(stage_hit, position + probe, vel, launch_room)):
			if wall_fx:
				ShotTileHit.once(self, position + probe)
			_on_tile(t)
	if not dead and solid_hit.is_valid() and harmful and solid_hit.call(world_box()):
		_on_solid()

func world_box() -> Rect2:
	var r := _box
	if dir < 0:
		r = Rect2(-(r.position.x + r.size.x), r.position.y, r.size.x, r.size.y)
	return Rect2(position + r.position, r.size)

func hit_rects() -> Array:
	if dead or not harmful or _box.size == Vector2.ZERO:
		return []
	return [world_box()]

## CharacterSpells calls this after a hit on enemy `e`.
func on_hit(e: Node2D) -> void:
	if on_enemy_hit.is_valid():
		on_enemy_hit.call(e)
	_on_enemy(e)

## Colour fade `t` seconds in at `rate` alpha units per second (`t x rate - 255` in the game).
func fade(t: float, rate: float) -> void:
	modulate.a = clampf(1.0 - t * rate / 255.0, 0.0, 1.0)

func fall(dt: float, cap := 300.0) -> void:
	if vel.y < cap:
		vel.y += G * dt

func solid_at(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

## The shot shell's floor and ceiling probe (0x823c2d80 / 0x823c29c8) at a point: the offset out of the solid, 0 = free. Without a stage (tests) by `is_solid`.
func floor_probe(p: Vector2) -> int:
	if stage_hit != null:
		return stage_hit.floor_ofs(int(p.x), int(p.y), false, true)
	var n := 0
	while n < 17 and solid_at(Vector2(int(p.x), int(p.y) - n)):
		n += 1
	return -n

func ceil_probe(p: Vector2) -> int:
	if stage_hit != null:
		return stage_hit.ceil_ofs(int(p.x), int(p.y), true)
	var n := 0
	while n < 17 and solid_at(Vector2(int(p.x), int(p.y) + n)):
		n += 1
	return n

## The shot ends: velocity 0, hit flag off, removed on the next update.
func end_shot() -> void:
	if ended or dead:
		return
	ended = true
	vel = Vector2.ZERO
	harmful = false

func remove() -> void:
	dead = true
	queue_free()

## Tile type touched at pixel `p`, 0 = none: the shared contact test of every exe shot (StageHit.shot_type).
static func contact_type(h: StageHit, p: Vector2) -> int:
	return h.shot_type(int(floor(p.x)), int(floor(p.y)))

## Line trail (class 0x82235320) behind this shot: fed with the position every step while `trail_on`; lives in the parent so it outlives the shot.
var trail: LineTrail = null
var trail_on := true

func add_trail(keep: float, full: float, c_new: Color, c_old: Color, z: int) -> void:
	trail = AttackFx.tag(LineTrail.new()) as LineTrail
	trail.setup(keep, full, c_new, c_old, z)
	trail.owner_ref = weakref(self)
	trail.feed(position)
	if get_parent() != null:
		get_parent().add_child.call_deferred(trail)

## The stage the shot touches (set by CharacterSpells._add_shot): the probes of `contact_normal`.
var stage_hit: StageHit = null

## Contact normal of the object update (0x82483d08, docs/attacks/shared/subweapon-shot.md 7): a unit axis vector, x to the right, y UP (a floor gives (0, +1)).
## Uses the shot velocity, position + probe offset and the wall / floor / ceiling probes of the stage; the tile bytes 16 px to each side decide that solid ground
## on both sides is not a wall.
func contact_normal() -> Vector2:
	return normal_at(stage_hit, position + probe, vel)

## The same rule for any object (Charlotte Summon Skeleton bone, SK-N1): `p` = the probe point, `v` = the object velocity.
static func normal_at(stage_hit: StageHit, p: Vector2, v: Vector2) -> Vector2:
	if stage_hit == null:
		return Vector2(0, 1)
	var d := v.normalized() if v != Vector2.ZERO else Vector2.ZERO
	var px := int(floor(p.x))
	var py := int(floor(p.y))
	var dx := 0.0
	var dy := 0.0
	var wall := true   # 0x82483da0 li r25, 1: the flag starts on (dx 0 for |d.x| <= 1e-5 -> (1, 0))
	var right := d.x > 0.0
	var down := d.y > 0.0
	if absf(d.x) > 1e-5:
		dx = absf(float(stage_hit.edge_r(px, py, true) if right else stage_hit.edge_l(px, py, true)))
	if absf(d.y) > 1e-5:
		dy = absf(float(stage_hit.floor_ofs(px, py, false, true) if down else stage_hit.ceil_ofs(px, py, true)))
	if dx > 1e-5:
		var l := stage_hit.tile_px(px - 16, py)
		var r := stage_hit.tile_px(px + 16, py)
		if l != 0 and r != 0 and l != 8 and r != 8:
			wall = false
			dx = 0.0
	if wall and dx <= dy:
		return Vector2(-1, 0) if right else Vector2(1, 0)
	return Vector2(0, 1) if down else Vector2(0, -1)
