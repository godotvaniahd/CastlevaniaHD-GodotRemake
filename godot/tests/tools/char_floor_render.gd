# Debug render (not headless): godot --path godot --script res://tests/tools/char_floor_render.gd -- <out.png> [ids]
# Characters (default Fuma 11, Julius 4, Soma 1, Richter 5) standing idle on a floor row; green line = the floor surface.
# Feet must touch the line (a floating character = a pivot / anchor bug).
extends SceneTree
const FLOOR := 160
var frames := 0
var cv: Node2D
var ids: Array = [11, 4, 1, 5]

func _init() -> void:
	cv = Node2D.new()
	cv.scale = Vector2(4.0, 4.0)
	root.add_child(cv)

func _process(_d: float) -> bool:
	frames += 1
	var a := OS.get_cmdline_user_args()
	if frames == 1:
		if a.size() > 1:
			ids = []
			for s in a[1].split(","):
				ids.append(int(s))
		var h := StageHit.new()
		h.w = 40; h.h = 40
		h.data.resize(h.w * h.h * 2)
		var tile := 3
		if a.size() > 2:
			tile = int(a[2])   # e.g. 33 = 0x21, the one-way pillar tops of chapter 4
		for tx in h.w:
			h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = tile
		var ln := Line2D.new()
		var sy := FLOOR + (8 if tile == 0x31 else 0)
		ln.points = PackedVector2Array([Vector2(0, sy), Vector2(400, sy)])
		ln.width = 0.5
		ln.default_color = Color.GREEN
		cv.add_child(ln)
		for i in ids.size():
			var kit := CharacterRegistry.kit(ids[i])
			var p := Player.new()
			p.def = kit.player_def()
			p.use_script = true
			p.hit = h
			p.facing = 1
			p.fx = 30.0 + i * 40; p.fy = float(FLOOR - 30); p.on_ground = false   # dropped: lands on the surface row of the tile (0x31 = row 8)
			p.position = Vector2(p.fx, p.fy)
			cv.add_child(p)
			kit.build(p, null, SaveData.new())
	if frames == 40:
		var out: String = a[0] if a.size() > 0 else "user://char_floor.png"
		root.get_texture().get_image().save_png(out)
		print("saved ", out)
		return true
	return false
