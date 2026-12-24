# Headless test: godot --headless --path godot --script res://tests/gimmicks/debris_push_test.gd
# The pieces of a broken wall (0x8237bc68, +0x1a4) and candle (0x82381638, +0x16c / +0x168) fly along the attack's own vector (swing: facing; shot: its velocity; zero: from the
# attack box's centre), and a candle's piece speed is the attacking object's knock value x 0.5 .. x 1.2, not its damage. Through the production attack walks.
extends SceneTree
var th := TestHarness.new(self)
var so: StageObjects
var p: Player

class Atk extends CharacterAttack:
	func knock_vec() -> Vector2: return Vector2(1, 0)

class Shot extends Node2D:
	var vel := Vector2.ZERO
	var power := 40.0
	var dead := false

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

func _pieces(from: Array) -> Array:   # [mean direction, slowest, fastest] of the pieces that are new since `from`
	for c in so.get_children():
		if c not in from and ("parts" in c or "pieces" in c):
			var vs: Array = (c.parts if "parts" in c else c.pieces).map(func(q: Dictionary) -> Vector2: return q.get("vel", q.get("v", Vector2.ZERO)))
			if not vs.is_empty():
				var m: Vector2 = vs.reduce(func(a: Vector2, v: Vector2) -> Vector2: return a + v.normalized(), Vector2.ZERO)
				var l: Array = vs.map(func(v: Vector2) -> float: return v.length())
				return [m.normalized(), l.min(), l.max()]
	return [Vector2.ZERO, 0.0, 0.0]

func _run() -> void:
	await th.setup()
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	p = Player.new()
	p.hit = hit
	root.add_child(p)
	p.set_physics_process(false)
	so = StageObjects.new()
	root.add_child(so)
	so.setup(hit, "00_00", [p])
	so.process_mode = Node.PROCESS_MODE_DISABLED
	var a := Atk.new()
	p.add_child(a)
	a.player = p
	a.stage = so
	a.set_physics_process(false)
	var w: GimmickBreakWall = so.nodes_by_index[99]
	w.hits = 1
	w.cool = 0.0
	var wc := w.rect().get_center()
	p.position = Vector2(w.rect().position.x - 20.0, w.rect().end.y)   # feet far below the wall's centre
	a.knock_speed = 0.0
	var old := so.get_children()
	a.hit_targets([Rect2(wc - Vector2(10, 10), Vector2(20, 20))], {}, 10.0, 0x80000020, {}, 0.5)
	var g := _pieces(old)
	th.check("GIM-4 wall: a swing to the right throws the debris right", w.broken and g[0].x > 0.9, str(g))
	# candles: a shot flying up, then a knock value
	var spells := CharacterSpells.new()
	p.add_child(spells)
	spells.player = p
	spells.stage = so
	spells.set_physics_process(false)
	var got := []
	for c: Array in [[Vector2(0, -200), 300.0], [Vector2(150, 0), 0.0]]:
		var cd: StageObjects.Candle = null
		for k in so.candles:
			if k is StageObjects.Candle and not k.broken and StageObjects.Candle.sb(int(k.entry[3])) >= 0:
				cd = k
				break
		var s := Shot.new()
		s.vel = c[0]
		s.set_meta("knock_speed", c[1])
		root.add_child(s)
		old = so.get_children()
		p.position = cd.position + Vector2(-60, 40)
		var r: Rect2 = HitCheck.rects_of(cd)[0]
		s.position = r.get_center()
		spells.break_candles(s, [r], [cd])
		got.append(_pieces(old))
	th.check("GIM-4 candle: a shot flying up throws the pieces up", got[0][0].y < -0.8, str(got[0]))
	th.check("GIM-5 candle: knock 300 = 150 .. 360 px/s", got[0][1] >= 149.9 and got[0][2] <= 360.1 and got[0][2] > 200.0, str(got[0]))
	th.check("GIM-5 candle: knock 0 = 80 .. 200 px/s, to the right", got[1][1] >= 79.9 and got[1][2] <= 200.1 and got[1][1] > 0.0 and got[1][0].x > 0.8, str(got[1]))
	th.finish()
