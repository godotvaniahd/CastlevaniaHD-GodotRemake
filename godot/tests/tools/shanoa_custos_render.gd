# Windowed: <Godot> --path godot --script res://tests/tools/shanoa_custos_render.gd -- <output prefix>   (docs/attacks/glyph/custos.md step 12)
# Dextro Custos on X (top row) and Sinestro Custos on Y (bottom row), facing right and left, at 1, 6, 12, 20 and 30 frames after the press; one PNG per time.
extends SceneTree
var ps: Array = []
var f := -20
var pre := "user://custos"

func _init() -> void:
	SePlayer.enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		pre = a[0]
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.27, 0.33)
	bg.size = Vector2(2000, 2000)
	bg.z_index = -4000
	root.add_child(bg)
	var world := Node2D.new()
	world.scale = Vector2(3, 3)
	root.add_child(world)
	for i in 4:
		var h := StageHit.new()
		h.w = 60
		h.h = 40
		h.data.resize(h.w * h.h * 2)
		var kit := CharacterRegistry.kit(6)
		var p := Player.new()
		p.def = kit.player_def()
		p.hit = h
		p.use_script = true
		p.facing = 1 if i % 2 == 0 else -1
		p.on_ground = true
		var at := Vector2(100 + 200 * (i % 2), 90 + 110 * (i / 2))
		for tx in h.w:
			h.set_type(tx, int(at.y) / 16 + 1, 3)
		p.fx = at.x
		p.fy = float((int(at.y) / 16 + 1) * 16)
		p.position = Vector2(p.fx, p.fy)
		world.add_child(p)
		kit.build(p, null, SaveData.new())
		p.attack.set_hands(ItemDef.of(188), ItemDef.of(189))
		ps.append(p)

func _physics_process(_dt: float) -> bool:
	f += 1
	if f == 0:
		for i in 4:
			ps[i].facing = 1 if i % 2 == 0 else -1
			ps[i].attack.request(i / 2)
	return false

func _process(_dt: float) -> bool:
	if f in [1, 6, 12, 20, 30] and not has_meta("s%d" % f):
		set_meta("s%d" % f, true)
		root.get_texture().get_image().save_png("%s_%02d.png" % [pre, f])
	if f > 60:
		print("left: ", ps.map(func(p) -> int: return p.attack.weapon_shots.size()))
		quit()
	return false
