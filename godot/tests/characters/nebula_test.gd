# Headless test: godot --headless --path godot --script res://tests/characters/nebula_test.gd   (docs/attacks/weapon-type/snake-sword.md NEB-1..6)
# Nebula chain object: 30 links of 3 px, aim at 0.1 s (clamp +-60 deg, default -10 deg), extend 0.1 s, hold 0.2 s, boxes, release, Survival player target.
extends SceneTree
var th := TestHarness.new(self)

class FakeAtk extends Node:
	var player: Node2D
	var kind := 0
	var flags := 0
	var rehit_time := 0.0
	var attacking := true
	var crouch := false
	var stage = null
	var targets: Array = []
	func power() -> float:
		return 10.0
	func _targets() -> Array:
		return targets

class Foe extends Node2D:
	var removed := false
	var hp := 10.0
	var box := Rect2()
	func hurt_boxes() -> Array:
		return [box]
	func target_point() -> Vector2:
		return box.get_center()

func _mk(facing := 1, foes: Array = []) -> Array:
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	p.position = Vector2(300, 300)
	p.facing = facing
	var a := FakeAtk.new()
	a.player = p
	a.targets = foes
	root.add_child(a)
	var n := WeaponNebula.start(a)
	n.set_physics_process(false)
	return [p, a, n]

func _run(n: WeaponNebula, secs: float) -> void:
	for i in int(round(secs * 60.0)):
		if is_instance_valid(n) and not n.dead:
			n.step(1.0 / 60.0)

func _init() -> void:
	GameInput.setup()
	var r := _mk()
	var n: WeaponNebula = r[2]
	var body: Vector2 = r[0].target_point()
	th.check("spawn = body point + (12, -5) (stand)", n.position.is_equal_approx(body + Vector2(12, -5)), str(n.position))
	th.check("registered as a cast with the weapon snap", WeaponCasts.live(r[1]).has(n) and n.get_meta("snap").power == 10.0)
	_build_checks(n)
	# default angle without a target, chain exists after 0.1 s
	_run(n, 0.12)
	th.check("no target: default -10 deg", absf(n.angle_deg - (-10.0)) < 0.001 and n.state == 1, "%s %d" % [n.angle_deg, n.state])
	th.check("30 links built", n.links.size() == 30)
	# extend: tip index follows int(clamp(10 t) x 30)
	_run(n, 0.05)
	th.check("half way: tip index ~15", n.tip >= 10 and n.tip <= 22, str(n.tip))
	_run(n, 0.06)
	th.check("extended: tip 29, hold state", n.tip == 29 and n.state == 2, "%d %d" % [n.tip, n.state])
	var rects := n.hit_rects()
	th.check("boxes: tip box 4 x 4 plus every 7th link", rects.size() >= 5 and rects[0].size == Vector2(4, 4), str(rects.size()))
	_run(n, 0.25)
	th.check("removed after 0.1 + 0.1 + 0.2 s", n.dead)
	# swing end releases it
	var r2 := _mk()
	_run(r2[2], 0.15)
	r2[1].attacking = false
	_run(r2[2], 0.02)
	th.check("swing end frees the chain", r2[2].dead)
	# aim at an enemy in front: angle clamp
	var foe := Foe.new()
	foe.box = Rect2(Vector2(360, 260), Vector2(20, 40))
	var r3 := _mk(1, [foe])
	_run(r3[2], 0.12)
	var a_pt: Vector2 = r3[2].anchor()
	var want := clampf(rad_to_deg(atan2(foe.target_point().y - a_pt.y, foe.target_point().x - a_pt.x)), -60.0, 60.0)
	th.check("enemy in front: aimed at its target point", absf(r3[2].angle_deg - want) < 0.01, "%s %s" % [r3[2].angle_deg, want])
	var high := Foe.new()
	high.box = Rect2(Vector2(330, 120), Vector2(10, 10))
	var r4 := _mk(1, [high])
	_run(r4[2], 0.12)
	th.check("enemy out of the aim boxes is not a target (default -10)", absf(r4[2].angle_deg + 10.0) < 0.001, str(r4[2].angle_deg))
	# facing left mirrors the chain
	var r5 := _mk(-1)
	_run(r5[2], 0.12)
	th.check("facing left: links run to -x", r5[2].link_pos(29).x < r5[2].anchor().x)
	# SO-P8-3: draw parts, state 2 facing left / right
	for fc in [-1, 1]:
		var rd := _mk(fc)
		_run(rd[2], 0.4 - 0.2)   # 0.2 s: state 1 done? run until state 2
		var guard := 0
		while rd[2].state != 2 and guard < 60:
			_run(rd[2], 1.0 / 60.0)
			guard += 1
		var parts: Array = rd[2].draw_parts()
		var ok: bool = parts.size() == rd[2].tip + 1 and rd[2].tip == 29
		for k in parts.size() - 1:
			ok = ok and parts[k].frame == 0 and parts[k].flip_x == (fc < 0)
		var last: Dictionary = parts[parts.size() - 1]
		th.check("draw_parts facing %d: frame 0 links, frame 1 unmirrored tip" % fc, ok and last.frame == 1 and last.flip_x == false, str(parts.size()))
		th.check("draw_parts facing %d: tip rotation = a x dir" % fc, absf(last.rot - float(rd[2].links[29].a) * float(fc)) < 1e-6)
	# Survival: a player in front within 160 px is aimed at, one behind or too far is not
	var front := Player.new()
	root.add_child(front)
	front.set_physics_process(false)
	front.position = Vector2(400, 330)
	var behind := Player.new()
	root.add_child(behind)
	behind.set_physics_process(false)
	behind.position = Vector2(200, 330)
	var pts := [PvpTarget.create(front, 1, Callable()), PvpTarget.create(behind, 2, Callable())]
	var r6 := _mk(1, pts)
	_run(r6[2], 0.12)
	var ap: Vector2 = r6[2].anchor()
	var fp: Vector2 = front.target_point()
	var w6 := clampf(rad_to_deg(atan2(fp.y - ap.y, fp.x - ap.x)), -60.0, 60.0)
	th.check("Survival: the player in front is the target", absf(r6[2].angle_deg - w6) < 0.01, "%s %s" % [r6[2].angle_deg, w6])
	var r7 := _mk(1, [pts[1]])
	_run(r7[2], 0.12)
	th.check("Survival: a player behind is not", absf(r7[2].angle_deg + 10.0) < 0.001, str(r7[2].angle_deg))
	for target in pts:
		target.free()
	foe.free()
	high.free()
	th.finish()

func _build_checks(n: WeaponNebula) -> void:
	n._build(0.0)
	th.check("angle 0: chain 90 px straight", n.links.size() == 30 and (n.links[29].off as Vector2).is_equal_approx(Vector2(90, 0)), str(n.links[29].off))
	n._build(-60.0)
	var last: Vector2 = n.links[29].off
	th.check("angle -60: chain curves upward", last.y < -10.0 and last.length() < 90.0, str(last))
	n.state = 0
	n._t = 0.0
