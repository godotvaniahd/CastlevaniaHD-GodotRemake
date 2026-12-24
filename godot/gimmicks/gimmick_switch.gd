# footSwitch (set.dat class, init 0x823925f0, update vt 0x82392850, docs/STAGES.md "Boss door and footSwitch").
# State machine decoded from the update (obj+0xe4): 1 idle -> contact -> 2 (0.1 s) -> pressed, message to the children -> 3 pressed;
# p1 == 0 (not latching) and contact gone -> 4 (0.1 s) -> released, message again -> 1. Children = set.dat objects whose `+` parent is this switch.
# Message 0x20a(byte) is sent on every change only when p0 != 0 (both chapter 1 switches: `toggled`); p0 == 0 sends 0x209 to the children on the press only (`pressed`;
# no placed switch uses it, footswitch_test checks the data).
# Draw (0x82392b08, checklist run 1): p_hd_sw00 frame 4 (base) at (x, y) and frame 5 (plate) at (x, y + offset), offset -4 up / 0 down with the 0.1 s linear ramps of states 2 / 4
# (offset [0x821bde38] = -4); layer 5 FRONT, depth [0x829224e8] (base) / + 65.536 (plate): the plate is added after the base.
# Contact: the exe's solid 32 x 16 box (x - 16, y)..(x + 16, y + 16) gets message 0x204 from the bodies resting on it; the senders are the shared open item (roadmap M4/09), so
# Godot takes the players' collision boxes standing on the top line. The snap is the shared snapFloor (stage_objects.snap_floor, 4 probes + climb, 2026-11-16).
class_name FootSwitch extends Node2D
signal toggled(pressed: bool)   # 0x20a {byte} to the children (p0 != 0)
signal pressed                    # the press (state 2 -> 3): 0x209 to the children when p0 == 0
const DELAY := 0.1                 # state 2 and 4 last 0.1 s (f8 * 10 >= 1)
const HALF_W := 16.0               # the solid box (x - 16 .. x + 16)
const OFFSET_UP := -4.0            # plate offset [0x821bde38]
const DIR := "res://assets/gimmicks/switch"
var base_spr: Sprite2D = null
var plate_spr: Sprite2D = null
const SE_PUSH := 232               # 0xe8 = SE_GM_SWITCH_PUSH (sluice.md, se.json)
var p0 := true
var latch := false                 # p1 (obj+0xec): stays pressed once pressed
var state := 1
var t := 0.0
var down := false                  # obj+0xfd: last sent message byte
var held := false                  # obj+0xfc: contact seen in state 1
var contact := false               # test hook: forces contact when set

func build() -> void:
	z_index = DrawOrder.FRONT   # layer 5
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var mat := OpdLoader.make_material(DIR)
	base_spr = _frame_sprite(d.frames[4], mat)
	plate_spr = _frame_sprite(d.frames[5], mat)   # added after the base: one depth step in front
	_draw_plate()

func _frame_sprite(f: Dictionary, mat: Material) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.material = mat
	s.texture = load(DIR + "/" + f.png)
	s.position = Vector2(f.ox, f.oy)
	add_child(s)
	return s

# Plate offset +0x100 (Update 0x82392850): up -4 (state 1), going down (1 - 10 t) x -4, down 0 (state 3), going up 10 t x -4.
func plate_offset() -> float:
	match state:
		2: return (1.0 - minf(t * 10.0, 1.0)) * OFFSET_UP
		3: return 0.0
		4: return minf(t * 10.0, 1.0) * OFFSET_UP
	return OFFSET_UP

func _draw_plate() -> void:
	if plate_spr != null:
		plate_spr.position = Vector2(-16, plate_offset())   # frame 5 ox -16, oy 0

# A body resting on the box: a player's collision box standing on the top line (x - 16 .. x + 16, y), same rule as the movers.
func is_contact(players: Array) -> bool:
	if contact:
		return true
	for p in players:
		if not ("fx" in p) or not p.on_ground or p.dead:
			continue
		var cb: Rect2 = p.col_box() if p is Object and p.has_method("col_box") else Rect2(-4, -44, 8, 43)   # tests pass plain dictionaries
		if p.fx >= position.x - HALF_W + cb.position.x and p.fx < position.x + HALF_W + cb.end.x and absf(p.fy - position.y) <= 2.0:
			return true
	return false

var locks := 0                     # vt+0x64 / +0x68 (0x20b / 0x20c from a moving shutter)
func lock() -> void:
	locks += 1

func unlock() -> void:
	locks = maxi(locks - 1, 0)

func step(dt: float, players: Array) -> void:
	if locks > 0 and (state == 1 or state == 3):   # vt+0x58: states 1 and 3 are skipped while locked, a step on or off is only seen afterwards
		return
	var on := is_contact(players)
	match state:
		1:
			if on and not held:
				held = true
				state = 2
				t = 0.0
				SePlayer.play(SE_PUSH, position)   # sound/effect 0xe8 on contact (STAGES.md)
			elif not on:
				held = false
		2:
			t += dt
			if t >= DELAY:
				down = true
				pressed.emit()
				if p0:
					toggled.emit(true)
				state = 3
				t = 0.0
		3:
			if not latch and not on:
				state = 4
				t = 0.0
				SePlayer.play(SE_PUSH, position)   # effect 0xe8 on release (STAGES.md)
		4:
			t += dt
			if t >= DELAY:
				down = false
				if p0:
					toggled.emit(false)
				state = 1
				t = 0.0
	_draw_plate()
