## Weapon art row 12, Fist of Tulkas fireball (docs/attacks/art/weapon-art-alucard.md row 12, ctor 0x8256acd8, start 0x8256af58, update 0x8256b2c8): from cast + (5 f, -16) a p_ub11 anim 1
## flame (additive, palette row 0xff, layer 3 depth 10000.001 = behind the players, AL-P5-1) flies at 300 f px/s for up to 60 s, fading in over 0.1 s. No trail (the exe makes none); instead, when the tile at the spawn point has t & 3 == 0, an optcam heat lens
## (copy of part 0, scale 1.7, power 0.2, layer 3, one depth step behind) follows it (AL-P4-2, `0x822348e8`, `0x824bea60`). SE 0x70 at the start.
## End (AL-P4-1, `0x8256b2c8` / `0x8256b530` / `0x8256b5e8`): the shared tile filter at position + (7 f, 0), a touched guard region or an enemy body all go through struck():
## box off, velocity 0, lens off, SE 0x37; the next frame one p_com00 effect anim 0 (palette row 0xc, additive, rotation +-pi/2 by facing) is spawned and the shot is freed.
## The 60 s life ends the same way without the SE. Box = the frame boxes of the sprite. Contact = WeaponCasts `struck()`.
class_name TulkasFireballArt extends AlucardCastObject

const SPEED := 300.0
const LIFE_T := 60.0
const TILE_PROBE := 7.0
const LENS_SCALE := 1.7      # part scale 1.0 + 0.7
const LENS_POWER := 0.2
const LENS_Z := DrawOrder.ENEMY - 1   # layer 3, one depth step behind the fireball
const FLAME_ROW := 0xc
const END_SE := 0x37

var part := WeaponArtPart.new()
var terrain: StageHit = null   # set by AlucardArtObjects (tile end + lens test)
var vel_x := 0.0
var ending := false            # struck(): the flame + removal follow on the next frame
var lens: Sprite2D = null
var lens_mat: ShaderMaterial = null

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point + Vector2(5.0 * (-1 if facing < 0 else 1), -16.0))
	owner_point = Callable()   # a shot: it does not follow the owner
	vel_x = SPEED * dir

func _ready() -> void:
	z_index = DrawOrder.layer_depth(3, 10000.001)   # AL-P5-1: layer 3 depth 10000.001 (0x8292f07c) = DrawOrder.ENEMY, behind the players
	Player.attack_se(self, 0x70, position)
	part.blend = OpdLoader.BLEND_ADD   # additive (0x8256af58)
	part.play(self, WeaponArtPart.UB, "ub11", 1, dir, true)
	part.set_row(0xff)                 # c_ub11 row 255 (cyan -> white ramp; shift_all: row 0 + 255)
	if part.pivot != null:
		part.pivot.z_index = 0         # the object's own z is the part's depth
	var t := terrain.type_at(floori(position.x / 16.0), floori(position.y / 16.0)) if terrain != null else 0
	if t & 3 == 0 and part.sprite != null:
		_build_lens()

func _build_lens() -> void:
	lens = Sprite2D.new()
	lens.centered = false
	lens.scale = Vector2.ONE * LENS_SCALE
	lens_mat = Optcam.material(part.sprite.material, 1.0, LENS_POWER, OpdLoader.BLEND_NORMAL)
	lens.material = lens_mat
	lens.z_as_relative = false
	lens.z_index = LENS_Z
	add_child(lens)
	_lens_sync()

func _lens_sync() -> void:
	if lens == null or part.sprite == null:
		return
	lens.texture = part.sprite.texture
	lens.flip_h = part.sprite.flip_h
	lens.offset = part.sprite.position

func _process(_dt: float) -> void:
	if lens != null:
		_lens_sync()
		Optcam.update_quad_sprite(lens, lens_mat)

func _update(dt: float) -> void:
	if ending:
		_flame()
		return
	position.x += vel_x * dt
	part.advance(dt)
	if part.pivot != null:
		part.pivot.modulate.a = minf(age * 10.0, 1.0)
	if terrain != null and terrain.shot_contact(int(position.x + TILE_PROBE * dir), int(position.y)):
		ShotTileHit.once(self, position + Vector2(TILE_PROBE * dir, 0.0))
		struck()
		return
	if age >= LIFE_T:
		_flame()

func hit_rects() -> Array:
	if dead or ending or part.boxes.is_empty():
		return []
	var out := []
	for b in part.boxes:
		var r: Rect2 = b
		if dir < 0:
			r = Rect2(-(b.position.x + b.size.x), b.position.y, b.size.x, b.size.y)
		out.append(Rect2(position + r.position, r.size))
	return out

## +0x90 / +0x94 (`0x8256b5e8`): a touched guard region or enemy body stops the shot too (SE 0x37), even when the hit itself is blocked by re-hit time.
func contacts(atk: Object) -> void:
	if not dead and not ending and ArtContact.touch(atk, hit_rects()) != ArtContact.NONE:
		struck()

## AL-I-1 candle contact (message 2, slot 0x8256b5e8): ends as on a hit.
func on_candle(_c: Node2D) -> void:
	if not dead and not ending:
		struck()

## The end (tile / guard / body): box off, velocity 0, lens off, SE 0x37; the flame and the removal come with the next update.
func struck() -> void:
	if dead or ending:
		return
	Player.attack_se(self, END_SE, position)
	ending = true
	vel_x = 0.0
	if lens != null:
		lens.queue_free()
		lens = null
		lens_mat = null

## The end flame: p_com00 anim 0, palette row 0xc, additive, rotation +pi/2 facing right (positive angle = counter-clockwise on screen: Godot rotation = -angle, FACTS "Sprite angle handedness").
func _flame() -> void:
	if dead:
		return
	var host := get_parent()
	var f := FxSprite.front(AttackFx.fx_sprite(host, 0, position))   # layer 5 (0x8256b2c8)
	if f != null:
		var m := OpdLoader.make_material(FxSprite.DIR, OpdLoader.BLEND_ADD)
		m.set_shader_parameter("palette_offset", FLAME_ROW)
		f.material = m
		f.rotation = -PI / 2.0 * dir
	finish()

func finish() -> void:
	if lens != null:
		lens.queue_free()
		lens = null
	part.trail_stop()
	part.free_part()
	super.finish()
