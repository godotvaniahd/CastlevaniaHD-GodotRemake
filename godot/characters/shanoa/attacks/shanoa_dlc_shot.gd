## Shared body of Shanoa's three DLC glyph objects (Globus 2066, Acerbatus 2067, Luminatio 2068; docs/attacks/glyph/globus.md, acerbatus.md, luminatio.md).
## They are DLL shots (record o36 = 1) with their own sprite sets (p_ram13 / p_ram12 / p_ram06 -> assets/fx/skill/dlc_ram13 / dlc_ram12 / dlc_ram06) and run on the same
## shot host as ShanoaGlyphShot (CharacterSpells: `dead`, `power`, `hit_rects()`, `on_hit()`, `_on_solid()` for a guard region, `vel` for the knock direction).
class_name ShanoaDlcShot extends Node2D

const GLOBUS := 2066
const ACERBATUS := 2067
const LUMINATIO := 2068
const DIRS := {2066: "res://assets/fx/skill/dlc_ram13", 2067: "res://assets/fx/skill/dlc_ram12", 2068: "res://assets/fx/skill/dlc_ram06"}

var id := GLOBUS
var dir := 1                  # f = +1 when the facing flag is 0 (facing right)
var power := 0.0
var index := 0                # 0 / 1 of the two Globus / Luminatio objects
var level_byte := 0           # glyph level - 1
var dead := false
var vel := Vector2.ZERO
var state := 0
var t := 0.0
var hit_on := true
var is_solid := Callable()    # set by CharacterSpells._add_shot (StageHit.point)
var stage_hit: StageHit = null
var type_at := Callable()     # collision byte at a pixel (set by _add_shot)
var sf: SpriteFrames
var mat: ShaderMaterial

static func is_dlc(glyph_id: int) -> bool:
	return DIRS.has(glyph_id)

## Objects per cast: Globus and Luminatio push a second object from their init, Acerbatus one.
static func object_count(glyph_id: int) -> int:
	return 1 if glyph_id == ACERBATUS else 2

static func make_cast(glyph_id: int, facing: int, dmg: float, cast_point: Vector2, lvl: int) -> Array:
	var out := []
	for i in object_count(glyph_id):
		var s: ShanoaDlcShot
		match glyph_id:
			GLOBUS:
				s = ShanoaGlobus.new()
			ACERBATUS:
				s = ShanoaAcerbatus.new()
			_:
				s = ShanoaLuminatio.new()
		s.setup_dlc(glyph_id, facing, dmg, cast_point, i, lvl)
		out.append(s)
	return out

func setup_dlc(glyph_id: int, facing: int, dmg: float, cast_point: Vector2, i: int, lvl: int) -> void:
	id = glyph_id
	dir = -1 if facing < 0 else 1
	power = dmg
	index = i
	level_byte = lvl
	position = cast_point + start_offset() * Vector2(dir, 1.0)
	z_index = DrawOrder.FRONT   # the glyph DLLs give every part layer 5
	var d: String = DIRS[id]
	sf = OpdLoader.load_object(d)
	mat = OpdLoader.make_material(d)

## Spawn offset from the cast point (x times the facing sign).
func start_offset() -> Vector2:
	return Vector2.ZERO

func _solid(p: Vector2) -> bool:
	return is_solid.is_valid() and is_solid.call(p)

## An animated part of the OPD (anim index n), uncentred, placed by the frame offsets (SpriteFlip.place).
func new_part(anim: int, looped: bool, mirror: bool, parent: Node = null) -> AnimatedSprite2D:
	var s := StepSprite.new()
	var nm := "a%03d" % anim
	sf.set_animation_loop(nm, looped)
	s.sprite_frames = sf
	s.material = mat
	s.centered = false
	s.animation = nm
	s.set_meta("mirror", mirror)
	s.frame_changed.connect(func() -> void: _place(s))
	(parent if parent != null else self).add_child(s)
	s.play()
	_place(s)
	return s

func set_anim(s: AnimatedSprite2D, anim: int, looped: bool) -> void:
	var nm := "a%03d" % anim
	sf.set_animation_loop(nm, looped)
	s.animation = nm
	s.frame = 0
	s.play()
	_place(s)

func _place(s: AnimatedSprite2D) -> void:
	var offs: Array = sf.get_meta("offsets")[s.animation]
	SpriteFlip.place(s, offs[mini(s.frame, offs.size() - 1)], bool(s.get_meta("mirror", false)))

## A single OPD frame (static part), uncentred at its offset, mirrored when asked.
func new_frame(n: int, mirror: bool, parent: Node = null) -> Sprite2D:
	var f: Dictionary = (sf.get_meta("frames") as Array)[n]
	var s := Sprite2D.new()
	s.texture = OpdLoader.held("%s/frames/%03d.png" % [DIRS[id], n])
	s.material = mat
	s.centered = false
	s.flip_h = mirror
	s.position = Vector2(SpriteFlip.mirror_x(float(f.ox), float(f.w), mirror), float(f.oy))
	(parent if parent != null else self).add_child(s)
	return s

## The OPD boxes of an OPD frame at `at`.
func frame_box(n: int, at: Vector2, mirror := false) -> Array:
	var f: Dictionary = (sf.get_meta("frames") as Array)[n]
	var out := []
	for b in f.boxes:
		out.append(SpriteFlip.box(b, at, mirror))
	return out

## The OPD frame index the part shows now.
func frame_of(s: AnimatedSprite2D) -> int:
	return int((sf.get_meta("steps") as Dictionary)[s.animation][s.frame])

func hit_rects() -> Array:
	return []

## Contact with an enemy / breakable shot (CharacterSpells calls it after the hit).
func on_hit(_e: Node2D) -> void:
	pass

## A guard region was hit (shared fix 2, 0x82534be0).
func _on_solid() -> void:
	pass

## Tile test of the update: false for the tiles the DLL shots ignore (half-surface tiles: bit 0x20 without 0xc4; floor-only tiles: bit 1 without bit 2).
func blocking_at(p: Vector2) -> bool:
	if not _solid(p):
		return false
	if type_at.is_valid():
		var tt: int = type_at.call(p)
		if (tt & 0x20) != 0 and (tt & 0xc4) == 0:
			return false
		if (tt & 1) != 0 and (tt & 2) == 0:
			return false
	return true

func _end() -> void:
	dead = true
	queue_free()
