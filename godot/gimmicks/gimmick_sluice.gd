# sluice (gate, class 42, vtable 0x821e7be0) and sluiceWater (class 43, vtable 0x821e7c88), docs/gimmicks/sluice.md.
# Chain: switch 50 (one-shot) -0x20a-> sluice -0x209-> sluiceWater. Both react to 0x209 or 0x20a with byte != 0. Hard-coded room (1328,1568).
# sluice Update 0x823b4e00: 1 waits for the message -> SE 0xe8 at (1328, 1568), 2: value +0xec = 0.15, at 0.18 s 0x209 to the water, SE 0xe6, box off (+0x104 = 0),
# 3: value = 0.15 + 0.85 x 3.125 t (clamp 1) -> 4 (never closes). Gate geometry every Update (v = 2 x value): v < 1: c = cos(v pi/2), scale A = 1 - c, scale B = c,
# yA = 1568 + 16 v, yB = yA + 64 (1 - c); v >= 1: A = 1 - 0.35 sin((v - 1) pi), B = -1 (hidden), yA = 1584, yB = 1648. At rest (value 0): A hidden, B = 1 at y 1568.
# Draw 0x823b5100: part 0 frame 0x32 "tobira" (64 x 64) at (1328, yA) with y scale A while yA < yB; part 1 frame 0x33 "danmen" (64 x 16) at (1328, yB) with y scale B while B > 0.
# Collider 0x823b4c28: one solid kind-3 box (1328, yB)..(1392, yB + 16), enabled until state 2 ends (the "tobira" art and the 64 x 16 slab are the gate).
# INFERRED: the layer-2 depth [0x82923c38] (static initialiser unread, the water's z is used).
class_name GimmickSluice extends StageMover
const DIR := "res://assets/gimmicks/sluice"
const GATE := Rect2(1328, 1568, 64, 16)   # 0x821f9580 / 0x821f9570: x 1328..1392, 16 thick
const SE_PUSH := 0xe8
const SE_KIRIKAE := 0xe6
signal opened_gate
var state := 1
var t := 0.0
var open_v := 0.0          # +0xec (0 at rest, 0.15 from state 2)
var spr: Sprite2D = null   # part 0 "tobira"
var slab: Sprite2D = null  # part 1 "danmen"
var geo := {}              # last gate geometry

static func add_to(so: Node, _o: Dictionary) -> GimmickSluice:
	var s := GimmickSluice.new()
	s.position = GATE.position
	s.w = GATE.size.x; s.h = GATE.size.y; s.solid = true
	so.add_child(s)
	if so.hit:
		so.hit.movers.append(s)
	so.movers.append(s)
	s.build()
	return s

# Gate geometry for a value (0x823b4e00, after the state switch): {a, b, ya, yb}.
static func geometry(value: float) -> Dictionary:
	var v := 2.0 * value
	if value <= 0.0:
		return {"a": 0.0, "b": 1.0, "ya": 1568.0, "yb": 1568.0}   # rest: A hidden (yA == yB), B = 1
	if v < 1.0:
		var c := cos(v * PI / 2.0)
		var ya := 1568.0 + 16.0 * v
		return {"a": 1.0 - c, "b": c, "ya": ya, "yb": ya + 64.0 * (1.0 - c)}
	return {"a": 1.0 - 0.35 * sin((v - 1.0) * PI), "b": -1.0, "ya": 1584.0, "yb": 1648.0}

func rect() -> Rect2:   # box (1328, +0x100)..(1392, +0x100 + 16)
	return Rect2(GATE.position.x, geo.yb if not geo.is_empty() else GATE.position.y, GATE.size.x, GATE.size.y)

func build() -> void:
	geo = geometry(open_v)
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var d = JsonCache.read(DIR + "/object.json")
	var mat := OpdLoader.make_material(DIR)
	var z := DrawOrder.layer_depth(2, 20000.0)   # layer 2, depth [0x82923c38] = 20000.0 (read 2026-11-16)
	for i in 2:
		var s := Sprite2D.new()
		s.centered = false
		s.texture = load(DIR + "/" + d.frames[50 + i].png)
		s.material = mat
		s.z_index = z
		s.z_as_relative = false
		s.top_level = true
		add_child(s)
		if i == 0: spr = s
		else: slab = s
	_apply()

func message(on = null) -> void:
	if state == 1 and (on == null or bool(on)):
		state = 2   # SE_GM_SWITCH_PUSH 0xe8 at (0x530, 0x620)
		t = 0.0
		open_v = 0.15
		SePlayer.play(SE_PUSH, GATE.position)

func step(dt: float) -> void:
	match state:
		2:
			t += dt
			if t >= 0.18:
				opened_gate.emit()   # 0x209 to the water
				SePlayer.play(SE_KIRIKAE, GATE.position)
				enabled = false      # +0x104 = 0
				state = 3
				t = 0.0
		3:
			t = minf(t + dt * 3.125, 1.0)
			open_v = minf(0.15 + 0.85 * t, 1.0)
			if t >= 1.0:
				state = 4
	geo = geometry(open_v)
	_apply()

func _apply() -> void:
	if spr == null:
		return
	spr.visible = geo.ya < geo.yb
	spr.position = Vector2(GATE.position.x, geo.ya)
	spr.scale = Vector2(1.0, geo.a)
	slab.visible = geo.b > 0.0
	slab.position = Vector2(GATE.position.x, geo.yb)
	slab.scale = Vector2(1.0, geo.b)

func active() -> bool:
	return enabled
