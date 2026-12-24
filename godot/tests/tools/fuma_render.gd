# Debug render (not headless): godot --path godot --script res://tests/tools/fuma_render.gd -- <out.png>
# Getsu Fuma character checklist step 12 (docs/characters/fuma.md 9): every OPD anim of p_fuma.opd (35) at its middle frame, facing right
# (top row of each pair) and left (bottom row), placed through the shared sprite pivot (SpriteFlip.place); green = feet line,
# red = body box (standing -4,-30,4,-1; crouch box for the crouch anims 3, 10, 22). Labels = OPD index. Scaled x1.4.
# FU-W1: with the second user arg `sword` (godot --path godot --script res://tests/tools/fuma_render.gd -- out.png sword) it renders instead a real X swing (FumaAttack,
# the shared weapon placement, `wpad` at weapon offset 0 in every stance) mid-swing: stand / crouch / air, both facings (left column = facing right).
extends SceneTree
const COLS := 9
const CW := 52
const CH := 48
var frames := 0
var cv: Node2D
var ps: Array = []

class Boxes extends Node2D:
	var cells: Array = []   # [feet position, box]
	func _draw() -> void:
		for c in cells:
			var f: Vector2 = c[0]
			draw_line(f + Vector2(-20, 0), f + Vector2(20, 0), Color.GREEN, 1.0)
			draw_rect(Rect2(f + c[1].position, c[1].size), Color.RED, false, 1.0)
			draw_string(ThemeDB.fallback_font, f + Vector2(-24, -36), c[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)

func _init() -> void:
	cv = Node2D.new()
	cv.scale = Vector2(1.4, 1.4)   # 8 rows fit the 960 x 540 window
	root.add_child(cv)

var swing_cells: Array = []

func _sword_setup() -> void:
	var kit := CharacterRegistry.kit(11)
	var def: CharacterDef = kit.player_def()
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((200 >> 4) * h.w + tx) * 2 + 1] = 3
	for stance in 3:
		for face in [1, -1]:
			var feet := Vector2(80 + stance * 140 + (0 if face == 1 else 70), 200.0)
			var p := Player.new()
			p.def = def
			p.use_script = true
			p.hit = h
			p.facing = face
			p.fx = feet.x; p.fy = feet.y; p.on_ground = true
			p.position = feet
			cv.add_child(p)
			kit.build(p, null, SaveData.new())
			swing_cells.append([p, stance])
	cv.scale = Vector2(2.0, 2.0)

func _sword_step() -> void:
	if frames == 4:
		for c in swing_cells:
			var p: Player = c[0]
			if c[1] == 1:
				p.script_in = Vector3(0, 0, 1)   # crouch
			elif c[1] == 2:
				p.fy -= 40.0; p.position.y -= 40.0; p.on_ground = false   # air
	if frames == 8:
		for c in swing_cells:
			(c[0].attack as FumaAttack).request(0)

func _process(_d: float) -> bool:
	frames += 1
	if OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "sword":
		if frames == 1:
			_sword_setup()
		_sword_step()
		if frames == 16:
			var a := OS.get_cmdline_user_args()
			root.get_texture().get_image().save_png(a[0])
			print("saved ", a[0])
			return true
		return false
	if frames == 1:
		var def: CharacterDef = load("res://characters/fuma/fuma.tres")
		var b := Boxes.new()
		var h := StageHit.new()   # empty grid: nothing solid, the players are frozen before they move
		h.w = 40; h.h = 40
		h.data.resize(h.w * h.h * 2)
		for i in 35:
			for face in [1, -1]:
				var row := (i / COLS) * 2 + (0 if face == 1 else 1)
				var feet := Vector2(28 + (i % COLS) * CW, 40 + row * CH)
				var p := Player.new()
				p.def = def
				p.use_script = true
				p.hit = h
				p.fx = feet.x; p.fy = feet.y; p.on_ground = true
				p.position = feet
				cv.add_child(p)
				ps.append([p, i, face, feet])
				b.cells.append([feet, def.low_box if i in [3, 10, 22] else def.body_box, str(i)])
		cv.add_child(b)
	if frames == 3:
		for e in ps:
			var p: Player = e[0]
			p.process_mode = Node.PROCESS_MODE_DISABLED
			p.position = e[3]   # the empty grid lets the player fall a few px in the frames before the freeze
			var n := "a%03d" % e[1]
			if not p.spr.sprite_frames.has_animation(n):
				continue
			p.spr.animation = n
			p.spr.frame = p.spr.sprite_frames.get_frame_count(n) / 2
			p.facing = e[2]
			var o: Vector2 = p.spr.sprite_frames.get_meta("offsets")[n][p.spr.frame]
			SpriteFlip.place(p.spr, o, e[2] < 0)
	if frames == 6:
		var args := OS.get_cmdline_user_args()
		var out: String = args[0] if args.size() > 0 else "user://fuma.png"
		root.get_texture().get_image().save_png(out)
		print("saved ", out)
		return true
	return false
