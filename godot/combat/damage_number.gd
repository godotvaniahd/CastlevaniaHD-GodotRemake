# Floating damage number on an enemy or player that took damage. V-OBSERVED (Xenia 2026-10-18): red on a player, orange on an enemy.
# Original: the hit handler 0x82246df0 calls 0x825a8088(pos, (int)damage) for every damaging hit (iVar6 > 0; 0xfd colour/state for damage, 0xff for heals).
# Layout (CH-P1-1, CONFIRMED, Opus read 2026-11-22): digits right-aligned, ones digit at the anchor, pitch 7 px to the left per place, node scale
# S = max(z, 1) / z world px per sprite px (z = the original's camera zoom, every frame; 0x825a7560: max(z, 1) x 1920 / screen width 1920), life 1.0 s (t = age in seconds), pop-in per digit scale (4 - 3u, u), u = clamp(4 age, 0, 1).
# Rise (0x825a7c80): y = anchor - rise_factor x h(age) x S, h piecewise linear 16t | 4+24(t-.25) | 11.2+18(t-.55) | 13+12(t-.65) (17.2 at t=1);
# rise_factor 1.5 enemy, 1.0 player heal, 0 player damage. alpha = clamp(5(1-t)) from t = 0.8. Value capped at 9999 (0x825a78b8).
# Glyph ids 0x100+digit = p_com00 frames 256..265 (sign frame 267 for a negative value = enemy heal). Palette row shift 0xfc player red / 0xfd enemy orange /
# 0xff heal green / 0 MP blue via Dust.shift_material (DN-2). Player numbers follow the player (spawn_player), stacked 8 x S per popup in one physics frame.
class_name DamageNumber extends Node2D
const DIR := "res://assets/fx/common/com00"
const FIRST_DIGIT := 256   # p_com00 frames 256..265 = "0".."9"
const SIGN_FRAME := 267    # sign glyph of a negative value (enemy heal)
const LIFE := 1.0
const ROW_PLAYER := 0xfc   # row 2 red, damage on a player
const ROW_ENEMY := 0xfd    # row 3 orange, damage on an enemy
const ROW_HEAL := 0xff     # row 5 green, HP heal
const ROW_MP := 0          # row 6, the digits' own blue: MP gain of a used item (0x8244e3c8 with flag 1)
const RISE_ENEMY := 1.5
const ADVANCE := 7.0       # digit pitch, right-aligned
const ABOVE := Vector2(0.0, 16.0)   # 0x821f89f0: every caller of 0x825a8088 for an enemy or a shot takes the contact point - 16 px
const STACK := 8.0         # per extra popup of one player in one physics frame, x S
static var _frames: Array = []   # 0..9 digits, 10 = sign
var age := 0.0
var anchor := Vector2.ZERO
var rise_factor := RISE_ENEMY
var follow: Node = null
var stack_y := 0         # n (popup index)
var _digits: Array = []

static func _load() -> bool:
	if not _frames.is_empty():
		return true
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	if data == null:
		return false
	for i in 11:
		var f = data.frames[(FIRST_DIGIT + i) if i < 10 else SIGN_FRAME]
		_frames.append(null if f.png == null else {"tex": load(DIR + "/" + f.png), "ox": f.ox, "oy": f.oy})
	return true

static func spawn(parent: Node, pos: Vector2, value: int, shift := ROW_ENEMY, rise_mul := RISE_ENEMY) -> DamageNumber:
	if parent == null or value == 0 or not _load():
		return null
	var n := DamageNumber.new()
	n.anchor = pos
	n.position = pos
	n.rise_factor = rise_mul
	n.z_index = DrawOrder.NUMBERS
	var mag := mini(absi(value), 9999)
	var s := str(mag)
	var slots := {}   # place -> frame index (0..9 digit, 10 sign)
	for k in s.length():
		slots[k] = s.unicode_at(s.length() - 1 - k) - 48
	if value < 0:   # exe quirk: sign one slot left of the lowest non-zero digit among tens / hundreds / thousands (slot 3 when none), overwrites
		var sk := 3
		for k in [1, 2, 3]:
			if slots.has(k) and slots[k] != 0:
				sk = k + 1
				break
		slots[sk] = 10
	var keys := slots.keys()
	keys.sort()
	keys.reverse()
	for k in keys:
		var f = _frames[slots[k]]
		if f == null:
			continue
		var sp := Sprite2D.new()
		sp.texture = f.tex
		sp.centered = false
		sp.offset = Vector2(f.ox, f.oy)
		sp.material = Dust.shift_material(shift)
		sp.position = Vector2(-ADVANCE * k, 0.0)
		sp.scale = Vector2(4.0, 0.0)
		n.add_child(sp)
		n._digits.append(sp)
	n._frame_update()
	parent.add_child(n)
	return n

## The number of a hit at its contact point.
static func spawn_hit(parent: Node, contact: Vector2, value: int, shift := ROW_ENEMY, rise_mul := RISE_ENEMY) -> DamageNumber:
	return spawn(parent, contact - ABOVE, value, shift, rise_mul)

# Player numbers: anchored to the body rect (centre x, bottom - 48), re-read every frame; stacked per popup count of this physics frame.
static func spawn_player(player: Node, value: int, shift := ROW_PLAYER) -> DamageNumber:
	if player == null or player.get_parent() == null:
		return null
	var idx := next_index(player)
	var n := spawn(player.get_parent(), _player_anchor(player), value, shift, 0.0 if shift == ROW_PLAYER else 1.0)
	if n != null:
		n.follow = player
		n.stack_y = idx
		n._frame_update()
	return n

## Popups of this player so far in this physics frame (+0xb88), counted up: the numbers and the stat texts of a used item stack 8 px each.
static func next_index(player: Node) -> int:
	var frame := Engine.get_physics_frames()
	if player.get_meta("dn_frame", -1) != frame:
		player.set_meta("dn_frame", frame)
		player.set_meta("dn_n", 0)
	var idx: int = player.get_meta("dn_n")
	player.set_meta("dn_n", idx + 1)
	return idx

static func _player_anchor(player: Node) -> Vector2:
	var r: Rect2 = player.body_rect()
	return Vector2(r.get_center().x, r.end.y - 48.0)

func screen_scale() -> float:
	var z := 1.0
	if is_inside_tree():
		z = PlayerCamera.view_zoom(get_viewport())
	return maxf(z, 1.0) / z

func _frame_update() -> void:
	var sc := screen_scale()
	scale = Vector2(sc, sc)
	if follow != null and is_instance_valid(follow):
		anchor = _player_anchor(follow)
	position = anchor + Vector2(0.0, STACK * stack_y * sc - rise_factor * rise(age) * sc)
	modulate.a = alpha(age / LIFE)
	var u := clampf(4.0 * age, 0.0, 1.0)
	for sp in _digits:
		sp.scale = Vector2(4.0 - 3.0 * u, u)

func _process(dt: float) -> void:
	age += dt
	_frame_update()
	if age / LIFE >= 1.0:
		queue_free()

static func rise(t: float) -> float:   # 0x825a7c80
	if t < 0.25:
		return 16.0 * t
	if t < 0.55:
		return 4.0 + 24.0 * (t - 0.25)
	if t < 0.65:
		return 11.2 + 18.0 * (t - 0.55)
	return 13.0 + 12.0 * (t - 0.65)

static func alpha(t: float) -> float:
	return 1.0 if t < 0.8 else clampf((t - 1.0) * -5.0, 0.0, 1.0)
