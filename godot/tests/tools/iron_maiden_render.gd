# Debug render (not headless): godot --path godot --script res://tests/tools/iron_maiden_render.gd -- <out prefix>
# ironMaiden (docs/gimmicks/ironMaiden.md): two rows, the player facing right / left; per row five maidens stepped with the real update():
# trap (player pulled in, door closing), closed (state 4, player hidden), release (door opening, blood, player back), crouch (not taken),
# seal (a crate on top, standing player not taken). Scaled x2. Writes <prefix>.png.
extends SceneTree
var f := 0
var pre := "user://iron_maiden"
var cv: Node2D
var hit: StageHit
var cases: Array = []   # [maiden, player, seconds]

func _player(at: Vector2, facing: int, crouch: bool) -> Player:
	var p := Player.new()
	p.hit = hit
	p.use_script = true
	p.fx = at.x
	p.fy = at.y
	p.position = at
	p.facing = facing
	p.crouching = crouch
	p.on_ground = true
	cv.add_child(p)
	return p

func _init() -> void:
	SePlayer.enabled = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: pre = args[0]
	cv = Node2D.new()
	cv.scale = Vector2(2, 2)
	root.add_child(cv)
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	cv.add_child(so)
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.1, 0.16)
	bg.size = Vector2(640, 360)
	bg.z_index = -4000
	so.add_child(bg)
	hit = StageHit.new()
	hit.w = 40; hit.h = 24
	hit.data.resize(hit.w * hit.h * 2)
	for fy in [144, 304]:
		for tx in hit.w:
			hit.data[((fy >> 4) * hit.w + tx) * 2 + 1] = 3
	var secs := [0.12, 1.5, 2.6, 0.5, 0.5]
	for row in 2:
		var facing := 1 if row == 0 else -1
		var y := 144.0 + row * 160.0
		for k in 5:
			var x := 70.0 + k * 120.0
			var m := GimmickIronMaiden.add_to(so, {"x": x, "y": y, "params": [0, 0]})
			so.movers.erase(m)
			if k == 4:
				GimmickPushBox.add_to(so, {"x": x, "y": y, "index": 1 + row, "params": []})
			var p := _player(Vector2(x + 5, y), facing, k == 3)
			cases.append([m, p, secs[k], k == 3])

func _physics_process(_d: float) -> bool:
	f += 1
	for c in cases:
		c[1].crouching = c[3]
	if f == 2:
		for c in cases:
			var m: GimmickIronMaiden = c[0]
			var so := m.get_parent() as StageObjects
			so.players = [c[1]]   # a maiden only takes the console's own player
			m.process_mode = Node.PROCESS_MODE_DISABLED
			for i in int(c[2] * 60.0):
				m.update(1.0 / 60.0, [c[1]])
	if f == 16:
		root.get_texture().get_image().save_png("%s.png" % pre)
		for c in cases:
			print("maiden state ", c[0].state, " held ", c[1].held_by != null, " visible ", c[1].visible)
	return f > 20
