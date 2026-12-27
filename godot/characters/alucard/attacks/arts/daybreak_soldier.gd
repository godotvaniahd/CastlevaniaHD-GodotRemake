## Daybreak summon units, classes 0..5 (docs/attacks/art/weapon-art-alucard.md "Row 9" Summons + per-class table; WA-AL09f..h). One class for the six units (the exe has six ctors on one base:
## 0x8255a8c8, 0x8255b430, 0x8255bcc8, 0x8255cf80, 0x8255d5a0, 0x8255f3a0). The object point is the FEET: the P_ARSW08 part sits at (4 f, -23) (walkers) or (0, -23) (the others) and is
## flipped when f > 0 (the art faces left). Every update vy += 500 dt with the floor snap (floor probe at the feet < 0 -> vy 0, y += probe). Palette row / power multiplier per class and
## sub-variant (0 / 1 / 2 -> x 1.0 / 1.1 / 1.2). Box = the current frame's box at the part. End (0x8255c698 / 0x8255df38 / 0x8255fe78): on the first enemy contact or guard region
## (+0x90 / +0x94, `contacts`), the walker's front probe or 20 s: velocity 0, anim frozen, hit off, 0.5 s fade (alpha 1 - 2 t), removed.
## Class 0 / 1 walkers (anims 6 / 7): vx 48 f, slope slow-down cos 1 / sqrt 2, 2 / sqrt 5, 4 / sqrt 17 (slope kinds 1 / 2 / 3), feet snapped with the floor probe at y + 6 on slopes,
## front probe at (10 f, -16). Class 2 / 3 archers (anims 8 / 9): an arrow at anim clock 0.65 s each loop from (19 f, -38) / (19 f, -28); at the wrap after a shot SE 0x5a while < 2 shots,
## else the fade. Class 4 wizard (anim 10): two spells every 1.5 s at (20 f, -60) and (-20 f, -70) (two casts), fade at 4 s. Class 5 witch (anim 11 once): one fire at (0, -64) at 3.0 s;
## at 4.46 s the fire is launched (if still waiting), anim 12 for 2.1 s, then the fade. Not built: the kill-zone end (tile region kind 3, 0x823c33d0: no Godot region helper).
## Frees itself when its owner is removed.
class_name DaybreakSoldier extends AlucardCastObject

const GRAV := 500.0
const SPEED := 48.0
const LIFE := 20.0
const FADE := 0.5
const ANIM := [6, 7, 8, 9, 10, 11]
const ROWS := [[0, 1, 14], [0, 1, 16], [0, 3, 10], [0, 1, 8], [0, 3, 9], [0, 1, 7]]
const MULT := [1.0, 1.1, 1.2]
const SLOPE_COS := [1.0, 0.70710678, 0.89442719, 0.97014250]   # 1 / sqrt 2, 2 / sqrt 5, 4 / sqrt 17
const ARROW_AT := [Vector2(19, -38), Vector2(19, -28)]
const SPELL_AT := [Vector2(20, -60), Vector2(-20, -70)]

var terrain: StageHit = null
var spawner: Callable = Callable()
var cls := 0
var sub := 0
var power_mult := 1.0
var part := WeaponArtPart.new()
var vel := Vector2.ZERO
var fading := false
var fade_t := 0.0
var hit_on := true
var shots := 0           # +0x17d (archers) / +0x180 (wizard casts)
var _armed := true
var _last_clock := 0.0
var _cast_t := 0.0
var _phase_t := 0.0
var _witch_phase := 0
var fire: DaybreakShot = null

func setup_unit(facing: int, spot: Vector2, p_cls: int, p_sub: int, point: Callable) -> void:
	setup_cast(facing, point, spot)
	free_with_owner = point.is_valid()
	cls = p_cls
	sub = p_sub
	power_mult = MULT[sub]

func walker() -> bool:
	return cls <= 1

func part_ofs() -> Vector2:
	return Vector2(4.0 * dir, -23.0) if walker() else Vector2(0.0, -23.0)

func _ready() -> void:
	part.use_pivot = true
	part.play(self, WeaponArtPart.AR, "arsw08", int(ANIM[cls]), -dir, cls != 5)
	if part.pivot != null:
		part.pivot.position = part_ofs()
	var r: int = ROWS[cls][sub]
	if r != 0:
		part.set_row(r)

func _end() -> void:
	if not fading:
		fading = true
		fade_t = 0.0
		hit_on = false
		vel = Vector2.ZERO   # 0x8255c698; no gravity from here on: it fades where it is

func _update(dt: float) -> void:
	if fading:
		fade_t += dt
		if part.pivot != null:
			part.pivot.modulate.a = clampf(1.0 - 2.0 * fade_t, 0.0, 1.0)
		if fade_t >= FADE:
			finish()
		return
	var wrapped := part.advance(dt) if cls == 5 else false
	if age >= LIFE:
		_end()
		return
	match cls:
		0, 1:
			_walk(dt)
		2, 3:
			_archer()
		4:
			_wizard(dt)
		5:
			_witch(dt, wrapped)
	if cls != 5:
		part.advance(dt)
	_fall(dt)

func _fall(dt: float) -> void:
	if terrain != null and terrain.moving_collider_at(int(position.x), int(position.y)):   # WA-AL09i: the feet inside a moving collider (kind bit 29) end the unit before the floor snap
		_end()
		return
	vel.y += GRAV * dt
	position.y += vel.y * dt
	if terrain != null:
		var fp := terrain.floor_ofs(int(position.x), int(position.y), false, true)
		if fp < 0:
			vel.y = 0.0
			position.y += float(fp)

func _walk(dt: float) -> void:
	vel.x = SPEED * dir
	var dx := vel.x * dt
	if terrain != null:
		var t := terrain.tile_px(int(position.x), int(position.y))
		var k := (t & 0xc0) >> 6
		if k != 0:
			dx -= dx * (1.0 - float(SLOPE_COS[k]))   # x pulled back by dt vx (1 - cos)
			var fp := terrain.floor_ofs(int(position.x + dx), int(position.y) + 6, false, true)
			if fp < 0:
				position.y += 6.0 + float(fp)
	position.x += dx
	if _front_blocked():
		_end()

## Front probe at (x + 10 f, y - 16): a tile byte other than 0 / 4 / 8 / slope / half-surface ends the walk.
func _front_blocked() -> bool:
	if terrain == null:
		return false
	var p := position + Vector2(10.0 * dir, -16.0)
	var t := terrain.tile_px(int(p.x), int(p.y))
	if t == 0:
		return terrain.floor_ofs(int(p.x), int(p.y), false, true) != 0 or terrain.edge_r(int(p.x), int(p.y), true) != 0
	if t == 4 or t == 8 or (t & 0xc0) != 0:
		return false
	if (t & 0x20) != 0 and (t & 0xc4) == 0:
		return false
	return true

func _archer() -> void:
	var c := part.clock()
	if _armed and c >= 0.65:
		_armed = false
		shots += 1
		var o := DaybreakShot.new()
		var at: Vector2 = ARROW_AT[cls - 2]
		o.setup_shot(DaybreakShot.ARROW, dir, position + Vector2(at.x * dir, at.y), owner_point)
		_spawn(o)
	elif not _armed and c < _last_clock:
		if shots < 2:
			Player.attack_se(self, 0x5a, position)
			_armed = true
		else:
			_end()
	_last_clock = c

func _wizard(dt: float) -> void:
	_phase_t += dt
	if shots < 2:
		_cast_t += dt
		if _cast_t >= 1.5:
			_cast_t -= 1.5
			shots += 1
			for at in SPELL_AT:
				var o := DaybreakShot.new()
				o.setup_shot(DaybreakShot.SPELL, dir, position + Vector2(at.x * dir, at.y), owner_point)
				_spawn(o)
	if _phase_t >= 4.0:
		_end()

func _witch(dt: float, _wrapped: bool) -> void:
	_phase_t += dt
	if _witch_phase == 0:
		if fire == null and _phase_t >= 3.0:
			fire = DaybreakShot.new()
			fire.setup_shot(DaybreakShot.FIRE, dir, position + Vector2(0.0, -64.0), owner_point)
			_spawn(fire)
		if _phase_t >= 4.46:
			if is_instance_valid(fire) and fire.state <= 1:
				fire.launch()
			_witch_phase = 1
			_phase_t = 0.0
			part.play(self, WeaponArtPart.AR, "arsw08", 12, -dir)
			if part.pivot != null:
				part.pivot.position = part_ofs()
	elif _phase_t >= 2.1:
		_end()

func _spawn(o: Node2D) -> void:
	o.terrain = terrain
	if spawner.is_valid():
		spawner.call(o)
		if has_meta("snap"):
			o.set_meta("snap", (get_meta("snap") as Dictionary).duplicate())   # power copied from the unit
	else:
		(get_parent() if get_parent() != null else self).add_child(o)

## +0x90 / +0x94: any guard region or enemy contact ends the unit (its frame box is its attack).
func contacts(atk: Object) -> void:
	if not fading and hit_on and ArtContact.touch(atk, hit_rects(), true) != ArtContact.NONE:
		_end()

## AL-I-1 candle contact (message 2, slot 0x8255c698): the unit ends as on an enemy contact.
func on_candle(_c: Node2D) -> void:
	if not fading and hit_on:
		_end()

func hit_rects() -> Array:
	if dead or fading or not hit_on or part.pivot == null or not part.pivot.visible:
		return []
	return part.world_boxes(position + part.pivot.position)

func finish() -> void:
	part.free_part()
	super.finish()
