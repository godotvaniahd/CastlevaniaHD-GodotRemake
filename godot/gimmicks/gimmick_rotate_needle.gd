# rotateNeedle (rotating spike arms, class 33, vtable 0x821e7320), docs/gimmicks/rotateNeedle.md.
# p0 start angle (deg), p1 period s (rate 2 pi / p1), p2.. arm frames, value 3 = no hitbox; arms spaced 2 pi / count.
# Each harmful arm registers an attack (0x823c4c40, flags 0x30081, power 10): 0x30081 has bit 0x10000 = percent attack (damage.gd),
# so a touch costs 10 % of max HP (INFERRED: same flag meaning as the enemy path). Same hazard interface as EnemyBone (stage.bones).
# The exe angle grows (counter-clockwise in its y-up maths); on the y-down screen that is a negative rotation: V 2026-10-24 (V-OBSERVED) the arms turn
# counter-clockwise, so the drawn / hit angle is -angle (screen_angle).
# Arm polygon (0x823a4050, CONFIRMED 2026-10-24: corners (16, -4), (16, 4), (60, 4), (60, -4), constants 0x821f89f0 / 0x821f8d50 / 0x821f8ae0 /
# 0x821f89a0) rotated by the arm angle: only the rod 16..60 px from the hub, 8 px thick, hurts (not the hub, not the spike tips). hits_rect() is the exact
# rotated-box test; hit_rects() lists 8x8 squares along it for the overlay and generic users.
# Draw (0x823a3ed8, update 0x823a3db8): every OPD instance in layer 5 FRONT, slot i at depth +0x10c + i x 65.536 x 0.02 = + 1.31 per slot: all arms share the FRONT z and
# slot i draws one step in front of slot i - 1 (tree order); rate 0 (p1 = 0) freezes the arms (update state 2).
class_name GimmickRotateNeedle extends Node2D
const DIR := "res://assets/gimmicks/rotatd"
var angle := 0.0
var rate := 0.0
var arms: Array = []
var atk := 10.0
var flags := 0x30081
var player_rehit := 0.5   # 0x823c4c40 float = the victim's re-hit time (COMBAT.md; filter 0x8224e4e8 in PlayerDamage)
var harmful := true
var dead := false
var sprs: Array = []
var started := false     # stage_start() called: update state 1 waits for vt+0x50, state 2 turns the arms

static func add_to(so: Node, o: Dictionary) -> GimmickRotateNeedle:
	var p: Array = o.params
	var n := GimmickRotateNeedle.new()
	n.position = Vector2(int(o.x), int(o.y))
	n.angle = deg_to_rad(float(p[0]))
	var period := GimmickPendulum._f32(p[1])
	n.rate = TAU / period if period != 0.0 else 0.0
	for i in range(2, mini(p.size(), 6)):
		n.arms.append(int(p[i]))
	so.add_child(n)
	so.bones.append(n)
	n.build()
	if so.has_method("on_stage_start"):
		so.on_stage_start(n.stage_start)   # update 0x823a3db8 state 1 waits for vt+0x50 (the arms hurt from the load)
	else:
		n.stage_start()                     # a test parent without the hook: started at once
	return n

func stage_start() -> void:   # 0x8247c3b0: state 1 -> 2
	started = true

func build() -> void:
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var mat := OpdLoader.make_material(DIR)
	for a in arms:
		var f = d.frames[clampi(a, 0, 3)]
		var s := Sprite2D.new()
		s.centered = false
		s.texture = load(DIR + "/" + f.png)
		s.material = mat
		s.offset = Vector2(f.ox, f.oy)
		s.z_index = DrawOrder.FRONT   # layer 5; slot i is added after slot i - 1 = 1.31 depth in front
		s.z_as_relative = false   # an absolute layer (the host's own z is not added)
		add_child(s)
		sprs.append(s)
	_apply()

func screen_angle(i: int) -> float:   # y-down screen rotation of arm i
	return -arm_angle(i)

func arm_angle(i: int) -> float:
	return angle + TAU * i / maxf(1.0, arms.size())

func _apply() -> void:
	for i in sprs.size():
		sprs[i].rotation = screen_angle(i)

func _physics_process(dt: float) -> void:
	if not started:
		return
	dt = minf(dt, Player.DT_MAX)
	angle = fposmod(angle + rate * dt, TAU)
	_apply()

const ROD_X0 := 16.0
const ROD_X1 := 60.0
const ROD_HW := 4.0

func hit_rects() -> Array:
	var out := []
	for i in arms.size():
		if arms[i] == 3:
			continue
		var d := Vector2.from_angle(screen_angle(i))
		var x := ROD_X0 + ROD_HW
		while x <= ROD_X1 - ROD_HW + 0.01:
			out.append(Rect2(position + d * x - Vector2(ROD_HW, ROD_HW), Vector2(ROD_HW * 2, ROD_HW * 2)))
			x += ROD_HW
	return out

# Exact test: does any harmful arm's rotated rod box overlap the axis-aligned rect r (separating axis test)?
func hits_rect(r: Rect2) -> bool:
	for i in arms.size():
		if arms[i] == 3:
			continue
		var d := Vector2.from_angle(screen_angle(i))
		var n := Vector2(-d.y, d.x)
		var c := position + d * (ROD_X0 + ROD_X1) * 0.5
		var hl := (ROD_X1 - ROD_X0) * 0.5
		var rc := r.get_center()
		var rh := r.size * 0.5
		var sep := false
		for ax in [Vector2.RIGHT, Vector2.DOWN, d, n]:
			var rod_r: float = hl * absf(d.dot(ax)) + ROD_HW * absf(n.dot(ax))
			var box_r: float = rh.x * absf(ax.x) + rh.y * absf(ax.y)
			if absf((rc - c).dot(ax)) > rod_r + box_r:
				sep = true
				break
		if not sep:
			return true
	return false
