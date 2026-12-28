## Weapon art row 0x12, Masamune group slash burst (docs/attacks/art/weapon-art-18-masamune.md, ctor 0x82571768, update 0x82571a88, box 0x82571e88): for 0.5 s one p_com00 slash sprite
## (frame 0x1f5) every 0.02 s at position + table[n % 5] ((4, 4), (4, -4), (-4, -4), (-4, 4), (0, 0), x times f), palette row 148 + (n & 7), each slash its own object (class Slash, AL-P3-5: 3D Euler pitch 1.11 n,
## yaw 2.34 n f, roll 4.32 n f drawn as the 2D part of the rotation, roll spin 5 pi / s, alpha 1 - 5 age, gone at 0.2 s, stays where it spawned); one 60 x 60 box around the position from t > 0.05 to 0.5 s. Follows the owner. Used by Soma and Alucard.
class_name MasamuneArt extends AlucardCastObject

const LIFE_T := 0.5
const EVERY := 0.02
const BOX_FROM := 0.05
const CYCLE := [Vector2(4, 4), Vector2(4, -4), Vector2(-4, -4), Vector2(-4, 4), Vector2(0, 0)]
const FRAME := 0x1f5

var _acc := 0.0
var _n := 0
var copies: Array = []

func setup_art(facing: int, point: Callable, cast_point: Vector2) -> void:
	setup_cast(facing, point, cast_point)
	life = LIFE_T

func _update(dt: float) -> void:
	_follow()
	_acc += dt
	while _acc >= EVERY and _n < 25:
		_acc -= EVERY
		var k: Vector2 = CYCLE[_n % 5]
		var n1 := _n + 1   # the slash's 1-based count
		var s := Slash.make(n1, dir, position + Vector2(k.x * dir, k.y))
		if s != null and get_parent() != null:
			get_parent().add_child(s)
			copies.append(s)
		_n += 1

## XMQuaternionRotationRollPitchYaw(sprite +0x30 = pitch, +0x34 = yaw, +0x38 = roll) (0x8228e158, its code run 2026-12-28: EFFECTS.md "Three-angle rotation") as the 2D part of the matrix (0x823d6bc8): image x axis = (m11, m12), y axis = (m21, m22) in the y-up frame, y flipped for Godot
## (FACTS "Sprite angle handedness": a positive roll turns counter-clockwise on screen).
static func euler_basis(pitch: float, yaw: float, roll: float) -> Transform2D:
	var cy := cos(yaw * 0.5)
	var sy := sin(yaw * 0.5)
	var cp := cos(pitch * 0.5)
	var sp := sin(pitch * 0.5)
	var cr := cos(roll * 0.5)
	var sr := sin(roll * 0.5)
	var qx := cy * sp * cr + sy * cp * sr
	var qy := sy * cp * cr - cy * sp * sr
	var qz := cy * cp * sr - sy * sp * cr
	var qw := cy * cp * cr + sy * sp * sr
	var m11 := 1.0 - 2.0 * (qy * qy + qz * qz)
	var m12 := 2.0 * (qx * qy + qz * qw)
	var m21 := 2.0 * (qx * qy - qz * qw)
	var m22 := 1.0 - 2.0 * (qx * qx + qz * qz)
	return Transform2D(Vector2(m11, -m12), Vector2(-m21, m22), Vector2.ZERO)

## Slash effect class 0x821f2400 (update 0x82571f78): static frame 0x1f5, palette row 148 + ((n - 1) & 7), alpha 1 - 5 age, removed at 0.2 s, roll -= 5 pi dt (+= when mirrored).
class Slash extends Node2D:
	const LIFE := 0.2
	const SPIN := 15.708
	const SIZE := 0.95       # on-load slot vt+0x40 0x82571ef0: additive (sprite +0x8c = 1), scale 0.95 (0x821ca2b4), SE 0x1d at its place
	const SE := 0x1d         # SE_PL_ATK_SWORD, one per copy
	var n := 1
	var f := 1
	var pitch := 0.0   # sprite +0x30, about the horizontal axis
	var yaw := 0.0     # sprite +0x34, about the vertical axis
	var roll := 0.0
	var age := 0.0
	var spr: Sprite2D = null

	## `pal` >= 0: a fixed palette row (the katana wave's `+0x194`, AL-I-8), else the cycle 148 + ((count - 1) & 7).
	static func make(count: int, facing: int, at: Vector2, pal := -1) -> Slash:
		var sp := AlucardCastObject.com00_sprite(MasamuneArt.FRAME, facing, pal if pal >= 0 else 148 + ((count - 1) & 7), true)
		if sp == null:
			return null
		if sp.material is ShaderMaterial:
			(sp.material as ShaderMaterial).set_shader_parameter("shift_all", true)
		var s := Slash.new()
		s.n = count
		s.f = -1 if facing < 0 else 1
		s.pitch = 1.11 * count
		s.yaw = 2.34 * count * s.f
		s.roll = 4.32 * count * s.f
		s.spr = sp
		s.position = at
		s.z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 25000 (0x82571a88)
		s.add_child(sp)
		s._apply()
		return s

	func _ready() -> void:
		Player.attack_se(self, SE, position)

	func _apply() -> void:
		var basis := MasamuneArt.euler_basis(pitch, yaw, roll)
		transform = Transform2D(basis.x * SIZE, basis.y * SIZE, position)
		spr.modulate.a = clampf(1.0 - 5.0 * age, 0.0, 1.0)

	func step(dt: float) -> void:
		age += dt
		if age >= LIFE:
			queue_free()
			return
		roll += (-SPIN if f > 0 else SPIN) * dt
		_apply()

	func _physics_process(dt: float) -> void:
		step(dt)

func hit_rects() -> Array:
	if dead or age <= BOX_FROM or age >= LIFE_T:
		return []
	return [Rect2(position - Vector2(30, 30), Vector2(60, 60))]

## Host slot-1 removal (vt+0x5c, `0x82571a88`): freed at once; the slash sprites already made are their own objects and fade out in 0.2 s (AL-P2-1, AL-P3-5).
func host_remove() -> void:
	finish()
