# Headless: godot --headless --path godot --script res://tests/gimmicks/platform_ride_test.gd
# suite-timeout: 120
# Riders (docs/gimmicks/moveFloor.md "Rider at a wall", elevator.md "Cage"): a platform that runs along or into a wall leaves the rider at the wall instead of pushing
# him into it (GIM-6: 0x205 is added before his own move step, 0x82458448 -> 0x82456ef8), and everyone inside the moving elevator cage goes with it, also in the air
# (GIM-7: 0x823b1918 / 0x823b3010). Real stages, real Player physics, no input except the jump.
extends SceneTree
const FLOORS := {"00_00": [Vector2(2992, 816)], "00_09": [Vector2(2192, 816), Vector2(2288, 928)],
	"00_10": [Vector2(4416, 3352), Vector2(5520, 3352), Vector2(4688, 3352), Vector2(5712, 3352), Vector2(1440, 1088)]}
var th := TestHarness.new(self)

func _init() -> void:
	call_deferred("_run")

func _player(hit: StageHit) -> Player:
	var p := Player.new()
	p.hit = hit
	p.use_script = true
	root.add_child(p)
	return p

func _run() -> void:
	await th.setup()
	SePlayer.enabled = false
	for st in FLOORS:
		var d := StageLoader.stage_dir(st)
		var hit := StageHit.load_bin(d + "_hit.bin")
		var so := StageObjects.new()
		so.begin_stage()
		root.add_child(so)
		so.setup(hit, st, [])
		so.set_physics_process(false)
		for at in FLOORS[st]:
			var fl: GimmickMoveFloor = null
			for m in so.movers:
				if m is GimmickMoveFloor and m.position == at:
					fl = m
			if fl == null:
				th.check("%s floor at %s exists" % [st, at], false)
				continue
			for dx in [-1.0, 0.0, 1.0]:
				var p := _player(hit)
				p.set_physics_process(false)
				p.fx = at.x + dx * (fl.w * 0.5 - 2.0)
				p.fy = at.y
				p.position = Vector2(p.fx, p.fy)
				p.on_ground = true
				if p._blocked(int(p.fx), int(p.fy)):   # no room to stand at this end
					p.free()
					continue
				var pos0: Vector2 = fl.position
				var deep := 0
				var rode := 0
				for i in 600:   # one floor and one player by hand: 10 s of the ride in one go
					rode += int(fl._riding(p))
					fl.update(1.0 / 60.0, [p])
					hit.invalidate_movers()   # as StageObjects does after its movers
					deep += int(p._blocked(int(floor(p.fx)), int(floor(p.fy))))
					p._physics_process(1.0 / 60.0)
				th.check("%s floor %s, start %+d: never inside a wall (%d ticks inside, rode %d)" % [st, at, int(dx), deep, rode], deep == 0 and rode > 5)
				p.free()
				fl.position = pos0
				fl.seg = 0
				fl.dir = 1
				fl._next_point()
		so.free()

	# the elevator of 00_00, down and up, a jump on the way
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var g: Array = []   # height over the floor of a jump on the ground, per tick
	for ride in ["ground", "down", "up"]:
		var so := StageObjects.new()
		so.begin_stage()
		root.add_child(so)
		var p := _player(hit)
		so.setup(hit, "00_00", [p])
		so.set_physics_process(false)
		p.set_physics_process(false)
		var el: GimmickElevator = so.nodes_by_index[54]
		p.fx = el.position.x; p.fy = el.position.y
		p.position = Vector2(p.fx, p.fy)
		p.on_ground = true
		if ride == "up":
			el.position.y = el.bottom
			el.going_up = true
			el.want_bottom = true
			for dr in el.doors:
				dr.frac = 1.0 if dr.end == 0 else 0.0
			p.fy = el.position.y
			p.position.y = p.fy
		if ride != "ground":
			el.message()
		var worst := 0.0
		var over: Array = []
		var arrived := false
		var t_jump := -1
		for i in 500:
			if t_jump < 0 and ((ride == "ground" and i == 5) or (el.state == 4 and el.t > 2.2)):
				t_jump = i
			p.script_in = Vector3(0, 1.0 if t_jump >= 0 and i >= t_jump and i < t_jump + 20 else 0.0, 0)
			el.update(1.0 / 60.0, [p])
			hit.invalidate_movers()
			p._physics_process(1.0 / 60.0)
			var h: float = el.position.y - p.fy
			if t_jump >= 0 and over.size() < 60:
				over.append(h)
			worst = minf(worst, h)
			if el.state == 5:
				arrived = true
			if arrived or (ride == "ground" and over.size() >= 60):
				break
		if ride == "ground":
			g = over
			th.check("a jump in the standing cage leaves the floor (%.0f px)" % over.max(), over.max() > 20.0)
		else:
			var diff := 0.0
			for i in g.size():
				diff = maxf(diff, absf(over[i] - g[i])) if i < over.size() else diff
			th.check("cage going %s: never under its floor (lowest %.1f)" % [ride, worst], worst > -1.5)
			th.check("cage going %s: the jump is the one of the standing cage (off by %.1f px)" % [ride, diff], diff < 3.0)
			th.check("cage going %s: he arrives with it" % ride, arrived and absf(p.fy - el.position.y) < 1.5, "%s %s" % [p.fy, el.position.y])
		p.free()
		so.free()
		hit = StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	th.finish()
