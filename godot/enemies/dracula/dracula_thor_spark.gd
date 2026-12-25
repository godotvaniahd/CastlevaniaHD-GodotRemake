# Thor bolt wall spark 0x8254ec18 (0x1a8 bytes, vtable 0x821f0890; docs/enemies/DRA3.md "RE pass 6"): made by the bolt every second 0.08 s tick while its beam ends on a wall. NO OPD part, so
# no region: harmless (INFERRED from the Load). Two sub-sprites i = 0 / 1 (sp05_04 / sp05_05): cell = 0x825c08c8(0, 2) = 0 or 1 (the end is exclusive) of a 2 x 2 atlas {(0, 0), (0.5, 0), (0, 0.5)}, alpha frand(0.7, 1) falling 2 / s,
# angle frand(0, pi), scale frand(0.7, 1) growing 0.8 / s; every 0.08 s the cell and angle are re-rolled; removed when both alphas are 0 (<= 0.5 s). Quad +-32 x scale turned by the angle,
# white with alpha int(255 x alpha), additive, layer 5. Rule 9: no box, not breakable.
class_name DraculaThorSpark extends Node2D

var pictures := ["sp05_04", "sp05_05"]   # Thunder Cross's own spark class (0x825518f0) is the same with sp04_04 / sp04_05

const CELLS := [Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(0.0, 0.5)]
const REROLL := 0.08
const FALL := 2.0
const GROW := 0.8

var boss: Node = null
var harmful := false
var dead := false
var cell := [0, 0]
var alpha := [1.0, 1.0]
var angle := [0.0, 0.0]
var scale_ := [1.0, 1.0]
var clock := 0.0
var _tex: Array = []

func hit_rects() -> Array:
	return []

func _ready() -> void:
	z_index = DrawOrder.EFFECT_ORTHO
	material = DraculaFx.add_material()
	_tex = [DraculaFx.tex(pictures[0]), DraculaFx.tex(pictures[1])]
	for i in 2:
		cell[i] = randi() % 2
		alpha[i] = randf_range(0.7, 1.0)
		angle[i] = randf_range(0.0, PI)
		scale_[i] = randf_range(0.7, 1.0)

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	if dead:
		return
	if boss == null or not is_instance_valid(boss) or boss.get("removed") == true:
		dead = true
		queue_free()
		return
	clock += dt
	if clock > REROLL:
		clock -= REROLL
		for i in 2:
			cell[i] = randi() % 2
			angle[i] = randf_range(0.0, PI)
	for i in 2:
		alpha[i] = maxf(alpha[i] - FALL * dt, 0.0)
		scale_[i] += GROW * dt
	if alpha[0] <= 0.0 and alpha[1] <= 0.0:
		dead = true
		queue_free()
		return
	queue_redraw()

func _draw() -> void:
	for i in 2:
		var tx: Texture2D = _tex[i] if i < _tex.size() else null
		if tx == null or alpha[i] <= 0.0:
			continue
		var c: Vector2 = CELLS[cell[i]]
		var h := 32.0 * float(scale_[i])
		var col := Color(1, 1, 1, float(int(255.0 * alpha[i])) / 255.0)
		var q := PackedVector2Array()
		for v in [Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]:
			q.append(v.rotated(angle[i]))
		draw_primitive(q, PackedColorArray([col, col, col, col]), PackedVector2Array([c, c + Vector2(0.5, 0), c + Vector2(0.5, 0.5), c + Vector2(0, 0.5)]), tx)
