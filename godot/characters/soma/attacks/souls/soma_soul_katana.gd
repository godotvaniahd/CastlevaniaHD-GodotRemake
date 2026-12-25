# Soma's Oxocutioner soul (DLC local 0x58; SO-B2-40, docs/attacks/soul/oxocutioner.md): `dllshotSoulFumaKyokotsu`, mode 0 (the player's soul). 1 / 2 / 4 katanas around Soma's FEET point:
# katana k is held at P + (offs_k.x dir_k, offs_k.y), offs = (24, -16), (24, -16), (16, -48), (16, -48); katana k + 1 faces the other way (dir_{k+1} = -dir_k) and is pushed 0.1 s after
# katana k while k < [0, 0, 0, 1, 1, 1, 1, 1, 3][rank] (1 katana at levels 1..3, 2 at 4..8, 4 at level 9). p_kyokotsu anim 2 ("katana kaiten") looped, hidden at first, flip x when
# dir >= 0, layer 5 depth 25000. State 0: anim 2 restarted -> 1; state 1 (0.3 s): box off, the shown byte toggles every update; state 2 (2.0 s): box ON, palette row cycles
# [9 .. 15] every update (rows 0 otherwise), meta flags = row flags | 0x10 (counts as a guard region while it spins), follows P; then anim 1 ("katana", the straight blade), v (300 dir,
# 0), state 4 (the shell tile test 14 dir ahead; after 1.0 s or a tile it stops: v = 0, box off) -> state 7: hidden + DLL_fumacom anim 5 (record vt+0x4ac: sprite list 1) -> removed. Pierces enemies; no guard or
# contact reaction. Flags 0x800010a2 (row), knock 100, re-hit 20 f. Rule 9: BREAKABLE NO (no hurt record). No SE in the player mode.
class_name SomaSoulKatana extends SomaDllShot
const FLAGS := 0x800010a2
const NEXT_COUNT := [0, 0, 0, 1, 1, 1, 1, 1, 3]
const OFFS := [Vector2(24, -16), Vector2(24, -16), Vector2(16, -48), Vector2(16, -48)]
const PAL := [9, 10, 11, 12, 13, 14, 15]
const PUSH_AFTER := 0.1
const MATERIALISE := 0.3
const ARMED := 2.0
const SLASH_SPEED := 300.0
const SLASH_TIME := 1.0
var k := 0
var feet_point := Callable()     # () -> Vector2: the owner's feet point (0x82448998)
var on_shot := Callable()
var pushed := false
var timer := 0.0
var pal_i := 0
var tile_ofs := Vector2.ZERO
var next_katana: SomaSoulKatana = null

func _init() -> void:
	box_mode = BoxMode.QUAD   # SO-G5: the DLL calls vt+0x17c once
	sheet = "res://assets/enemies_dlc/03/dll_kyokotsu/kyokotsu"
	anim = 2
	shown = false
	box_on = false

func _init_soul() -> void:
	flip_x = dir >= 0
	tag(FLAGS, 100.0)

func held_point() -> Vector2:
	var o: Vector2 = OFFS[clampi(k, 0, 3)]
	if feet_point.is_valid():
		var p = feet_point.call()
		if p is Vector2:
			return (p as Vector2) + Vector2(o.x * dir, o.y)
	return position

func _palette(row: int) -> void:
	if spr != null and spr.material is ShaderMaterial:
		(spr.material as ShaderMaterial).set_shader_parameter("palette_offset", row)

func _push_next() -> void:
	pushed = true
	var n := SomaSoulKatana.new()
	n.k = k + 1
	n.setup_soul(level, -dir, power)
	n.feet_point = feet_point
	n.on_shot = on_shot
	n.stage_hit = stage_hit
	n.is_solid = is_solid
	n.targets = targets
	n.position = n.held_point()
	next_katana = n
	if on_shot.is_valid():
		on_shot.call(n)
	elif get_parent() != null:
		get_parent().add_child(n)

func _update(dt: float) -> void:
	if not pushed and k < int(NEXT_COUNT[clampi(rank, 0, 8)]) and t >= PUSH_AFTER:
		_push_next()
	if state < 4:
		position = held_point()
	match state:
		0:
			play(2)
			_palette(0)
			state = 1
			timer = 0.0
		1:
			box_on = false
			shown = not shown
			timer += dt
			if timer >= MATERIALISE:
				shown = true
				timer = 0.0
				state = 2
		2:
			box_on = true
			pal_i = (pal_i + 1) % PAL.size()
			_palette(int(PAL[pal_i]))
			tag(FLAGS | 0x10, 100.0)
			timer += dt
			if timer >= ARMED:
				_palette(0)
				tag(FLAGS, 100.0)
				play(1)
				vel = Vector2(SLASH_SPEED * dir, 0)
				tile_ofs = Vector2(14.0 * dir, 0)
				timer = 0.0
				state = 4
		4:
			timer += dt
			if shell_tile(position + tile_ofs) or timer >= SLASH_TIME:
				vel = Vector2.ZERO
				box_on = false
				state = 7
				shown = false
				var host := get_parent()
				if host != null:
					SomaDllShot.puff(host, position, 5, SomaDllLife.FUMACOM)   # record vt+0x4ac {sprite list 1 = DLL_fumacom, anim 5}
		7:
			state = 8
		8:
			remove()
