# Standing on the church bell (docs/gimmicks/bell.md, solid polygons): a player who lands, walks or jumps on the crown moves only by his own input (V's report of 2026-12-13, "slippery top").
extends SceneTree
var th := TestHarness.new(self)
const BELL := Vector2(320, 400)

class Host extends Node2D:
	var hit: StageHit
	var movers: Array = []

var bell: GimmickBell
var host: Host

func _surface(dx: float) -> float:   # highest crown row under the body's three foot columns (-4, 0, 4)
	for y in range(-33, -18):
		for c in [-4, 0, 4]:
			if bell.contains(BELL + Vector2(int(dx) + c, y)): return float(y)
	return 0.0

func _player(dx: float) -> Player:
	var p := Player.new()
	p.def = load("res://characters/soma/soma.tres")
	p.hit = host.hit
	p.use_script = true
	root.add_child(p)
	p.fx = BELL.x + dx; p.fy = BELL.y - 70.0
	p.position = Vector2(p.fx, p.fy)
	p.on_ground = false
	return p

func _step(p: Player, n: int) -> void:
	for i in n:
		await physics_frame
		bell.update(1.0 / 60.0, [p])

func _land(p: Player) -> void:
	for i in 90:
		await _step(p, 1)
		if p.on_ground: return

func _init() -> void:
	create_timer(100.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await th.setup()
	host = Host.new()
	host.hit = StageHit.new()
	host.hit.w = 60; host.hit.h = 40
	host.hit.data.resize(60 * 40 * 2)
	for tx in 60: host.hit.data[(30 * 60 + tx) * 2 + 1] = 3
	root.add_child(host)
	bell = GimmickBell.add_to(host, {"x": int(BELL.x), "y": int(BELL.y)})
	for dx in [-34, -30, -24, -19, -10, 0, 10, 16, 18, 24, 30, 33]:
		var p := _player(dx)
		await _land(p)
		await _step(p, 60)
		th.check("dropped at %+d: stays there on the crown's surface" % dx, p.on_ground and p.fx == BELL.x + dx and absf(p.fy - BELL.y - _surface(dx)) <= 1.0, "(%.1f, %.1f) surface %.0f" % [p.fx - BELL.x, p.fy - BELL.y, _surface(dx)])
		p.script_in = Vector3(0, 1, 0)
		await _step(p, 2)
		p.script_in = Vector3.ZERO
		await _step(p, 2)
		await _land(p)
		await _step(p, 30)
		th.check("a jump on the spot at %+d lands on the same spot" % dx, p.on_ground and p.fx == BELL.x + dx, "x %.1f" % (p.fx - BELL.x))
		p.free()
	for side in [-1.0, 1.0]:
		var p := _player(-40.0 * side)
		p.script_in = Vector3(side, 0, 0)
		await _land(p)
		p.script_in = Vector3.ZERO
		await _step(p, 3)
		var x := p.fx
		await _step(p, 60)
		th.check("landing on the move (%+d), then no input: stays" % int(side), p.on_ground and p.fx == x and p.fy < BELL.y - 18.0, "(%.1f, %.1f)" % [p.fx - BELL.x, p.fy - BELL.y])
		p.free()
	th.finish()
